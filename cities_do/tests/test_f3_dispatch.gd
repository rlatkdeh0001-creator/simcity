extends SceneTree

const Model = preload("res://core/city_model.gd")
const SCRIPT = "res://core/service_dispatch.gd"
var Dispatch
var checks := 0
var failures := 0

func _initialize():
	var city = street()
	check(FileAccess.file_exists(SCRIPT), "fire response needs an operational dispatch module")
	if failures == 0:
		Dispatch = load(SCRIPT)
		fire_response(city)
		for kind in ["illness", "corpse"]: transport(city, kind)
		directed(street(1))
		edits(street())
		checkpoint(city)
		congestion(street())
		intersection(street())
		elevated(street())
	print("F3 dispatch: %d/%d" % [checks - failures, checks])
	quit(int(failures != 0))

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)

func street(direction := 0):
	var city = Model.new(80, 64)
	var result: Dictionary = city.add_road(PackedVector2Array([Vector2(4, 20), Vector2(72, 20)]), "local", true, 2, false, false, 1, {}, direction)
	check(result.ok, "real local road built")
	var road: Dictionary = city.roads[0]
	var edge: float = 20 + road.width / 2
	var center := Vector2(12, edge + 2)
	city.public_facilities.lots.append({"id": 1, "public_asset_id": "fire-station-01", "position": center,
		"polygon": city.public_facilities.polygon(center, 4, 4, 0), "front_direction": Vector2.UP, "front_road_id": road.parcel_id})
	var home := {"id": 2, "x": 59, "y": edge, "size": 2}
	city.orient_building(home)
	city.buildings.append(home)
	check(home.front_road_id == road.parcel_id, "building bound to actual frontage")
	return city

func transport(city, kind: String):
	var dispatch = Dispatch.new()
	var fleet := {}
	check(dispatch.start(city, fleet, 9, kind, city.public_facilities.lots[0], city.buildings[0]), kind + " can reach and return")
	if not fleet.has(9): return
	var before: Dictionary = Dispatch.poses(fleet)[0]
	check(before.get("asset_id") == ({"corpse": "hearse-01", "illness": "ambulance-01", "waste": "garbage-truck-01"}[kind]), kind + " transport sprite")
	var events := []
	var continuous := true
	for tick in 1200:
		events.append_array(dispatch.advance(city, fleet, 1.0 / 30))
		if fleet.is_empty(): break
		var pose: Dictionary = Dispatch.poses(fleet)[0]
		continuous = continuous and pose.id == before.id and pose.position.distance_to(before.position) < .6
		before = pose
		if not events.is_empty(): break
	check(continuous and before.position.is_equal_approx(Vector2(240, 86)), kind + " reaches actual curb without teleporting")
	check(events == [{"id": 9, "phase": "scene"}] and fleet.has(9), kind + " pickup is not delivery")
	if fleet.is_empty(): return
	check(dispatch.advance(city, fleet, 9.0).is_empty(), kind + " still returning")
	var back: Dictionary = Dispatch.poses(fleet)[0]
	check(back.get("heading") == Vector2.LEFT and back.position.x < 240 and is_equal_approx(back.position.y, 78.25), kind + " drives back in opposite lane")
	check(dispatch.advance(city, fleet, 45.0) == [{"id": 9, "phase": "returned", "lot_id": 1}] and fleet.is_empty(), kind + " delivers to station exactly once")

func directed(city):
	var dispatch = Dispatch.new()
	var fleet := {}
	var lot: Dictionary = city.public_facilities.lots[0]
	var home: Dictionary = city.buildings[0]
	check(not dispatch.start(city, fleet, 3, "illness", lot, home) and fleet.is_empty(), "one-way trip without return cannot pick up")
	check(not dispatch.start(city, fleet, 4, "fire", home, lot) and fleet.is_empty(), "wrong way dispatch rejected")
	check(dispatch.start(city, fleet, 3, "crime", lot, home), "police may take the one-way trip")
	if fleet.is_empty(): return
	check(Dispatch.poses(fleet)[0].get("asset_id") == "police-car-01", "police sprite")
	check(dispatch.advance(city, fleet, 45) == [{"id": 3, "phase": "scene"}] and fleet.is_empty(), "crime needs no return")
	var corners := [Vector2(72, 20), Vector2(72, 56), Vector2(4, 56), Vector2(4, 20)]
	for i in 3:
		check(city.add_road(PackedVector2Array([corners[i], corners[i+1]]), "local", true, 2, true, false, 1, {}, 1).ok, "close directed loop")
	check(dispatch.start(city, fleet, 4, "illness", lot, home), "new detour permits directed return to upstream frontage")
	if fleet.is_empty(): return
	var phases := []
	var far_side := false
	for tick in 150:
		phases.append_array(dispatch.advance(city, fleet, 1))
		if fleet.is_empty(): break
		if fleet[4].position.y > 210: far_side = true
	check(far_side and phases == [{"id": 4, "phase": "scene"}, {"id": 4, "phase": "returned", "lot_id": 1}], "return drives the loop rather than reversing along one-way")

func edits(city):
	var dispatch = Dispatch.new()
	var fleet := {}
	var lot: Dictionary = city.public_facilities.lots[0]
	var home: Dictionary = city.buildings[0]
	check(city.add_road(PackedVector2Array([Vector2(4, 40), Vector2(72, 40)])).ok, "disconnected road built")
	var isolated := {"id": 3, "x": 59, "y": 41.5, "size": 2}
	city.orient_building(isolated)
	city.buildings.append(isolated)
	check(isolated.front_road_id == city.roads[1].parcel_id and not dispatch.start(city, fleet, 1, "fire", lot, isolated), "different road component is unreachable")
	check(dispatch.start(city, fleet, 5, "fire", lot, home), "dispatch before edits")
	dispatch.advance(city, fleet, 5)
	check(city.add_road(PackedVector2Array([Vector2(4, 50), Vector2(72, 50)])).ok, "unrelated road built")
	check(dispatch.advance(city, fleet, 1).is_empty() and fleet.has(5) and fleet[5].position.x > 48, "unrelated edit doesn't restart an unchanged route")
	city.roads[0].travel_dir = -1
	check(dispatch.advance(city, fleet, 1) == [{"id": 5, "phase": "cancelled"}] and fleet.is_empty(), "never reuse a lane number after reversal")
	city.roads[0].erase("travel_dir")
	check(dispatch.start(city, fleet, 6, "illness", lot, home), "transport before deletion")
	city.buildings.erase(home)
	check(dispatch.advance(city, fleet, 1) == [{"id": 6, "phase": "cancelled"}] and fleet.is_empty(), "demolished scene cancels pickup")
	city.buildings.append(home)
	check(dispatch.start(city, fleet, 8, "corpse", lot, home), "hearse dispatched")
	city.public_facilities.lots.clear()
	check(dispatch.advance(city, fleet, 1) == [{"id": 8, "phase": "cancelled"}] and fleet.is_empty(), "demolished station cancels service")

func intersection(city):
	var crossing: Dictionary = city.add_road(PackedVector2Array([Vector2(36, 4), Vector2(36, 60)]))
	check(crossing.ok and city.junctions.size() == 1, "real four-arm junction built")
	var dispatch = Dispatch.new()
	var fleet := {}
	for id in [1, 2]:
		check(dispatch.start(city, fleet, id, "fire", city.public_facilities.lots[0], city.buildings[0]), "shared dispatch request admitted")
	if fleet.size() != 2: return
	check(Dispatch.poses(fleet).size() == 1, "second truck queues off-map at occupied origin")
	var seen_hold := false
	var separated := true
	var events := []
	var second_later := false
	for tick in 500:
		events.append_array(dispatch.advance(city, fleet, .1))
		if events.size() == 1: second_later = true
		if fleet.is_empty(): break
		var poses: Array = Dispatch.poses(fleet)
		if poses.size() > 1: separated = separated and poses[0].position.distance_to(poses[1].position) >= 7.6
		if not seen_hold and fleet.has(1) and not fleet[1].get("held", []).is_empty():
			seen_hold = true
			var save: Dictionary = bytes_to_var(var_to_bytes(fleet))
			check(Dispatch.valid(save), "checkpoint during real junction grant")
			var fresh = Dispatch.new()
			var joined: Array = fresh.advance(city, save, 2.0)
			var split := []
			for step in 20: split.append_array(dispatch.advance(city, fleet, .1))
			check(joined == split and save == fleet, "grant retained identically across split ticks and restore")
			events.append_array(split)
	check(seen_hold, "junction reservation held across publications")
	check(separated and second_later, "queue delays following engine without overlap")
	check(events == [{"id": 1, "phase": "scene"}, {"id": 2, "phase": "scene"}], "both vehicles traverse the junction in order")

func congestion(city):
	var dispatch = Dispatch.new()
	var fleet := {}
	var lot: Dictionary = city.public_facilities.lots[0]
	check(dispatch.start(city, fleet, 21, "crime", lot, city.buildings[0]), "traffic fixture started")
	var clear := fleet.duplicate(true)
	check(dispatch.advance(city, clear, 40) == [{"id": 21, "phase": "scene"}], "unobstructed police response")
	# Scheduled bus poses are the detached worker's measured body positions, in metres.
	city.transit_state.bus.visible = [{"kind": "bus", "position": Vector2(140, 81.75), "heading": Vector2.RIGHT,
		"height_m": 0.0, "length_m": 10.8, "width_m": 2.5}]
	check(dispatch.advance(city, fleet, 40).is_empty() and fleet.has(21), "bus queue delays actual arrival")
	if not fleet.is_empty(): check(fleet[21].position.x > 120 and fleet[21].position.x < 133, "stops short of bus rear")
	city.transit_state.bus.visible[0].position.y = 78.25
	city.transit_state.bus.visible[0].heading = Vector2.LEFT
	check(dispatch.advance(city, fleet, 40) == [{"id": 21, "phase": "scene"}], "opposing bus does not obstruct response")
	city.transit_state.bus.clear()
	city.transit_routes.append({"id": 5, "kind": "rail", "points": PackedVector2Array([Vector2(36, 4), Vector2(36, 40)])})
	var controls = preload("res://core/street_controls.gd").new()
	controls.build(city)
	for crossing in controls.crossings: city.transit_state.get_or_add("street_controls", {})[crossing] = {"stop": true}
	check(controls.crossings.size() == 1 and dispatch.start(city, fleet, 22, "fire", lot, city.buildings[0]), "real crossing bound to route")
	check(dispatch.advance(city, fleet, 40).is_empty() and fleet.has(22) and fleet[22].position.x < 144, "crossing blocks until cleared")
	city.transit_state.street_controls.clear()
	check(dispatch.advance(city, fleet, 40) == [{"id": 22, "phase": "scene"}], "released crossing allows arrival")

func elevated(city):
	# Preserve real frontages, bridge their two ground roads with an elevated span.
	var original: Dictionary = city.roads[0]
	original.points = PackedVector2Array([Vector2(4, 20), Vector2(16, 20)])
	var bridge := original.duplicate(true)
	bridge.parcel_id = 91
	bridge.points = PackedVector2Array([Vector2(16, 20), Vector2(34, 20), Vector2(38, 20), Vector2(56, 20)])
	bridge.heights_m = PackedFloat64Array([0, 5, 5, 0])
	var far := original.duplicate(true)
	far.parcel_id = 92
	far.points = PackedVector2Array([Vector2(56, 20), Vector2(72, 20)])
	city.roads.append(bridge)
	city.roads.append(far)
	city.orient_building(city.buildings[0])
	var dispatch = Dispatch.new()
	var fleet := {}
	check(dispatch.start(city, fleet, 2, "fire", city.public_facilities.lots[0], city.buildings[0]), "road-connected bridge")
	var on_deck := false
	var events := []
	for tick in 150:
		events.append_array(dispatch.advance(city, fleet, .25))
		if fleet.is_empty(): break
		var pose: Dictionary = Dispatch.poses(fleet)[0]
		if pose.road_id == 91 and pose.height_m == 5.0 and pose.position.x > 136 and pose.position.x < 152: on_deck = true
	check(on_deck and events == [{"id": 2, "phase": "scene"}], "metre-space pose follows elevated route to scene")

func checkpoint(city):
	check(Dispatch.has_method("valid"), "checkpoint validator available")
	if not Dispatch.has_method("valid"): return
	check(Dispatch.valid({}) and not Dispatch.valid([]) and not Dispatch.valid({1: {}}), "only empty dictionary or validated entries")
	var dispatch = Dispatch.new()
	var fleet := {}
	check(dispatch.start(city, fleet, 11, "illness", city.public_facilities.lots[0], city.buildings[0]) and Dispatch.valid(fleet), "curb checkpoint")
	dispatch.advance(city, fleet, 8.017)
	var saved: Dictionary = bytes_to_var(var_to_bytes(fleet))
	check(saved == fleet and Dispatch.valid(saved), "object-free save including moving car and fractional step")
	var fresh = Dispatch.new()
	var first: Array = dispatch.advance(city, fleet, 23.01)
	check(first == [{"id": 11, "phase": "scene"}] and fresh.advance(city, saved, 23.01) == first and fleet == saved and Dispatch.valid(saved), "cold restore through pickup matches uninterrupted return")
	for mutation in [{"position": Vector2(NAN, 0)}, {"direction": Vector2.ZERO}, {"lot_id": "1"}, {"kind": "fire"}, {"credit": INF}, {"stage": 1}, {"car": {}}, {"leg": null}]:
		var bad := saved.duplicate(true)
		bad[11].merge(mutation, true)
		check(not Dispatch.valid(bad), "reject invalid trip " + str(mutation.keys()))
	for mutation in [{"route_index": 99}, {"route": ["0"]}, {"progress": -1.0}, {"progress": 1e12}, {"speed": NAN}, {"clearing": []}, {"id": 12}, {"short_pair": {}}, {"state": null}, {"accel": 0.0}]:
		var bad := saved.duplicate(true)
		bad[11].car.merge(mutation, true)
		check(not Dispatch.valid(bad), "reject invalid lane state " + str(mutation.keys()))
	var restored = Dispatch.new()
	check(restored.advance(city, saved, 45.0) == [{"id": 11, "phase": "returned", "lot_id": 1}] and saved.is_empty(), "restore in return leg delivers without second pickup")

func fire_response(city):
	var dispatch = Dispatch.new()
	var fleet := {}
	var lot: Dictionary = city.public_facilities.lots[0]
	check(dispatch.start(city, fleet, 7, "fire", lot, city.buildings[0]), "connected fire dispatch accepted")
	if not fleet.has(7): return
	check(fleet[7].kind == "fire" and fleet[7].lot_id == 1 and fleet[7].building_id == 2, "trip retains both endpoints")
	var initial: Dictionary = Dispatch.poses(fleet)[0]
	check(initial.get("asset_id") == "fire-engine-01" and initial.position.is_equal_approx(Vector2(48, 86)), "engine starts at station curb in metres")
	check(initial.get("kind") == "service" and initial.id == "service-7" and initial.get("length_m") == 7.6 and initial.get("width_m", 0) > 0, "renderer contract with catalog dimensions")
	check(dispatch.advance(city, fleet, 7.0).is_empty(), "no instant arrival")
	var moving: Dictionary = Dispatch.poses(fleet)[0]
	check(moving.position.x > 48 and moving.position.x < 240 and is_equal_approx(moving.position.y, 81.75), "engine on forward lane, not centreline")
	check(moving.id == initial.id and moving.get("heading") == Vector2.RIGHT and moving.get("height_m") == 0.0 and moving.get("road_id") == lot.front_road_id, "stable renderer identity, heading and road height")
	check(dispatch.advance(city, fleet, 45.0) == [{"id": 7, "phase": "scene"}] and fleet.is_empty(), "fire resolves once at scene")
