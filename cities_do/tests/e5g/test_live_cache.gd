extends SceneTree
## Exercise the same live publication path as main, not a standalone solver shortcut.
class CountedCity extends "res://core/city_model.gd":
	# Feed deterministic published credit; worker scheduling is covered separately.
	func advance_society(_seconds: float) -> void: pass
	var power_prep := 0
	var water_prep := 0
	var power_applies := 0
	var water_applies := 0
	func power_consumers() -> Array:
		power_prep += 1
		return super.power_consumers()
	func water_consumers() -> Array:
		water_prep += 1
		return super.water_consumers()
	func _apply_power_state(state: Dictionary):
		power_applies += 1
		super._apply_power_state(state)
	func _apply_water_state(state: Dictionary):
		water_applies += 1
		super._apply_water_state(state)

var checks := 0
var errors := 0
func check(ok: bool, label: String):
	checks += 1
	if not ok:
		printerr("FAIL E5G_LIVE_", label)
		errors += 1

func _initialize(): run.call_deferred()

func run():
	var c := CountedCity.new(100,100)
	c.buildings.append({"id":1,"asset_id":"","score":0.0,"x":20,"y":48,"size":2,"level":1,"zone":"residential","power_demand_kw":80.0,"water_demand_m3_day":20.0,"sewage_return_ratio":.8})
	c.next_id = 2
	var wire: Dictionary = c.power.add_wire(PackedVector2Array([c.power.ports[0].position, Vector2(96,200)]))
	var pipe: Dictionary = c.water.add_pipe(PackedVector2Array([c.water.geometry.ports[0].position, Vector2(96,200)]))
	check(wire.ok and pipe.ok, "SETUP")
	c.utilities.start()
	var b: Dictionary = c.buildings[0]
	check(b.has_power and b.has_water, "PRIMED")
	var scene = load("res://main.tscn").instantiate()
	scene.city = c
	scene.paused = true
	root.add_child(scene)
	scene.set_process(false)
	while not c.simulation.is_ready() and c.simulation.get_fault().is_empty(): await process_frame
	check(c.simulation.is_ready(), "BOOT")
	scene.paused = false
	var first: Dictionary = c.utilities.power_snapshot
	var initial_water: Dictionary = c.utilities.water_snapshot
	var initial_p: Dictionary = first.consumers[b.id]
	var initial_w: Dictionary = initial_water.consumers[b.id]
	var original_water_display: Dictionary = initial_water.display.duplicate(true)
	var prior: float = c.power.imported_kwh
	c.clock.game_seconds = 96.0
	for i in 4: scene._process(1.0)
	check(c.utilities.elapsed == 96.0 and c.utilities.power_generation==3 and c.utilities.water_generation==3, "CLOCK")
	check(c.power.imported_kwh > prior and first.display.imported_kwh == prior and c.utilities.power_snapshot.display.imported_kwh == c.power.imported_kwh, "LATCH")
	check(is_same(c.power.last_state, c.utilities.power_snapshot), "ALIAS")
	check([c.power_prep,c.water_prep,c.power_applies,c.water_applies] == [1,1,1,1], "STEADY_REBUILT")
	check(not is_same(first, c.utilities.power_snapshot) and not is_same(initial_water, c.utilities.water_snapshot), "DISTINCT_ROOTS")
	check(not is_same(initial_water.display, c.utilities.water_snapshot.display) and initial_water.display == original_water_display, "DISTINCT_DISPLAY")
	check(is_same(initial_p, c.utilities.power_snapshot.consumers[b.id]) and is_same(initial_w, c.utilities.water_snapshot.consumers[b.id]), "NESTED_HIT")
	c.funds = 0
	c.power.pending_doth = 0.0
	c.water.pending_doth = 0.0
	c.clock.game_seconds = 144.0
	scene._process(1.0)
	check(not b.has_water and b.has_power, "FUNDS_WATER")
	scene._process(1.0)
	check(initial_p.powered and initial_w.has_water and not c.utilities.power_snapshot.consumers[b.id].powered and not c.utilities.water_snapshot.consumers[b.id].has_water, "OLD_ROWS_DETACHED_ON_SOLVE")
	check(not b.has_power and not b.has_water, "FUNDS_POWER")
	check(c.power_prep == 1 and c.water_prep == 1, "BUDGET_REBUILT_LOADS")
	c.funds = 10000
	c.clock.game_seconds = 192.0
	scene._process(1.0); scene._process(1.0)
	check(b.has_power and b.has_water, "RECONNECT")
	c.power.remove_wire(wire.wire.id)
	c.clock.game_seconds = 240.0
	scene._process(1.0)
	check(b.has_power, "NO_EARLY_CUT")
	scene._process(1.0)
	check(not b.has_power and b.has_water, "CUT")
	var held_water: Dictionary = c.utilities.water_snapshot.consumers[b.id]
	b.water_demand_m3_day = 13.75
	c.utilities.mark_dirty()
	c.clock.game_seconds = 264.0
	scene._process(1.0)
	check(c.utilities.water_snapshot.demand_m3_day == 13.75, "CHANGED_LOAD")
	check(held_water.demand_m3_day == 20.0 and c.utilities.water_snapshot.consumers[b.id].demand_m3_day == 13.75 and not is_same(held_water, c.utilities.water_snapshot.consumers[b.id]), "LOAD_NOTIFICATION")
	var previous: Dictionary = c.utilities.water_snapshot
	b.water_demand_m3_day = 20.0
	c.clock.game_seconds = 312.0
	var raw: Dictionary = c.advance_utilities(2.0)
	check(raw.water.demand_m3_day == 20.0 and previous.demand_m3_day == 13.75, "PUBLIC_RAW_MUTATION")
	# No signalled change: public access already invalidated retained inputs.
	b.water_demand_m3_day = 17.5
	c.clock.game_seconds = 360.0
	scene._process(1.0); scene._process(1.0)
	check(raw.water.consumers[b.id].demand_m3_day == 20.0 and c.utilities.water_snapshot.consumers[b.id].demand_m3_day == 17.5, "PUBLIC_TO_LIVE")
	scene.queue_free(); await process_frame; await process_frame
	print("E5G_LIVE_CACHE checks=",checks," errors=",errors)
	quit(1 if errors else 0)
