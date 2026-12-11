extends "res://tests/test_outage_departures.gd"
## Scratch replacement for the existing suite; retains its original boundary case.

func preexisting_low_streak(pop_script, happiness_script, config: Dictionary) -> void:
	var town := fixture(pop_script, happiness_script, config, "preexisting low housing streak")
	if town.is_empty():
		return
	var checkpoint: Dictionary = town.happiness.ExportCityCheckpoint()
	checkpoint.states[HOME].actual = 15.0
	var h = happiness_script.new()
	h.BindPopulation(town.population)
	h.ImportCityCheckpoint(checkpoint)
	var supplied := PackedInt64Array([HOME, 1, 1])
	var offline := PackedInt64Array([HOME, 0, 1])
	for day in range(1, 3):
		town.population.AssessTaxesThroughDay(day, town.buildings)
		h.Tick(DAY - 1.0 if day == 1 else DAY, supplied)
	if not setup(h.Inspect(HOME).actual == 25.0 and departures(town).departed_households == 0,
			"two low supplied days without departures"):
		return
	for day in range(3, 6):
		town.population.AssessTaxesThroughDay(day, town.buildings)
		h.Tick(DAY, offline)
		var remaining: int = town.population.Stats().population
		if day < 5:
			expect(remaining == N, "outage has not lasted for three daily boundaries on day %d" % day)
		else:
			expect(remaining == N - 1, "the third low day during the outage starts a partial wave")

func set_zero_wages(town: Dictionary) -> void:
	# Keep the real incumbent jobs and supplied target healthy. No necessities
	# charge means the test does not depend on starting savings running out.
	town.population.ConfigureTaxPolicy({"wages": [0, 0, 0, 0, 0], "necessities_per_person": 0})

func settled_income(town: Dictionary, positive: bool) -> bool:
	var snapshot: Dictionary = town.population.ExportState()
	if snapshot.households.is_empty():
		return false
	for household: Dictionary in snapshot.households:
		var finance: Dictionary = town.population.GetHouseholdFinances(household.id)
		if not finance.get("settled", false) or int(household.home_id) != HOME:
			return false
		var income := float(finance.get("income", -1.0))
		if (positive and income <= 0.0) or (not positive and income != 0.0):
			return false
	return true

func check_departure_totals(town: Dictionary, total: int, label: String) -> void:
	var moving := departures(town)
	var stats: Dictionary = town.population.Stats()
	expect(int(moving.departed_households) == total and int(moving.departed_people) == total
		and int(moving.household_moves) == 0 and int(stats.households) == N - total
		and int(stats.population) == N - total,
		"%s: expected %d cumulative exits; got %s, population %d, households %d" % [
			label, total, str(moving), int(stats.population), int(stats.households)])

func restore_repaired_town(pop_script, happiness_script, config: Dictionary, town: Dictionary) -> Dictionary:
	var state: Dictionary = town.population.ExportState()
	var pop = pop_script.new()
	pop.Initialize(42)
	pop.Configure(config)
	pop.ImportState(state.people, state.households, state.workplaces)
	pop.SetNextPerson(N + 1)
	pop.SetNextHousehold(N + 1)
	pop.SyncPacked(town.buildings)
	pop.MatchJobs()
	pop.ImportTaxCheckpoint(town.population.ExportTaxCheckpoint())
	var h = happiness_script.new()
	h.BindPopulation(pop)
	h.ImportCityCheckpoint(town.happiness.ExportCityCheckpoint())
	return {"population": pop, "happiness": h, "buildings": town.buildings}

func late_repair_keeps_poverty_cap(pop_script, happiness_script, config: Dictionary) -> void:
	var town := fixture(pop_script, happiness_script, config, "late repair")
	if town.is_empty():
		return
	set_zero_wages(town)
	var h = town.happiness
	var supplied := PackedInt64Array([HOME, 1, 1])
	var offline := PackedInt64Array([HOME, 0, 1])
	h.Tick(DAY - 1.0, supplied)
	h.Tick(1.0, offline) # First loss at DAY + 1, not a daily boundary.
	if not setup(h.Inspect(HOME).has("outage_since") and int(town.population.Stats().population) == N,
			"outage observed off-boundary with the whole cohort still housed"):
		return

	var low_days := 0
	var exited := 0
	var last_outage_day := 0
	for day in range(2, 10):
		town.population.AssessTaxesThroughDay(day, town.buildings)
		if day == 2 and not setup(settled_income(town, false), "all five households settled with zero income"):
			return
		h.Tick(DAY - 1.0 if day == 2 else DAY, offline)
		var row: Dictionary = h.Inspect(HOME)
		low_days = low_days + 1 if float(row.actual) <= 20.0 else 0
		# At N=5, ceil(20% of the remaining households) is one throughout.
		if low_days >= 3:
			exited += 1
		check_departure_totals(town, exited, "active outage day %d" % day)
		if exited == 2:
			last_outage_day = day
			break
	if not setup(last_outage_day != 0 and int(departures(town).departed_households) == 2
			and int(town.population.Stats().households) == N - 2 and settled_income(town, false),
			"two capped waves left three settled, zero-income households at the only home"):
		return

	var before: Dictionary = h.Inspect(HOME)
	h.Tick(1.0, supplied) # Late repair, one second after the second active wave.
	var repaired: Dictionary = h.Inspect(HOME)
	expect(not repaired.has("outage_since") and not repaired.has("pre_outage_actual")
		and is_equal_approx(float(repaired.actual), float(before.actual))
		and float(repaired.actual) <= 20.0 and float(repaired.target) >= 60.0,
		"late repair clears the visible outage and restores the target, not the low actual score")
	check_departure_totals(town, 2, "repair edge before daily settlement")

	# Both managed cores are restored, as in native continuation. No worker is
	# booted by this core fixture. Legacy-field behavior is not mocked here.
	var restored := restore_repaired_town(pop_script, happiness_script, config, town)
	var positive := restore_repaired_town(pop_script, happiness_script, config, town)
	positive.population.ConfigureTaxPolicy({"wages": [30, 40, 55, 75, 100]})
	if not setup(restored.happiness.Inspect(HOME) == repaired and settled_income(restored, false)
			and int(departures(restored).departed_households) == 2,
			"fresh cores resume the same low score, settled cohort and moving counters"):
		return
	for offset in range(1, 3):
		var day := last_outage_day + offset
		var dt := DAY - 1.0 if offset == 1 else DAY
		for subject: Dictionary in [town, restored, positive]:
			subject.population.AssessTaxesThroughDay(day, subject.buildings)
			subject.happiness.Tick(dt, supplied)
		if offset == 1:
			expect(settled_income(positive, true), "matched positive-income control is settled after repair")
		var live: Dictionary = h.Inspect(HOME)
		expect(not live.has("outage_since") and float(live.actual) <= 20.0,
			"day %d is supplied but still in the poverty-score range" % day)
		check_departure_totals(town, 2 + offset, "repaired day %d still caps poverty exits" % day)
		check_departure_totals(restored, 2 + offset, "restored repaired day %d keeps the cap" % day)
		check_departure_totals(positive, 2, "positive-income repaired day %d does not cause town exits" % day)

func supplied_poverty_is_uncapped(pop_script, happiness_script, config: Dictionary) -> void:
	var town := fixture(pop_script, happiness_script, config, "ordinary supplied poverty")
	if town.is_empty():
		return
	set_zero_wages(town)
	var supplied := PackedInt64Array([HOME, 1, 1])
	town.happiness.Tick(DAY - 1.0, supplied)
	# Seed a low score without an outage. All later scores and exits come from
	# real daily evaluation; the three low poverty days are 5, 10 and 15.
	var checkpoint: Dictionary = town.happiness.ExportCityCheckpoint()
	checkpoint.states[HOME].actual = 0.0
	var h = happiness_script.new()
	h.BindPopulation(town.population)
	h.ImportCityCheckpoint(checkpoint)
	for day in range(2, 5):
		town.population.AssessTaxesThroughDay(day, town.buildings)
		if day == 2 and not setup(settled_income(town, false), "ordinary poverty cohort also settled at zero income"):
			return
		h.Tick(DAY, supplied)
		var row: Dictionary = h.Inspect(HOME)
		expect(not row.has("outage_since") and float(row.actual) <= 20.0,
			"ordinary supplied poverty day %d remains low without an outage" % day)
		check_departure_totals(town, N if day == 4 else 0, "ordinary supplied poverty day %d" % day)

func run() -> void:
	var pop_script = load("res://simulation/PopulationCore.cs")
	var happiness_script = load("res://simulation/HappinessCore.cs")
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://core/population_config.json"))
	if setup(pop_script != null and pop_script.can_instantiate() and happiness_script != null
			and happiness_script.can_instantiate() and config is Dictionary, "managed cores and population config available"):
		preexisting_low_streak(pop_script, happiness_script, config)
		late_repair_keeps_poverty_cap(pop_script, happiness_script, config)
		supplied_poverty_is_uncapped(pop_script, happiness_script, config)
	print("RESULT outage_departure_boundary checks=%d behavior_failures=%d setup_failures=%d" % [checks, failures, setup_failures])
	quit(2 if setup_failures > 0 else (1 if failures > 0 else 0))
