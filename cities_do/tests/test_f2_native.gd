extends SceneTree

const Population = preload("res://simulation/PopulationCore.cs")
const Happiness = preload("res://simulation/HappinessCore.cs")
var checks := 0
var failures := 0

func _check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)

func _population():
	var p = Population.new()
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/population_config.json"))
	cfg.commercial_jobs = [1, 0, 0, 0, 0]
	cfg.industrial_jobs = [1, 0, 0, 0, 0]
	p.Initialize(673)
	p.Configure(cfg)
	return p

func _business():
	var p = _population()
	p.ConfigureLaborPolicy({"enabled": true, "jobs_per_worker": 1, "commercial_share": 0.5})
	for i in 20:
		p.AddPerson(1, 0, 30, "immigrant")
	p.EnableGeometryTransport(PackedInt64Array())
	var base: Dictionary = p.DemandManaged()
	_check(base.commercial == 10 and base.industrial == 10, "labor demand setup")
	var mods := {"business_growth": 1.2, "business_tax": 0.85}
	p.ApplyCityCards(mods)
	var boosted: Dictionary = p.DemandManaged()
	_check(boosted.commercial == 12 and boosted.industrial == 12 and boosted.residential == base.residential, "cached managed business demand without taxes")
	p.ConfigureTaxPolicy({"enabled": true, "rates": [9,9,9,10,9,9,10,9,9]})
	_check(p.DemandManaged().commercial == 11 and p.DemandManaged().industrial == 11, "combine tax and growth before flooring")
	p.ApplyCityCards({})
	_check(p.DemandManaged().commercial == 9 and p.DemandManaged().industrial == 9, "clear demand modifiers")

	p = _population()
	var lots := PackedInt64Array([1,0,2,1, 2,1,2,1, 3,2,2,1])
	p.ConfigureTaxPolicy({"enabled": true})
	p.ImportState([], [{"id": 1, "home_id": 1}], {})
	p.SetNextHousehold(2)
	p.AddPerson(1, 0, 30, "immigrant")
	p.AddPerson(1, 0, 30, "immigrant")
	p.EnableGeometryTransport(lots)
	p.SyncManaged()
	p.MatchJobs()
	_check(p.GetBusinessTaxBasis(2) == 30 and p.GetBusinessTaxBasis(3) == 30, "both businesses staffed")
	p.ApplyCityCards(mods)
	var report: Dictionary = p.AssessTaxesManaged(1)
	for zone in ["commercial", "industrial"]:
		_check(is_equal_approx(report.zones[zone].assessed, 2.295) and is_equal_approx(report.zones[zone].collected, 2.295), zone + " assessment and collection")
	_check(is_equal_approx(report.zones.residential.collected, 5.4) and report.posted == 9 and is_equal_approx(report.carry, 0.99), "household unaffected; treasury credited with discounted amount")
	p.ApplyCityCards({})
	var restored: Dictionary = p.AssessTaxesThroughDay(2, lots)
	_check(is_equal_approx(restored.zones.commercial.assessed, 2.7) and is_equal_approx(restored.zones.industrial.collected, 2.7) and restored.posted == 11, "packed settlement after deactivation retains carry")

func _immigration():
	var p = _population()
	var draws := RandomNumberGenerator.new()
	draws.seed = p.GetRng().seed
	draws.state = p.GetRng().state
	var shifted := 0
	p.EnableGeometryTransport(PackedInt64Array([1,0,8,5]))
	for multiplier in [1.3, 1.0]:
		p.ApplyCityCards({"immigration": multiplier} if multiplier > 1 else {})
		# Five equal weights: stages 0/1 together are 40% before the policy.
		var start: int = p.StatsManaged().population
		var expected := []
		for admission in 24:
			p.AdvanceManaged(1)
			for adult in 2:
				var roll := draws.randf()
				draws.randf_range(20, 50)
				expected.append(roll < 0.4 * multiplier)
				if roll >= 0.4 and roll < 0.4 * multiplier:
					shifted += 1
		var people: Array = p.ExportState().people.slice(start)
		_check(people.map(func(person): return person.education <= 1) == expected, "low-education admissions x%s" % multiplier)
		_check(draws.state == p.GetRng().state, "same household count and RNG stream")
	_check(shifted > 0, "seed exercises changed education band")

func _home() -> Dictionary:
	return {"id": 75, "zone": "residential", "level": 1, "road": 1, "position": Vector2.ZERO,
		"occupants": 6, "eligible": 1, "employed": 1, "students": [5,0,0,0], "noise": true, "power": true, "water": true}

func _set_world(h, students := 5):
	var home := _home()
	home.students[0] = students
	var factory := {"id": 76, "zone": "industrial", "level": 1, "position": Vector2(150,0), "power": false, "water": true}
	var school := {"id": 8, "kind": "education", "road": 1, "position": Vector2(50,0), "school_stage": 0, "capacity": 4}
	h.SetWorld([home, factory], [school], PackedFloat64Array([1,0,0,200,0]))

func _scores():
	var h = Happiness.new()
	_set_world(h)
	h.Tick(1, PackedInt64Array())
	var old = h.CaptureCityReadView()
	_check(old.Inspect(75).actual == 40 and old.Preview(75).factors.pollution_noise == -10, "noise plus industry setup")
	var mods := {"happiness": -3, "health": 2, "pollution": 0.6}
	h.ApplyCityCards(mods)
	var live = h.CaptureCityReadView()
	_check(live.Preview(75).factors.health == 2 and live.Preview(75).factors.pollution_noise == -6, "refresh cached pollution, noise and health")
	_check(live.Inspect(75).target == 43 and live.Inspect(75).actual == 40 and old.Inspect(75).target == 40, "new target only; prior publication unchanged")
	_check(live.Preview(76).target == 0 and not live.Inspect(76).initialized, "outage gate and unscheduled bucket preserved")
	h.ApplyCityCards({"happiness": 1, "pollution": 1.2, "health": -2})
	var score: Dictionary = h.Score({"health": 6, "pollution_noise": -5, "power": true, "water": true})
	_check(score.factors.health == 4 and score.factors.pollution_noise == -6 and score.target == 19, "signed points and penalty multiplier")
	h.ApplyCityCards({})
	_check(h.Preview(75) == old.Preview(75) and h.Inspect(75) == old.Inspect(75), "off restores neutral scores and factor shape")
	var initial = Happiness.new()
	initial.SetParallelWorkers(2)
	initial.ApplyCityCards(mods)
	_set_world(initial)
	var first: Dictionary = initial.TickCityRows(1, PackedInt64Array())
	_check(first.updates[75].actual == 43 and first.city_happiness == 43, "initial worker bucket uses policy")

func _schools():
	var h = Happiness.new()
	var mods := {"school_capacity": 1.25, "health": 2}
	h.ApplyCityCards(mods)
	_set_world(h)
	h.Tick(1, PackedInt64Array())
	_check(h.Inspect(75).factors.education == 10, "four seats accommodate five students on initial tick")
	h.ApplyCityCards({})
	_check(h.Preview(75).factors.education == 0, "deactivation removes school assignment without geometry changes")
	h.ApplyCityCards(mods)
	_check(h.Inspect(75).factors.education == 10, "school assignment restored on warm world")
	# Rebuilt world can have more students than at the last assignment boundary.
	_set_world(h, 6)
	var saved: Dictionary = h.ExportCityCheckpoint()
	_check(saved.facilities[0].capacity == 4 and saved.assignments.size() == 1, "raw seats and delayed assignment preserved")
	var restored = Happiness.new()
	restored.ImportCityCheckpoint(saved)
	restored.ApplyCityCards(mods)
	_check(restored.ExportCityCheckpoint() == saved, "boot derives effects without rescheduling services or scores")
	restored.TickCityRows(86400, PackedInt64Array())
	_check(restored.Preview(75).factors.education == 0, "six students exceed five seats after daily assignment")
	_set_world(restored)
	restored.TickCityRows(86400, PackedInt64Array())
	_check(restored.Preview(75).factors.education == 10, "school multiplier persists through imported world rebuild")

func _growth():
	var p = _population()
	p.ImportState([{"id": 1, "household_id": 1, "education": 0, "age_years": 30, "origin": "immigrant", "workplace_id": 2, "job_stage": 0}], [{"id": 1, "home_id": 75}], {})
	p.SyncPacked(PackedInt64Array([75,0,2,2, 2,1,2,1]))
	p.ConfigureTaxPolicy({"enabled": true})
	var h = Happiness.new()
	h.BindPopulation(p)
	var home := _home()
	home.level = 2
	var clinic := {"id": 8, "kind": "health", "road": 1, "position": Vector2(50,0), "capacity": 5}
	h.SetWorld([home], [clinic], PackedFloat64Array([1,0,0,200,0]))
	var mods := {"growth_threshold": -5}
	p.ApplyCityCards(mods)
	h.ApplyCityCards(mods)
	h.Tick(1, PackedInt64Array())
	h.Tick(1000, PackedInt64Array())
	_check(h.Inspect(75).actual == 55, "occupied level 2 home at exact reduced threshold")
	_check(h.Inspect(75).held_seconds == 1000, "reduced growth threshold starts continuous hold")
	p.ApplyCityCards({})
	h.ApplyCityCards({})
	_check(h.Inspect(75).held_seconds == 0, "removal immediately cancels unqualified credit")
	p.ApplyCityCards(mods)
	h.ApplyCityCards(mods)
	p.ConfigureTaxPolicy({"rates": [9,10,9,9,9,9,9,9,9]})
	h.NotifyTaxPolicyChanged()
	for i in 75:
		h.Tick(1, PackedInt64Array())
	_check(h.Inspect(75).held_seconds == 0, "income-tax threshold adjustment stacks with policy")
	p.ConfigureTaxPolicy({"rates": [9,9,9,9,9,9,9,9,9]})
	h.NotifyTaxPolicyChanged()
	for i in 73:
		h.Tick(1, PackedInt64Array())
	var upgrades := []
	for i in 76:
		upgrades.append_array(h.TickCityRows(1152, PackedInt64Array()).upgrades)
	_check(upgrades == [75], "full day at reduced threshold requests level 3 once")
	p.ApplyCityCards({})
	h.ApplyCityCards({})
	_check(not h.ExportCityCheckpoint().states[75].pending, "deactivation withdraws invalid pending growth")

func _business_growth():
	for zone in ["commercial", "industrial", "residential"]:
		var h = Happiness.new()
		var b = _home()
		b.zone=zone; b.noise=false
		h.SetWorld([b], [{"id": 8, "kind": "health", "road": 1, "position": Vector2(50,0), "capacity": 20}], PackedFloat64Array([1,0,0,200,0]))
		h.Tick(1,PackedInt64Array())
		h.ApplyCityCards({"business_growth":1.2})
		var upgrades:=[]
		for i in 75: upgrades.append_array(h.Tick(960,PackedInt64Array()).upgrades)
		_check(upgrades==([] if zone=="residential" else [75]),"business growth changes actual upgrade time: "+zone+" "+str(h.Inspect(75)))
		h.ApplyCityCards({})
		var before:float=h.Inspect(75).held_seconds
		h.Tick(100,PackedInt64Array())
		_check(is_equal_approx(h.Inspect(75).held_seconds,before+100),"no further credit after switch-off")

func _initialize():
	_business_growth()
	_business()
	_immigration()
	_scores()
	_schools()
	_growth()
	print("F2 native: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
