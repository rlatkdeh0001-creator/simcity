extends RefCounted
## v1: 8-byte magic, little-endian u32 version and JSON byte count,
## SHA-256(JSON), UTF-8 JSON, then contiguous Zstandard frames in section order.
const MAGIC := "CDSAVE\r\n"
const FORMAT_VERSION := 1
const SECTION_NAMES := ["model", "population", "happiness", "view"]
const PREFIX_SIZE := 48
const MAX_HEADER := 64 * 1024
const MAX_SECTION := 256 * 1024 * 1024
const MAX_TOTAL := 512 * 1024 * 1024

static func _error(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "error": message}

static func _sha256(data: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	return hash.finish()

# JSON numbers are parsed as doubles. Keep full-width integer seeds/balances
# as decimal strings only outside the exact range, then restore the int type.
const EXACT_INT := 9007199254740991

static func _integer(value: Variant) -> bool:
	return value is int or (value is float and absf(value) <= EXACT_INT and floorf(value) == value)

static func _metadata_valid(header: Dictionary) -> bool:
	for key in ["game_build", "saved_at", "city_name"]:
		if not header.get(key) is String or header[key].is_empty() or header[key].length() > 1024:
			return false
	for key in ["population", "game_day"]:
		if not _integer(header.get(key)) or header[key] < 0 or header[key] > EXACT_INT:
			return false
	var map: Variant = header.get("map")
	if not map is Dictionary or map.size() != 4:
		return false
	for key in ["width", "height"]:
		if not _integer(map.get(key)) or map[key] <= 0 or map[key] > EXACT_INT:
			return false
	for number: Variant in [header.get("playtime_seconds"), map.get("cell_meters")]:
		if not (number is int or number is float) or not is_finite(number) or number < 0:
			return false
	return map.cell_meters > 0 and _integer(map.get("seed")) and _integer(header.get("funds"))

static func _validate_header(header: Dictionary, version: int, remaining: int) -> Dictionary:
	var invalid := _error("header", "저장 정보가 올바르지 않습니다.")
	if header.size() != 10 or not _integer(header.get("format_version")):
		return invalid
	if header.format_version > FORMAT_VERSION:
		return _error("newer_version", "더 새 버전에서 만든 저장입니다.")
	if header.format_version != version or not header.get("map") is Dictionary:
		return invalid
	for pair in [[header, "funds"], [header.map, "seed"]]:
		var number: Variant = pair[0].get(pair[1])
		if number is String and number.is_valid_int() and str(number.to_int()) == number:
			pair[0][pair[1]] = number.to_int()
	if not _metadata_valid(header):
		return invalid
	for key in ["funds", "population", "game_day", "format_version"]:
		header[key] = int(header[key])
	for key in ["width", "height", "seed"]:
		header.map[key] = int(header.map[key])
	if not header.get("sections") is Array or header.sections.size() != SECTION_NAMES.size():
		return _error("section", "필수 저장 구획이 없습니다.")
	var total := 0
	for i in SECTION_NAMES.size():
		var d: Variant = header.sections[i]
		if not d is Dictionary or not d.get("name") is String or d.name != SECTION_NAMES[i]:
			return _error("section", "저장 구획이 올바르지 않습니다: " + SECTION_NAMES[i])
		if not _integer(d.get("version")) or d.version < 1:
			return invalid
		if d.version > 1:
			return _error("newer_version", "더 새 버전에서 만든 저장입니다.")
		d.version = int(d.version)
		for key in ["sha256", "stored_sha256"]:
			if not d.get(key) is String or d[key].length() != 64 or not d[key].is_valid_hex_number(false):
				return invalid
		for key in ["raw_size", "stored_size"]:
			if not _integer(d.get(key)) or d[key] < 8 or d[key] > MAX_SECTION:
				return _error("size", "저장 구획 크기가 잘못되었습니다: " + d.name)
			d[key] = int(d[key])
		total += d.raw_size
		remaining -= d.stored_size
	if remaining != 0 or total > MAX_TOTAL:
		return _error("size", "저장 파일 크기가 잘못되었습니다.")
	return {"ok": true}

static func write(path: String, metadata: Dictionary, sections: Dictionary, validate_old: Callable = Callable()) -> Dictionary:
	# Godot registers an empty config/version even in unversioned projects,
	# so ProjectSettings.get_setting never reaches its development fallback.
	if metadata.get("game_build") is String and metadata.game_build.is_empty():
		metadata = metadata.duplicate()
		metadata.game_build = "S1-dev"
	if metadata.size() != 8 or not _metadata_valid(metadata) or sections.size() != SECTION_NAMES.size():
		return _error("metadata", "저장할 도시 정보가 올바르지 않습니다.")
	if path.get_file().is_empty():
		return _error("path", "저장 파일 이름이 없습니다.")
	var target := ProjectSettings.globalize_path(path)
	var tmp := target + ".tmp"
	if DirAccess.make_dir_recursive_absolute(target.get_base_dir()) != OK:
		return _error("path", "저장 폴더를 만들 수 없습니다.")
	for name in [target, tmp, target + ".bak"]:
		if DirAccess.dir_exists_absolute(name):
			return _error("path", "저장할 위치에 같은 이름의 폴더가 있습니다.")
	# Unlink stale temporary files rather than writing through a possible link.
	if FileAccess.file_exists(tmp) and DirAccess.remove_absolute(tmp) != OK:
		return _error("write", "이전 임시 파일을 지울 수 없습니다.")
	var result := _write_temp(tmp, metadata, sections)
	if result.ok:
		result = _replace(target, tmp, result.header, validate_old)
	if not result.ok and FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	return result

static func _write_temp(path: String, metadata: Dictionary, sections: Dictionary) -> Dictionary:
	var header := metadata.duplicate(true)
	if header.map.seed < -EXACT_INT or header.map.seed > EXACT_INT:
		header.map.seed = str(header.map.seed)
	if header.funds < -EXACT_INT or header.funds > EXACT_INT:
		header.funds = str(header.funds)
	header.format_version = FORMAT_VERSION
	header.sections = []
	var frames: Array[PackedByteArray] = []
	var total := 0
	for section: String in SECTION_NAMES:
		if not sections.get(section) is Dictionary:
			return _error("section", "저장할 구획이 없습니다: " + section)
		var raw := var_to_bytes(sections[section])
		total += raw.size()
		if raw.is_empty() or raw.size() > MAX_SECTION or total > MAX_TOTAL:
			return _error("size", "저장 구획 크기가 잘못되었습니다: " + section)
		var frame := raw.compress(FileAccess.COMPRESSION_ZSTD)
		if frame.is_empty() or frame.size() > MAX_SECTION:
			return _error("compress", "저장 구획을 압축할 수 없습니다: " + section)
		frames.append(frame)
		header.sections.append({"name": section, "version": 1, "raw_size": raw.size(),
			"stored_size": frame.size(), "sha256": _sha256(raw).hex_encode(),
			"stored_sha256": _sha256(frame).hex_encode()})
	var json := JSON.stringify(header, "", true, true).to_utf8_buffer()
	if json.size() > MAX_HEADER:
		return _error("header", "저장 정보가 너무 큽니다.")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return _error("write", "저장 파일을 쓸 수 없습니다.")
	file.store_buffer(MAGIC.to_ascii_buffer())
	file.store_32(FORMAT_VERSION)
	file.store_32(json.size())
	file.store_buffer(_sha256(json))
	file.store_buffer(json)
	for frame in frames:
		file.store_buffer(frame)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return _error("write", "저장 파일을 끝까지 쓰지 못했습니다.")
	var verified := read_one(path)
	if not verified.ok:
		return verified
	return {"ok": true, "header": verified.header}

static func _replace(path: String, tmp: String, header: Dictionary, validate_old: Callable) -> Dictionary:
	var backup := path + ".bak"
	var rotated := false
	if FileAccess.file_exists(path):
		var old := read_one(path)
		if old.ok and validate_old.is_valid():
			old = validate_old.call(old, false)
		if not old.ok and old.code in ["open", "newer_version", "old_version"]:
			return old
		# Never rotate a broken primary over the only usable backup. A crash
		# between renames is recoverable even when the primary is missing.
		if old.ok or not FileAccess.file_exists(backup):
			if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
				return _error("backup", "이전 백업을 교체할 수 없습니다.")
			if DirAccess.rename_absolute(path, backup) != OK:
				return _error("backup", "기존 저장 파일을 백업할 수 없습니다.")
			rotated = true
		elif DirAccess.remove_absolute(path) != OK:
			return _error("replace", "손상된 저장 파일을 교체할 수 없습니다.")
	if DirAccess.rename_absolute(tmp, path) != OK:
		if rotated:
			DirAccess.rename_absolute(backup, path)
		return _error("replace", "새 저장 파일로 교체할 수 없습니다.")
	return {"ok": true, "header": header}

static func read(path: String) -> Dictionary:
	var primary := read_one(path)
	if primary.ok or primary.code in ["newer_version", "old_version"]:
		return primary
	var backup := read_one(path + ".bak")
	if not backup.ok:
		return primary
	backup.recovered = true
	return backup

static func read_one(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _error("open", "저장 파일을 열 수 없습니다.")
	if file.get_length() < PREFIX_SIZE or file.get_buffer(8) != MAGIC.to_ascii_buffer():
		return _error("magic", "올바른 저장 파일이 아닙니다.")
	var version := file.get_32()
	if version > FORMAT_VERSION:
		return _error("newer_version", "더 새 버전에서 만든 저장입니다.")
	if version < 1:
		return _error("old_version", "지원하지 않는 이전 저장 형식입니다.")
	var size := file.get_32()
	if size <= 0 or size > MAX_HEADER or size > file.get_length() - PREFIX_SIZE:
		return _error("header", "저장 정보 길이가 잘못되었습니다.")
	var digest := file.get_buffer(32)
	var json := file.get_buffer(size)
	if json.size() != size or _sha256(json) != digest:
		return _error("header", "저장 정보가 손상되었습니다.")
	var parser := JSON.new()
	if parser.parse(json.get_string_from_utf8()) != OK or not parser.data is Dictionary:
		return _error("header", "저장 정보를 읽을 수 없습니다.")
	var header: Dictionary = parser.data
	var validation := _validate_header(header, version, file.get_length() - file.get_position())
	if not validation.ok:
		return validation
	var sections := {}
	for descriptor: Dictionary in header.sections:
		var frame := file.get_buffer(int(descriptor.stored_size))
		if frame.size() != descriptor.stored_size or _sha256(frame).hex_encode() != descriptor.stored_sha256:
			return _error("checksum", "압축된 저장 구획이 손상되었습니다: " + descriptor.name)
		var raw := frame.decompress(int(descriptor.raw_size), FileAccess.COMPRESSION_ZSTD)
		if raw.size() != descriptor.raw_size or _sha256(raw).hex_encode() != descriptor.sha256:
			return _error("checksum", "저장 구획이 손상되었습니다: " + descriptor.name)
		# bytes_to_var forbids full objects, but permits object IDs and can
		# allocate containers directly from untrusted lengths. Check tags first.
		if _value_end(raw, 0, 0) != raw.size():
			return _error("data", "허용되지 않은 저장 자료입니다: " + descriptor.name)
		var data: Variant = bytes_to_var(raw)
		if not data is Dictionary or var_to_bytes(data) != raw:
			return _error("data", "저장 구획을 읽을 수 없습니다: " + descriptor.name)
		sections[descriptor.name] = data
	return _migrate(version, {"ok": true, "header": header, "sections": sections, "recovered": false})

static func _migrate(version: int, save: Dictionary) -> Dictionary:
	while version < FORMAT_VERSION:
		match version:
			# Register each vN -> vN+1 here once a second format exists.
			_: return _error("old_version", "지원하지 않는 이전 저장 형식입니다.")
		version += 1
	return save

# Allow only the data subset of Godot 4's little-endian Variant encoding.
# Each value starts with a 32-bit type/flags word; variable fields are padded
# to four bytes. No RID, object (even by ID), callable, signal or script type.
const WIDE := 1 << 16
const MAX_ITEMS := 2000000
const PACKED_STRIDE := {
	TYPE_STRING: 1, TYPE_STRING_NAME: 1, TYPE_PACKED_BYTE_ARRAY: 1,
	TYPE_PACKED_INT32_ARRAY: 4, TYPE_PACKED_FLOAT32_ARRAY: 4,
	TYPE_PACKED_INT64_ARRAY: 8, TYPE_PACKED_FLOAT64_ARRAY: 8,
	TYPE_PACKED_VECTOR2_ARRAY: 8, TYPE_PACKED_VECTOR3_ARRAY: 12,
	TYPE_PACKED_COLOR_ARRAY: 16, TYPE_PACKED_VECTOR4_ARRAY: 16,
}

static func _value_end(raw: PackedByteArray, pos: int, depth: int) -> int:
	if depth > 48 or pos + 4 > raw.size():
		return -1
	var kind := raw.decode_u32(pos)
	pos += 4
	match kind:
		TYPE_NIL: return pos
		TYPE_BOOL, TYPE_INT, TYPE_FLOAT: return pos + 4
		TYPE_INT | WIDE, TYPE_FLOAT | WIDE, TYPE_VECTOR2, TYPE_VECTOR2I: return pos + 8
		TYPE_VECTOR3, TYPE_VECTOR3I: return pos + 12
		TYPE_VECTOR4, TYPE_VECTOR4I, TYPE_RECT2, TYPE_RECT2I, TYPE_COLOR: return pos + 16
		TYPE_TRANSFORM2D: return pos + 24
	# Typed containers use two flag bits per type. Accept builtin types
	# only, never the class-name or script-path forms.
	if (kind & 0xffff) in [TYPE_ARRAY, TYPE_DICTIONARY]:
		var flags := kind >> 16
		kind &= 0xffff
		for i in (2 if kind == TYPE_DICTIONARY else 1):
			if flags & 3:
				if (flags & 3) != 1 or pos + 4 > raw.size():
					return -1
				var builtin := raw.decode_u32(pos)
				if builtin >= TYPE_MAX or (builtin >= TYPE_NODE_PATH and builtin <= TYPE_SIGNAL):
					return -1
				pos += 4
			flags >>= 2
		if flags != 0:
			return -1
	if pos + 4 > raw.size():
		return -1
	var count := raw.decode_u32(pos)
	pos += 4
	if PACKED_STRIDE.has(kind):
		return pos + ((count * int(PACKED_STRIDE[kind]) + 3) & ~3)
	if count > MAX_ITEMS:
		return -1
	if kind == TYPE_PACKED_STRING_ARRAY:
		for i in count:
			if pos + 4 > raw.size():
				return -1
			pos += 4 + ((raw.decode_u32(pos) + 3) & ~3)
		return pos
	if kind != TYPE_ARRAY and kind != TYPE_DICTIONARY:
		return -1
	for i in (2 * count if kind == TYPE_DICTIONARY else count):
		pos = _value_end(raw, pos, depth + 1)
		if pos < 0 or pos > raw.size():
			return -1
	return pos
