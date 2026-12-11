extends SceneTree
## Real utility solves -> live CityModel -> native mailbox -> detached city.
## Preview checks availability, not the old/new Actual decay or recovery policy.
const Model = preload("res://core/city_model.gd")
const STEP := 2.0
const SERVICE_FIELDS := ["has_power", "power_ratio", "has_water", "water_ratio", "has_sewage", "sewage_ratio"]
var behavior_failures := 0
var setup_failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func setup(ok: bool, label: String) -> bool:
	if not ok:
		setup_failures += 1
		printerr("SETUP_FAIL " + label)
	return ok

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		behavior_failures += 1
		printerr("FAIL " + label)
	else:
		print("PASS " + label)

func service_fields(row: Dictionary) -> Dictionary:
	var result := {}
	for key: String in SERVICE_FIELDS:
		if row.has(key):
			result[key] = row[key]
	return result

func make_fixture() -> Dictionary:
	var city = Model.new(160, 160, 42)
	if not setup(city.add_road(PackedVector2Array([Vector2(10, 40), Vector2(140, 40)])).ok,
			"fixture road"):
		return {}
	var home: Dictionary = {}
	for parcel: Dictionary in city.zoning_grid.parcels.values():
		if parcel.center.distance_to(Vector2(70, 40)) > 8.0:
			continue
		var placed: Dictionary = city.add_building_at(parcel.center, "residential")
		if placed.ok:
			home = placed.building
			break
	if not setup(not home.is_empty(), "road-front home"):
		return {}
	var id: int = home.id
	var center: Vector2 = city.power_consumers()[0].position
	var source := center + Vector2.DOWN * 16.0
	var end := source + Vector2.DOWN * 32.0
	var trunk := PackedVector2Array([source, end])
	if not setup(city.power.add_plant(source, 300.0) >= 0 and city.power.add_wire(trunk).ok,
			"isolated real power network"):
		return {}
	if not setup(city.water.add_facility(source, "water", 300.0) >= 0
			and city.water.add_facility(end, "sewage", 300.0) >= 0 and city.water.add_pipe(trunk).ok,
			"isolated real water/sewage network"):
		return {}
	var power: Dictionary = city.power_state().consumers[id]
	var water: Dictionary = city.water_state().consumers[id]
	if not setup(power.powered and water.has_water and water.has_sewage,
			"both main solvers actually supply the home at boot"):
		return {}
	city.population.import_fixture_state({
		"people": [{"id": 1, "household_id": 1, "age_years": 30.0, "education": 0,
			"origin": "fixture", "workplace_id": -1, "job_stage": -1}],
		"households": [{"id": 1, "home_id": id}],
		"workplaces": {}, "next_person": 2, "next_household": 2})
	city.population.enable_geometry_transport(city.buildings)
	city.population.sync(city.buildings)
	for i in range(75):
		city.advance_society(STEP)
	if not setup(bool(city.happiness.inspect(id).get("initialized", false))
			and float(city.happiness.preview(id).get("target", -1.0)) > 0.0,
			"initialized supplied happiness with positive preview"):
		return {}
	return {"city": city, "home": home}

func solve_with_capacity(city, id: int, service: String, on: bool) -> bool:
	# Change only the solver's source capacity input; connectivity is fixed. Bypass
	# setters' topology signals so this cannot hitchhike on an unrelated world edit.
	# Never set the building flags or manually invoke the worker journal.
	var capacity := 300.0 if on else 0.0
	if service == "power":
		city.power.plants[0].output_kw = capacity
		var result: Dictionary = city.power_state().consumers[id]
		return bool(result.powered) == on and float(result.ratio) == (1.0 if on else 0.0)
	city.water.facilities[0].capacity_m3_day = capacity
	var result: Dictionary = city.water_state().consumers[id]
	return bool(result.has_water) == on and float(result.water_ratio) == (1.0 if on else 0.0)

func publish(city, tick: int, before: float, stage: String) -> bool:
	var sim = city.simulation
	if not setup(sim.validation_publish(), stage + " native publish: " + sim.get_fault()):
		return false
	return setup(sim.get_published_tick() == tick and city.clock.game_seconds == before + STEP * Model.Clock.SCALE,
		stage + " exactly one accepted native step")

func worker_home(city, id: int, stage: String) -> Dictionary:
	var exported: Dictionary = city.simulation.export_validation_state()
	for row: Dictionary in exported.get("buildings", []):
		if int(row.id) == id:
			return row
	setup(false, stage + " detached worker export missing fixture home")
	return {}

func exercise(town: Dictionary, service: String) -> bool:
	var city = town.city
	var home: Dictionary = town.home
	var id: int = home.id
	var sim = city.simulation
	var tick: int = sim.get_published_tick()
	var clock: float = city.clock.game_seconds
	var before: Dictionary = city.happiness.preview(id)
	if not setup(home.has_power and home.has_water and float(before.get("target", -1.0)) > 0.0,
			service + " published supplied starting state"):
		return false
	if not setup(solve_with_capacity(city, id, service, false)
			and home.has_power == (service != "power") and home.has_water == (service != "water"),
			service + " real solver loses exactly the selected service on main"):
		return false
	var old_view = city.happiness.published_read_view()
	sim.worker.SetValidationGate(true)
	city.advance_society(STEP)
	if not setup(sim.has_pending() and sim.worker.IsBusy(), service + " outage submitted to gated native worker"):
		return false
	if not setup(solve_with_capacity(city, id, service, true) and home.has_power and home.has_water,
			service + " real solver restores main service while outage is pending"):
		return false
	var restored_main := service_fields(home)
	expect(city.happiness.preview(id) == before and sim.get_published_tick() == tick
		and city.clock.game_seconds == clock, service + " unpublished step leaves preview and clock alone")
	if not publish(city, tick + 1, clock, service + " outage"):
		return false
	var lost := worker_home(city, id, service + " outage")
	if lost.is_empty():
		return false
	expect(lost.has_power == (service != "power") and lost.has_water == (service != "water"),
		service + " published worker received the submitted solver outage (not the newer main restoration)")
	var outage: Dictionary = city.happiness.preview(id)
	expect(float(outage.get("target", -1.0)) == 0.0, service + " published happiness preview sees the outage")
	expect(service_fields(home) == restored_main and is_same(city.find_building(id), home),
		service + " older worker publication preserves the restored main fields and row identity")
	# Checking after a second submission proves the pending restoration wasn't just
	# retained on the main row; it reached the detached city at the next boundary.
	sim.resume()
	city.advance_society(STEP)
	if not setup(sim.has_pending(), service + " restoration submitted"):
		return false
	if not publish(city, tick + 2, clock + STEP * Model.Clock.SCALE, service + " restoration"):
		return false
	var recovered := worker_home(city, id, service + " restoration")
	if recovered.is_empty():
		return false
	expect(recovered.has_power and recovered.has_water
		and float(city.happiness.preview(id).get("target", -1.0)) > 0.0,
		service + " next worker publication sees the restored service")
	expect(old_view.Preview(id) == before, service + " historical supplied view stays immutable")
	sim.resume()
	return true

func exercise_clock_publication(town: Dictionary) -> void:
	var city = town.city
	var home: Dictionary = town.home
	var id: int = home.id
	var sim = city.simulation
	var tick: int = sim.get_published_tick()
	var clock: float = city.clock.game_seconds
	var credit: float = STEP * Model.Clock.SCALE
	# If needed, publish one ordinary tick to reach a natural minute crossing.
	# Do not assign game_seconds or emit the signal from the fixture.
	if floori(clock / 60.0) == floori((clock + credit) / 60.0):
		city.advance_society(STEP)
		if not publish(city, tick + 1, clock, "clock alignment"):
			return
		sim.resume()
		tick = sim.get_published_tick()
		clock = city.clock.game_seconds
	if not setup(floori(clock / 60.0) != floori((clock + credit) / 60.0)
			and home.has_power and home.has_water and home.power_ratio == 1.0,
			"clock solve: supplied main home and next publication crosses a minute"):
		return

	sim.worker.SetValidationGate(true)
	city.advance_society(STEP)
	if not setup(sim.has_pending() and sim.worker.IsBusy() and city.clock.game_seconds == clock,
			"clock solve: supplied tick submitted before the signal"):
		return
	var observed := {"calls": 0, "synchronous": false, "outage": false}
	var on_minute := func() -> void:
		observed.calls += 1
		observed.synchronous = (sim.is_publishing_clock and sim.get_published_tick() == tick + 1
			and city.clock.game_seconds == clock + credit)
		if observed.synchronous:
			observed.outage = solve_with_capacity(city, id, "power", false)
	if not setup(city.clock.minute_changed.connect(on_minute) == OK, "clock solve: connect minute_changed"):
		return
	var published := publish(city, tick + 1, clock, "clock solve trigger")
	city.clock.minute_changed.disconnect(on_minute)
	if not published:
		return
	if not setup(observed.calls == 1 and observed.synchronous and observed.outage
			and not home.has_power and home.power_ratio == 0.0 and home.has_water,
			"clock solve: one inline signal caused a real main-only power outage"):
		return
	var supplied := worker_home(city, id, "clock solve trigger")
	if supplied.is_empty():
		return
	expect(supplied.has_power and supplied.has_water and is_same(city.find_building(id), home),
		"clock solve: already-submitted worker epoch stays supplied while live row loses power")

	# Same source input and same flags: the normal changed check cannot retry the edge.
	var unchanged: Dictionary = city.power_state().consumers[id]
	if not setup(not unchanged.powered and unchanged.ratio == 0.0 and not home.has_power,
			"clock solve: identical solve still reports outage outside publication"):
		return
	sim.resume()
	city.advance_society(STEP)
	if not setup(sim.has_pending(), "clock solve: next worker tick submitted"):
		return
	if not publish(city, tick + 2, clock + credit, "clock solve next epoch"):
		return
	var outage := worker_home(city, id, "clock solve next epoch")
	if outage.is_empty():
		return
	expect(not outage.has_power and outage.has_water,
		"clock solve: next worker epoch receives outage raised inside minute_changed")
	expect(not home.has_power and home.power_ratio == 0.0 and home.has_water
		and is_same(city.find_building(id), home), "clock solve: next publication preserves live outage and row identity")

func run() -> void:
	var town := make_fixture()
	if not town.is_empty():
		var city = town.city
		city.enable_simulation_worker()
		if setup(city.simulation != null, "native facade exists"):
			var sim = city.simulation
			sim.worker.Suspend() # Join boot, don't submit a tick or earn clock credit.
			if setup(sim.is_ready() and sim.worker.GetWorkerThread() > 0
					and sim.worker.GetWorkerThread() != OS.get_thread_caller_id(), "real native worker ready on another thread"):
				if exercise(town, "power"):
					if exercise(town, "water"):
						exercise_clock_publication(town)
			sim.shutdown() # Also opens an outstanding validation gate on setup failure.
	print("RESULT outage_solver_journal checks=%d behavior_failures=%d setup_failures=%d" % [checks, behavior_failures, setup_failures])
	quit(2 if setup_failures > 0 else (1 if behavior_failures > 0 else 0))
