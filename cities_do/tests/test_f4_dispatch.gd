extends SceneTree

const City = preload("res://core/city_model.gd")
const Dispatch = preload("res://core/service_dispatch.gd")
var checks := 0
var failures := 0

func _initialize():
	var dispatch = Dispatch.new()
	if check(dispatch.has_method("start_waste"), "waste pickup dispatch available"):
		_facility(dispatch)
		_public_pickup(dispatch)
		_shared_traffic(dispatch)
		_export(dispatch)
		_unreachable(dispatch)
		_highway(dispatch)
	print("F4 dispatch: %d/%d" % [checks - failures, checks])
	quit(int(failures != 0))

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
	return ok

func _district(start := 5, finish := 110, direction := 0):
	var city = City.new(120, 100, 791)
	city.evaluate_milestones(100000)
	city.funds = 2000000
	var points := PackedVector2Array([Vector2(start, 50.5), Vector2(finish, 50.5)])
	if not check(city.add_road(points, "local", true, 2, false, false, 1, {}, direction).ok, "build street"): return null
	if not check(city.add_building(87, 47).ok, "place private pickup"): return null
	if not check(city.public_facilities.place("waste-recycling-center", Vector2(20, 56), 0, true).ok, "place depot"): return null
	return city

func _facility(dispatch):
	var city = _district()
	if city == null: return
	var fleet := {}
	var depot: Dictionary = city.public_facilities.lots[0]
	var home: Dictionary = city.buildings[0]
	if not check(dispatch.start_waste(city, fleet, 7, depot, home), "private pickup round trip"): return
	check(not dispatch.start_waste(city, fleet, 7, depot, home), "duplicate job rejected")
	check(fleet[7].kind == "waste" and fleet[7].building_id == home.id and Dispatch.poses(fleet)[0].asset_id == "garbage-truck-01", "garbage truck registered with job")
	check(dispatch.advance(city, fleet, 8.017).is_empty() and fleet[7].stage == "drive", "no instant pickup")
	var saved: Dictionary = bytes_to_var(var_to_bytes(fleet))
	check(Dispatch.valid(saved), "moving truck checkpoint")
	var invalid := saved.duplicate(true)
	invalid[7].lot_id = 0
	check(not Dispatch.valid(invalid), "cannot relabel a curb departure as an export")
	var restored := Dispatch.new()
	var expected := [{"id": 7, "phase": "scene"}, {"id": 7, "phase": "returned", "lot_id": depot.id}]
	check(restored.advance(city, saved, 120) == expected and saved.is_empty(), "cold restore collects and delivers once")
	check(dispatch.advance(city, fleet, 120) == expected and fleet.is_empty(), "uninterrupted delivery matches")

func _public_pickup(dispatch):
	var city = _district()
	if city == null: return
	var lots = city.public_facilities
	if not check(lots.place("medical-clinic", Vector2(78, 52 + lots.entries["medical-clinic"].depth / 2.0), 0, true).ok, "place public pickup"): return
	var depot: Dictionary = lots.lots[0]
	var clinic: Dictionary = lots.lots[1]
	var fleet := {}
	if not check(dispatch.start_waste(city, fleet, 8, depot, clinic), "public pickup round trip"): return
	var outbound := fleet.duplicate(true)
	var updates := []
	for tick in 60:
		updates = dispatch.advance(city, fleet, 1.0)
		if not updates.is_empty(): break
	if not check(updates == [{"id": 8, "phase": "scene"}] and fleet.has(8) and fleet[8].returning, "collect from public lot before returning"): return
	lots.lots.erase(clinic)
	check(dispatch.advance(city, outbound, 1) == [{"id": 8, "phase": "cancelled"}] and outbound.is_empty(), "missing pickup cancels outbound truck")
	var returning: Dictionary = bytes_to_var(var_to_bytes(fleet))
	check(Dispatch.valid(returning) and Dispatch.new().advance(city, returning, 90) == [{"id": 8, "phase": "returned", "lot_id": depot.id}], "demolition after pickup preserves cargo across restore")
	lots.lots.erase(depot)
	check(dispatch.advance(city, fleet, 1) == [{"id": 8, "phase": "cancelled"}] and fleet.is_empty(), "missing depot cancels returning truck")

func _shared_traffic(dispatch):
	var city = _district()
	if city == null: return
	var fleet := {}
	var depot: Dictionary = city.public_facilities.lots[0]
	var home: Dictionary = city.buildings[0]
	if not check(dispatch.start(city, fleet, 15, "fire", depot, home) and dispatch.start_waste(city, fleet, 16, depot, home), "mix one-way response and two-leg pickup"): return
	check(Dispatch.poses(fleet).size() == 1 and fleet[16].stage == "queued", "busy curb queues the second vehicle")
	city.transit_state.bus.visible = [{"position": Vector2(200, 203.75), "heading": Vector2.RIGHT,
		"height_m": 0.0, "length_m": 10.8, "width_m": 2.5}]
	check(dispatch.advance(city, fleet, 60).is_empty() and Dispatch.valid(fleet)
		and fleet[16].position.x < fleet[15].position.x and fleet[15].position.x < 200, "both wait behind scheduled bus")
	city.transit_state.bus.clear()
	check(dispatch.advance(city, fleet, 120) == [{"id": 15, "phase": "scene"}, {"id": 16, "phase": "scene"},
		{"id": 16, "phase": "returned", "lot_id": depot.id}] and fleet.is_empty(), "only waste returns, phases retain original job IDs")

func _export(dispatch):
	var city = _district(0, 120)
	if city == null: return
	var fleet := {}
	var home: Dictionary = city.buildings[0]
	if not check(dispatch.start_waste(city, fleet, 9, {}, home), "export via connected boundary"): return
	var pose: Dictionary = Dispatch.poses(fleet)[0]
	check(fleet[9].lot_id == 0 and pose.position.is_equal_approx(Vector2(480, 200.25)) and pose.heading == Vector2.LEFT, "nearer east endpoint, entering lane")
	var continuous := true
	var updates := []
	var saved := fleet.duplicate(true)
	for tick in 2400:
		updates.append_array(dispatch.advance(city, fleet, Dispatch.STEP))
		if fleet.is_empty(): break
		var current: Dictionary = Dispatch.poses(fleet)[0]
		continuous = continuous and pose.position.distance_to(current.position) < 0.6 and Dispatch.valid(fleet)
		pose = current
	check(continuous and pose.position.distance_to(Vector2(480, 203.75)) < 0.1, "continuous valid poses through pickup and opposite exit lane")
	check(updates == [{"id": 9, "phase": "scene"}, {"id": 9, "phase": "returned", "lot_id": 0}] and fleet.is_empty(), "export delivered once to same endpoint")
	city.roads[0].parcel_id += 10
	check(dispatch.advance(city, saved, 1) == [{"id": 9, "phase": "cancelled"}] and saved.is_empty(), "identical geometry on rebuilt road does not preserve export")

func _unreachable(dispatch):
	var city = _district()
	if city == null: return
	var home: Dictionary = city.buildings[0]
	var fleet := {}
	check(not dispatch.start_waste(city, fleet, 10, home, city.public_facilities.lots[0]), "private building is not a depot")
	fleet.clear()
	check(city.add_road(PackedVector2Array([Vector2(0, 15), Vector2(120, 15)])).ok, "isolated boundary road")
	check(not dispatch.start_waste(city, fleet, 11, {}, home) and fleet.is_empty(), "unconnected boundary cannot collect")
	city = _district(0, 120, 1)
	if city == null: return
	fleet.clear()
	check(not dispatch.start_waste(city, fleet, 12, {}, city.buildings[0]) and fleet.is_empty(), "do not combine distinct entry and exit terminals on a one-way road")
	check(not dispatch.start_waste(city, fleet, 13, city.public_facilities.lots[0], city.buildings[0]) and fleet.is_empty(), "no pickup without route back to depot")

func _highway(dispatch):
	var city = City.new(2500, 2500)
	city.evaluate_milestones(100000)
	city.funds = 2000000
	var plan := {"highway": {"offset_m": 800, "interchange_distance_m": 3000}}
	if not check(preload("res://core/map_highway.gd").install(city, plan), "install actual map highway"): return
	if not check(city.add_road([Vector2(1250, 1072), Vector2(1250, 1092)], "local", true, 2, true, true).ok, "extend trumpet"): return
	var lots = city.public_facilities
	var x: float = 1251.5 + lots.entries["medical-clinic"].depth / 2.0
	if not check(lots.place("medical-clinic", Vector2(x, 1085), 0, true).ok, "place public pickup beyond ramp"): return
	var fleet := {}
	if not check(dispatch.start_waste(city, fleet, 14, {}, lots.lots[0]), "export via interchange"): return
	var entry: Dictionary = dispatch.network.lanes[fleet[14].leg.route[0]]
	var exit_lane: Dictionary = dispatch.network.lanes[fleet[14].back.route[-1]]
	check(entry.start == exit_lane.end and entry.road == exit_lane.road and entry.index == 1 and exit_lane.index == 1, "use outer highway lanes at one terminal")
	check(dispatch.advance(city, fleet, 20).is_empty() and fleet.has(14) and fleet[14].stage == "drive", "drive highway before pickup")
	var saved: Dictionary = bytes_to_var(var_to_bytes(fleet))
	check(Dispatch.valid(saved) and Dispatch.new().advance(city, saved, 1200) == [{"id": 14, "phase": "scene"}, {"id": 14, "phase": "returned", "lot_id": 0}] and saved.is_empty(), "restored truck traverses both ramps")
