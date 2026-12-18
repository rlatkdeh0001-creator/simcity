extends RefCounted
## Capacity is reserved from dispatch until delivery. A failed route never reserves a place.
const Rules=preload("res://data/service_events.json")
const Dispatch=preload("res://core/service_dispatch.gd")

static func available(lot:Dictionary,kind:String,state:Dictionary)->bool:
	if not lot.get("effect_enabled",true):return false
	var asset:String=lot.public_asset_id
	var cap:Dictionary=lot.capacity
	var limit:=0
	match kind:
		"fire":
			if not asset.ends_with("fire-station"):return false
			limit=mini(cap.vehicle_bays,cap.simultaneous_incidents)
		"crime":
			if not asset.ends_with("police-station"):return false
			limit=int(cap.vehicle_bays)
		"illness":
			if not asset.begins_with("medical-"):return false
			limit=mini(Rules.data.illness.ambulances,cap.outpatient_day-state.treated.get(lot.id,0))
		"corpse":
			if asset!="crematorium-4x4":return false
			limit=mini(Rules.data.corpse.hearses,mini(cap.storage,cap.rated_throughput)-state.cremations.get(lot.id,0))
	for trip:Dictionary in state.fleet.values():
		if trip.lot_id==lot.id:limit-=1
	return limit>0

static func assign_trip(city,events,dispatch:Dispatch,e:Dictionary):
	var b:Dictionary=city.find_building(e.building_id)
	if b.is_empty():return
	var center:=Vector2(b.x,b.y)
	var candidates:Array=city.public_facilities.lots.filter(func(lot):return available(lot,e.kind,events.state))
	candidates.sort_custom(func(a,b_lot):
		var da:=center.distance_squared_to(a.position)
		var db:=center.distance_squared_to(b_lot.position)
		return a.id<b_lot.id if da==db else da<db)
	for lot:Dictionary in candidates:
		if dispatch.start(city,events.state.fleet,e.id,e.kind,lot,b):return
	if e.kind=="corpse" and not e.shortage:
		e.shortage=true
		events._notice("shortage",e.building_id)

static func dispatcher(events)->Dispatch:
	# Derived geometry lives outside the worker's recursive value snapshot.
	if not events.has_meta(&"dispatch"):events.set_meta(&"dispatch",Dispatch.new())
	return events.get_meta(&"dispatch")

static func advance(city,events,seconds:float)->bool:
	var state:Dictionary=events.state
	if state.active.is_empty() and state.fleet.is_empty():return false
	var dispatch:=dispatcher(events)
	for e:Dictionary in state.active.values():
		if not state.fleet.has(e.id):assign_trip(city,events,dispatch,e)
	var updates:=dispatch.advance(city,state.fleet,seconds)
	for update:Dictionary in updates:
		if state.waste.jobs.has(update.id):
			events.Waste.update(city,state.waste,update)
			continue
		var e:Dictionary=state.active[update.id]
		match update.phase:
			"cancelled":e.picked_up=false
			"scene":
				if e.kind in Dispatch.TRANSPORT:e.picked_up=true
				else:
					if e.kind=="crime" and e.person_id>=0:events.arrest(city,e.person_id)
					events._close(e.id)
			"returned":
				var ledger:Dictionary=state.treated if e.kind=="illness" else state.cremations
				ledger[update.lot_id]=ledger.get(update.lot_id,0)+1
				events._close(e.id)
	return not updates.is_empty()
