extends "res://tests/test_f3_response.gd"
const Waste=preload("res://core/waste.gd")

func _initialize():
	run.call_deferred()

func run():
	var a=district("")
	var b=district("")
	for c in [a,b]:
		var e=c.service_events
		var before:Dictionary=c.happiness.inspect(1)
		Waste.produce(c,e.state.waste,7200.0)
		e.refresh(c)
		var full:Dictionary=c.happiness.inspect(1)
		check(full.factors.get("garbage")==-10 and is_equal_approx(full.actual,before.actual-10),"full bin applies immediate local penalty")
		e.advance(c,10)
		check(e.state.fleet.is_empty() and e.state.waste.bins[1]==2,"no boundary route: no teleport")
		var r:Dictionary=c.public_facilities.place("waste-incinerator",Vector2(76,45),0,true)
		if not check(r.ok,"place incinerator"):continue
		e.advance(c,10)
		if not check(e.state.fleet.size()==1,"dispatch starts"):continue
		var id:int=e.state.fleet.keys()[0]
		check(e.state.fleet[id].kind=="waste" and not e.state.fleet[id].returning and e.state.waste.full.has(1),"dispatch is not pickup")
		for i in 60:
			e.advance(c,2)
			if not e.state.waste.full.has(1):break
		check(e.state.waste.bins[1]==0 and not e.state.waste.full.has(1) and e.markers.is_empty(),"pickup empties only on arrival")
		check(c.happiness.inspect(1).factors.garbage==0 and c.happiness.inspect(1).actual==before.actual,"recovery at pickup, not on return")
		check(e.state.waste.plants[r.record.id].processed==0 and e.state.waste.jobs.get(id,{}).get("load")==2.0,"cargo not yet processed")
		var s:=Save.capture_sections(c)
		var bad:=s.duplicate(true)
		bad.model.service_events.state.waste.bins[1]=-1.0
		check(not State.restore(bad,false).ok,"reject negative waste")
		bad=s.duplicate(true)
		bad.model.service_events.state.waste.bins[1]=10000.0
		check(not State.restore(bad,false).ok,"reject bin beyond lot capacity")
		bad=s.duplicate(true)
		bad.model.service_events.state.waste.plants[r.record.id].asset="waste-recycling-center"
		check(not State.restore(bad,false).ok,"reject relabeled depot")
		bad=s.duplicate(true)
		bad.model.service_events.state.waste.jobs[id].load=INF
		check(not State.restore(bad,false).ok,"reject infinite cargo")
		bad=s.duplicate(true)
		bad.model.service_events.state.waste.jobs.erase(id)
		check(not State.restore(bad,false).ok,"reject truck without job")
		var path:="user://f4-%d.sav"%OS.get_process_id()
		if not check(Save.save(c,path).ok,"save returning truck"):continue
		var restored:=Save.load_game(path,false)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if not check(restored.ok,"read returning truck"):continue
		var d=restored.city
		check(d.service_events.state==e.state,"cargo, bin and route preserved")
		for i in 60:
			e.advance(c,2);d.service_events.advance(d,2)
			if e.state.fleet.is_empty():break
		check(e.state.fleet.is_empty() and e.state.waste.plants[r.record.id].processed==2.0,"return burns only delivered cargo")
		check(d.service_events.state==e.state and d.funds==c.funds and d.power.plants==c.power.plants,"identical continuation")
		check(Waste.power(e.state.waste).get(r.record.id)==7.5,"two units supply proportional power")
	check(a.service_events.state==b.service_events.state and a.service_events.rng.state==b.service_events.rng.state,"same seed replays same jobs")
	print("F4_COLLECTION checks=",checks," failures=",failures)
	quit(int(failures>0))
