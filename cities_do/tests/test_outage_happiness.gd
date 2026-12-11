extends SceneTree
## Standalone RED: existing managed evaluator, no city/worker/utility fixture required.
const DAY := 86400
const HOME := 75 # Bucket zero is evaluated on the first tick.
const CONTROL := 150
const RATE := 20.0 # Provisional outage loss per game day.
const EPS := 0.001 # Covers one 1-second edge tick, not a simulation step/day.
var setup_failures := 0
var failures := 0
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
		failures += 1
		printerr("FAIL " + label)
	else:
		print("PASS " + label)

func near(got: float, want: float, label: String) -> void:
	expect(absf(got - want) <= EPS, "%s (actual=%.6f expected=%.6f)" % [label, got, want])

func body(id: int, x: float) -> Dictionary:
	return {"id": id, "position": Vector2(x, 20), "road": 0, "zone": "residential",
		"level": 1, "power": true, "water": true, "occupants": 4, "eligible": 4, "employed": 4}

func new_fixture(script, label: String):
	var core = script.new()
	var rows := [body(HOME, 100), body(CONTROL, 200)]
	var roads := PackedFloat64Array([0, 0, 0, 2000, 0])
	core.Configure({"goods": 10.0, "commute": 0.0, "garbage": 0.0, "tax": 0.0, "fire_buildings_per_incident": 100})
	core.SetWorld(rows, [], roads)
	core.Tick(21600.0, PackedInt64Array()) # 06:00, deliberately not a day boundary.
	for i in range(74):
		core.Tick(1.0, PackedInt64Array())
	# Raise the connected target without changing today's actual, so restoring the
	# current target instead of the saved actual cannot pass the recovery check.
	var landmark := {"id": 1, "road": 0, "position": Vector2(100, 20), "kind": "clock-square"}
	core.SetWorld(rows, [landmark], roads)
	core.Tick(1.0, PackedInt64Array())
	var ready: Dictionary = core.Inspect(HOME)
	if not setup(ready.get("initialized", false) and ready.get("actual") == 50.0
			and ready.get("target") == 55.0 and ready.get("held_seconds", 0.0) > 0.0
			and core.Inspect(CONTROL).get("actual") == 50.0, label + " connected actual=50, target=55, active growth hold"):
		return null
	return core

func tick(core, seconds: float, power: bool, water: bool) -> Dictionary:
	return core.Tick(seconds, PackedInt64Array([HOME, int(power), int(water)]))

func actual(core) -> float:
	return float(core.Inspect(HOME).actual)

func outage_and_restore(script, power: bool, water: bool, duration: int, label: String) -> void:
	var core = new_fixture(script, label)
	if core == null:
		return
	var before := actual(core)
	var loss: Dictionary = tick(core, 1.0, power, water)
	var first := actual(core)
	expect(first > 0.0 and first <= before, "%s first loss tick does not zero actual (actual=%.6f)" % [label, first])
	expect(core.Inspect(HOME).held_seconds == 0.0 and not loss.upgrades.has(HOME), label + " interruption resets held growth before HOME bucket")
	# Half of a game day elapses before midnight in this fixture.
	tick(core, float(DAY) / 2.0, power, water)
	near(actual(core), before - RATE / 2.0, label + " half-day actual loss")
	near(float(core.Inspect(CONTROL).actual), before, label + " unaffected home before midnight")
	# Equal 1-second pulses define the edges. Their start times AND their end
	# times are duration seconds apart, independent of the tick-edge convention.
	tick(core, float(duration - DAY / 2.0 - 1.0), power, water)
	var lowered := actual(core)
	near(lowered, before - RATE * float(duration) / float(DAY), label + " sustained loss across midnight")
	expect(core.Inspect(HOME).held_seconds == 0.0, label + " growth hold stays reset through outage")
	tick(core, 1.0, true, true)
	if duration <= DAY:
		expect(actual(core) == before, "%s exact pre-outage actual restored on the first supplied tick (actual=%.6f saved=%.6f)" % [label, actual(core), before])
	else:
		var restored := actual(core)
		expect(restored < before, label + " late repair does not snap to saved actual")
		near(restored, lowered, label + " late repair does not grant an immediate rebound")
		tick(core, float(DAY), true, true)
		near(actual(core), restored + 5.0, label + " late repair regains five at the next ordinary daily update")

func staggered(script, duration: int, label: String) -> void:
	var core = new_fixture(script, label)
	if core == null:
		return
	var before := actual(core)
	tick(core, 1.0, false, false)
	tick(core, DAY * 0.5 - 1.0, false, false)
	var at_partial := actual(core)
	tick(core, 1.0, true, false) # Power returns; water is still out.
	near(actual(core), at_partial, label + " partial return cannot snap actual")
	expect(actual(core) < before, label + " water-only interruption is still part of the original outage")
	expect(core.Inspect(HOME).held_seconds == 0.0, label + " partial return does not restart growth hold")
	tick(core, float(duration) - DAY * 0.5 - 1.0, true, false)
	near(actual(core), before - RATE * float(duration) / float(DAY), label + " decay clock did not restart on partial return")
	var lowered := actual(core)
	tick(core, 1.0, true, true)
	if duration <= DAY:
		expect(actual(core) == before, label + " final service restores the original snapshot, not the partial-return value")
	else:
		expect(actual(core) < before, label + " late final service cannot restart the short-outage window")
		near(actual(core), lowered, label + " late final service cannot snap to a replacement snapshot either")

func run() -> void:
	var script = load("res://simulation/HappinessCore.cs")
	if setup(script != null and script.can_instantiate(), "managed HappinessCore available"):
		outage_and_restore(script, false, true, DAY - 1, "power only / day-1s")
		outage_and_restore(script, true, false, DAY, "water only / exactly one day")
		outage_and_restore(script, false, true, DAY + 1, "power only / day+1s")
		staggered(script, DAY, "both then water / exactly one day")
		staggered(script, DAY + 1, "both then water / day+1s")
	print("RESULT outage_happiness checks=%d behavior_failures=%d setup_failures=%d" % [checks, failures, setup_failures])
	quit(2 if setup_failures > 0 else (1 if failures > 0 else 0))
