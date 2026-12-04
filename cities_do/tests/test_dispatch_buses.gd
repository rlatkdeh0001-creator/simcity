extends SceneTree

const Fixture = preload("res://tests/test_scheduled_buses.gd")
const Ops = preload("res://core/transit_operations.gd")
const STEP := 1.0 / 30.0
var checks := 0
var failed := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", label)
	return ok

func _initialize(): run.call_deferred()

func line_fixture(count: int):
	var city = Fixture.fixture(4)
	var stops: Array = city.public_facilities.lots.map(func(lot): return lot.id)
	var made: Dictionary = city.create_transit_line("bus", stops, {"dwell_seconds": 2.0})
	if not check(made.ok, "real curb loop accepts the service"): return null
	var curve: Array = []; curve.resize(24); curve.fill(1); curve[0] = count
	city.transit_lines[0].dispatch_curve = curve
	return city

func test_staggered():
	var city = line_fixture(3)
	if city == null: return
	var ops := Ops.new()
	ops.advance(city, STEP)
	var buses: Array = city.transit_state.bus.vehicles
	if not check(buses.size() == 1 and buses[0].at_stop and buses[0].distance == 0, "only the lead bus initially occupies its origin berth"): return
	var interval := (float(buses[0].cycle_length) / 12.0 + 2.0 * 2) / 3.0
	ops.advance(city, 1.0)
	check(city.transit_state.bus.vehicles[0].departures == 0 and city.transit_state.bus.vehicles[0].distance == 0, "initial dwell is served before any departure")
	ops.advance(city, interval * 2.0 + 4.0)
	buses = city.transit_state.bus.vehicles
	if not check(buses.size() == 3 and city.transit_state.visible.size() == 3, "three distinct real buses dispatched in a single accepted time block"): return
	var ids := {}; var times: Array[float] = []
	for bus: Dictionary in buses:
		ids[bus.id] = true; times.append(bus.last_departure)
		check(bus.distance > 0 and bus.departures == 1, "each published bus has actually left the berth")
	check(ids.size() == 3 and city.transit_state.visible.all(func(p): return ids.has(int(p.id.get_slice(":", 1)))), "poses have distinct stable physical IDs")
	check(times[0] >= 2.0 - STEP and absf(times[1] - times[0] - interval) <= STEP + .001 and absf(times[2] - times[1] - interval) <= STEP + .001, "actual departures separated by lap / target, within one fixed step: %s, interval %f" % [times, interval])

func test_hourly_retirement():
	var city = line_fixture(3)
	if city == null: return
	var ops := Ops.new()
	ops.advance(city, 75.0)
	var fleet: Array = city.transit_state.bus.vehicles
	if not check(fleet.size() == 3, "retirement fixture has three in-service buses"): return
	var retained: int = fleet[0].id
	city.clock.game_seconds = 3600.0
	ops.advance(city, STEP)
	check(city.transit_state.bus.vehicles.size() == 3, "lower hour target does not despawn moving buses")
	var previous: Dictionary; var retired := 0; var at_origin := true; var clean := true
	var nondecreasing := true; var departures := 0
	for tick in range(700):
		previous = city.transit_state.bus
		ops.advance(city, .25)
		var bus: Dictionary = city.transit_state.bus
		var live: Array = bus.vehicles.map(func(v): return v.id)
		for old: Dictionary in previous.vehicles:
			if live.has(old.id): continue
			retired += 1
			at_origin = at_origin and old.id != retained and old.stop_index == 0 and old.stops_served >= 2 and absf(old.distance - old.cycle_length) < .04
			clean = clean and not bus.visible.any(func(p): return p.id == "bus:%d" % old.id) and not bus.route_paths.has(old.id) and not bus.reservations.values().has(old.id) and not bus.waiting.keys().any(func(k): return int(k.get_slice(":", 0)) == old.id)
		nondecreasing = nondecreasing and city.transit_state.lines[1].departures >= departures
		departures = city.transit_state.lines[1].departures
		if live.size() == 1: break
	check(retired == 2 and at_origin and city.transit_state.bus.vehicles[0].id == retained, "only surplus buses retire at their own completed circuit, original ID survives")
	check(retired == 2 and clean, "retirement releases only that body's pose, route evidence, grants and queue")
	check(nondecreasing and departures >= 3, "line departure history includes all buses, including retired ones")

func test_shared_berth():
	var city = line_fixture(2)
	if city == null: return
	var second: Dictionary = city.create_transit_line("bus", city.transit_lines[0].stops, {"dwell_seconds": 2.0})
	if not check(second.ok, "second line shares the real origin and both stop pockets"): return
	city.transit_lines[1].dispatch_curve = city.transit_lines[0].dispatch_curve.duplicate()
	var ops := Ops.new(); ops.advance(city, STEP)
	var first: Dictionary = city.transit_state.bus.vehicles[0]
	city.transit_state.bus.signals[first.lane] = {"progress": first.progress + first.length * .5, "red": true}
	ops.advance(city, 60.0)
	first = city.transit_state.bus.vehicles[0]
	check(city.transit_state.bus.vehicles.size() == 1 and first.distance == 0 and first.departures == 0 and first.last_departure < 0, "red at origin blocks movement, new spawns and phantom departure counts across missed slots")
	city.transit_state.bus.signals.clear(); ops.advance(city, STEP)
	var sim = ops.bus_simulation; var safe := true; var separated := true; var seen := {}; var last := {}; var totals := {}
	var interval := (float(first.cycle_length) / 12.0 + 4.0) / 2.0
	for tick in range(5700):
		for i in sim.vehicles.size():
			var bus: Dictionary = sim.vehicles[i]
			for j in range(i):
				if sim.overlaps(bus, sim.vehicles[j]): safe = false
			if bus.departures > seen.get(bus.id, 0):
				if last.has(bus.line_id) and bus.last_departure - last[bus.line_id] < interval - .0001: separated = false
				last[bus.line_id] = bus.last_departure; seen[bus.id] = bus.departures
				totals[bus.line_id] = totals.get(bus.line_id, 0) + 1
		sim.update(STEP)
	check(sim.vehicles.size() == 4 and seen.size() == 4 and totals.get(1, 0) >= 3 and totals.get(2, 0) >= 3, "both lines fill their fleets and revisit the shared terminal after a blocked departure")
	check(safe and separated, "every fixed-step pair of bodies stays disjoint; even delayed and repeat departures obey line headway")

func worker_step(w, world: Dictionary = {}) -> Dictionary:
	return w.run_step({"base_tick": w.logical_tick, "base_revision": w.edit_revision, "world": world}, float(w.city.config.development_interval_seconds), w.logical_tick + 1)

func test_serialization():
	const Worker = preload("res://core/city_simulation_worker.gd")
	var city = line_fixture(3)
	if city == null: return
	var w := Worker.new(); w.boot(Worker.capture(city)); worker_step(w)
	var before: Dictionary = w.city.transit_state.bus
	var rows: Array = w.city.transit_lines.duplicate(true); rows[0].dispatch_curve[0] = 1
	var edited := worker_step(w, {"transit_lines": rows})
	if not check(edited.ok and w.city.transit_state.bus.topology_key == before.topology_key and w.city.transit_state.bus.vehicles[0].id == before.vehicles[0].id and w.city.transit_state.bus.vehicles[0].distance > before.vehicles[0].distance, "accepted curve-only worker edit neither blocks nor replaces a moving bus"): return
	var copy := Worker.new(); copy.boot(bytes_to_var(var_to_bytes(Worker.capture(w.city))))
	var exact := true
	while w.city.transit_state.bus.elapsed < 75:
		var a := worker_step(w); var b := worker_step(copy)
		exact = exact and a.transit_state == b.transit_state
	check(exact and w.city.transit_state.bus.vehicles.size() == 3, "save with future spawns pending retains this hour's target despite edited curve; exact worker continuation")
	# The same numbered hour on a later day is a new latch, even across a clock jump.
	w.city.clock.game_seconds += 86400
	worker_step(w)
	var snapshot: Dictionary = bytes_to_var(var_to_bytes(Worker.capture(w.city)))
	copy = Worker.new(); copy.boot(snapshot); exact = true
	while w.city.transit_state.bus.elapsed < 240 and w.city.transit_state.bus.vehicles.size() > 1:
		var a := worker_step(w); var b := worker_step(copy)
		exact = exact and a.transit_state == b.transit_state
	check(exact and w.city.transit_state.bus.vehicles.size() == 1, "next day's matching hour applies lower target; retirement and published poses replay exactly")
	# Real pre-fleet data shape: only one occupied bus, no curve or line timetable.
	var one = line_fixture(1); var op := Ops.new(); op.advance(one, 8.0)
	var old: Dictionary = Worker.capture(one); var values: Dictionary = old.model.values
	values.transit_lines[0].erase("dispatch_curve"); values.transit_state.bus.erase("dispatch")
	var incumbent: Dictionary = values.transit_state.bus.vehicles[0]
	copy = Worker.new(); copy.boot(old); var restored := worker_step(copy)
	check(restored.ok and restored.transit_state.bus.vehicles.size() == 1 and restored.transit_state.bus.vehicles[0].id == incumbent.id and restored.transit_state.bus.vehicles[0].distance > incumbent.distance and restored.transit_state.bus.vehicles[0].departures == incumbent.departures, "moving legacy single-bus save migrates without relocation or invented departure")

func test_individual_topology_cleanup():
	var city = line_fixture(2)
	if city == null: return
	var edge: float = city.RoadProfile.asphalt_width(city.roads[0]) / 2
	var reverse_stops: Array = []
	for p: Vector2 in [Vector2(35, 20 - edge), Vector2(65, 80 + edge)]:
		var placed: Dictionary = city.public_facilities.place("bus-stop-01", p)
		if not check(placed.ok, "opposing curb placed before any occupancy"): return
		reverse_stops.append(placed.record.id)
	var ops := Ops.new(); ops.advance(city, 5.0)
	var original: Dictionary = city.transit_state.bus.vehicles[0]
	if not check(city.update_transit_line(1, reverse_stops).ok, "new schedule direction uses the opposite curbs"): return
	ops.advance(city, 65.0)
	var bus: Dictionary = city.transit_state.bus
	if not check(bus.vehicles.size() == 2 and bus.vehicles[0].route != bus.vehicles[1].route, "two occupied itineraries on the same line before replacement"): return
	# Both occupied itineraries can have a terminal departure pending at once.
	# Stop them with real signals after arrival; unblocking both is not two slots.
	var sim = ops.bus_simulation; var held := {}
	for tick in range(6500):
		for v: Dictionary in sim.vehicles:
			if v.at_stop and v.stop_index == 0 and v.departures > 0 and not held.has(v.id):
				sim.signals[v.lane] = {"red": true, "progress": v.progress + v.length * .5 + .01}
				held[v.id] = v.departures
		sim.update(STEP)
		if held.size() == 2 and sim.vehicles.all(func(v): return v.get("departure_pending", false)): break
	if not check(held.size() == 2 and sim.vehicles.all(func(v): return v.get("departure_pending", false)), "both occupied origins have genuinely blocked terminal departures"): return
	sim.signals.clear(); sim.update(STEP)
	check(sim.vehicles.filter(func(v): return v.departures > held[v.id]).size() == 1, "simultaneous green at old and new origins consumes exactly one actual departure slot")
	var retained: Dictionary = bus.vehicles[1]; var pose: Dictionary = bus.visible[1]
	if not check(city.demolish("road", city.roads[1].parcel_id).ok, "cut the loop between stops"): return
	ops.advance(city, 1.0)
	check(city.transit_state.bus == bus and city.transit_state.visible.size() == 2, "demolition alone freezes both buses")
	if not check(city.add_road(PackedVector2Array([Vector2(90,80),Vector2(90,20)]), "local", true, 4, true, false, 1, {}, 1).ok, "replace the leg with northbound-only flow"): return
	ops.advance(city, 1.0)
	bus = city.transit_state.bus
	check(bus.vehicles == [retained] and bus.route_paths.has(retained.id) and not bus.route_paths.has(original.id), "only wrong-way bus loses its route; the surviving occupied graph stays frozen")
	check(bus.visible == [pose] and city.transit_state.visible == [pose], "retiring one obsolete itinerary does not erase its same-line sibling pose")

func test_line_deletion():
	var city = line_fixture(2)
	if city == null: return
	if not check(city.add_road(PackedVector2Array([Vector2(90,50), Vector2(65,50)]), "local", true, 4).ok, "add a controlled junction to the line"): return
	var ops := Ops.new(); var queued := false
	const POLL_SECONDS := 0.1
	var polls := 300 # Original approach window on an unsignalled junction.
	ops.rebuild(city)
	var street = ops.get("street")
	if street != null:
		# This fixture has one junction. Read its configured phases, not a presumed cycle length.
		var arm: Dictionary = street.approaches.values()[0]
		var cycle_seconds: float = (street.GREEN + street.CHANGE) * arm.groups
		polls += roundi(cycle_seconds * 1.10 / POLL_SECONDS)
	for i in polls:
		ops.advance(city, POLL_SECONDS)
		if not city.transit_state.bus.waiting.is_empty() and not city.transit_state.bus.reservations.is_empty(): queued = true; break
	if not check(queued, "line has an actual queued approach and live reservation"): return
	check(city.remove_transit_line(1).ok, "delete operating service")
	ops.advance(city, 1.0)
	var bus: Dictionary = city.transit_state.bus
	check(bus.vehicles.is_empty() and bus.visible.is_empty() and bus.reservations.is_empty() and bus.waiting.is_empty() and bus.dispatch.is_empty(), "deletion removes bodies, timetable, visibility and every stale grant/request")

func run():
	test_staggered(); test_hourly_retirement(); test_shared_berth(); test_serialization()
	test_individual_topology_cleanup(); test_line_deletion()
	print("DISPATCH_BUSES checks=%d failed=%d" % [checks, failed]); quit(int(failed > 0))
