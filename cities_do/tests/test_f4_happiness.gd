extends SceneTree
## Use the city's real configuration and deterministic occupants for growth tests.
const Happiness = preload("res://core/happiness.gd")
const Core = preload("res://simulation/HappinessCore.cs")
const Waste = preload("res://data/waste.json")
var population := {"core": preload("res://simulation/PopulationState.cs").new()}
var checks := 0
var failures := 0

func _check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL F4 happiness: ", label)

func _body(id: int, zone := "residential") -> Dictionary:
	return {"id":id, "zone":zone, "level":1, "position":Vector2(id, 0), "road":0,
		"power":true, "water":true, "occupants":4, "eligible":4, "employed":4}

func _core():
	var happiness = Happiness.new(self)
	var core = Core.new()
	core.Configure(happiness.core.ExportCityCheckpoint().configuration)
	return core

func _initialize():
	_run.call_deferred()

func _run():
	_transitions()
	_restore()
	_clipped_losses()
	print("F4_HAPPINESS checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

func _transitions():
	var core = _core()
	core.SetWorld([_body(75), _body(150), _body(225, "commercial")], [], PackedFloat64Array())
	core.Tick(48, PackedInt64Array())
	core.Tick(48, PackedInt64Array())
	var before = core.CaptureCityReadView()
	_check(before.Inspect(75).held_seconds > 0 and before.Inspect(75).actual == 50, "growth already earned")
	_check(before.Preview(75).factors.garbage == 0, "no blanket penalty")
	var full := PackedInt64Array([75, 225, 75, 999])
	var changed: PackedInt64Array = core.ApplyGarbage(full, false)
	_check(changed == PackedInt64Array([75, 225]), "only changed private scores returned once")
	var row: Dictionary = core.Inspect(75)
	_check(Waste.data.happiness_loss == 10 and row.factors.garbage == -Waste.data.happiness_loss and row.actual == 40 and row.target == 40, "full home immediately loses ten")
	_check(core.Inspect(225).actual == 40 and core.Inspect(150).actual == 50 and core.CityHappiness() == 45, "local penalty; only residents count toward city average")
	_check(row.held_seconds == 0, "full interrupts qualifying growth")
	var during = core.CaptureCityReadView()
	_check(before.Preview(75).target == 50 and during.Preview(75).target == 40 and during.Preview(150).target == 50, "cached and published states stay isolated")
	_check(core.ApplyGarbage(full, false).is_empty() and core.Inspect(75) == row, "no repeated shock")
	_check(core.ApplyGarbage(PackedInt64Array([225]), false) == PackedInt64Array([75]), "pickup changes only collected home")
	row = core.Inspect(75)
	_check(row.actual == 50 and row.target == 50 and row.factors.garbage == 0 and core.CityHappiness() == 50 and row.held_seconds == 0, "pickup immediately restores score but not growth credit")
	_check(during.Inspect(75).actual == 40 and core.Preview(225).target == 40, "earlier snapshot and other full store untouched")

func _restore():
	var core = _core()
	core.SetWorld([_body(75)], [], PackedFloat64Array())
	core.Tick(48, PackedInt64Array())
	var legacy: Dictionary = core.ExportCityCheckpoint()
	legacy.configuration.garbage = 0.0
	var migrated = _core()
	migrated.ImportCityCheckpoint(legacy)
	var full := PackedInt64Array([75])
	migrated.ApplyGarbage(PackedInt64Array(), true)
	migrated.ApplyGarbage(full, false)
	_check(migrated.Inspect(75).actual == 40 and migrated.Preview(75).factors.garbage == -10 and legacy.configuration.garbage == 0, "pre-F4 save uses live waste weight without mutating checkpoint")
	var incident := {75:-7.0}
	core.ApplyGarbage(full, false)
	core.ApplyIncidentLoss(incident, false)
	var saved: Dictionary = core.ExportCityCheckpoint()
	var restored = _core()
	restored.ImportCityCheckpoint(saved)
	restored.ApplyIncidentLoss(incident, true)
	_check(restored.ApplyGarbage(full, true).is_empty() and restored.ApplyGarbage(full, true).is_empty(), "restoring rebinds without another shock")
	_check(restored.ExportCityCheckpoint() == saved and restored.Preview(75).target == 33 and restored.Inspect(75).actual == 33, "checkpoint and both losses survive restore exactly")
	restored.Tick(86400, PackedInt64Array())
	_check(restored.Inspect(75).actual == 33, "no second penalty on daily update")
	restored.ApplyGarbage(PackedInt64Array(), false)
	var row: Dictionary = restored.Inspect(75)
	_check(row.actual == 43 and row.target == 43 and row.factors.incident == -7 and row.factors.garbage == 0, "pickup leaves F3 incident intact")

func _clipped_losses():
	var full := PackedInt64Array([75])
	var incident := {75:-45.0} # Crime and corpse together leave five before garbage.
	for order in ["before_world", "incident_first", "waste_first"]:
		var core = _core()
		core.SetParallelWorkers(2)
		if order == "before_world":
			_check(core.ApplyGarbage(full, false).is_empty(), "no premature materialization before first bucket")
			core.ApplyIncidentLoss(incident, false)
		core.SetWorld([_body(75)], [], PackedFloat64Array())
		core.Tick(48, PackedInt64Array())
		if order == "incident_first":
			core.ApplyIncidentLoss(incident, false)
			core.ApplyGarbage(full, false)
		elif order == "waste_first":
			core.ApplyGarbage(full, false)
			core.ApplyIncidentLoss(incident, false)
		_check(core.Inspect(75).actual == 0 and core.Inspect(75).factors.garbage == -10, order + ": combined loss floors at zero")
		var restored = _core()
		restored.ImportCityCheckpoint(core.ExportCityCheckpoint())
		restored.ApplyGarbage(full, true)
		restored.ApplyIncidentLoss(incident, true)
		restored.ApplyGarbage(PackedInt64Array(), false)
		_check(restored.Inspect(75).actual == 5 and restored.Inspect(75).target == 5, order + ": pickup refunds only the applied loss after restore")
		core.ApplyIncidentLoss({}, false)
		core.Tick(86400, PackedInt64Array())
		core.ApplyGarbage(PackedInt64Array(), false)
		_check(core.Inspect(75).actual == 10 and core.Inspect(75).target == 50, order + ": pickup preserves gradual incident recovery")
	var outage = _core()
	outage.SetWorld([_body(75)], [], PackedFloat64Array())
	outage.Tick(48, PackedInt64Array())
	outage.Tick(48, PackedInt64Array([75, 0, 1]))
	outage.ApplyGarbage(full, false)
	outage.Tick(216000, PackedInt64Array())
	outage.ApplyGarbage(PackedInt64Array(), false)
	var row: Dictionary = outage.Inspect(75)
	_check(row.target == 0 and row.actual == 0 and row.pre_outage_actual == 50, "pickup restores outage baseline, not happiness already lost to decay")
	var late = _core()
	late.SetWorld([_body(75)], [], PackedFloat64Array())
	late.Tick(48, PackedInt64Array())
	late.ApplyGarbage(full, false)
	late.Tick(48, PackedInt64Array([75, 1, 0]))
	late.Tick(194400, PackedInt64Array([75, 1, 1]))
	late.ApplyGarbage(PackedInt64Array(), false)
	_check(late.Inspect(75).actual == 5, "late repair retains only the unexpired portion of the pickup credit")
	var boosted = _core()
	boosted.ApplyCityCards({"happiness":59.0})
	boosted.SetWorld([_body(75)], [], PackedFloat64Array())
	boosted.ApplyGarbage(full, false)
	boosted.Tick(48, PackedInt64Array())
	boosted.Tick(86400, PackedInt64Array())
	_check(boosted.Inspect(75).actual == 99, "upper cap does not cause a second daily loss")
	boosted.ApplyGarbage(PackedInt64Array(), false)
	_check(boosted.Inspect(75).actual == 100, "pickup cannot exceed the score cap")
