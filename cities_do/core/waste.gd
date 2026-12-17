extends RefCounted
## Worker-owned ledger; keyed by the shared private/public building ID.
const Rules=preload("res://data/waste.json")
const Clock=preload("res://core/city_clock.gd")
const Parcels=preload("res://core/road_parcels.gd")

static func initial()->Dictionary:
	return {"bins":{},"full":{},"plants":{},"jobs":{},"elapsed":0.0,"scan":0.0,
		"income":0.0,"expense":0.0,"carry":0.0,"hour":0,"cursor":0}

static func daily(row:Dictionary)->float:
	var area:float=roundf(Parcels.area(row.polygon)) if row.has("public_asset_id") else row.size*row.size
	return area*Rules.data.units_per_day/Rules.data.cells_per_unit

static func produce(city,w:Dictionary,seconds:float)->bool:
	var step:float=Clock.REAL_SECONDS_PER_DAY/Rules.data.production_steps_per_day
	w.elapsed+=seconds
	var count:=floori(w.elapsed/step)
	if count==0:return false
	w.elapsed-=count*step
	w.hour+=count
	for plant:Dictionary in w.plants.values():
		for hour:int in plant.burn.keys():
			if w.hour-hour>=Rules.data.production_steps_per_day:plant.burn.erase(hour)
	var scale:float=city.policy_modifiers().get("waste",1.0)*count/Rules.data.production_steps_per_day
	var alive:Dictionary={}
	var changed:=false
	for b:Dictionary in city.buildings+city.public_facilities.lots:
		var rate:=daily(b)
		if rate<=0:continue
		alive[b.id]=true
		var limit:float=rate*Rules.data.storage_days
		var amount:float=w.bins.get(b.id,0.0)+rate*scale
		if amount>=limit-1e-8:
			amount=limit
			if not w.full.has(b.id):changed=true
			w.full[b.id]=true
		w.bins[b.id]=amount
	for id in w.bins.keys():
		if not alive.has(id):
			w.bins.erase(id)
			if w.full.erase(id):changed=true
	return changed

static func facilities(city,w:Dictionary)->Dictionary:
	var sites:Dictionary={}
	for lot:Dictionary in city.public_facilities.lots:
		var asset:String=lot.public_asset_id
		if asset not in [Rules.data.incinerator.asset,Rules.data.recycling.asset] or not lot.get("effect_enabled",true):continue
		sites[lot.id]=lot
		if not w.plants.has(lot.id):
			w.plants[lot.id]={"asset":asset,"processed":0.0,"materials":0.0,"burn":{}}
	for id:int in w.plants.keys():
		if not sites.has(id):w.plants.erase(id)
	return sites

static func capacity(plant:Dictionary)->Dictionary:
	return Rules.data.incinerator if plant.asset==Rules.data.incinerator.asset else Rules.data.recycling

static func remaining(plant:Dictionary)->float:
	return maxf(0.0,capacity(plant).daily_limit-plant.processed)

static func post(city,w:Dictionary,income:float,expense:float):
	w.income+=income
	w.expense+=expense
	w.carry+=income-expense
	if absf(w.carry-roundf(w.carry))<1e-8:w.carry=roundf(w.carry)
	var posted:=int(w.carry)
	w.carry-=posted
	city.funds+=posted

static func process_load(city,w:Dictionary,id:int,amount:float):
	var plant:Dictionary=w.plants[id]
	amount=clampf(amount,0.0,remaining(plant))
	if amount<=0:return
	plant.processed+=amount
	if plant.asset==Rules.data.incinerator.asset:
		plant.burn[w.hour]=plant.burn.get(w.hour,0.0)+amount
	else:
		var rules:Dictionary=Rules.data.recycling
		var produced:float=amount*city.policy_modifiers().get("recycled_material",1.0)/rules.waste_per_material
		var sold:=minf(produced,maxf(0,rules.material_cap-plant.materials))
		plant.materials+=sold
		post(city,w,sold*rules.price,0.0)

static func power(w:Dictionary)->Dictionary:
	# Each load generates for one game day. Midnight resets quotas, not energy.
	var outputs:Dictionary={}
	var rules:Dictionary=Rules.data.incinerator
	for id:int in w.plants:
		var p:Dictionary=w.plants[id]
		if p.asset!=rules.asset:continue
		var units:=0.0
		for amount:float in p.burn.values():units+=amount
		outputs[id]=rules.max_kw*minf(1.0,units/rules.daily_limit)
	return outputs

static func reset_limits(w:Dictionary):
	for plant:Dictionary in w.plants.values():
		plant.processed=0.0
		plant.materials=0.0

static func close_period(w:Dictionary,fiscal:Dictionary):
	fiscal.recycling_income=w.income/fiscal.days
	fiscal.waste_expense=w.expense/fiscal.days
	w.income=0.0
	w.expense=0.0

static func scan(city,events,seconds:float)->bool:
	var w:Dictionary=events.state.waste
	w.scan+=seconds
	if w.scan<Rules.data.scan_seconds:return false
	w.scan=fmod(w.scan,Rules.data.scan_seconds)
	var sites:=facilities(city,w)
	var changed:=false
	var assigned:Dictionary={}
	var slots:Dictionary={}
	var free:Dictionary={}
	for id:int in sites:
		slots[id]=int(capacity(w.plants[id]).trucks)
		free[id]=remaining(w.plants[id])
	if sites.is_empty():
		slots[0]=int(Rules.data.export.trucks)
		free[0]=INF
	for job:Dictionary in w.jobs.values():
		assigned[job.building_id]=true
		if not slots.has(job.lot_id):continue
		slots[job.lot_id]-=1
		free[job.lot_id]-=job.reserved
	for id:int in sites:
		var amount:=minf(w.bins.get(id,0.0),free[id])
		if amount<=0:continue
		# The plant's own bin is already on site and does not require a trip.
		w.bins[id]-=amount
		free[id]-=amount
		if w.full.erase(id):changed=true
		process_load(city,w,id,amount)
	var depots:=slots.keys().filter(func(id):return slots[id]>0 and free[id]>1e-8)
	if depots.is_empty() or w.bins.is_empty():return changed
	var urgent:Array=[]
	var normal:Array=[]
	for b:Dictionary in city.buildings+city.public_facilities.lots:
		if sites.has(b.id) or assigned.has(b.id) or not w.bins.has(b.id):continue
		if w.full.has(b.id):urgent.append(b)
		elif w.bins[b.id]+1e-8>=daily(b)*Rules.data.storage_days*Rules.data.pickup_fraction:normal.append(b)
	# Bound failed route probes; rotate through disconnected streets across scans.
	var dispatch=events.Response.dispatcher(events)
	for queue:Array in [urgent,normal]:
		if depots.is_empty():break
		var start:int=w.cursor
		for i in mini(queue.size(),Rules.data.probes_per_queue):
			var b:Dictionary=queue[(start+i)%queue.size()]
			var point:Vector2=b.position if b.has("public_asset_id") else Vector2(b.x,b.y)
			depots.sort_custom(func(a,d):
				var da:=point.distance_squared_to(sites[a].position)
				var dd:=point.distance_squared_to(sites[d].position)
				return a<d if da==dd else da<dd)
			for id:int in depots:
				var trip:int=events.state.next_id
				if not dispatch.start_waste(city,events.state.fleet,trip,sites.get(id,{}),b):continue
				var amount:=minf(w.bins[b.id],free[id])
				w.jobs[trip]={"lot_id":id,"building_id":b.id,"reserved":amount,"load":0.0}
				events.state.next_id+=1
				slots[id]-=1
				free[id]-=amount
				if slots[id]==0 or free[id]<=1e-8:depots.erase(id)
				break
			if depots.is_empty():break
	w.cursor+=int(Rules.data.probes_per_queue)
	return changed

static func update(city,w:Dictionary,event:Dictionary):
	var job:Dictionary=w.jobs[event.id]
	var bid:int=job.building_id
	if event.phase=="scene":
		job.load=minf(job.reserved,w.bins[bid])
		w.bins[bid]-=job.load
		w.full.erase(bid)
		return
	w.jobs.erase(event.id)
	if event.phase=="returned" and job.lot_id==0:
		post(city,w,0.0,job.load*Rules.data.export.price)
	elif event.phase=="returned" and w.plants.has(job.lot_id):
		process_load(city,w,job.lot_id,job.load)
	elif job.load>0:
		# An interrupted delivery restores cargo if the original lot still exists.
		for b:Dictionary in city.buildings+city.public_facilities.lots:
			if b.id!=bid:continue
			var limit:float=daily(b)*Rules.data.storage_days
			w.bins[bid]=minf(w.bins.get(bid,0.0)+job.load,limit)
			if w.bins[bid]>=limit:w.full[bid]=true
			break

static func quantity(value:Variant)->bool:
	return value is float and is_finite(value) and value>=0

static func valid_lots(w:Dictionary,lots:Dictionary)->bool:
	for id:int in w.plants:
		if lots.get(id,{}).get("public_asset_id")!=w.plants[id].asset:return false
	for id:int in w.bins:
		if not lots.has(id):return false
		var row:Dictionary=lots[id]
		if row.has("public_asset_id"):
			if not row.polygon is PackedVector2Array:return false
		elif not row.size is int:return false
		var limit:float=daily(row)*Rules.data.storage_days
		if not is_finite(limit) or limit<=0 or w.bins[id]>limit or w.full.has(id)!=(w.bins[id]==limit):return false
	for job:Dictionary in w.jobs.values():
		if not lots.has(job.building_id):
			if job.load==0:return false # Loaded vehicles may outlive their address.
		elif not w.bins.has(job.building_id) or job.reserved>daily(lots[job.building_id])*Rules.data.storage_days:return false
	return true

static func valid(s:Dictionary)->bool:
	var w:Variant=s.get("waste",initial()) # F3 saves have no waste or trucks.
	if not w is Dictionary:return false
	for key in ["bins","full","jobs","plants"]:
		if not w.get(key) is Dictionary:return false
		for id in w[key]:
			if not id is int or id<=0:return false
	for key in ["hour","cursor"]:
		if not w.get(key) is int or w[key]<0:return false
	for key in ["income","expense","elapsed","scan"]:
		if not quantity(w.get(key)):return false
	if not w.get("carry") is float or not is_finite(w.carry) or absf(w.carry)>=1:return false
	if w.scan>=Rules.data.scan_seconds or w.elapsed>=Clock.REAL_SECONDS_PER_DAY/Rules.data.production_steps_per_day:return false
	for amount in w.bins.values():
		if not quantity(amount):return false
	for id in w.full:
		if not w.full[id] is bool or not w.full[id] or w.bins.get(id,0)<=0:return false
	for p in w.plants.values():
		if not p is Dictionary or p.get("asset") not in [Rules.data.incinerator.asset,Rules.data.recycling.asset]:return false
		if not quantity(p.get("processed")) or p.processed>capacity(p).daily_limit:return false
		if not quantity(p.get("materials")) or p.materials>Rules.data.recycling.material_cap:return false
		if not p.get("burn") is Dictionary:return false
		if p.asset==Rules.data.recycling.asset and not p.burn.is_empty():return false
		if p.asset==Rules.data.incinerator.asset and p.materials!=0:return false
		# Midnight's closing scan and the new fiscal day share one burn hour.
		var rolling_burn:=0.0
		for hour in p.burn:
			if not hour is int or hour<0 or hour>w.hour or w.hour-hour>=Rules.data.production_steps_per_day:return false
			if not quantity(p.burn[hour]):return false
			rolling_burn+=p.burn[hour]
		if rolling_burn>2.0*Rules.data.incinerator.daily_limit+1e-8:return false
	for id in s.fleet:
		if s.fleet[id].kind=="waste" and not w.jobs.has(id):return false
	var seen:Dictionary={}
	var counts:Dictionary={}
	var reserved:Dictionary={}
	for id in w.jobs:
		var j:Variant=w.jobs[id]
		if not j is Dictionary or id>=s.next_id or s.active.has(id) or not s.fleet.has(id):return false
		var t:Dictionary=s.fleet[id]
		if not j.get("building_id") is int or not j.get("lot_id") is int:return false
		if t.kind!="waste" or t.building_id!=j.building_id or t.lot_id!=j.lot_id or seen.has(t.building_id):return false
		seen[t.building_id]=true
		if not quantity(j.get("reserved")) or not quantity(j.get("load")) or j.load>j.reserved or j.reserved<=0:return false
		if t.returning!=(j.load>0) or (not t.returning and w.bins.get(t.building_id,0)<j.reserved):return false
		var depot:int=t.lot_id
		counts[depot]=counts.get(depot,0)+1
		if depot!=0:
			if not w.plants.has(depot):return false
			reserved[depot]=reserved.get(depot,0.0)+j.reserved
			if reserved[depot]>remaining(w.plants[depot])+1e-8 or counts[depot]>capacity(w.plants[depot]).trucks:return false
		elif counts[depot]>Rules.data.export.trucks:return false
	return true
