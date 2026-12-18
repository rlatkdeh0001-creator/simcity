extends "res://tests/test_f3_response.gd"
const Waste=preload("res://core/waste.gd")

func _initialize():run.call_deferred()

func run():
	export_town()
	for asset in ["waste-recycling-center","waste-incinerator"]:limits(asset)
	worker()
	legacy()
	geometry()
	print("F4_LEDGER checks=",checks," failures=",failures)
	quit(int(failures>0))

func export_town():
	var c=City.new(160,100,791)
	c.evaluate_milestones(100000);c.funds=2000000
	check(c.add_road(PackedVector2Array([Vector2(0,50.5),Vector2(150,50.5)])).ok,"edge link")
	for x in [32,37,42]:check(c.add_building(x,47).ok,"home")
	c.enable_taxation()
	var e=c.service_events
	var w:Dictionary=e.state.waste
	Waste.produce(c,w,7200)
	var before:int=c.funds
	e.advance(c,10)
	check(w.jobs.size()==2 and w.expense==0 and c.funds==before,"citywide two edge trucks, no advance charge")
	for i in 100:
		e.advance(c,2)
		if w.expense==30:break
	check(w.expense==30 and c.funds==before-30 and w.jobs.is_empty(),"three complete exports charged once")
	var r:Dictionary=c.public_facilities.place("waste-recycling-center",Vector2(76,45),0,true)
	if not check(r.ok,"recycling plant"):return
	before=c.funds
	Waste.produce(c,w,3600)
	e.advance(c,10)
	check(w.jobs.size()==3 and w.jobs.values().all(func(j):return j.lot_id==r.record.id),"new trips originate at local recycler")
	for i in 80:
		e.advance(c,2)
		if w.jobs.is_empty():break
	check(w.income>=28.5 and is_equal_approx(c.funds+w.carry-before,w.income),"fractional sales reconcile with treasury")
	var earned:float=w.income
	for i in 3600:c.advance_utilities(1)
	c.clock.game_seconds=86400;c._assess_tax_boundary()
	var status:Dictionary=c.economic_status()
	check(status.available and status.waste_expense==30 and status.recycling_income==earned,"same fiscal day: two independent budget rows")
	check(w.income==0 and w.expense==0,"settle once")
	var restored:=State.restore(Save.capture_sections(c),false)
	check(restored.ok and restored.city.economic_status()==status and restored.city.service_events.state==e.state,"settled ledger roundtrip")

func limits(asset:String):
	var c=district(asset)
	var e=c.service_events
	var w:Dictionary=e.state.waste
	for x in range(36,68,4):check(c.add_building(x,47).ok,"fleet demand")
	var id:int=c.public_facilities.lots[0].id
	var inc:bool=asset=="waste-incinerator"
	Waste.produce(c,w,7200)
	e.advance(c,10)
	check(w.jobs.size()==(8 if inc else 6),"vehicle slots "+asset)
	check(w.jobs.size()==e.state.fleet.size(),"one reservation per trip")
	var fresh=district(asset)
	w=fresh.service_events.state.waste
	Waste.facilities(fresh,w)
	var plant:Dictionary=w.plants[id]
	check(fresh.set_policy_card(0,"recycling").ok,"recycling mandate")
	Waste.produce(fresh,w,3600)
	check(is_equal_approx(w.bins[1],0.7),"policy scales production")
	Waste.process_load(fresh,w,id,20)
	if not inc:check(plant.materials==15 and w.income==45,"mandate increases output")
	Waste.process_load(fresh,w,id,500)
	check(plant.processed==(400 if inc else 250),"daily throughput cap")
	if inc:check(Waste.power(w)[id]==1500,"power cap")
	else:check(plant.materials==125 and w.income==375,"sales cap still applies with policy")
	Waste.reset_limits(w)
	check(plant.processed==0 and plant.materials==0,"reset daily quotas")
	if inc:
		check(Waste.power(w)[id]==1500,"midnight does not erase energy")
		Waste.produce(fresh,w,3600)
		check(Waste.power(w)[id]==0,"one day later output has expired")

func worker():
	var c=district("")
	Waste.produce(c,c.service_events.state.waste,7200)
	c.service_events.refresh(c)
	var r:Dictionary=c.public_facilities.place("waste-incinerator",Vector2(76,45),0,true)
	var loaded:=State.restore(Save.capture_sections(c),true)
	if not check(r.ok and loaded.ok,"boot full worker with penalty"):return
	var d=loaded.city
	d.simulation.suspend()
	check(d.service_events.markers.size()==1 and d.happiness.inspect(1).factors.garbage==-10,"restore full marker without repeated shock")
	for i in 60:
		d.simulation.resume();d.advance_society(2)
		if not d.simulation.validation_publish():break
		if d.power.plants[0].output_kw>0:break
	check(d.power.plants[0].output_kw==7.5 and d.service_events.markers.is_empty(),"real worker publishes generator and releases marker")
	var saved:=Save.capture_sections(d)
	d.simulation.shutdown()
	var again:=State.restore(saved,false)
	check(again.ok and again.city.power.plants[0].output_kw==7.5,"generation survives save")

func legacy():
	var c=district("")
	var old:=Save.capture_sections(c)
	old.model.service_events.state.erase("waste")
	var migrated:=State.restore(old,false)
	check(migrated.ok and migrated.city.service_events.state.waste==Waste.initial(),"F3 saves start with empty bins")

func geometry():
	var c=district("")
	var e=c.service_events
	var w:Dictionary=e.state.waste
	Waste.produce(c,w,7200);e.refresh(c)
	check(c._upgrade(c.buildings[0]) and c.buildings[0].size==4,"expand lot")
	check(w.bins[1]==2 and w.full.is_empty() and e.markers.is_empty(),"expansion keeps volume but raises limit")
	Waste.produce(c,w,7200);e.refresh(c)
	var r:Dictionary=c.public_facilities.place("waste-incinerator",Vector2(76,45),0,true)
	for i in 50:
		e.advance(c,2)
		if not w.full.has(1):break
	if not check(r.ok and w.jobs.size()==1 and w.bins[1]==0,"collect from expanded lot"):return
	check(c.public_facilities.remove(r.record.id),"remove depot via direct facility API")
	check(w.bins[1]==8 and w.full.has(1) and w.jobs.is_empty() and w.plants.is_empty(),"restore undelivered load on removal")
	check(c.demolish("building",1).ok and w.bins.is_empty() and e.markers.is_empty(),"demolished address removed from ledger")
