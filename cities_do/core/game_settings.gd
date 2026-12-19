extends RefCounted
## F7b settings (DECISION_KO.md s2-B, user 2026-12-09 "모든 설정은 적용버튼을눌러야 적용하자"):
## the values in `current` are the applied ones. The settings card edits a copy and only
## `apply()` (its [적용] button) changes the game, writes the file and makes them current.
## Stored in user://settings.cfg (tests point `path` at their own folder).
const Text = preload("res://core/menu_text.gd")
const SECTION := "settings"
const RESOLUTIONS := [Vector2i(1280, 820), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const FPS_LIMITS := [30, 60, 120, 144, 0] # 0 = 제한 없음
const AUTOSAVE_MINUTES := [0, 5, 10, 20, 30] # 0 = 끔
const BUSES := ["Music", "SFX"] # added under Master in code (no bus layout file / project.godot line)
const DEFAULTS := {
	"fullscreen":false, "resolution":"1280x820", "vsync":true, "fps_limit":0,
	"volume_master":80, "volume_music":70, "volume_sfx":80,
	"autosave_minutes":10, "language":"ko",
	"tutorial_goals":true, # F9 first-goals card (× turns it off, 설정 > 게임 turns it back on)
}
static var path := "user://settings.cfg"
static var current: Dictionary = {}
static var loaded := false
static var started := false
## Tests running in a real window turn this off so a fullscreen value is not pushed on the desktop.
static var touch_window := true

static func values() -> Dictionary:
	if not loaded: load_file()
	return current

static func get_value(key: String) -> Variant:
	return values().get(key, DEFAULTS.get(key))

static func resolution_text(size: Vector2i) -> String: return "%dx%d" % [size.x, size.y]
static func resolution_size(text: String) -> Vector2i:
	var parts := text.split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int(): return RESOLUTIONS[0]
	return Vector2i(int(parts[0]), int(parts[1]))

## Unknown or out-of-range stored values fall back to the default (a hand-edited file
## can never crash the menu or set a 0 px window).
static func sanitize(raw: Dictionary) -> Dictionary:
	var clean := DEFAULTS.duplicate()
	for key in DEFAULTS:
		if not raw.has(key): continue
		var value: Variant = raw[key]
		match key:
			"fullscreen", "vsync", "tutorial_goals":
				if value is bool: clean[key] = value
			"resolution":
				for size in RESOLUTIONS:
					if str(value) == resolution_text(size): clean[key] = str(value)
			"fps_limit":
				if int(value) in FPS_LIMITS: clean[key] = int(value)
			"autosave_minutes":
				if int(value) in AUTOSAVE_MINUTES: clean[key] = int(value)
			"language":
				if str(value) in Text.T: clean[key] = str(value)
			_:
				if value is int or value is float: clean[key] = clampi(int(value), 0, 100)
	return clean

static func load_file() -> Dictionary:
	var file := ConfigFile.new()
	var raw := {}
	if file.load(path) == OK:
		for key in DEFAULTS:
			if file.has_section_key(SECTION, key): raw[key] = file.get_value(SECTION, key)
	current = sanitize(raw)
	loaded = true
	Text.language = current.language
	return current

static func save_file(data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := ConfigFile.new()
	for key in DEFAULTS: file.set_value(SECTION, key, data.get(key, DEFAULTS[key]))
	return file.save(path) == OK

## One value changed outside the settings card (F9 goal card ×): keep it current and write the
## file, without pushing window/audio values again.
static func set_value(key: String, value: Variant) -> bool:
	if not loaded: load_file()
	var data: Dictionary = current.duplicate()
	data[key] = value
	current = sanitize(data)
	return save_file(current)

## [적용]: push every value to the engine, keep it as current and write the file.
static func apply(data: Dictionary, tree: SceneTree = null) -> bool:
	var previous: Dictionary = current.duplicate() if loaded else {}
	current = sanitize(data)
	loaded = true
	push(tree, previous)
	return save_file(current)

## Engine side of the values (startup and [적용]). Window size/mode only when they changed,
## so starting the game never resizes a window the player did not touch.
static func push(tree: SceneTree = null, previous: Dictionary = {}):
	Text.language = current.language
	ensure_buses()
	set_volume("Master", current.volume_master)
	set_volume("Music", current.volume_music)
	set_volume("SFX", current.volume_sfx)
	Engine.max_fps = current.fps_limit
	if not touch_window or DisplayServer.get_name() == "headless": return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if current.vsync else DisplayServer.VSYNC_DISABLED)
	var window: Window = tree.root if tree != null else null
	if window == null: return
	var changed: bool = previous.is_empty() or previous.fullscreen != current.fullscreen or previous.resolution != current.resolution
	if not changed: return
	if current.fullscreen:
		window.mode = Window.MODE_FULLSCREEN
	else:
		if window.mode != Window.MODE_WINDOWED: window.mode = Window.MODE_WINDOWED
		if previous.is_empty() and current.resolution == DEFAULTS.resolution: return
		window.size = resolution_size(current.resolution)
		var screen := DisplayServer.window_get_current_screen()
		var area := DisplayServer.screen_get_usable_rect(screen)
		window.position = area.position + (area.size - window.size) / 2

static func ensure_buses():
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) != -1: continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
		AudioServer.set_bus_send(index, "Master")

## 0..100 slider value -> bus gain. 100 = 0 dB, 50 = -6 dB, 0 = muted.
static func volume_db(percent: int) -> float:
	return -80.0 if percent <= 0 else linear_to_db(percent / 100.0)

static func set_volume(bus: String, percent: int):
	var index := AudioServer.get_bus_index(bus)
	if index == -1: return
	AudioServer.set_bus_volume_db(index, volume_db(percent))
	AudioServer.set_bus_mute(index, percent <= 0)

static func autosave_seconds() -> float:
	return float(get_value("autosave_minutes")) * 60.0

## Main menu start: read the file once and push it (audio, fps, saved window size/mode).
static func startup(tree: SceneTree):
	if started: return
	started = true
	if not loaded: load_file()
	push(tree)
