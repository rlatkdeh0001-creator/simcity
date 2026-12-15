extends SceneTree
const Model = preload("res://core/city_model.gd")
var checks := 0
var failures := 0
func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL S1 boundary: ",label)

func _between_solves(state):
	var a = Model.new(100,100,42)
	var wire := PackedVector2Array([Vector2(0,200),Vector2(200,200)])
	check(a.power.add_wire(wire).ok and a.water.geometry.add_wire(wire).ok,"external networks")
	a.advance_utilities(0.25)
	# No solver boundary has occurred since this edit. The old tariff inputs
	# still own the partial period, but graph and display data must be rebuilt.
	check(a.add_road(PackedVector2Array([Vector2(10,40),Vector2(90,40)])).ok,"meter road")
	var cell = a.zoning_grid.parcels.values()[0]
	check(a.add_building_at(cell.center).ok,"meter consumer")
	var original: Dictionary = state.capture(a,{})
	var result: Dictionary = state.restore(bytes_to_var(var_to_bytes(original)),false)
	check(result.ok,"between solves")
	if not result.ok: return
	var b = result.city
	check(state.capture(b,{}) == original,"immediate resave between solves")
	for seconds in [0.5,0.5,1.0,2.0]:
		a.advance_utilities(seconds)
		b.advance_utilities(seconds)
		check(a.water.supplied_m3==b.water.supplied_m3 and a.power.imported_kwh==b.power.imported_kwh and a.economic_ledger.days==b.economic_ledger.days,"old tariff and meter period")
	check(a.water.supplied_m3>0 and a.power.imported_kwh>0,"both meters active")
	var prior: Dictionary = a.utilities.power_snapshot
	check(prior.import_kw>0 and a.power.remove_wire(a.power.wires[0].id),"remove active feeder")
	result = state.restore(state.capture(a,{}),false)
	check(result.ok,"load disconnected feeder")
	if not result.ok: return
	var display: Dictionary = result.city.utilities.power_snapshot
	check(display.import_kw == prior.import_kw and display.export_kw == prior.export_kw,"previous bill totals")
	check(display.groups.size() == prior.groups.size(),"all metered groups")
	for i in mini(display.groups.size(),prior.groups.size()):
		for key in ["generation_kw","demand_kw","supplied_kw"]:
			check(display.groups[i].get(key) == prior.groups[i][key],"power tab " + key)

func _automatic_id(state):
	var a = Model.new(100,100,42)
	check(a.add_road(PackedVector2Array([Vector2(2,40),Vector2(90,40)]),"local",true,4).ok,"development street")
	var zone := PackedVector2Array([Vector2(5,25),Vector2(50,25),Vector2(50,55),Vector2(5,55)])
	check(a.paint_zones(zone,"residential").changed > 0,"development zoning")
	a.enable_simulation_worker()
	a.simulation.worker.Suspend()
	var curb := Vector2(70,40-a.RoadProfile.asphalt_width(a.roads[0])/2)
	var stop: Dictionary = a.public_facilities.place("bus-stop-01",curb,0,true)
	check(stop.ok and a.public_facilities.remove(stop.record.id),"cancel public lot")
	var saved: Dictionary = state.capture(a,{})
	var worker_id: int = a.simulation.worker.ExportCheckpoint().model.values.next_id
	check(worker_id < a.next_id and saved.model.next_id == a.next_id,"distinct watermarks")
	var idle: Dictionary = state.restore(bytes_to_var(var_to_bytes(saved)),false)
	check(idle.ok and state.capture(idle.city,{}) == saved,"worker watermark round trip before boot")
	if idle.ok:
		var added: Dictionary = idle.city.public_facilities.place("bus-stop-01",curb,0,true)
		check(added.ok and added.record.id == a.next_id,"unattached manual placement")
		var manual: Dictionary = state.capture(idle.city,{})
		check(state.restore(manual,false).ok,"saved after unattached manual allocation")
	var restored: Dictionary = state.restore(bytes_to_var(var_to_bytes(saved)),true)
	check(restored.ok,"automatic growth restore")
	if restored.ok:
		var b = restored.city
		check(b.next_id == a.next_id and b.simulation.worker.ExportCheckpoint().model.values.next_id == worker_id,"both watermarks restored")
		for model in [a,b]:
			model.advance_society(2.0)
			check(model.simulation.validation_publish(),"automatic growth tick")
			check(model.buildings.size()==1 and model.buildings[0].get("automatically_developed",false),"residential demand built")
		if not a.buildings.is_empty() and not b.buildings.is_empty():
			check(a.buildings[0].id == b.buildings[0].id and a.buildings[0].id == worker_id,"automatic ID after canceled stop")
		b.simulation.shutdown()
	a.simulation.shutdown()
	for bad_id in [0, saved.model.next_id+1, 1.5]:
		var invalid: Dictionary = saved.model.duplicate(true)
		invalid.worker_next_id = bad_id
		check(not state._valid_model(invalid),"invalid worker watermark")

func _initialize():
	if not ResourceLoader.exists("res://core/save_state.gd"):
		printerr("FAIL S1 boundary: missing state transport")
		quit(1)
		return
	var state = load("res://core/save_state.gd")
	_between_solves(state)
	_automatic_id(state)
	var a = Model.new(100,100,9127)
	a.enable_taxation()
	a.advance_utilities(0.0)
	a.enable_simulation_worker()
	a.simulation.worker.Suspend()
	a.advance_society(2.0)
	check(a.simulation.has_pending(),"unpublished tick")
	var edit: Dictionary = a.add_road(PackedVector2Array([Vector2(10,10),Vector2(80,80)]))
	check(edit.get("queued",false),"FIFO edit behind tick")
	var original: Dictionary = state.capture(a,{})
	check(not original.is_empty(),"drain")
	check(a.simulation.queued_edit_count()==0 and not a.simulation.has_pending(),"idle")
	check(a.clock.game_seconds==48.0 and a.roads.size()==1,"publish edit without advancing time")
	check(a.simulation._revision==a.simulation._submitted_revision,"same revision")
	# Removing a just-created record cancels its journal entry, not its ID.
	var parcel = a.zoning_grid.parcels.values()[0]
	var created: Dictionary = a.add_building_at(parcel.center)
	check(created.ok and a.demolish("building",created.building.id).ok,"create then remove before submission")
	a.advance_society(1.0)
	check(a.simulation._elapsed == 1.0,"half interval")
	original = state.capture(a,{})
	check(original.model.next_id == a.next_id and a.next_id > created.building.id,"preserve allocated ID watermark")
	var result: Dictionary = state.restore(bytes_to_var(var_to_bytes(original)),true)
	check(result.ok,"fresh worker")
	if result.ok:
		var b = result.city
		check(b.zoning_grid.parcels==a.zoning_grid.parcels and not a.zoning_grid.parcels.is_empty(),"diagonal parcels")
		check(b.utilities.power_dirty and b.utilities.water_dirty and b.utilities.export_price_dirty,"dirty after load")
		var copy: Dictionary = state.capture(b,{})
		for key in original:
			check(var_to_bytes(copy[key])==var_to_bytes(original[key]),"stable "+key)
		for model in [a,b]:
			var placed: Dictionary = model.add_building_at(parcel.center)
			check(placed.ok and placed.building.id == original.model.next_id,"same next building ID")
			model.advance_society(1.0)
			check(model.simulation.has_pending() and model.simulation.validation_publish(),"next half interval publishes")
		check(a.clock.game_seconds == b.clock.game_seconds,"same tick after restore")
		b.simulation.shutdown()
	a.simulation.shutdown()
	original.model.erase("loans")
	original.model.erase("_treasury_recovered")
	var older: Dictionary = state.restore(original,false)
	check(older.ok and older.city.loans.principal==0 and older.city.loans.last_day==older.city.clock.day(),"default omitted fields")
	# Even records with valid section hashes can have unusable nested values.
	for key in ["parcel_block_length","development_interval_seconds"]:
		var bad: Dictionary = original.model.duplicate(true)
		bad.config[key] = 0.0
		check(not state._valid_model(bad),"invalid interval "+key)
	var malformed: Dictionary = original.model.duplicate(true)
	malformed.roads[0].zoning_source_points = PackedVector2Array([Vector2.ZERO,Vector2(INF,1)])
	check(not state._valid_model(malformed),"nonfinite frontage")
	malformed = original.model.duplicate(true)
	malformed.transit_state.trains = 42
	check(not state._valid_model(malformed),"invalid train table")
	for value in [INF,NAN,-1.0,1.0]:
		for bus in [false,true]:
			malformed = original.model.duplicate(true)
			var service: Dictionary = malformed.transit_state.bus if bus else malformed.transit_state
			service.accumulator = value
			check(not state._valid_model(malformed),"transit residual %s %s" % [bus,value])
		malformed = original.model.duplicate(true)
		malformed.coordinator_elapsed = value * 3.0
		check(not state._valid_model(malformed),"coordinator residual %s" % value)
	original.model.roads[0].points = PackedVector2Array()
	check(not state.restore(original,false).ok,"invalid road rejected before model boot")
	print("SAVE_S1_BOUNDARY checks=",checks," failures=",failures)
	quit(1 if failures else 0)
