extends SceneTree
## Standalone RED: synchronous CityModel vs the real native full-city worker/mailbox.
const Model = preload("res://core/city_model.gd")
const STEP := 450.0 # Fixture-fixed 3 game hours; avoids thousands of real joins.
var checks := 0
var failures := 0
var setup_failures := 0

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
		failures += 1
		printerr("FAIL " + label)
	else:
		print("PASS " + label)

func fixture(label: String) -> Dictionary:
	var city = Model.new(160, 160, 42)
	var road: Dictionary = city.add_road(PackedVector2Array([Vector2(10, 40), Vector2(140, 40)]))
	if not setup(road.ok, label + " fixture road"):
		return {}
	var home: Dictionary = {}
	for p: Dictionary in city.zoning_grid.parcels.values():
		var placed: Dictionary = city.add_building_at(p.center, "residential")
		if placed.ok:
			home = placed.building
			break
	if not setup(not home.is_empty(), label + " road-front residential placement"):
		return {}
	var people := []
	var households := []
	# Fill the 2x2 home to keep immigration/empty vacancies out of this witness.
	for id in [1, 2]:
		people.append({"id": id, "household_id": id, "age_years": 30.0, "education": 0,
			"origin": "fixture", "workplace_id": -1, "job_stage": -1})
		households.append({"id": id, "home_id": home.id})
	city.population.import_fixture_state({"people": people, "households": households,
		"workplaces": {}, "next_person": 3, "next_household": 3})
	city.population.enable_geometry_transport(city.buildings)
	city.population.sync(city.buildings)
	home.has_power = true
	home.has_water = true
	for i in range(75):
		city.advance_society(2.0)
	city.config.development_interval_seconds = STEP
	var row: Dictionary = city.happiness.inspect(home.id)
	if not setup(row.get("initialized", false) and float(row.get("actual", -1.0)) > 0.0
			and not city.happiness.preview(home.id).is_empty() and city.population.stats().population == 2,
			label + " inhabited, supplied and initialized at T0"):
		return {}
	return {"city": city, "home": home}

func set_water(town: Dictionary, supplied: bool) -> void:
	# Inject the already-resolved utility flag; exercise the existing worker journal,
	# not infrastructure construction, the solver, or a test adapter.
	town.home.has_water = supplied
	if town.city.simulation != null:
		town.city.simulation.note_supply(town.home)

func read(town: Dictionary) -> Dictionary:
	var id: int = town.home.id
	return {"inspect": town.city.happiness.inspect(id), "preview": town.city.happiness.preview(id)}

func parity(direct: Dictionary, native: Dictionary, label: String) -> void:
	var left := read(direct)
	var right := read(native)
	expect(not left.inspect.is_empty() and not right.inspect.is_empty() and left.inspect == right.inspect,
		label + " published inspect matches synchronous inspect")
	expect(not left.preview.is_empty() and not right.preview.is_empty() and left.preview == right.preview,
		label + " published preview matches synchronous preview")

func publish(native: Dictionary, tick: int) -> bool:
	var sim = native.city.simulation
	var start_seconds: float = native.city.clock.game_seconds
	if not setup(sim.has_pending(), "native tick %d submitted (%s)" % [tick, sim.get_fault()]):
		return false
	if not setup(sim.validation_publish(), "native tick %d publishes (%s)" % [tick, sim.get_fault()]):
		return false
	return setup(sim.get_published_tick() == tick and native.city.clock.game_seconds == start_seconds + STEP * Model.Clock.SCALE,
		"native tick %d advances exactly one logical clock interval" % tick)

func behavior(direct: Dictionary, native: Dictionary) -> void:
	var sim = native.city.simulation
	sim.worker.Suspend() # Boot joined, no simulation step or credit earned.
	if not setup(sim.is_ready() and sim.worker.GetWorkerThread() > 0
			and sim.worker.GetWorkerThread() != OS.get_thread_caller_id(), "actual native worker booted on another thread"):
		return
	var id: int = native.home.id
	var old_view = native.city.happiness.published_read_view()
	var boot := read(native)
	if not setup(old_view != null and boot == read(direct) and boot.inspect.initialized,
			"same initialized inspect and preview before supply change"):
		return
	var before: float = boot.inspect.actual
	set_water(direct, false)
	set_water(native, false)
	sim.worker.SetValidationGate(true)
	native.city.advance_society(STEP)
	if not setup(sim.has_pending() and sim.worker.IsBusy(), "outage submitted with real worker gated"):
		return
	var paused_seconds: float = native.city.clock.game_seconds
	native.city.advance_society(STEP) # This attempted time must not count.
	expect(sim.get_published_tick() == 0 and native.city.clock.game_seconds == paused_seconds and read(native) == boot,
		"unpublished outage does not change inspect, preview, tick or game clock")
	direct.city.advance_society(STEP)
	if not publish(native, 1):
		return
	parity(direct, native, "first outage step")
	var first: float = read(native).inspect.actual
	expect(first > 0.0 and first <= before, "native first outage does not zero actual (actual=%.6f)" % first)
	var outage_view = native.city.happiness.published_read_view()
	var outage_1 := read(native)
	sim.resume()
	native.city.advance_society(STEP)
	direct.city.advance_society(STEP)
	if not publish(native, 2):
		return
	parity(direct, native, "second outage step")
	var second: float = read(native).inspect.actual
	expect(second > 0.0 and second < before and second < first, "native sustained outage lowers actual progressively (first=%.6f second=%.6f)" % [first, second])
	sim.resume()
	set_water(direct, true)
	set_water(native, true)
	native.city.advance_society(STEP)
	direct.city.advance_society(STEP)
	if not publish(native, 3):
		return
	parity(direct, native, "first recovered step")
	var recovered := read(native)
	expect(recovered.inspect.actual == before and read(direct).inspect.actual == before,
		"both paths restore the exact saved value on the first supplied step")
	expect(recovered.preview == boot.preview and float(recovered.preview.get("target", 0.0)) > 0.0,
		"recovered preview exposes the connected target again")
	expect(old_view.Inspect(id) == boot.inspect and old_view.Preview(id) == boot.preview
		and outage_view.Inspect(id) == outage_1.inspect and outage_view.Preview(id) == outage_1.preview,
		"historical inspect and preview stay immutable after recovery")

func run() -> void:
	var direct := fixture("direct")
	var native := fixture("native")
	if not direct.is_empty() and not native.is_empty():
		native.city.enable_simulation_worker()
		if setup(native.city.simulation != null, "native city facade initialized"):
			behavior(direct, native)
			# Shutdown joins the owned worker (and opens a still-closed validation gate).
			native.city.simulation.shutdown()
	print("RESULT outage_native_publication checks=%d behavior_failures=%d setup_failures=%d" % [checks, failures, setup_failures])
	quit(2 if setup_failures > 0 else (1 if failures > 0 else 0))
