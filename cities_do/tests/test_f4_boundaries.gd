extends "res://tests/test_f3_response.gd"
const Waste=preload("res://core/waste.gd")

func _initialize():run.call_deferred()

func run():
	for pickup_first in [true,false]:demolition(pickup_first)
	midnight()
	midnight_burn()
	print("F4_BOUNDARIES checks=",checks," failures=",failures)
	quit(int(failures>0))

func midnight_burn():
	var c=district("waste-incinerator")
	if c==null:return
	var id:int=c.public_facilities.lots[0].id
	var w:Dictionary=c.service_events.state.waste
	var step:float=c.config.development_interval_seconds
	var prior:float=c.Clock.REAL_SECONDS_PER_DAY-step
	c.clock.advance_real(prior)
	Waste.produce(c,w,prior)
	Waste.scan(c,c.service_events,prior)
	var plant:Dictionary=w.plants[id]
	# Leave a quarter unit for the on-site scan on the closing tick.
	Waste.process_load(c,w,id,399.75-plant.processed)
	c.advance_society(step)
	check(w.hour==24 and plant.burn.get(24)==0.25 and plant.processed==0,"midnight scan uses closing quota before reset")
	Waste.process_load(c,w,id,401.0)
	check(plant.processed==400 and plant.burn.get(24)==400.25 and Waste.power(w)[id]==1500,"shared hour respects new quota and power cap")
	var saved:=Save.capture_sections(c)
	var restored:=State.restore(saved,false)
	check(restored.ok and restored.city.service_events.state.waste==w and restored.city.power.plants[0].output_kw==1500,"restore shared midnight burn at capped power")
	var bad:=saved.duplicate(true)
	bad.model.service_events.state.waste.plants[id].burn={22:0.01,23:400.0,24:400.0}
	check(not State.restore(bad,false).ok,"reject rolling burn above two quotas across valid buckets")
	for amount in [-0.01,INF,NAN]:
		bad.model.service_events.state.waste.plants[id].burn={24:amount}
		check(not State.restore(bad,false).ok,"reject invalid burn "+str(amount))
	if not restored.ok:return
	var loaded:Dictionary=restored.city.service_events.state.waste
	var hour:float=c.Clock.REAL_SECONDS_PER_DAY/24
	Waste.produce(restored.city,loaded,23*hour)
	check(loaded.plants[id].burn=={24:400.25} and Waste.power(loaded)[id]==1500,"only midnight burn remains after 23 hours")
	Waste.produce(restored.city,loaded,hour)
	check(loaded.plants[id].burn.is_empty() and Waste.power(loaded)[id]==0,"shared burn expires at 24 hours")

func midnight():
	var c=district("waste-recycling-center")
	if c==null:return
	c.enable_taxation()
	var lot:Dictionary=c.public_facilities.lots[0]
	var w:Dictionary=c.service_events.state.waste
	Waste.facilities(c,w)
	var plant:Dictionary=w.plants[lot.id]
	var step:float=c.config.development_interval_seconds
	var prior:float=c.Clock.REAL_SECONDS_PER_DAY-step
	for day in [1,2]:
		var label:="day %d: "%day
		Waste.process_load(c,w,lot.id,250)
		check(plant.materials==125 and w.income==375,label+"full sales quota available")
		# Leave the last production hour and scan to the actual fiscal closing tick.
		c.clock.advance_real(prior)
		Waste.produce(c,w,prior)
		Waste.scan(c,c.service_events,prior)
		c.advance_society(step)
		c.advance_utilities(c.Clock.REAL_SECONDS_PER_DAY)
		var status:Dictionary=c.economic_status()
		check(status.available and status.day==day and status.recycling_income==375,label+"closed recycling income = "+str(status.get("recycling_income")))
		check(w.hour==24*day and is_equal_approx(w.bins[lot.id],Waste.daily(lot)*day),label+"midnight waste stays on site")
		check(plant.processed==0 and plant.materials==0 and w.income==0,label+"new period starts clean")

func demolition(pickup_first:bool):
	var c=City.new(160,100,791)
	c.evaluate_milestones(100000);c.funds=2000000
	check(c.add_road(PackedVector2Array([Vector2(5,50.5),Vector2(150,50.5)])).ok,"street")
	var order:=["park-plaza-4x4","waste-recycling-center"]
	if not pickup_first:order.reverse()
	var label:String=order[0]+" first: "
	for asset:String in order:
		var x:=40 if asset=="park-plaza-4x4" else 76
		var y:=49.0-float(c.public_facilities.entries[asset].depth)/2
		if not check(c.public_facilities.place(asset,Vector2(x,y),0,true).ok,label+"place "+asset):return
	Waste.produce(c,c.service_events.state.waste,7200)
	c.service_events.refresh(c)
	c.enable_simulation_worker()
	c.simulation.suspend()
	var loaded:=false
	for i in 60:
		c.simulation.resume();c.advance_society(2)
		if not c.simulation.validation_publish():break
		var s:Dictionary=c.service_events.state
		if s.waste.jobs.size()!=1:continue
		var trip:int=s.waste.jobs.keys()[0]
		if s.waste.jobs[trip].load>0 and s.fleet[trip].returning:
			loaded=true
			break
	if not check(loaded,label+"loaded truck returning"):
		c.simulation.shutdown()
		return
	# Flush both removals in a single save submission, before production can prune stale bins.
	c.simulation.resume()
	for lot:Dictionary in c.public_facilities.lots.duplicate():
		check(c.demolish("public_facility",lot.id).ok,label+"demolish "+lot.public_asset_id)
	var saved:=Save.capture_sections(c)
	c.simulation.shutdown()
	var w:Dictionary=c.service_events.state.waste
	check(w.jobs.is_empty() and w.plants.is_empty() and c.service_events.state.fleet.is_empty(),label+"cancel delivery")
	check(w.bins.is_empty() and w.full.is_empty(),label+"no orphan bin")
	var restored:=State.restore(saved,false)
	check(restored.ok and restored.city.public_facilities.lots.is_empty() and restored.city.service_events.state.waste==w,label+"immediate save restores")
