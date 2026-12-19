extends RefCounted
## F7a save slots on top of the S1 container (save_game.gd / save_file.gd, header untouched).
## SAVE_LOAD_PLAN_KO.md 2.6 (user decision 2026-12-09): auto every 10 min into 3 rotating
## slots, 1 slot on leaving the game (= 이어하기), 10 manual slots. A small JSON sidecar
## keeps the display label, kind, real save time and the list fields; a PNG sidecar keeps
## the thumbnail when the renderer can capture one.
const Save = preload("res://core/save_game.gd")
const ContainerFile = preload("res://core/save_file.gd")
const Clock = preload("res://core/city_clock.gd")
const Text = preload("res://core/menu_text.gd")
const EXTENSION := ".cdsave"
const AUTO_SLOTS := 3
const MANUAL_LIMIT := 10
const AUTOSAVE_SECONDS := 600.0 # Default interval (10분); the player's choice is GameSettings.autosave_minutes (F7b).
const EXIT_SLOT := "exit"
const THUMB_SIZE := Vector2i(528, 297)
## Tests point this at their own folder so user://saves stays clean.
static var directory := "user://saves"
## True once the main menu has run in this process: enables the Esc menu, autosave and
## the exit save. Scenes opened directly (old tests, editor F6) keep the old behaviour.
static var menu_session := false

static func path_for(slot: String) -> String: return directory.path_join(slot + EXTENSION)
static func meta_path(path: String) -> String: return path.trim_suffix(EXTENSION) + ".json"
static func thumb_path(path: String) -> String: return path.trim_suffix(EXTENSION) + ".png"

static func kind_of(slot: String) -> String:
	if slot == EXIT_SLOT: return "exit"
	if slot.begins_with("auto-"): return "auto"
	return "manual"

static func game_date(day: int) -> String:
	return Text.text("date_format") % [day / Clock.DAYS_PER_YEAR + 1, day % Clock.DAYS_PER_YEAR + 1]

static func clock_text(unix: float) -> String:
	var bias: int = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var t := Time.get_datetime_dict_from_unix_time(int(unix) + bias)
	return "%04d-%02d-%02d %02d:%02d" % [t.year, t.month, t.day, t.hour, t.minute]

static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

static func _write_json(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(data, "  ") + "\n")
	file.close()
	return true

## Newest first; auto and exit saves are mixed into the same order (s3-B).
static func list() -> Array:
	var found: Array = []
	var dir := DirAccess.open(directory)
	if dir == null: return found
	for file in dir.get_files():
		if not file.ends_with(EXTENSION): continue
		var path := directory.path_join(file)
		var slot := file.trim_suffix(EXTENSION)
		var meta := _read_json(meta_path(path))
		if meta.is_empty():
			var read := ContainerFile.read(path)
			if not read.ok: continue
			meta = {"city_name":str(read.header.get("city_name", "")), "population":int(read.header.get("population", 0)),
				"game_day":int(read.header.get("game_day", 0)), "saved_unix":float(FileAccess.get_modified_time(path))}
		var city_name := str(meta.get("city_name", ""))
		var label := str(meta.get("label", city_name))
		found.append({"path":path, "slot":slot, "kind":kind_of(slot), "label":label if not label.is_empty() else slot,
			"city_name":city_name, "population":int(meta.get("population", 0)), "game_day":int(meta.get("game_day", 0)),
			"saved_unix":float(meta.get("saved_unix", 0.0)),
			"thumb":thumb_path(path) if FileAccess.file_exists(thumb_path(path)) else ""})
	found.sort_custom(func(a, b): return a.saved_unix > b.saved_unix or (a.saved_unix == b.saved_unix and a.path < b.path))
	return found

static func latest() -> Dictionary:
	var all := list()
	return all[0] if not all.is_empty() else {}

static func manual_count() -> int:
	return list().filter(func(e): return e.kind == "manual").size()

## First free manual slot name, "" when the 10 manual slots are taken.
static func new_manual_slot() -> String:
	if manual_count() >= MANUAL_LIMIT: return ""
	var n := 1
	while FileAccess.file_exists(path_for("slot-%02d" % n)): n += 1
	return "slot-%02d" % n

## A missing auto slot first, otherwise the oldest of the three.
static func next_auto_slot() -> String:
	var oldest := ""
	var oldest_time := INF
	for i in range(1, AUTO_SLOTS + 1):
		var slot := "auto-%d" % i
		var path := path_for(slot)
		if not FileAccess.file_exists(path): return slot
		var time := float(_read_json(meta_path(path)).get("saved_unix", FileAccess.get_modified_time(path)))
		if time < oldest_time:
			oldest_time = time
			oldest = slot
	return oldest

## Game frame for the thumbnail. `bottom` (> 0) keeps only the map above the HUD dock,
## cut to 16:9 around the centre.
static func capture_image(viewport: Viewport, bottom: float = 0.0) -> Image:
	if DisplayServer.get_name() == "headless" or viewport == null: return null
	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty(): return null
	if bottom > 90.0 and bottom < image.get_height():
		var h := int(bottom)
		var w := mini(image.get_width(), int(h * 16.0 / 9.0))
		h = mini(h, int(w * 9.0 / 16.0))
		image = image.get_region(Rect2i((image.get_width() - w) / 2, 0, w, h))
	return image

static func save(city, view: Dictionary, slot: String, label: String, image: Image = null) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var path := path_for(slot)
	var result: Dictionary = Save.save(city, path, view)
	if not result.ok: return result
	var header: Dictionary = result.get("header", {})
	var name := label.strip_edges()
	if name.is_empty(): name = str(city.city_name)
	# Real time in ms so two saves in the same second still sort.
	_write_json(meta_path(path), {"label":name, "kind":kind_of(slot), "saved_unix":Time.get_unix_time_from_system(),
		"city_name":str(city.city_name), "population":int(header.get("population", 0)), "game_day":int(header.get("game_day", city.clock.day()))})
	var thumb := thumb_path(path)
	if image != null:
		var small := image.duplicate() as Image
		small.convert(Image.FORMAT_RGB8)
		small.resize(THUMB_SIZE.x, THUMB_SIZE.y, Image.INTERPOLATE_BILINEAR)
		small.save_png(thumb)
	elif FileAccess.file_exists(thumb):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(thumb))
	return {"ok":true, "path":path}

static func rename(path: String, label: String) -> bool:
	var name := label.strip_edges()
	if name.is_empty() or not FileAccess.file_exists(path): return false
	var meta := _read_json(meta_path(path))
	if meta.is_empty():
		for entry in list():
			if entry.path == path:
				meta = {"kind":entry.kind, "saved_unix":entry.saved_unix, "city_name":entry.city_name,
					"population":entry.population, "game_day":entry.game_day}
	meta.label = name
	return _write_json(meta_path(path), meta)

static func remove(path: String) -> void:
	for file in [path, path + ".bak", path + ".tmp", meta_path(path), thumb_path(path)]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

## Same path as F9/bankruptcy (dev_save.open_slot): validated model handed to a fresh main.tscn.
static func open(tree: SceneTree, path: String) -> Dictionary:
	var loaded: Dictionary = Save.load_game(path, true)
	if not loaded.ok: return {"ok":false, "error":str(loaded.get("error", Text.text("load_failed")))}
	tree.set_meta("construction_session", {"city":loaded.city, "map_zoom":loaded.view.map_zoom,
		"origin":loaded.view.origin, "simulation_speed":loaded.view.simulation_speed, "recovered":loaded.recovered})
	if tree.change_scene_to_file("res://main.tscn") != OK:
		tree.remove_meta("construction_session")
		loaded.city.simulation.shutdown()
		return {"ok":false, "error":Text.text("load_failed")}
	return {"ok":true}
