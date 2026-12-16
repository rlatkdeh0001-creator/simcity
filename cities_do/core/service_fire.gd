extends RefCounted
## Rebuild tickets keep only the site, never the destroyed building's occupants or stage.
const Rules=preload("res://data/service_events.json")
const Parcels=preload("res://core/road_parcels.gd")

static func adjacent(a:PackedVector2Array,b:PackedVector2Array)->bool:
	for i in a.size():
		for j in b.size():
			var pair:=Geometry2D.get_closest_points_between_segments(a[i],a[i-1],b[j],b[j-1])
			if pair[0].distance_to(pair[1])*4<=Rules.data.fire.gap_m:return true
	return false

static func spread(city,events,b:Dictionary):
	var source:PackedVector2Array=city.footprint(b)
	for other:Dictionary in city.buildings:
		if other.id==b.id or events.burning(other.id) or not adjacent(source,city.footprint(other)):continue
		var protection:float=events.factors(city,other).get("fire",0)
		var risk:float=Rules.data.fire.spread_chance*(1.0-Rules.data.fire.coverage_reduction*protection/10.0)
		if events.rng.randf()<risk:events.report(city,"fire",other.id)

static func burn(city,queue:Array,b:Dictionary):
	var point:=Vector2(b.x,b.y)
	if b.has("frame"):point+=(b.frame.along+b.frame.outward)*0.5
	queue.append({"point":point,"footprint":city.footprint(b),"zoned":b.get("automatically_developed",false),"parcel":b.has("frame"),"zone":b.zone,"remaining":Rules.data.fire.rebuild_seconds})
	city.demolish("building",b.id)

static func reserved(queue:Array,polygon:PackedVector2Array,own_site:Dictionary={})->bool:
	for site:Dictionary in queue:
		if not is_same(site,own_site) and Parcels.overlap(site.footprint,polygon):return true
	return false

static func _zoning_allows_rebuild(city,site:Dictionary,cell:Dictionary,size:int)->bool:
	if site.zoned:return city.zoned_lot_matches(cell.frame,cell.u,cell.v,size,site.zone)
	# Manual homes may use unzoned cells, but never another designation.
	for u in range(cell.u,cell.u+size):
		for v in range(cell.v,cell.v+size):
			var key:String=city.zoning_grid.key(cell.frame.id,u,v)
			if city.zone_designations.get(key,"") not in ["",site.zone]:return false
	return true

static func rebuild(city,queue:Array,seconds:float):
	for site:Dictionary in queue.duplicate():
		site.remaining-=seconds
		if site.remaining>0:continue
		# A player edit during cleanup takes priority. Do not overwrite a changed zone.
		var p:Vector2=site.point
		var result:Dictionary
		if site.parcel:
			var cell:Dictionary=city.zoning_grid.parcel_at(p)
			if cell.is_empty():
				queue.erase(site)
				continue
			for size in [4,2]:
				if not _zoning_allows_rebuild(city,site,cell,size):continue
				if reserved(queue,Parcels.polygon(cell.frame,cell.u,cell.v,size),site):continue
				result=city.add_building_at(p,site.zone,0.0,size)
				if result.ok:break
		else:
			result=city.add_building(int(p.x),int(p.y),site.zone)
		# Older saves can have an automatic neighbor already grown across this site.
		# Keep a positive countdown for checkpoint validation, but never evict it.
		if not result.is_empty() and not result.ok and city.buildings.any(func(b):
			return b.get("automatically_developed",false) and Parcels.overlap(site.footprint,city.footprint(b))):
			site.remaining=city.config.development_interval_seconds
			continue
		queue.erase(site)
		if result.get("ok",false):
			if site.zoned:result.building.automatically_developed=true
			city.population.sync(city.buildings)
