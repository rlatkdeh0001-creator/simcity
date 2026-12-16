extends SceneTree
const City=preload("res://core/city_model.gd")
const Save=preload("res://core/save_game.gd")
const State=preload("res://core/save_state.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
	return ok

func _initialize():
	var city=City.new(100,100,251)
	city.evaluate_milestones(2500)
	check(city.set_policy_card(0,"patrol").ok and is_equal_approx(city.policy_modifiers().get("crime",1),0.7),"patrol reduces crime")
	check(city.set_policy_card(0,"health").ok and is_equal_approx(city.policy_modifiers().get("illness",1),0.75),"health reduces illness")
	check(city.get("service_events")!=null,"city owns service events")
	_damage()
	_fire()
	_police()
	_worker()
	_seeded()
	print("F3_EVENTS checks=",checks," failures=",failures)
	quit(int(failures>0))

func town():
	var c=City.new(100,100,251)
	c.population.configure_labor_policy({"enabled":false})
	c.buildings.assign([{"id":1,"zone":"residential","size":2,"level":1,"x":10,"y":10},{"id":2,"zone":"commercial","size":2,"level":1,"x":12,"y":10}])
	c.next_id=3
	for b in c.buildings:
		b.has_power=true;b.has_water=true
	c.population.import_fixture_state({"people":[{"id":1,"household_id":1,"education":0,"age_years":25.0,"origin":"fixture","workplace_id":2,"job_stage":0}],"households":[{"id":1,"home_id":1}],"next_person":2,"next_household":2})
	c.population.enable_geometry_transport(c.buildings);c.population.sync(c.buildings)
	c.enable_taxation()
	for i in 3:c.advance_happiness(48)
	return c

func _seeded():
	# Select natural rolls below the unprotected minimum, without changing runtime probabilities.
	var seeds:Dictionary={}
	var probe:=RandomNumberGenerator.new()
	for s in 500000:
		probe.seed=s
		var a:=probe.randf();var b:=probe.randf();var crime:=probe.randf();var illness:=probe.randf()
		if a<0.00003:seeds.fire=s
		if a>0.001 and b>0.001:
			if crime<0.00006:seeds.crime=s
			if crime>0.001 and illness<0.00002:seeds.illness=s
		if seeds.size()==3:break
	if not check(seeds.size()==3,"found nontrivial ignition, crime and patient seeds"):return
	for kind in seeds:
		var a=town();var b=town()
		for city in [a,b]:
			city.service_events.rng.seed=seeds[kind]
			for i in 30:city.advance_society(2)
		check(a.service_events.markers.any(func(m):return m.kind==kind),"live natural roll: "+kind)
		check(a.service_events.state==b.service_events.state and a.service_events.notices==b.service_events.notices and a.service_events.rng.state==b.service_events.rng.state,"independent same-seed runs: "+kind)

func _damage():
	var c=town()
	var baseline:float=c.population.core.GetBusinessTaxBasis(2)
	var before:float=c.happiness.inspect(1).actual
	check(baseline>0 and before>0,"fixture is employed, taxed and supplied")
	var e=c.service_events
	if not check(e.has_method("report"),"service incidents affect real scores and ledger"):return
	e.report(c,"crime",2)
	check(c.population.core.GetBusinessTaxBasis(2)<baseline,"crime lowers store basis")
	var clean=town()
	var damaged:Dictionary=c.population.core.AssessTaxesManaged(1)
	var normal:Dictionary=clean.population.core.AssessTaxesManaged(1)
	check(damaged.zones.commercial.collected<normal.zones.commercial.collected and damaged.zones.residential==normal.zones.residential,"crime lowers only commercial taxes")
	check(c.happiness.inspect(2).actual<clean.happiness.inspect(2).actual,"crime hurts building happiness")
	e.report(c,"corpse",1,11)
	check(c.happiness.inspect(1).actual<=maxf(0,before-30),"corpse awaiting cremation causes a major loss")
	var sections:=Save.capture_sections(c)
	var restored:=State.restore(sections,false)
	if check(restored.ok,"save ongoing damage"):
		check(restored.city.service_events.markers==e.markers and restored.city.service_events.notices.is_empty(),"restore icons but no replay")
		check(restored.city.happiness.inspect(1)==c.happiness.inspect(1),"no double loss at boot")
		check(restored.city.population.core.GetBusinessTaxBasis(2)==c.population.core.GetBusinessTaxBasis(2),"restore reduced sales")

func _fire():
	var c=town()
	var e=c.service_events
	if not check(e.has_method("advance"),"incident time advances with society"):return
	var b:Dictionary=c.buildings[0]
	check(c.add_road(PackedVector2Array([Vector2(2,13.5),Vector2(90,13.5)])).ok and c.placement_error(10,10,2,1)=="","legal replacement frontage")
	b.level=3;c.population.record_building(b)
	var id:int=e.report(c,"fire",1)
	check(e.report(c,"fire",1)==id and e.markers.size()==1,"one fire per building")
	check(e.fire_chance(b,0)>e.fire_chance(b,10),"coverage reduces ignition")
	for s in 100:
		e.rng.seed=s
		if e.rng.randf()<0.5:
			e.rng.seed=s;break
	for i in 20:c.advance_society(2)
	check(e.markers.any(func(row):return row.kind=="fire" and row.building_id==2),"uncovered fire spreads to neighbor")
	var saved:=Save.capture_sections(c)
	var loaded:=State.restore(saved,false)
	if not check(loaded.ok,"load mid-fire"):return
	for i in 40:
		c.advance_society(2);loaded.city.advance_society(2)
	check(c.find_building(1).is_empty() and e.notices.any(func(n):return n.kind=="burnout"),"automatic burnout at deadline")
	check(e.state==loaded.city.service_events.state and e.rng.state==loaded.city.service_events.rng.state,"continued fire and RNG match")
	for i in 15:c.advance_society(2)
	check(c.buildings.any(func(row):return row.x==10 and row.y==10 and row.id!=1 and row.level==1 and row.zone=="residential"),"level-one replacement at same address")
	var bad:=saved.duplicate(true)
	bad.model.service_events.state.active[id].kind="bogus"
	check(not State.restore(bad,false).ok,"reject malformed incident")

func _police():
	var c=town()
	var e=c.service_events
	if not check(e.has_method("arrest"),"arrest outcome uses prison capacity"):return
	var risk:float=e.crime_chance(c,1,50,0,false)
	e.arrest(c,1)
	check(e.state.sentences.is_empty() and e.crime_chance(c,1,50,0,false)>risk,"no prison: warning raises personal risk")
	c.public_facilities.lots.append({"id":3,"public_asset_id":"prison-8x8","capacity":{"inmates":1}})
	e.arrest(c,1)
	check(e.state.sentences.size()==1 and e.crime_chance(c,1,50,0,false)==0,"incarceration stops repeat crime")
	e.arrest(c,2)
	check(e.state.warnings.has(2) and e.state.sentences.size()==1,"full prison releases next offender")
	c.evaluate_milestones(2500)
	c.set_policy_card(0,"patrol")
	check(is_equal_approx(e.crime_chance(c,3,50,0,false),0.7*risk),"patrol changes actual risk")
	var illness:float=e.illness_chance(c,25,0,0)
	c.set_policy_card(0,"health")
	check(is_equal_approx(e.illness_chance(c,25,0,0),0.75*illness),"health changes actual risk")

func _zoned():
	var city=City.new(60,60,42)
	city.add_road(PackedVector2Array([Vector2(10,30),Vector2(42,30)]))
	var frame:Dictionary=city.zoning_grid.frames.values()[0]
	var shape:PackedVector2Array=city.Parcels.polygon(frame,0,0,4)
	city.paint_zones(shape,"residential")
	city.advance_society(2)
	if not check(city.buildings.size()==1 and city.buildings[0].size==4,"real zoned large lot"):return
	var b:Dictionary=city.buildings[0]
	var event:int=city.service_events.report(city,"fire",b.id)
	city.service_events.state.active[event].age=118.0
	city.enable_simulation_worker();city.simulation.suspend()
	for tick in 16:
		city.simulation.resume();city.advance_society(2)
		if not check(city.simulation.validation_publish(),"worker cleanup tick"):break
		if tick in [0,14]:check(city.buildings.is_empty(),"zoned parcel remains clear through cleanup")
		if tick==0:
			var saved:=Save.capture_sections(city)
			city.simulation.shutdown()
			var restored:=State.restore(saved,true)
			if not check(restored.ok,"restore pending rebuild"):return
			city=restored.city
	check(city.buildings.size()==1 and city.buildings[0].level==1 and city.buildings[0].id!=b.id and city.footprint(city.buildings[0])==shape,"same real footprint, automatic replacement after cleanup")
	city.simulation.shutdown()

func _fresh():
	var city=City.new(60,60,42)
	city.add_road(PackedVector2Array([Vector2(2,13.5),Vector2(50,13.5)]))
	var result:Dictionary=city.add_building(10,10)
	if not check(result.ok,"new frontage before first score"):return
	city.service_events.state.elapsed=58.0
	city.enable_simulation_worker();city.simulation.suspend()
	city.simulation.resume();city.advance_society(2)
	check(city.simulation.validation_publish() and city.service_events.state.elapsed==0,"first event roll on a cold worker")
	city.simulation.shutdown()

func _reserved():
	var city=City.new(60,60,42)
	city.population_enabled=false
	city.add_road(PackedVector2Array([Vector2(10,30),Vector2(42,30)]))
	var frame:Dictionary=city.zoning_grid.frames.values()[0]
	city.paint_zones(city.Parcels.polygon(frame,0,0,4),"residential")
	city.advance_development(2)
	if not check(city.buildings.size()==1,"zoning without demand throttling"):return
	var queue:Array=city.service_events.state.rebuild
	city.service_events.Fire.burn(city,queue,city.buildings[0])
	city.paint_zones(city.Parcels.polygon(frame,4,0,4),"residential")
	for i in 3:city.advance_development(2)
	check(city.buildings.size()==1 and city.footprint(city.buildings[0])==city.Parcels.polygon(frame,4,0,4),"cleanup holds only the burned site, not adjacent growth")

func _worker():
	_fresh()
	_reserved()
	_zoned()
	var c=town()
	var e=c.service_events
	e.report(c,"fire",1)
	c.enable_simulation_worker();c.simulation.worker.Suspend()
	c.simulation.resume();c.advance_society(2)
	check(c.simulation.validation_publish(),"accepted worker event step")
	check(c.service_events.state.active[1].age==2 and c.service_events.markers.size()==1,"worker publishes fire")
	var sections:=Save.capture_sections(c)
	c.simulation.shutdown()
	var loaded:=State.restore(sections,true)
	if check(loaded.ok,"reboot worker with ongoing fire"):
		var d=loaded.city
		d.simulation.resume();d.advance_society(2)
		check(d.simulation.validation_publish() and d.service_events.state.active[1].age==4 and d.service_events.notices.is_empty(),"continues exactly once after boot")
		d.simulation.shutdown()
