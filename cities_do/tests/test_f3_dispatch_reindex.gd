extends SceneTree

const City = preload("res://core/city_model.gd")
const Response = preload("res://core/service_response.gd")
const Dispatch = preload("res://core/service_dispatch.gd")
var checks := 0
var failures := 0

func _initialize():
	_reindex(false)
	_reindex(true)
	_junctions()
	_endpoint_edits()
	print("F3 dispatch reindex: %d/%d" % [checks - failures, checks])
	quit(int(failures != 0))

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
	return ok

func _district(pair := false):
	var city = City.new(160, 100, 791)
	city.evaluate_milestones(100000)
	city.funds = 2000000
	if not check(city.add_road(PackedVector2Array([Vector2(12, 8), Vector2(12, 24)])).ok, "unrelated first road"): return null
	if pair and not check(city.add_road(PackedVector2Array([Vector2(4, 24), Vector2(28, 24)])).ok, "unrelated T junction"): return null
	if not check(city.add_road(PackedVector2Array([Vector2(5, 50.5), Vector2(150, 50.5)])).ok, "response road"): return null
	if pair:
		for x in [52.0, 55.5]:
			if not check(city.add_road(PackedVector2Array([Vector2(x, 36), Vector2(x, 72)])).ok, "short junction pair"): return null
	if not check(city.add_building(32, 47).ok, "home"): return null
	var y: float = 49.0 - city.public_facilities.entries["medical-clinic"].depth / 2.0
	if not check(city.public_facilities.place("medical-clinic", Vector2(76, y), 0, true).ok, "clinic"): return null
	return city

func _remove_first(city) -> bool:
	var selection: Dictionary = city.road_demolition_selection(city.roads[0].parcel_id, Vector2(12, 16))
	return check(city.demolish_road_selection(selection).ok, "demolish unrelated road")

func _reindex(returning: bool):
	var city = _district()
	var control = _district()
	if city == null or control == null or not _remove_first(control): return
	var events = city.service_events
	var id: int = events.report(city, "illness", city.buildings[0].id, 1)
	control.service_events.report(control, "illness", control.buildings[0].id, 1)
	for i in 60:
		Response.advance(city, events, 1.0)
		Response.advance(control, control.service_events, 1.0)
		var trip: Dictionary = events.state.fleet.get(id, {})
		if trip.get("stage") == "drive" and trip.returning == returning and trip.car.distance > 10: break
	var fleet: Dictionary = events.state.fleet
	var expected: Dictionary = control.service_events.state.fleet
	if not check(fleet.has(id) and expected.has(id) and fleet[id].returning == returning and fleet[id].stage == "drive"
			and fleet[id].car.lane != expected[id].car.lane, "moving ambulance with different lane IDs"): return
	if not _remove_first(city): return
	Response.advance(city, events, .01)
	Response.advance(control, control.service_events, .01)
	if not check(fleet.has(id) and events.state.active[id].picked_up == returning, "removal preserves ambulance and pickup (returning=%s)" % returning): return
	check(fleet == expected and Dispatch.valid(fleet), "same car, full progress, road and both routes as uninterrupted trip")
	Response.advance(city, events, 90.0)
	check(fleet.is_empty() and not events.state.active.has(id) and events.state.treated.get(city.public_facilities.lots[0].id) == 1, "one delivery without redispatch")

func _junctions():
	var city = _district(true)
	var control = _district(true)
	if city == null or control == null or not _remove_first(control): return
	var dispatch := Dispatch.new()
	var reference := Dispatch.new()
	var fleet := {}
	var expected := {}
	if not check(dispatch.start(city, fleet, 1, "illness", city.public_facilities.lots[0], city.buildings[0])
			and reference.start(control, expected, 1, "illness", control.public_facilities.lots[0], control.buildings[0]), "route through both junctions"): return
	var snapshots := {}
	for step in 300:
		dispatch.advance(city, fleet, .1)
		reference.advance(control, expected, .1)
		if fleet.is_empty() or expected.is_empty(): break
		var trip: Dictionary = fleet[1]
		if not trip.car.has("short_pair"): continue
		var phase := "waiting" if not trip.waiting.is_empty() else "clearing" if not trip.car.clearing.is_empty() else "inside"
		if not snapshots.has(phase): snapshots[phase] = [bytes_to_var(var_to_bytes(fleet)), expected.duplicate(true)]
		if snapshots.size() == 3: break
	if not check(snapshots.size() == 3 and snapshots.waiting[0][1].held != snapshots.waiting[1][1].held, "live paired grants with different junction IDs"): return
	if not _remove_first(city): return
	for phase in snapshots:
		var saved: Dictionary = snapshots[phase][0]
		var baseline: Dictionary = snapshots[phase][1]
		var restored := Dispatch.new()
		reference.advance(control, baseline, .01)
		check(restored.advance(city, saved, .01).is_empty() and saved == baseline and Dispatch.valid(saved), "cold restore remaps claims and cursor: " + phase)
		check(restored.advance(city, saved, 90) == [{"id": 1, "phase": "scene"}, {"id": 1, "phase": "returned", "lot_id": city.public_facilities.lots[0].id}], "complete both legs from " + phase)

func _endpoint_edits():
	var city = _district()
	if city == null: return
	var dispatch := Dispatch.new()
	var fleet := {}
	var lot: Dictionary = city.public_facilities.lots[0]
	if not check(dispatch.start(city, fleet, 1, "illness", lot, city.buildings[0]), "dispatch before endpoint edits"): return
	var outbound := fleet.duplicate(true)
	for i in 60:
		if not dispatch.advance(city, fleet, 1.0).is_empty(): break
	if not check(fleet.has(1) and fleet[1].returning, "picked up before edit"): return
	var changed := fleet.duplicate(true)
	city.buildings.clear()
	check(dispatch.advance(city, outbound, 1.0) == [{"id": 1, "phase": "cancelled"}], "missing home cancels before pickup")
	check(dispatch.advance(city, fleet, 90) == [{"id": 1, "phase": "returned", "lot_id": lot.id}], "missing home does not cancel a returning ambulance")
	city.roads[1].travel_dir = -1
	check(dispatch.advance(city, changed, 1.0) == [{"id": 1, "phase": "cancelled"}], "removing return direction still cancels")
