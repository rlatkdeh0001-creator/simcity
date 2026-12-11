extends SceneTree
## Standalone RED: observe real household/people departures from the population core.
const DAY := 86400.0
const HOME := 75
const JOB := 150
const N := 5
const HORIZON_DAYS := 12 # Finite observation window, not a proposed retention threshold.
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

func fixture(pop_script, happiness_script, config: Dictionary, label: String) -> Dictionary:
	var pop = pop_script.new()
	pop.Initialize(42)
	pop.Configure(config)
	pop.ConfigureTaxPolicy({"enabled": true})
	var people := []
	var households := []
	for id in range(1, N + 1):
		households.append({"id": id, "home_id": HOME})
		people.append({"id": id, "household_id": id, "education": 0, "age_years": 25.0,
			"origin": "fixture", "workplace_id": JOB, "job_stage": 0})
	# Existing packed contract: id, zone, size, level. One home, one employer.
	var buildings := PackedInt64Array([HOME, 0, 4, 5, JOB, 1, 4, 1])
	pop.ImportState(people, households, {})
	pop.SetNextPerson(N + 1)
	pop.SetNextHousehold(N + 1)
	pop.SyncPacked(buildings)
	pop.MatchJobs()
	pop.AssessTaxesThroughDay(1, buildings)
	var finances_ok := true
	for id in range(1, N + 1):
		var finance: Dictionary = pop.GetHouseholdFinances(id)
		finances_ok = finances_ok and finance.get("settled", false) and float(finance.get("income", 0.0)) > 0.0
	if not setup(finances_ok and pop.Stats().employed == N and pop.Stats().households == N,
			label + " five settled, employed one-person households; no poverty trigger"):
		return {}
	var h = happiness_script.new()
	h.BindPopulation(pop)
	h.SetWorld([
		{"id": HOME, "zone": "residential", "level": 5, "position": Vector2.ZERO, "road": 0, "power": true, "water": true},
		{"id": JOB, "zone": "commercial", "level": 1, "position": Vector2(500, 0), "road": 0, "power": true, "water": true}
	], [{"id": 1, "kind": "health", "position": Vector2.ZERO, "road": 0, "capacity": 100},
		{"id": 2, "kind": "police", "position": Vector2.ZERO, "road": 0, "capacity": 100}],
		PackedFloat64Array([0, -100, 0, 1000, 0]))
	h.Tick(1.0, PackedInt64Array())
	if not setup(h.Inspect(HOME).initialized and float(h.Inspect(HOME).actual) > 60.0,
			label + " connected home starts above level-five retention"):
		return {}
	return {"population": pop, "happiness": h, "buildings": buildings}

func departures(town: Dictionary) -> Dictionary:
	return town.population.GetTaxStatus().moving

func behavior(pop_script, happiness_script, config: Dictionary) -> void:
	var outage := fixture(pop_script, happiness_script, config, "outage")
	var control := fixture(pop_script, happiness_script, config, "connected control")
	if outage.is_empty() or control.is_empty():
		return
	var supplied := PackedInt64Array()
	var unpowered := PackedInt64Array([HOME, 0, 1])
	outage.happiness.Tick(1.0, unpowered)
	control.happiness.Tick(1.0, supplied)
	expect(departures(outage).departed_households == 0 and outage.population.Stats().population == N,
		"first interruption leaves all original residents in town")
	var previous := 0
	var waves := 0
	var batch_is_partial := true
	var nondecreasing := true
	var trace := PackedInt32Array()
	for day in range(1, HORIZON_DAYS + 1):
		# One update per actual fiscal/day boundary. No population Advance/immigration,
		# so new residents cannot mask a departure and no new vacancy is introduced.
		outage.population.AssessTaxesThroughDay(day, outage.buildings)
		control.population.AssessTaxesThroughDay(day, control.buildings)
		var delta := DAY - 2.0 if day == 1 else DAY
		outage.happiness.Tick(delta, unpowered)
		control.happiness.Tick(delta, supplied)
		var departed: int = departures(outage).departed_households
		trace.append(departed)
		nondecreasing = nondecreasing and departed >= previous and departed <= N
		if departed > previous:
			waves += 1
			if previous == 0:
				batch_is_partial = departed < N
		previous = departed
		if day == 1:
			expect(departed == 0 and outage.population.Stats().population == N, "no mass flight on the first outage day")
	var observation := " (cumulative=%s)" % [str(trace)]
	expect(departures(control).departed_households == 0 and control.population.Stats().population == N,
		"identical supplied town retains its full cohort")
	expect(nondecreasing and previous > 0, "sustained outage eventually produces real emigration" + observation)
	expect(batch_is_partial and waves >= 2, "outage emigration occurs in multiple waves, not one eviction" + observation)
	var stats: Dictionary = outage.population.Stats()
	expect(departures(outage).departed_people == previous and stats.population == N - previous and stats.households == N - previous,
		"departure counters agree with actual people/households removed")

func run() -> void:
	var pop_script = load("res://simulation/PopulationCore.cs")
	var happiness_script = load("res://simulation/HappinessCore.cs")
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://core/population_config.json"))
	if setup(pop_script != null and pop_script.can_instantiate() and happiness_script != null
			and happiness_script.can_instantiate() and config is Dictionary, "managed cores and population config available"):
		behavior(pop_script, happiness_script, config)
	print("RESULT outage_departures checks=%d behavior_failures=%d setup_failures=%d" % [checks, failures, setup_failures])
	quit(2 if setup_failures > 0 else (1 if failures > 0 else 0))
