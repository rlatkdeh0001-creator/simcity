extends RefCounted
## S1 entry points: synchronous, opt-in, never used from simulation or draw loops.
const State = preload("res://core/save_state.gd")
const ContainerFile = preload("res://core/save_file.gd")
const DEFAULT_VIEW = {"origin":Vector2.ZERO,"map_zoom":0.65,"simulation_speed":1.0}
static var calls := 0

static func _valid_view(view: Dictionary, map_id: Variant) -> bool:
	if not view.get("origin") is Vector2 or not view.origin.is_finite(): return false
	if not (view.get("map_zoom") is float or view.get("map_zoom") is int): return false
	if map_id is int and map_id == 1 and (view.map_zoom < 0.15 or view.map_zoom > 3.0): return false
	return view.map_zoom > 0 and is_finite(view.map_zoom) and view.get("simulation_speed") in [1.0,3.0]

static func capture_sections(city, view: Dictionary = {}) -> Dictionary:
	var camera := DEFAULT_VIEW.duplicate()
	for key in camera:
		if view.has(key): camera[key] = view[key]
	if not _valid_view(camera,city.map_id): return {}
	return State.capture(city,camera)

static func save(city, path: String, view: Dictionary = {}) -> Dictionary:
	calls += 1
	var body := capture_sections(city,view)
	if body.is_empty(): return {"ok":false,"code":"not_ready","error":"도시 변경을 모두 반영한 뒤 다시 저장해 주세요."}
	var m: Dictionary = body.model
	var header := {
		"game_build":ProjectSettings.get_setting("application/config/version","S1-dev"),
		"saved_at":Time.get_datetime_string_from_system(true) + "Z",
		"city_name":m.city_name,"population":body.population.population.people.size(),
		"funds":m.funds,"game_day":city.clock.day(),
		"playtime_seconds":m.clock.game_seconds / city.Clock.SCALE,
		"map":{"width":m.width,"height":m.height,"seed":m.rng.seed,"cell_meters":4},
	}
	return ContainerFile.write(path,header,body,_install_candidate)

static func _install_candidate(data: Dictionary, restart_worker: bool) -> Dictionary:
	if not _valid_view(data.sections.view,data.sections.model.get("map_id",0)):
		return {"ok":false,"code":"invalid_view","error":"도시 화면 정보가 올바르지 않습니다."}
	var result := State.restore(data.sections,restart_worker)
	if result.ok:
		result.header = data.header
		result.recovered = data.get("recovered",false)
	return result

static func load_game(path: String, restart_worker: bool = false) -> Dictionary:
	calls += 1
	var data := ContainerFile.read(path)
	if not data.ok: return data
	var result := _install_candidate(data,restart_worker)
	if result.ok or data.recovered or result.code in ["newer_version","old_version"] or not FileAccess.file_exists(path + ".bak"): return result
	# A valid checksum does not guarantee a usable city. Try the old generation
	# even when the damaged record failed at the semantic validation step.
	var backup := ContainerFile.read_one(path + ".bak")
	if not backup.ok: return result
	backup.recovered = true
	return _install_candidate(backup,restart_worker)
