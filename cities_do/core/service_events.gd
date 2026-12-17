extends RefCounted
## Simulation-owned state. The UI reads markers and notices, never mutates incidents.
var markers:Array=[]
var notices:Array=[]
const Waste=preload("res://core/waste.gd")
var state:Dictionary={"next_id":1,"active":{},"fleet":{},"day":0,"elapsed":0.0,"sentences":[],"warnings":{},"cremations":{},"treated":{},"damage":{},"rebuild":[],"waste":Waste.initial()}
var rng:=RandomNumberGenerator.new()
const Rules=preload("res://data/service_events.json")

func _notice(kind:String,building_id:int)->int:
	var id:int=state.next_id
	state.next_id+=1
	notices.append({"kind":kind,"building_id":building_id,"id":id})
	if notices.size()>Rules.data.notice_history:notices.pop_front()
	return id

func report(city,kind:String,building_id:int,person_id:int=-1)->int:
	if kind not in ["fire","crime","illness","corpse"] or city.find_building(building_id).is_empty():return -1
	for other:Dictionary in state.active.values():
		if other.kind==kind and other.building_id==building_id and other.person_id==person_id:return other.id
	var id:=_notice(kind,building_id)
	state.active[id]={"kind":kind,"id":id,"building_id":building_id,"person_id":person_id,"age":0.0,"picked_up":false,"shortage":false}
	if kind=="crime":state.damage[building_id]=city.clock.day()+int(Rules.data.crime.damage_days)
	refresh(city)
	return id

func refresh(city,restoring:bool=false):
	markers.clear()
	var losses:Dictionary={}
	var stores:=PackedInt64Array()
	for id:int in state.damage:
		if city.find_building(id).get("zone")=="commercial":stores.append(id)
		losses[id]=-Rules.data.crime.happiness_loss
	var seen:Dictionary={}
	for e:Dictionary in state.active.values():
		if e.picked_up or e.building_id<0:continue
		var key:=[e.building_id,e.kind]
		if seen.has(key):continue
		seen[key]=true
		markers.append({"id":e.id,"kind":e.kind,"building_id":e.building_id})
		if e.kind=="corpse":losses[e.building_id]=losses.get(e.building_id,0)-Rules.data.corpse.happiness_loss
	for id:int in state.waste.full:
		markers.append({"id":-id,"kind":"waste","building_id":id})
	city.population.core.ApplyCrimeDamage(stores,Rules.data.crime.remaining_sales)
	var affected:PackedInt64Array=city.happiness.core.ApplyIncidentLoss(losses,restoring)
	affected.append_array(city.happiness.core.ApplyGarbage(PackedInt64Array(state.waste.full.keys()),restoring))
	if not affected.is_empty():
		var changed:Array=[]
		for id in affected:
			if city.happiness.records.has(id):changed.append(city.happiness.records[id])
		city.happiness.materialize_values(changed)
		var average:Variant=city.happiness.core.CityHappiness()
		city.happiness.city_average=null if average==null else roundi(average)

const Fire=preload("res://core/service_fire.gd")
const Response=preload("res://core/service_response.gd")

func lot_expanded(city,b:Dictionary):
	if city.simulation!=null or city.happiness.background_enabled:return
	if state.waste.full.has(b.id) and state.waste.bins[b.id]<Waste.daily(b)*Waste.Rules.data.storage_days:
		state.waste.full.erase(b.id)
		refresh(city)

func lot_removed(city,id:int):
	# In live games the worker applies the journal, including zero-time save flushes.
	if city.simulation!=null or city.happiness.background_enabled:return
	var w:Dictionary=state.waste
	var changed:bool=w.full.erase(id)
	w.bins.erase(id)
	w.plants.erase(id)
	for trip:int in w.jobs.keys():
		var job:Dictionary=w.jobs[trip]
		if job.lot_id!=id and (job.building_id!=id or job.load>0):continue
		state.fleet.erase(trip)
		Waste.update(city,w,{"id":trip,"phase":"cancelled"})
		changed=true
	if changed:refresh(city)

func burning(id:int)->bool:
	for incident:Dictionary in state.active.values():
		if incident.building_id==id and incident.kind=="fire":return true
	return false

func factors(city,b:Dictionary)->Dictionary:
	if not city.happiness_enabled or not city.happiness.records.has(b.id):return {}
	return city.happiness.core.ServiceFactors(b.id)

func fire_chance(b:Dictionary,coverage:float)->float:
	var fire:Dictionary=Rules.data.fire
	return fire.per_roll[b.zone]*(1+fire.per_level*(b.level-1))*(1-fire.coverage_reduction*coverage/10.0)

func _close(id:int):
	state.active.erase(id)
	state.fleet.erase(id)

func arrest(city,person_id:int):
	var crime:Dictionary=Rules.data.crime
	for lot:Dictionary in city.public_facilities.lots:
		if lot.public_asset_id!="prison-8x8" or not lot.get("effect_enabled",true):continue
		var occupied:int=state.sentences.filter(func(row):return row.lot_id==lot.id).size()
		if occupied>=lot.capacity.get("inmates",0):continue
		state.sentences.append({"lot_id":lot.id,"person_id":person_id,"until":city.clock.day()+int(crime.sentence_days)})
		state.warnings.erase(person_id)
		return
	state.warnings[person_id]=city.clock.day()+int(crime.repeat_days)

func crime_chance(city,person_id:int,happiness:float,police:float,unemployed:bool)->float:
	for row:Dictionary in state.sentences:
		if row.person_id==person_id:return 0
	var r:Dictionary=Rules.data.crime
	var risk:float=r.per_roll*(1+r.discontent_extra*(1-happiness/100.0))
	if unemployed:risk*=1+r.unemployed_extra
	if state.warnings.has(person_id):risk*=r.repeat_multiplier
	return risk*(1-r.coverage_reduction*police/10.0)*city.policy_modifiers().get("crime",1.0)

func illness_chance(city,age:float,pollution:float,health:float)->float:
	var r:Dictionary=Rules.data.illness
	var risk:float=r.per_roll*(1+r.per_age*age+r.per_pollution_point*absf(pollution))
	return risk*(1-r.coverage_reduction*health/10.0)*city.policy_modifiers().get("illness",1.0)

const Life=preload("res://data/service_life.json")
const SCHOOLS=["elementary-school","high-school","technical-college","university"]

func _day(city):
	state.day=city.clock.day()
	state.treated.clear();state.cremations.clear()
	state.sentences=state.sentences.filter(func(row):return row.until>state.day)
	for id:int in state.warnings.keys():
		if state.warnings[id]<=state.day:state.warnings.erase(id)
	var seats:Dictionary={}
	var multiplier:float=city.policy_modifiers().get("school_capacity",1.0)
	for lot:Dictionary in city.public_facilities.lots:
		var stage:int=SCHOOLS.find(lot.public_asset_id)+1
		if stage>0 and lot.get("effect_enabled",true):
			seats[stage]=seats.get(stage,0)+floori(lot.capacity.students*multiplier)
	city.population._enter()
	var deaths:Array=city.population.core.AdvanceServiceLife(Life.data,seats)
	city.population._leave()
	for death:Dictionary in deaths:
		for e:Dictionary in state.active.values():
			if e.person_id==death.person_id and e.kind=="illness":_close(e.id)
		report(city,"corpse",death.building_id,death.person_id)

func _lost_address(city,e:Dictionary)->bool:
	# A dispatched ambulance keeps its passenger. An untreated resident keeps
	# the original illness deadline, even while waiting for a new dwelling.
	if e.kind!="illness":
		_close(e.id)
		return true
	if e.picked_up:return false
	var home:int=city.population.core.PatientHome(e.person_id)
	if home==-2:
		_close(e.id)
		return true
	if home==e.building_id:return false
	state.fleet.erase(e.id)
	e.building_id=home
	for notice:Dictionary in notices:
		if notice.id==e.id:notice.building_id=home
	return true

func advance(city,seconds:float):
	if seconds<=0:return
	var day_changed:bool=state.day<city.clock.day()
	if day_changed:_day(city)
	Fire.rebuild(city,state.rebuild,seconds)
	var changed:=Waste.produce(city,state.waste,seconds)
	if Waste.scan(city,self,seconds):changed=true
	if Response.advance(city,self,seconds):changed=true
	# Midnight production and returning trucks still post to the ending fiscal day.
	if day_changed:Waste.reset_limits(state.waste)
	if not city._detached_worker:city.public_facilities.sync_waste_power(Waste.power(state.waste))
	for e:Dictionary in state.active.values():
		if not state.active.has(e.id):continue
		var b:Dictionary=city.find_building(e.building_id)
		if b.is_empty():
			if _lost_address(city,e):changed=true
			if not state.active.has(e.id):continue
		var previous:float=e.age
		e.age+=seconds
		if e.kind=="illness" and e.age>=Rules.data.illness.timeout_seconds:
			_close(e.id);changed=true
			city.population._enter()
			var home:int=city.population.core.PatientHome(e.person_id)
			var died:bool=city.population.core.RemoveServicePatient(e.person_id)
			city.population._leave()
			if died:report(city,"corpse",home,e.person_id)
		elif e.kind=="crime" and e.age>=Rules.data.crime.timeout_seconds:
			_close(e.id);changed=true
		elif e.kind=="fire":
			var fire:Dictionary=Rules.data.fire
			if e.age>=fire.burn_seconds:
				Fire.burn(city,state.rebuild,b)
				_notice("burnout",b.id)
				for other:Dictionary in state.active.values():
					if other.building_id==b.id:_lost_address(city,other)
				changed=true
			elif floori(previous/fire.spread_seconds)<floori(e.age/fire.spread_seconds):Fire.spread(city,self,b)
	if changed:refresh(city)
	state.elapsed+=seconds
	while state.elapsed>=Rules.data.roll_seconds:
		state.elapsed-=Rules.data.roll_seconds
		_roll(city)

func _roll(city):
	var homes:Dictionary={}
	var shops:Array=[]
	for b:Dictionary in city.buildings:
		var scores:=factors(city,b)
		if rng.randf()<fire_chance(b,scores.get("fire",0)):report(city,"fire",b.id)
		if b.zone=="commercial":shops.append(b.id)
		if b.zone=="residential":homes[b.id]=scores
	if homes.is_empty():return
	var pending:Dictionary={}
	for incident:Dictionary in state.active.values():pending[[incident.person_id,incident.kind]]=true
	for p:Dictionary in city.population.core.ServiceResidents():
		if not homes.has(p.building_id):continue
		var scores:Dictionary=homes[p.building_id]
		if p.age>=city.population.config.working_age_years and not pending.has([p.person_id,"crime"]):
			var home:Dictionary=city.happiness.records.get(p.building_id,{})
			var chance:=crime_chance(city,p.person_id,home.get("happiness",Rules.data.crime.initial_happiness),scores.get("police",0),p.unemployed)
			if rng.randf()<chance:
				var index:=rng.randi_range(0,shops.size())
				report(city,"crime",p.building_id if index==shops.size() else shops[index],p.person_id)
		if pending.has([p.person_id,"illness"]):continue
		if rng.randf()<illness_chance(city,p.age,scores.get("pollution_noise",0),scores.get("health",0)):
			report(city,"illness",p.building_id,p.person_id)

func after_tax(city):
	var changed:=false
	for id:int in state.damage.keys():
		if state.damage[id]<=city.clock.day() or city.find_building(id).is_empty():
			state.damage.erase(id);changed=true
	if changed:refresh(city)

static func valid(snapshot:Variant)->bool:
	if not snapshot is Dictionary or not snapshot.get("state") is Dictionary or not snapshot.get("rng") is Dictionary:return false
	var s:Dictionary=snapshot.state
	if not s.get("day") is int or s.day<0 or not s.get("next_id") is int or s.next_id<1:return false
	if not s.get("elapsed") is float or not is_finite(s.elapsed) or s.elapsed<0 or s.elapsed>=Rules.data.roll_seconds:return false
	if not s.get("active") is Dictionary or not s.get("fleet") is Dictionary:return false
	for key in ["damage","warnings","treated","cremations"]:
		if not s.get(key) is Dictionary:return false
		for id in s[key]:
			if not id is int or not s[key][id] is int or s[key][id]<0:return false
	if not s.get("rebuild") is Array or not s.get("sentences") is Array:return false
	for row in s.sentences:
		if not row is Dictionary or not row.get("lot_id") is int or not row.get("person_id") is int or not row.get("until") is int:return false
	for entry in s.rebuild:
		if not entry is Dictionary or not entry.get("remaining") is float or not is_finite(entry.remaining) or entry.remaining<=0:return false
		if not entry.get("zoned") is bool or not entry.get("parcel") is bool or not entry.get("point") is Vector2 or not entry.point.is_finite():return false
		if entry.get("zone") not in ["residential","commercial","industrial"]:return false
		if not entry.get("footprint") is PackedVector2Array or entry.footprint.size()!=4:return false
		for point:Vector2 in entry.footprint:
			if not point.is_finite():return false
	for id in s.active:
		var e:Variant=s.active[id]
		if not id is int or id<1 or id>=s.next_id or not e is Dictionary or not e.get("id") is int or e.id!=id:return false
		if e.get("kind") not in ["fire","crime","illness","corpse"] or not e.get("building_id") is int or not e.get("person_id") is int:return false
		if not e.get("picked_up") is bool or not e.get("shortage") is bool or not e.get("age") is float or not is_finite(e.age) or e.age<0:return false
		if e.picked_up and not s.fleet.has(id):return false
	if not Response.Dispatch.valid(s.fleet) or not Waste.valid(s):return false
	for id in s.fleet:
		if s.fleet[id].kind=="waste":continue
		if not s.active.has(id):return false
		var trip:Dictionary=s.fleet[id]
		var incident:Dictionary=s.active[id]
		if trip.kind!=incident.kind or trip.building_id!=incident.building_id or trip.returning!=incident.picked_up:return false
	return true
