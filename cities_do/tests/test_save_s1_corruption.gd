extends SceneTree

const Save = preload("res://core/save_game.gd")
const Model = preload("res://core/city_model.gd")
const Adapter = preload("res://core/city_simulation_worker.gd")
const PREFIX_SIZE := 48
var path := "user://s1-corruption-%d.cdsave" % OS.get_process_id()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("SAVE S1 corruption: " + label)

func _initialize() -> void:
	_cleanup()
	check(_run(), "completed all corruption and recovery cases")
	_cleanup()
	print("SAVE S1 corruption: %d/%d passed" % [checks - failures, checks])
	quit(1 if failures else 0)

func _cleanup() -> void:
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func _hash(data: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish()

func _snapshot(city) -> PackedByteArray:
	var captured := Adapter.capture(city)
	check(not captured.is_empty(), "idle city snapshot available")
	return _hash(var_to_bytes(captured))

func _put(bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	check(file != null, "open damage fixture")
	if file == null: return
	if not bytes.is_empty(): file.store_buffer(bytes)
	file.close()
	check(FileAccess.get_file_as_bytes(path) == bytes, "exact damage fixture on disk")

func _reject(city, bytes: PackedByteArray, label: String, code := "") -> void:
	_put(bytes)
	var before := _snapshot(city)
	var result := Save.load_game(path)
	check(result.get("ok") is bool and not result.ok and not result.has("city"), label + ": rejected")
	check(result.get("error") is String and not result.error.is_empty(), label + ": explanation")
	check(result.get("code") is String and not result.code.is_empty() and (code.is_empty() or code == result.code), label + ": code")
	check(_snapshot(city) == before, label + ": live city unchanged")

# Rebuild both the declared lengths and the header digest so these cases
# must fail at version/section/type validation, not just an unrelated checksum.
func _repack(header: Dictionary, body: PackedByteArray) -> PackedByteArray:
	var json := JSON.stringify(header, "", true, true).to_utf8_buffer()
	var prefix := "CDSAVE\r\n".to_ascii_buffer()
	prefix.resize(16)
	prefix.encode_u32(8, header.format_version)
	prefix.encode_u32(12, json.size())
	return prefix + _hash(json) + json + body

func _run() -> bool:
	var city := Model.new(100, 100, 42)
	check(city.add_road(PackedVector2Array([Vector2(10, 40), Vector2(42, 40)])).ok, "live road fixture")
	city.city_name = "이전 도시"
	var saved := Save.save(city, path)
	check(saved.ok, "save fixture: " + str(saved.get("error", "")))
	if not saved.ok: return false
	var original := FileAccess.get_file_as_bytes(path)
	var body := original.slice(PREFIX_SIZE + original.decode_u32(12))
	var header: Dictionary = saved.header.duplicate(true)
	check(header.sections.size() == 4 and header.sections[-1].name == "view", "v1 sections")
	check(not FileAccess.file_exists(path + ".bak"), "no backup masks the failure cases")
	city.city_name = "현재 도시"
	city.funds += 123
	_reject(city, PackedByteArray(), "empty")
	_reject(city, original.slice(0, original.size() >> 1), "truncated")
	var changed := original.duplicate()
	changed[-1] ^= 1
	_reject(city, changed, "one changed payload byte", "checksum")
	changed = original.duplicate()
	changed[PREFIX_SIZE + 3] ^= 1
	_reject(city, changed, "one changed header byte", "header")
	var future := header.duplicate(true)
	future.format_version = 99
	_reject(city, _repack(future, body), "version 99", "newer_version")
	var missing := header.duplicate(true)
	var last: Dictionary = missing.sections.pop_back()
	var without_view := body.slice(0, body.size() - int(last.stored_size))
	_reject(city, _repack(missing, without_view), "missing view", "section")
	var oversized := header.duplicate(true)
	oversized.sections[0].raw_size = 0x7fffffff
	_reject(city, _repack(oversized, body), "oversized output", "size")
	var unsafe := header.duplicate(true)
	var raw := var_to_bytes_with_objects({"nested": [Resource.new()]})
	var frame := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var view: Dictionary = unsafe.sections[-1]
	view.raw_size = raw.size()
	view.stored_size = frame.size()
	view.sha256 = _hash(raw).hex_encode()
	view.stored_sha256 = _hash(frame).hex_encode()
	_reject(city, _repack(unsafe, without_view + frame), "serialized object", "data")
	var sections := Save.capture_sections(city)
	var tax: Dictionary = sections.population.population.tax_policy
	tax.version = 99
	check(Save.ContainerFile._write_temp(path,header,sections).ok,"valid checksums, newer tax checkpoint")
	_reject(city,FileAccess.get_file_as_bytes(path),"tax version 99","newer_version")
	tax.version = 1
	tax.last_assessed = ["0"]
	check(Save.ContainerFile._write_temp(path,header,sections).ok,"valid checksums, bad tax cells")
	_reject(city,FileAccess.get_file_as_bytes(path),"tax amounts","invalid_state")

	# Checksum-valid payloads must be safe for the next tick, not just import.
	var damaged := []
	for pair in [["next_day",-INF],["next_day",0.0],["next_day",172800.0],["next_day",1.0],
			["elapsed",-1.0],["elapsed",INF],["elapsed",NAN],["bucket",75],["bucket",-1],["bucket",1.5],["tax","bad"]]:
		sections = Save.capture_sections(city)
		if pair[0] == "tax":
			sections.population.population.tax_policy.last_assessed[4] = pair[1]
		else:
			sections.happiness.happiness[pair[0]] = pair[1]
		check(Save.ContainerFile._write_temp(path,header,sections).ok,"checksum fixture " + str(pair))
		damaged.append(FileAccess.get_file_as_bytes(path))
		_reject(city,damaged[-1],str(pair),"invalid_state")
	_put(original)
	var second := Save.save(city, path)
	check(second.ok, "save second generation")
	if not second.ok: return false
	var backup := path + ".bak"
	check(FileAccess.file_exists(backup) and FileAccess.get_file_as_bytes(backup) == original, "backup is the first generation")
	var current := FileAccess.get_file_as_bytes(path)
	for bytes in damaged:
		_put(bytes)
		var fallback := Save.load_game(path)
		check(fallback.ok and fallback.recovered and fallback.city.city_name == "이전 도시","nested state fallback")
	_put(current.slice(0, current.size() >> 1))
	var before := _snapshot(city)
	var recovered := Save.load_game(path)
	check(recovered.ok and recovered.recovered, "truncation recovered from backup")
	check(recovered.ok and recovered.city.city_name == "이전 도시" and recovered.city.funds == header.funds, "recovered the right generation")
	check(_snapshot(city) == before, "successful recovery did not replace the live city")
	check(Save.save(city, path).ok, "save over damaged primary")
	check(FileAccess.file_exists(backup) and FileAccess.get_file_as_bytes(backup) == original, "damaged primary did not displace good backup")
	check(not FileAccess.file_exists(path + ".tmp"), "no leftover temporary file")
	sections = Save.capture_sections(city)
	sections.view.map_zoom = 0.0
	check(Save.ContainerFile._write_temp(path,second.header,sections).ok,"valid checksums, invalid camera")
	recovered = Save.load_game(path)
	check(recovered.ok and recovered.recovered and recovered.city.city_name == "이전 도시","semantic recovery")
	check(Save.save(city,path).ok,"save after semantic recovery")
	check(FileAccess.get_file_as_bytes(backup) == original,"unusable primary did not displace valid backup")
	return true
