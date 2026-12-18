extends RefCounted
## Developer shortcuts on the playable bottom HUD only. No polling or autosave.
const Save = preload("res://core/save_game.gd")
const SLOT := "user://saves/dev.cdsave"

static func handle(game, code: Key) -> void:
	if game.showcase_view or not game.has_method("developer_tools_enabled") or not game.developer_tools_enabled(): return
	var tree: SceneTree = game.get_tree()
	if tree.current_scene != game or game.keyboard_camera.text_input_active(): return
	game.get_viewport().set_input_as_handled()
	if code == KEY_F5:
		var result: Dictionary = Save.save(game.city, SLOT, {"map_zoom":game.map_zoom, "origin":game.origin, "simulation_speed":game.simulation_speed})
		game.message = "" if result.ok else result.error
		game.refresh()
		return
	open_slot(game, SLOT)

## F9 and the bankruptcy face (F5b) share this path. Returns false when the save could not be opened.
static func open_slot(game, path: String) -> bool:
	var tree: SceneTree = game.get_tree()
	var loaded: Dictionary = Save.load_game(path, true)
	if not loaded.ok:
		game.message = loaded.error
		game.refresh()
		return false
	# Reuse the construction-session path: suppress fit_preview, bind every controller
	# to the validated model and let the outgoing main's _exit_tree join its worker.
	tree.set_meta("construction_session", {"city":loaded.city, "map_zoom":loaded.view.map_zoom,
		"origin":loaded.view.origin, "simulation_speed":loaded.view.simulation_speed, "recovered":loaded.recovered})
	if tree.change_scene_to_file("res://main.tscn") != OK:
		tree.remove_meta("construction_session")
		loaded.city.simulation.shutdown()
		game.message = "저장한 도시를 열지 못했습니다."
		game.refresh()
		return false
	return true

static func restore_playback(game, speed: float, recovered: bool) -> void:
	# The subclass creates these controls after main._ready, before the first frame.
	game.simulation_speed = speed
	game.speed_button.text = "%d×" % int(speed)
	if not game.paused: game.toggle_pause()
	if recovered:
		game.message = "저장 파일을 읽지 못해 이전 백업을 열었습니다."
		game.refresh()
