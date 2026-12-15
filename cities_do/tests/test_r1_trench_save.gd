extends SceneTree

const City = preload("res://core/city_model.gd")
const Height = preload("res://core/road_height.gd")
const Network = preload("res://core/traffic_network.gd")
const Save = preload("res://core/save_game.gd")
const EDGE := Vector2(0, 48)
const TEE := Vector2(48, 48)
const BRANCH := Vector2(48, 88)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := ProjectSettings.globalize_path("res://.godot/r1-trench-%s.cdsave" % Crypto.new().generate_random_bytes(16).hex_encode())
	var error := _round_trip(path)
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix) and DirAccess.remove_absolute(path + suffix) != OK:
			error += " cleanup failed: " + path + suffix
	if not error.is_empty():
		printerr("FAIL R1 trench S1: ", error)
		quit(1)
		return
	print("RESULT 1/1 R1 trench S1 roundtrip passed")
	quit()

func _round_trip(path: String) -> String:
	var city := City.new(100, 100)
	var levels := PackedFloat64Array([-5, -5])
	for points in [PackedVector2Array([EDGE, Vector2(96, 48)]), PackedVector2Array([TEE, BRANCH])]:
		var built := city.add_elevated_road(points, levels)
		if not built.ok: return "build %s: %s" % [points, built.reason]
	var error := _verify_trench(city)
	if not error.is_empty(): return "before save: " + error
	var roads := city.roads.duplicate(true)
	var saved := Save.save(city, path)
	if not saved.ok: return "save: " + saved.error
	var loaded := Save.load_game(path)
	if not loaded.ok: return "load: " + loaded.error
	if loaded.recovered or loaded.city == city: return "expected a fresh city from the primary file"
	if loaded.city.roads != roads or loaded.city.next_road_id != city.next_road_id:
		return "road records or next road ID changed"
	error = _verify_trench(loaded.city)
	if not error.is_empty(): return "after load: " + error
	if loaded.city.junctions[0].footprint != city.junctions[0].footprint:
		return "rebuilt junction footprint changed"
	return ""

func _verify_trench(city) -> String:
	if city.roads.size() != 2: return "expected two authored roads"
	for road in city.roads:
		if road.heights_m != PackedFloat64Array([-5, -5]) or not Height.covered_pieces(road).is_empty():
			return "expected a flat open -5 m trench"
	if city.roads[0].points[0] != EDGE or Height.height_at(city.roads[0], EDGE) != -5:
		return "lost -5 m boundary terminal"
	var neighbors: Array = city.regional_exchange().neighbors
	if not neighbors.any(func(town): return town.edge == "x_min" and town.channels.road.connected):
		return "west boundary has no regional road connection"
	if city.junctions.size() != 1: return "expected one junction"
	var junction: Dictionary = city.junctions[0]
	if junction.position != TEE or junction.height_m != -5 or junction.arms.size() != 3 or junction.footprint.is_empty():
		return "missing -5 m T junction geometry"
	var network := Network.new()
	if not network.build(city.roads): return "lane graph: " + str(network.errors)
	for lane in network.lanes:
		if lane.start != EDGE * Network.METRES_PER_CELL: continue
		for target in network.lanes:
			if target.end == BRANCH * Network.METRES_PER_CELL and not network.route(lane.id, target.id).is_empty():
				return ""
	return "no route from the boundary into the branch"
