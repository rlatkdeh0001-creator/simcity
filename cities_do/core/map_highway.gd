extends RefCounted
## Authored map infrastructure. Publish the full network in one city rebuild,
## not as paid player edits, and keep independent IDs for later demolition.
const Profile = preload("res://core/road_profile.gd")
const Height = preload("res://core/road_height.gd")
const METRES := 4.0
const MAIN_LANES := 4
const STREET_END := 68.0
const HALF_DECK := 4.0
const TOE := HALF_DECK + 200.0/METRES
const PARALLEL := 64.0/METRES
const TAPER := 48.0/METRES
const APPROACH := TOE + PARALLEL + TAPER

static func install(city, data:Dictionary)->bool:
	if not city.roads.is_empty() or not data.get("highway") is Dictionary:return false
	var spec:Dictionary = data.highway
	var middle:float = city.width*0.5
	var y:float = city.height*0.5 - float(spec.get("offset_m",INF))/METRES
	var spacing := float(spec.get("interchange_distance_m",0))/METRES
	if not is_finite(y) or not is_finite(spacing) or spacing <= 2*APPROACH or middle <= spacing+APPROACH or y<STREET_END or y>city.height-STREET_END:return false
	var roads:Array[Dictionary] = []
	var previous := Vector2(0,y)
	# Keep each slope pair separate from the ground sections: their shared
	# endpoints connect all four lanes, but only the decks need supports.
	var centers := [middle-spacing,middle,middle+spacing]
	for x:float in centers:
		var center := Vector2(x,y)
		var west := center-Vector2(APPROACH,0)
		var east := center+Vector2(APPROACH,0)
		var deck := _road([center-Vector2(TOE,0),center-Vector2(HALF_DECK,0),center+Vector2(HALF_DECK,0),center+Vector2(TOE,0)],"highway",MAIN_LANES)
		deck.heights_m = PackedFloat64Array([0,10,10,0])
		deck.flat_start=true
		deck.flat_end=true
		roads.append(_road([previous,west],"highway",MAIN_LANES))
		roads.append(_road([west,deck.points[0]],"highway",MAIN_LANES))
		roads.append(deck)
		roads.append(_road([deck.points[-1],east],"highway",MAIN_LANES))
		previous=east
	roads.append(_road([previous,Vector2(city.width,y)],"highway",MAIN_LANES))
	for x:float in centers:
		var center := Vector2(x,y)
		if x==middle:_trumpet(roads,center)
		else:_diamond(roads,center)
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

static func _curve(a:Vector2,b:Vector2,c:Vector2,d:Vector2,steps:int=24)->PackedVector2Array:
	# Preserve the exact port tangents in the sampled polyline, not just in
	# the mathematical cubic. The first/last baked chords drive lane joins.
	var points := PackedVector2Array([a,a+a.direction_to(b)*0.5])
	for i in range(1,steps):points.append(a.bezier_interpolate(b,c,d,float(i)/steps))
	points.append(d+d.direction_to(c)*0.5)
	points.append(d)
	return points

## Measured inwards from the highway portal, regardless of travel direction.
static func _approach(main:Dictionary,center:Vector2,arm:int,side:int)->PackedVector2Array:
	var outer := Profile.lane_center_metres(main,side,Profile.direction_count(main,side)-1)/METRES
	var edge:float = (main.width+Profile.width_for("highway",1))/2
	var start := center+Vector2(APPROACH*arm,outer*side)
	var parallel := center+Vector2((TOE+PARALLEL)*arm,edge*side)
	var lead := Vector2(arm*TAPER/3,0)
	var points := _curve(start,start-lead,parallel+lead,parallel,12)
	points.append(parallel-Vector2(arm*PARALLEL,0))
	return points

static func _diamond(roads:Array,center:Vector2):
	roads.append(_road([center-Vector2(0,STREET_END),center+Vector2(0,STREET_END)]))
	for side:int in [1,-1]:
		var junction := center+Vector2(0,46*side)
		for arm:int in [-1,1]:
			var points := _approach(roads[0],center,arm,side)
			var lead := Vector2(arm,0)
			points.append_array(_curve(points[-1],points[-1]-lead*24,junction+lead*28,junction+lead*4).slice(1))
			points.append(junction)
			if arm==side:points.reverse()
			roads.append(_road(points,"highway",1))

static func _trumpet(roads:Array,center:Vector2):
	var fork := center-Vector2(0,5)
	var merge := center+Vector2(0,54)
	var street := _road([fork,merge])
	roads.append(street)
	roads.append(_road([merge,center+Vector2(0,STREET_END)]))
	var lane := Profile.lane_center_metres(street,1,0)/METRES
	for side:int in [-1,1]:
		var points := _approach(roads[0],center,side,1)
		var end := merge+Vector2(lane*side,0)
		points.append_array(_curve(points[-1],points[-1]-Vector2(30*side,0),end-Vector2(0,30),end).slice(1))
		if side==1:points.reverse()
		roads.append(_road(points,"highway",1))
	# A common 64m westbound section replaces the old crossing of the loop
	# and the flyover. Both movements now use the same lane at grade.
	var join := center+Vector2(26,-36)
	var split := join-Vector2(16,0)
	var west := _approach(roads[0],center,-1,-1)
	var collector := _approach(roads[0],center,1,-1)
	var high := center+Vector2(36,-38)
	collector.append_array(_curve(collector[-1],collector[-1]-Vector2(10,0),high+Vector2(14,0),high).slice(1))
	collector.append_array(_curve(high,high-Vector2(3,0),join+Vector2(3,0),join,10).slice(1))
	collector.append(split)
	collector.append_array(_curve(split,split-Vector2(36,0),west[-1]+Vector2(24,0),west[-1]).slice(1))
	west.reverse()
	collector.append_array(west.slice(1))
	roads.append(_road(collector,"highway",1))
	var entry := fork+Vector2(lane,0)
	var turn := center+Vector2(14,-16)
	var loop := _curve(entry,entry-Vector2(0,7),turn-Vector2(7,0),turn,16)
	var pivot := join+Vector2(0,10)
	for i in range(25):loop.append(pivot+Vector2.from_angle(PI/2-PI*i/24)*10)
	roads.append(_road(loop,"highway",1))
	var exit := fork-Vector2(lane,0)
	var inbound := _curve(split,split+Vector2(-8,1),exit-Vector2(0,14),exit)
	roads.append(_road(inbound,"highway",1))
