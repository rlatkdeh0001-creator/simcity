extends SceneTree

const City = preload("res://core/city_model.gd")
const Save = preload("res://core/save_game.gd")

var checks := 0
var failures := 0

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL F1 save: ", label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := ProjectSettings.globalize_path("res://.godot/f1-%s.cdsave" % Crypto.new().generate_random_bytes(16).hex_encode())
	_round_trip(path)
	_compatibility(path)
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			_check(DirAccess.remove_absolute(path + suffix) == OK, "remove test save")
	print("F1_SAVE checks=", checks, " failures=", failures)
	quit(1 if failures else 0)

func _round_trip(path: String) -> void:
	var city := City.new(2500, 2500)
	_check(not Save.capture_sections(city, {"map_zoom":0.10}).is_empty(), "legacy S1 fit-to-buildings zoom remains valid")
	if not _check(preload("res://core/map_highway.gd").install(city, City.CityMap.data), "start with the official interchanges"): return
	city.map_id = 1
	city.update_unlock_radius(0)
	_check(Save.capture_sections(city, {"map_zoom":0.149}).is_empty(), "overview never changes camera limits")
	var street := PackedVector2Array([Vector2(1200, 1170), Vector2(1300, 1170)])
	if not _check(city.add_road(street).ok, "road in starting area"): return
	var home := {}
	for parcel: Dictionary in city.zoning_grid.parcels.values():
		var placed := city.add_building_at(parcel.center, "residential")
		if placed.ok:
			home = placed.building
			break
	if not _check(not home.is_empty(), "home in starting area"): return
	city.population.import_fixture_state({
		"people":[{"id":1,"household_id":1,"age_years":30.0,"education":0,"origin":"test","workplace_id":-1,"job_stage":-1}],
		"households":[{"id":1,"home_id":home.id}],"next_person":2,"next_household":2})
	city.population.sync(city.buildings)
	city.enable_simulation_worker()
	city.simulation.worker.Suspend()
	city.advance_society(city.config.development_interval_seconds)
	_check(city.simulation.validation_publish(), "publish first worker tick")
	var residents: int = city.population.stats().population
	var earned := City.CityMap.radius(residents)
	_check(residents > 0 and city.unlock_radius_m == earned, "radius from published residents")
	var worker: Dictionary = city.simulation.worker.ExportCheckpoint()
	_check(worker.model.values.unlock_radius_m == earned, "detached city updated too")
	# A historical unlock can exceed the radius earned by today's residents.
	city.update_unlock_radius(1731)
	var peak := city.unlock_radius_m
	_check(peak > earned, "historical radius exceeds current entitlement")
	var saved := Save.save(city, path, {"map_zoom":0.15})
	city.simulation.resume()
	city.advance_society(city.config.development_interval_seconds)
	_check(city.simulation.validation_publish(), "publish after saving")
	worker = city.simulation.worker.ExportCheckpoint()
	_check(worker.model.values.unlock_radius_m == peak, "next step applies the main city's high-water mark")
	city.simulation.shutdown()
	if not _check(saved.ok, "save official city"): return
	var restored := Save.load_game(path, true)
	if not _check(restored.ok, "load official city with worker"): return
	var loaded = restored.city
	_check(not restored.recovered and loaded.map_id == 1, "primary file identifies official map")
	_check(loaded.width == city.width and loaded.height == city.height, "saved dimensions")
	_check(loaded.roads == city.roads, "preserve authored interchange geometry, ramps and player street")
	_check(loaded.power.add_plant(Vector2(9000, 5000)) == -1, "restored grid still bound to city")
	_check(restored.view.map_zoom == 0.15, "minimum wheel zoom")
	_check(loaded.unlock_radius_m == peak, "restore highest unlock, not current entitlement")
	loaded.advance_society(loaded.config.development_interval_seconds)
	_check(loaded.simulation.validation_publish(), "publish after worker restart")
	worker = loaded.simulation.worker.ExportCheckpoint()
	_check(worker.model.values.map_id == 1 and worker.model.values.unlock_radius_m == peak, "worker retained historical radius")
	_check(loaded.unlock_radius_m == peak, "lower population cannot shrink the map")
	loaded.simulation.shutdown()

func _compatibility(path: String) -> void:
	var data := Save.ContainerFile.read_one(path)
	if not _check(data.ok, "read S1 sections"): return
	var sections: Dictionary = data.sections
	var model: Dictionary = sections.model
	sections.view.map_zoom = 0.15
	for values in [[2, 1000.0], [1, -1.0], [1, INF], [1, 7100.1], [0, 1000.0]]:
		model.map_id = values[0]
		model.unlock_radius_m = values[1]
		_check(Save.ContainerFile._write_temp(path, data.header, sections).ok, "write checksummed fixture")
		_check(Save.load_game(path).get("code") == "invalid_state", "reject invalid map state %s" % [values])
	model.map_id = 0
	model.erase("unlock_radius_m")
	_check(Save.ContainerFile._write_temp(path, data.header, sections).ok, "write incomplete map metadata")
	_check(Save.load_game(path).get("code") == "invalid_state", "map identity and radius are an atomic pair")
	model.erase("map_id")
	sections.view.map_zoom = 0.0
	_check(Save.ContainerFile._write_temp(path, data.header, sections).ok, "write legacy view fixture")
	_check(Save.load_game(path).get("code") == "invalid_view", "legacy file rejects zero zoom")
	sections.view.map_zoom = 0.10
	_check(Save.ContainerFile._write_temp(path, data.header, sections).ok, "write pre-F1 S1 fixture")
	var legacy := Save.load_game(path, true)
	if not _check(legacy.ok, "load S1 with both new fields absent"): return
	_check(legacy.view.map_zoom == 0.10, "legacy fit zoom survives load")
	var city = legacy.city
	city.advance_society(city.config.development_interval_seconds)
	_check(city.simulation.validation_publish(), "publish legacy worker")
	_check(city.map_id == 0 and city.unlock_radius_m == 0.0, "same dimensions do not opt old saves into unlocks")
	city.simulation.shutdown()
