extends RefCounted
## Authored map infrastructure. Publish the full network in one city rebuild,
## not as paid player edits, and keep independent IDs for later demolition.
const Profile = preload("res://core/road_profile.gd")
const Height = preload("res://core/road_height.gd")
const DIAMOND := "res://assets/interchanges/interchange-diamond-04/blueprint.json"
const TRUMPET := "res://assets/interchanges/interchange-trumpet-05/blueprint.json"
const METRES := 4.0
const MAIN_LANES := 4

## The authored roads for a width x height map (mainline, ramps and interchange streets), in
## publish order; empty when the data cannot be laid out. Pure: F9 also uses it to tell the
## map's own interchange streets from the player's roads.
static func plan(width:int, height:int, data:Dictionary)->Array[Dictionary]:
	var none:Array[Dictionary] = []
	if not data.get("highway") is Dictionary:return none
	var spec:Dictionary = data.highway
	var middle:float = width*0.5
	var y:float = height*0.5 - float(spec.get("offset_m",INF))/METRES
	var spacing := float(spec.get("interchange_distance_m",0))/METRES
	if not is_finite(y) or not is_finite(spacing) or spacing<=0:return none
	var diamond = JSON.parse_string(FileAccess.get_file_as_string(DIAMOND))
	var trumpet = JSON.parse_string(FileAccess.get_file_as_string(TRUMPET))
	if not diamond is Dictionary or diamond.get("kind")!="diamond":return none
	if not trumpet is Dictionary or trumpet.get("kind")!="trumpet":return none
	var roads:Array[Dictionary] = []
	var previous := Vector2(0,y)
	# Split the mainline at the slope toes and every outer-lane portal. The
	# trumpet has two east portals beyond the toe, not mirror-image approaches.
	var centers := [middle-spacing,middle,middle+spacing]
	for x:float in centers:
		var center := Vector2(x,y)
		var blueprint:Dictionary = trumpet if x==middle else diamond
		var points := PackedVector2Array()
		for p in blueprint.mainline.points_m:points.append(center+Vector2(p[0],-p[1])/METRES)
		if previous.x>=points[0].x or points[-1].x>=width:return none
		var deck := _road(points.slice(1,-1),"highway",MAIN_LANES)
		deck.heights_m = PackedFloat64Array(blueprint.mainline.heights_m).slice(1,-1)
		deck.flat_start=true
		deck.flat_end=true
		var stations := [points[0],deck.points[0],deck.points[-1],points[-1]]
		for item in blueprint.roads:
			if not item.has("main_end"):continue
			var port := center+Vector2(item.points_m[0 if item.main_end=="start" else -1][0],0)/METRES
			if not stations.has(port):stations.append(port)
		stations.sort()
		for station:Vector2 in stations:
			roads.append(deck if station==deck.points[-1] else _road([previous,station],"highway",MAIN_LANES))
			previous=station
	roads.append(_road([previous,Vector2(width,y)],"highway",MAIN_LANES))
	for x:float in centers:
		_interchange(roads,Vector2(x,y),trumpet if x==middle else diamond)
	return roads

static func install(city, data:Dictionary)->bool:
	if not city.roads.is_empty():return false
	var roads:Array[Dictionary] = plan(city.width,city.height,data)
	if roads.is_empty():return false
	# Plan supports against every ground path before publishing any road.
	for road in roads:
		if Height.validate(road,Vector2(city.width,city.height))!="":return false
		if not Height.raised(road):continue
		var plan := Height.supports({"roads":roads,"transit_routes":city.transit_routes},road)
		if not plan.ok:return false
		road.piers = plan.piers
	for road in roads:
		road.parcel_id = city.next_road_id
		city.next_road_id += 1
		city.roads.append(road)
	city.road_topology_revision += 1
	city._update_zoning_for_road({})
	return true

static func _road(points:PackedVector2Array, kind:String="local", lanes:int=2)->Dictionary:
	var heights := PackedFloat64Array()
	heights.resize(points.size())
	var road := {"points":points,"kind":kind,"lanes":lanes,"width":Profile.width_for(kind,lanes),"heights_m":heights}
	if lanes==1:road.travel_dir=1
	else:road.major_side=1
	return road

static func _interchange(roads:Array,center:Vector2,blueprint:Dictionary):
	var main:Dictionary = roads[0]
	var edge:float = main.width*METRES/2
	var street := {}
	for item in blueprint.roads:
		if item.role=="mainline":continue
		# Blueprint +Y is north; map +Y is south. Only ramp offsets are edge-relative.
		var side := -int(item.get("edge_sign",0))
		var outer := Profile.lane_center_metres(main,side,Profile.direction_count(main,side)-1) if side!=0 else 0.0
		var half_width:float = item.width_m/2
		var points := PackedVector2Array()
		for p in item.points_m:
			var y:float = side*edge-p[1]
			if side!=0 and absf(p[1])<half_width:
				# Carry the taper easing from the live outer lane onto the ramp.
				y = side*lerpf(outer,edge+half_width,absf(p[1])/half_width)
			points.append(center+Vector2(p[0],y)/METRES)
		if side!=0:
			if item.main_end=="start":points[1].y = points[0].y
			else:points[-2].y = points[-1].y
		if item.role in ["direct_exit","direct_entry"]:
			# Ease from the authored fan spacing to the game's outer local lane.
			var fan:float = item.shape.fan_center_x_m
			var shift := (signf(fan)*Profile.lane_center_metres(street,1,1)-fan)/METRES
			for i in points.size():
				points[i].x += shift*(1.0-smoothstep(0.0,5.0,street.points[-1].y-points[i].y))
			# A tilted end cap would intrude into the street's shoulder stripe.
			if item.main_end=="start":points[-2].x=points[-1].x
			else:points[1].x=points[0].x
		var road := _road(points,item.kind,int(item.lanes))
		road.heights_m = PackedFloat64Array(item.heights_m)
		if item.role=="local":street=road
		roads.append(road)
