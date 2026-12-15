extends SceneTree
const Model = preload("res://core/city_model.gd")
const State = preload("res://core/save_state.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL S1 meter: ",label)
	return ok

func _initialize():
	_disconnect()
	print("SAVE_S1_METER checks=",checks," failures=",failures)
	quit(1 if failures else 0)

func _disconnect():
	var a = Model.new(100,100,42)
	var wire := PackedVector2Array([Vector2(0,200),Vector2(200,200)])
	if not check(a.power.add_wire(wire).ok and a.water.add_pipe(wire).ok,"two feeders"): return
	if not check(a.add_road(PackedVector2Array([Vector2(10,40),Vector2(90,40)])).ok,"road"): return
	var parcels: Array = a.zoning_grid.parcels.values()
	if not check(a.add_building_at(parcels.front().center).ok,"consumer"): return
	for cell in parcels:
		if cell.center.x > 75 and a.add_building_at(cell.center).ok: break
	if not check(a.buildings.size() == 2,"out-of-range consumer"): return
	a.advance_utilities(0.25)
	var power: Dictionary = a.utilities.power_snapshot
	var water: Dictionary = a.utilities.water_snapshot
	var id: int = a.buildings[0].id
	var other: int = a.buildings[1].id
	if not check(power.consumers[id].powered and water.consumers[id].has_water and water.consumers[id].has_sewage,"served before cut"): return
	if not check(not power.consumers[other].powered and not water.consumers[other].has_water,"second building outside coverage"): return
	if not check(a.power.remove_wire(a.power.wires[0].id) and a.water.remove_pipe(a.water.geometry.wires[0].id),"remove both feeders before publication"): return
	var saved := State.capture(a,{})
	var result := State.restore(bytes_to_var(var_to_bytes(saved)),false)
	if not check(result.ok,"load disconnected city"): return
	var b = result.city
	var p: Dictionary = b.utilities.power_snapshot
	var w: Dictionary = b.utilities.water_snapshot
	for key in ["powered","ratio","supplied_kw"]:
		check(p.consumers[id][key] == power.consumers[id][key],"paused power " + key)
	for key in ["has_water","has_sewage","water_ratio","sewage_ratio","water_supplied_m3_day","sewage_handled_m3_day"]:
		check(w.consumers[id][key] == water.consumers[id][key],"paused water " + key)
	check(not p.consumers[other].powered and not w.consumers[other].has_water and not w.consumers[other].has_sewage,"no blanket service")
	for key in ["import_kw","export_kw","display"]:
		check(p[key] == power[key],"power totals " + key)
	for key in ["demand_m3_day","water_supplied_m3_day","water_import_m3_day","water_export_m3_day","sewage_generated_m3_day","sewage_treated_m3_day","sewage_export_m3_day","unhandled_sewage_m3_day","expense_doth_day","revenue_doth_day","display"]:
		check(w[key] == water[key],"water totals " + key)
	check(not b.power.last_state.consumers[id].powered and p.routes.is_empty() and w.water_routes.is_empty(),"rebuilt network stays disconnected")
	check(var_to_bytes(State.capture(b,{}).model) == var_to_bytes(saved.model),"stable paused resave")
	var kwh: float = a.power.imported_kwh
	var volume: float = a.water.supplied_m3
	for step in [0.75,1.0,0.5]:
		a.advance_utilities(step)
		b.advance_utilities(step)
		check(a.power.imported_kwh == b.power.imported_kwh and a.water.supplied_m3 == b.water.supplied_m3 and a.water.exported_sewage_m3 == b.water.exported_sewage_m3,"metered volumes")
		check(a.funds == b.funds and a.power.pending_doth == b.power.pending_doth and a.water.pending_doth == b.water.pending_doth and a.economic_ledger.days == b.economic_ledger.days,"unchanged bill")
		check(b.utilities.power_snapshot.consumers[id].powered == (step == 0.75) and not b.utilities.water_snapshot.consumers[id].has_water and not b.utilities.water_snapshot.consumers[id].has_sewage,"outages at staggered deadlines")
	check(b.power.imported_kwh > kwh and b.water.supplied_m3 > volume,"old period charged")
	check(b.utilities.power_snapshot.import_kw == 0 and b.utilities.water_snapshot.water_import_m3_day == 0,"disconnected rates replace old period")
