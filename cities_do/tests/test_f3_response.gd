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

func district(asset:String):
	var c=City.new(160,100,791)
	c.evaluate_milestones(100000);c.funds=2000000
	check(c.add_road(PackedVector2Array([Vector2(5,50.5),Vector2(150,50.5)])).ok,"street")
	var home:Dictionary=c.add_building(32,47)
	if not check(home.ok,"street home "+str(home.get("reason"))):return null
	home.building.has_power=true;home.building.has_water=true
	if asset!="":
		var y:float=49.0-float(c.public_facilities.entries[asset].depth)/2
		var site:Dictionary=c.public_facilities.place(asset,Vector2(76,y),0,true)
		if not check(site.ok,"real facility "+asset+" "+str(site.get("reason"))):return null
	c.population.import_fixture_state({"people":[{"id":1,"household_id":1,"age_years":32.0,"education":1,"origin":"resident","workplace_id":-1,"job_stage":-1}],"households":[{"id":1,"home_id":1}],"next_person":2,"next_household":2})
	c.population.enable_geometry_transport(c.buildings);c.population.sync(c.buildings)
	for i in 2:c.advance_happiness(48)
	return c

func response(kind:String,asset:String):
	var c=district(asset)
	if c==null:return
	var e=c.service_events
	if kind=="fire":check(e.factors(c,c.buildings[0]).fire>0,"actual fire service coverage")
	var id:int=e.report(c,kind,1,1 if kind in ["crime","illness"] else -1)
	c.advance_society(2)
	if not check(e.state.fleet.has(id),asset+" dispatch started on real street"):return
	var bad:=Save.capture_sections(c).duplicate(true)
	bad.model.service_events.state.fleet[id].building_id=500
	check(not State.restore(bad,false).ok,"reject mismatched dispatch target "+kind)
	var path:="user://test-f3-response-%s-%s.sav"%[OS.get_process_id(),kind]
	if not check(Save.save(c,path).ok,"save moving "+asset):return
	var result:=Save.load_game(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if not check(result.ok,"reload moving "+asset):return
	var other=result.city
	check(other.service_events.state.fleet==e.state.fleet,"restore pose and route "+kind)
	var picked_up:=false
	for step in 100:
		c.advance_society(2);other.advance_society(2)
		if not e.state.active.has(id):break
		if e.state.active[id].picked_up:picked_up=true
	check(e.state==other.service_events.state and e.rng.state==other.service_events.rng.state,"save continuation "+kind)
	check(not e.state.active.has(id) and e.state.fleet.is_empty(),"dispatch completes "+kind)
	match kind:
		"fire":check(not c.find_building(1).is_empty() and not e.notices.any(func(n):return n.kind=="burnout"),"fire extinguished before loss")
		"crime":check(e.state.warnings.has(1),"police arrived; no prison so warning")
		"illness":check(picked_up and e.state.treated.get(2)==1 and not e.markers.any(func(m):return m.kind=="corpse"),"ambulance picks up and delivers")
		"corpse":check(picked_up and e.state.cremations.get(2)==1,"hearse brings body to crematorium")

func no_treatment():
	var c=district("")
	if c==null:return
	var e=c.service_events
	e.report(c,"illness",1,1)
	for i in 121:c.advance_society(2)
	check(e.markers.size()==1 and e.markers[0].kind=="corpse" and e.notices.back().kind=="shortage","untreated death and no crematorium")
	check(c.happiness.inspect(1).factors.get("incident",0)<=-30,"home penalty")
	check(not c.population.core.ExportCityCheckpoint().people.any(func(p):return p.id==1),"patient removed from actual population")
	var full=district("crematorium-4x4")
	if full==null:return
	full.public_facilities.lots[0].capacity.storage=0
	full.service_events.report(full,"corpse",1,4)
	full.advance_society(2)
	check(full.service_events.state.fleet.is_empty() and full.service_events.notices.back().kind=="shortage","full crematorium leaves body at home")

func daily():
	var c=district("university")
	if c==null:return
	var fixture:Dictionary=c.population.core.ExportCityCheckpoint()
	var student:Dictionary=fixture.people[0]
	student.merge({"age_years":22.5,"origin":"local","education":2,"education_target":4,"education_days":47,"education_wait_days":0,"education_ended":false},true)
	var elderly:=student.duplicate(true)
	elderly.merge({"id":2,"age_years":60.0,"origin":"resident"},true)
	fixture.people.append(elderly);fixture.next_person=3
	c.population.import_fixture_state(fixture);c.population.sync(c.buildings)
	c.clock.game_seconds=c.Clock.GAME_SECONDS_PER_DAY-2*c.Clock.SCALE
	var saved:=Save.capture_sections(c)
	check(State.restore(saved.duplicate(true),false).ok,"allow final full day before graduation")
	for key:String in ["education_target","education_days","education_wait_days","education_ended"]:
		var partial:=saved.duplicate(true)
		partial.population.population.people[0].erase(key)
		check(not State.restore(partial,false).ok,"reject missing education field: "+key)
	for invalid:Dictionary in [{"education_target":5},{"education_days":48},{"education_wait_days":24},{"education_ended":true}]:
		var bad:=saved.duplicate(true)
		bad.population.population.people[0].merge(invalid,true)
		check(not State.restore(bad,false).ok,"reject impossible course state: "+str(invalid))
	c.advance_society(2)
	var people:Array=c.population.core.ExportCityCheckpoint().people
	check(people.any(func(p):return p.id==1 and p.education==4),"real university seat at day rollover")
	check(not people.any(func(p):return p.id==2) and c.service_events.markers.any(func(m):return m.kind=="corpse"),"natural death at daily boundary")
	check(c.service_events.state.day==1,"day consumed once")

func displaced(burn:bool):
	var c=district("")
	if c==null:return
	var next:Dictionary=c.add_building(51,47)
	if not check(next.ok,"new address available"):return
	c.population.sync(c.buildings)
	var e=c.service_events
	var patient:int=e.report(c,"illness",1,1)
	e.state.active[patient].age=234.0
	if burn:
		var fire:int=e.report(c,"fire",1)
		e.state.active[fire].age=118.0
	else:
		check(c.demolish("building",1).ok,"demolish patient home")
	c.advance_society(2)
	check(c.population.core.ServiceResidents().any(func(p):return p.person_id==1 and p.building_id==next.building.id),"resident is rehoused")
	check(e.state.active.has(patient) and e.state.active[patient].age==236.0 and e.markers.any(func(m):return m.kind=="illness" and m.building_id==next.building.id),"illness survives relocation without resetting the deadline")
	var saved:=State.restore(Save.capture_sections(c),false)
	if not check(saved.ok,"save displaced patient"):return
	for i in 2:saved.city.advance_society(2)
	check(not saved.city.population.core.ServiceResidents().any(func(p):return p.person_id==1) and saved.city.service_events.markers.any(func(m):return m.kind=="corpse" and m.building_id==next.building.id),"untreated death remains at current home after relocation")

func homeless():
	var c=district("")
	if c==null:return
	var patient:int=c.service_events.report(c,"illness",1,1)
	c.demolish("building",1)
	c.advance_society(2)
	check(c.service_events.state.active.get(patient,{}).get("building_id")==-1 and c.service_events.markers.is_empty(),"no stale icon while the patient is unhoused")
	var loaded:=State.restore(Save.capture_sections(c),false)
	if not check(loaded.ok,"unhoused illness is saved"):return
	c=loaded.city
	var result:Dictionary=c.add_building(51,47)
	if not check(result.ok,"replacement housing"):return
	c.advance_society(2)
	check(c.service_events.markers.any(func(m):return m.id==patient and m.building_id==result.building.id) and c.service_events.state.active[patient].age==4,"rehousing after save restores same case")

func en_route():
	var c=district("medical-clinic")
	if c==null:return
	var e=c.service_events
	var patient:int=e.report(c,"illness",1,1)
	for step in 60:
		c.advance_society(2)
		if e.state.active.get(patient,{}).get("picked_up",false):break
	if not check(e.state.active.get(patient,{}).get("picked_up",false),"patient on ambulance before demolition"):return
	check(c.demolish("building",1).ok,"remove home after pickup")
	for step in 60:
		c.advance_society(2)
		if not e.state.active.has(patient):break
	check(e.state.treated.get(2)==1,"removing original address does not abort hospital delivery")

func _initialize():
	displaced(false)
	displaced(true)
	homeless()
	en_route()
	daily()
	response("fire","small-fire-station")
	response("crime","small-police-station")
	response("illness","medical-clinic")
	response("corpse","crematorium-4x4")
	no_treatment()
	print("F3_RESPONSE checks=",checks," failures=",failures)
	quit(int(failures>0))
