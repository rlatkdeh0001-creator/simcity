extends "res://tests/test_outage_happiness.gd"
## Extra invariants for long ticks and persisted/immutable outage state.

func restored_copy(script, checkpoint: Dictionary):
	var result = script.new()
	result.ImportCityCheckpoint(checkpoint)
	return result

func checkpoint_episode(script) -> void:
	var source = new_fixture(script, "checkpoint")
	if source == null:
		return
	var before := actual(source)
	tick(source, 1, false, true)
	tick(source, DAY * 0.25, false, false)
	var archived: Dictionary = source.ExportCityCheckpoint()
	var state: Dictionary = archived.states[HOME]
	var inspected: Dictionary = source.Inspect(HOME)
	var predicted: Dictionary = source.Preview(HOME)
	expect(state.has("outage_since") and state.get("pre_outage_actual") == before,
		"checkpoint carries the first outage and exact pre-outage score")
	expect(inspected.get("outage_since") == state.get("outage_since") and predicted.get("outage_since") == state.get("outage_since")
		and inspected.get("pre_outage_actual") == before and predicted.get("pre_outage_actual") == before,
		"inspect and preview expose the same immutable episode values")
	var restored = restored_copy(script, archived)
	expect(restored.Inspect(HOME) == inspected and restored.Preview(HOME) == predicted,
		"fresh core checkpoint round-trip preserves all visible values")
	tick(source, DAY * 0.5, true, false)
	tick(restored, DAY * 0.5, true, false)
	expect(source.Inspect(HOME) == restored.Inspect(HOME) and source.Preview(HOME) == restored.Preview(HOME),
		"partial repair after restore preserves exact state")
	tick(source, 1, true, true)
	tick(restored, 1, true, true)
	expect(actual(restored) == before and restored.Inspect(HOME) == source.Inspect(HOME)
		and not restored.Preview(HOME).has("outage_since"), "restored short outage still snaps and clears both public views")
	var legacy := archived.duplicate(true)
	legacy.states[HOME].erase("outage_since")
	legacy.states[HOME].erase("pre_outage_actual")
	var old_format = restored_copy(script, legacy)
	var value := actual(old_format)
	tick(old_format, 1, true, true)
	expect(actual(old_format) == value and not old_format.Inspect(HOME).has("outage_since"),
		"legacy checkpoint without an episode does not fabricate a restoration")
	var long_held = restored_copy(script, archived)
	tick(long_held, DAY, false, false)
	var lowered := actual(long_held)
	tick(long_held, 1, true, true)
	near(actual(long_held), lowered, "late repair of restored outage uses current score, not snapshot")

func clock_boundaries(script) -> void:
	var s = new_fixture(script, "long game ticks")
	if s == null:
		return
	tick(s, 1, true, false)
	var start: Dictionary = s.ExportCityCheckpoint()
	var split = restored_copy(script, start)
	var long_tick = restored_copy(script, start)
	var cross: float = DAY - float(start.elapsed)
	tick(split, cross, true, false)
	tick(split, DAY, true, false)
	tick(split, 1.0, true, true)
	tick(long_tick, cross + DAY + 1.0, true, true)
	near(actual(long_tick), actual(split), "one long tick and split ticks agree at late repair")
	expect(long_tick.ExportCityCheckpoint().next_day == split.ExportCityCheckpoint().next_day,
		"long tick processes precisely the same calendar boundaries")
	var exact = restored_copy(script, start)
	tick(exact, DAY, true, true)
	expect(actual(exact) == start.states[HOME].actual, "repair at inclusive one-day cutoff restores across midnight")

func rebuild_supply_boundary(script) -> void:
	var s = new_fixture(script, "world rebuild supply")
	if s == null:
		return
	var cp: Dictionary = s.ExportCityCheckpoint()
	var rebuilt = restored_copy(script, cp)
	var rows: Array = cp.buildings.duplicate(true)
	for b: Dictionary in rows:
		if int(b.id) == HOME:
			b.power = false
	# Two world rebuilds before any accepted tick must not replace the old
	# supply observation. The first blackout is one second after midnight.
	rebuilt.SetWorld(rows, cp.facilities, cp.roads)
	rebuilt.SetWorld(rows, cp.facilities, cp.roads)
	var delayed := DAY - float(cp.elapsed) + 1.0
	tick(s, delayed, false, true)
	rebuilt.Tick(delayed, PackedInt64Array())
	near(actual(s), 55.0, "first loss after midnight preserves preceding supplied daily adjustment")
	expect(rebuilt.Inspect(HOME) == s.Inspect(HOME) and rebuilt.Preview(HOME) == s.Preview(HOME),
		"repeat rebuild and supply delta preserve the same old-day supply and loss snapshot")

func imported_factors_are_detached(script) -> void:
	var source = new_fixture(script, "imported factor isolation")
	if source == null:
		return
	var checkpoint: Dictionary = source.ExportCityCheckpoint()
	var factors: Dictionary = checkpoint.states[HOME].factors
	factors["legacy_detail"] = {"history": [1, 2]}
	var restored = restored_copy(script, checkpoint)
	var public_row: Dictionary = restored.Inspect(HOME)
	if not setup(public_row.factors.get("legacy_detail", {}) == {"history": [1, 2]},
			"checkpoint imports the nested factor without recomputing it"):
		return
	public_row.factors.legacy_detail.history[0] = 99
	var fresh: Dictionary = restored.Inspect(HOME)
	expect(fresh.factors.legacy_detail.history == [1, 2], "public inspection still deep-copies imported factors")
	var packed: Dictionary = tick(restored, 1.0, false, true)
	if not setup(packed.updates.has(HOME), "outage produces an updated row with freshly scored factors"):
		return
	packed.updates[HOME].factors.base = -999.0
	expect(restored.Inspect(HOME).factors.get("base") == 20.0, "mutating a freshly scored Tick row cannot affect internal factors")

func run() -> void:
	var script = load("res://simulation/HappinessCore.cs")
	if setup(script != null and script.can_instantiate(), "managed HappinessCore checkpoint API available"):
		checkpoint_episode(script)
		clock_boundaries(script)
		rebuild_supply_boundary(script)
		imported_factors_are_detached(script)
	print("RESULT outage_checkpoint checks=%d behavior_failures=%d setup_failures=%d" % [checks, failures, setup_failures])
	quit(2 if setup_failures > 0 else (1 if failures > 0 else 0))
