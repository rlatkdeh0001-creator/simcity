extends SceneTree
## A private adapter may compact supplies only if it agrees with a full pack
## at each publication, including edits that did not advance game time.
const Model = preload("res://core/city_model.gd")
const Adapter = preload("res://core/city_simulation_worker.gd")
var checks := 0
var errors := 0
func check(ok: bool, what: String):
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL supply epoch ", what)

func _initialize(): exercise.call_deferred()

func pair(snapshot: Dictionary) -> Array:
	var fast = Adapter.new()
	fast.use_owned_geometry()
	var both := [fast, Adapter.new()]
	for worker in both:
		assert(worker.boot(snapshot.duplicate(true)).ok)
	return both

func daily_case(c, id: int, update: Dictionary, supplied: Dictionary, black: Dictionary):
	var start := 86400.0 - 96.0
	var prior: Dictionary = c.happiness.core.ExportCityCheckpoint()
	c.advance_happiness(start - prior.elapsed)
	c.clock.game_seconds = start
	var workers := pair(Adapter.capture(c))
	var fast = workers[0]
	var full = workers[1]
	var series := [{"supplies":black},{"supplies":supplied,"financing_flush":true},
		{"building_ops":[{"kind":"update","id":id,"record":update}],"supplies":supplied},{}]
	for i in series.size():
		var delta: Dictionary = series[i].duplicate(true)
		delta.merge({"base_tick":i,"base_revision":i,"revision":i+1})
		var seconds := 0.0 if delta.has("financing_flush") else 2.0
		var a: Dictionary = fast.run_step(delta.duplicate(true),seconds,i+1)
		var o: Dictionary = full.run_step(delta.duplicate(true),seconds,i+1)
		assert(a.ok and o.ok)
		check(a.building_upserts == o.building_upserts and a.building_removals == o.building_removals,"daily edits %d"%i)
		check(fast.export_validation() == full.export_validation(),"daily checkpoint %d"%i)
		var row: Dictionary = a.happiness_view.Inspect(id)
		check(row == o.happiness_view.Inspect(id) and a.happiness_view.Preview(id) == o.happiness_view.Preview(id),"daily publication %d"%i)
		check(not row.is_empty() and row.has("outage_since") == (i < 2),"daily service %d"%i)
		if i == 2:
			var state: Dictionary = fast.city.happiness.core.ExportCityCheckpoint()
			check(state.elapsed == 86400.0 and state.next_day == 172800.0 and fast.city.clock.day() == 1,"daily boundary")
			check(fast.city.buildings[0].level == 2 and fast.city.buildings[0].has_power,"rebuild on recovery")

func exercise():
	var c = Model.new(100,100,42)
	assert(c.add_road(PackedVector2Array([Vector2(10,40),Vector2(85,40)])).ok)
	var parcel: Dictionary = c.zoning_grid.parcels.values()[0]
	var b: Dictionary = c.add_building_at(parcel.center).building
	b.has_water = true
	b.has_power = true
	c.population.enable_geometry_transport(c.buildings)
	c.advance_society(2.0)
	var id: int = b.id
	var snapshot: Dictionary = Adapter.capture(c)
	# The imported world still has power; the model already lost it.
	snapshot.model.values.buildings[0].has_power = false
	var workers := pair(snapshot)
	var supplied := {id:{"has_power":true,"has_water":true}}
	var black := {id:{"has_power":false,"has_water":false}}
	var dry := {id:{"has_power":true,"has_water":false}}
	var update := b.duplicate(true)
	update.level = 2
	var series := [{},{},{"supplies":supplied},{"supplies":black,"financing_flush":true},{},
		{"meta":{"happiness_enabled":false},"supplies":supplied},{"supplies":dry},{"meta":{"happiness_enabled":true}},
		{"supplies":supplied,"financing_flush":true},{},
		{"meta":{"population_enabled":false},"supplies":black},{"meta":{"population_enabled":true}},
		{"building_ops":[{"kind":"update","id":id,"record":update}],"supplies":dry},{},
		{"supplies":supplied},{"building_ops":[{"kind":"remove","id":id}]},{}]
	var retained := []
	for i in series.size():
		var fast = workers[0]
		var full = workers[1]
		var delta: Dictionary = series[i].duplicate(true)
		var tick: int = fast.logical_tick
		delta.merge({"base_tick":tick,"base_revision":tick,"revision":tick+1})
		var seconds := 0.0 if delta.has("financing_flush") else 2.0
		var a: Dictionary = fast.run_step(delta.duplicate(true),seconds,tick+1)
		var o: Dictionary = full.run_step(delta.duplicate(true),seconds,tick+1)
		assert(a.ok and o.ok)
		check(a.building_upserts == o.building_upserts and a.building_removals == o.building_removals,"edits %d"%i)
		check(fast.export_validation() == full.export_validation(),"complete checkpoint %d"%i)
		var row: Dictionary = a.happiness_view.Inspect(id)
		var preview: Dictionary = a.happiness_view.Preview(id)
		check(row == o.happiness_view.Inspect(id) and preview == o.happiness_view.Preview(id),"publication %d"%i)
		retained.append([a.happiness_view,row,preview])
		if i in [0,2,3,4,7,8,9,11,12,14]:
			check(not row.is_empty() and row.has("outage_since") == (i in [0,4,7,8,11,12]),"outage at %d"%i)
		if i == 8:
			var owned: Dictionary = Adapter.capture(fast.city)
			check(not owned.happiness_vars.values.has("_worker_supplies"),"no transient supply state in save")
			check(owned == Adapter.capture(full.city),"zero-time recovery checkpoint")
			workers = pair(owned)
	for old in retained:
		check(old[0].Inspect(id) == old[1] and old[0].Preview(id) == old[2],"immutable view")
	daily_case(c, id, update, supplied, black)
	print("SUPPLY_EPOCHS checks=%d errors=%d" % [checks,errors])
	quit(int(errors>0))
