extends SceneTree

const City = preload("res://core/city_model.gd")
const Network = preload("res://core/traffic_network.gd")
const Profile = preload("res://core/road_profile.gd")
const Height = preload("res://core/road_height.gd")
const Geometry = preload("res://core/road_geometry.gd")
const Parcels = preload("res://core/road_parcels.gd")
const Simulation = preload("res://core/traffic_simulation.gd")
const PLAN := {"highway":{"offset_m":800, "interchange_distance_m":3000}}
var checks := 0
var failed := 0

func check(ok:bool, label:String):
	checks += 1
	if not ok:
		failed += 1
		print("FAIL: ", label)

func highway_profile():
	var road := {"kind":"highway", "lanes":1, "width":1.0, "travel_dir":1,
		"points":PackedVector2Array([Vector2(4,4),Vector2(24,4)]), "heights_m":PackedFloat64Array([0,0])}
	check(Profile.valid_selection("highway",1,1,1) and Height.validate(road,Vector2(32,32))=="", "one-way highway is a valid road selection")
	check(not Profile.valid_selection("highway",1,1,0) and not Profile.valid_selection("highway",2,1,1), "no bidirectional single lane or one-way mainline")
	check(Profile.width_for_record(road)==1 and Profile.asphalt_width(road)==1 and Profile.lane_center_metres(road,1,0)==0, "4m asphalt with a centered lane")
	for side in [-1,1]:
		check(Profile.sidewalk_width(road,side)==0 and Profile.shoulder_width(road,side)==0, "no highway sidewalk or shoulder")
	check(Geometry.shoulder_marks(road).is_empty(), "no solid edge paint")
	var city = City.new(32,32)
	var built:Dictionary = city.add_road(road.points,"highway",true,1,false,false,1,{},1)
	check(built.ok and city.roads.size()==1 and city.roads[0].width==1 and Profile.travel_direction(city.roads[0])==1,"regular construction accepts the same one-way highway")
	road.kind="ramp"
	check(not Height.validate(road,Vector2(32,32)).is_empty(), "no special ramp validation bypass")

func _initialize():
	highway_profile()
	var city = City.new(2500,2500)
	var script := "res://core/map_highway.gd"
	var installed:bool = ResourceLoader.exists(script) and load(script).install(city,PLAN)
	check(installed and not city.roads.is_empty(), "new map receives its prebuilt highway")
	if installed:
		city.map_id = 1
		city.update_unlock_radius(0)
		var net = Network.new()
		check(net.build(city.roads), "drivable network %s" % [net.errors])
		for direction:int in [1,-1]:
			var start := Vector2(0 if direction==1 else 2500,1050)
			var finish := Vector2(2500-start.x,1050)
			for index in [0,1]:
				var path:Array = net.route(endpoint(net,start,true,index),endpoint(net,finish,false,index))
				check(not path.is_empty() and path.all(func(id):
					var lane:Dictionary = net.lanes[id]
					return lane.road>=0 and mainline(city.roads[lane.road]) and lane.index==index and lane.direction==direction
				), "uninterrupted edge-to-edge highway %s lane %d" % [direction,index])
		interchanges(city,net)
		diamond_blueprint(city)
		paint(city,net)
		check(not load(script).install(city,PLAN),"never seed over a live network")
		var extension:Dictionary=city.add_road([Vector2(1250,1072),Vector2(1250,1092)],"local",true,2,true,true)
		check(extension.ok and net.build(city.roads),"player can extend the starter street into the city")
		var street:=Vector2(1250,1092)
		for edge in [Vector2(0,1050),Vector2(2500,1050)]:
			for exit in [true,false]:
				var path:Array=net.route(endpoint(net,edge,true,1),endpoint(net,street,false)) if exit else net.route(endpoint(net,street,true),endpoint(net,edge,false,1))
				var ramps:=path.filter(func(id):return net.lanes[id].road>=0 and Profile.is_one_way_highway(city.roads[net.lanes[id].road]))
				check(ramps.size()==1 and drive(net,city,path,exit),"two-lane extension uses only the local trumpet facing %s exit=%s" % [edge,exit])
		paint(city,net)
	print("F1 highway %d/%d" % [checks-failed,checks])
	quit(1 if failed else 0)

func endpoint(net, point:Vector2, start:bool, index:int=0)->int:
	for lane in net.lanes:
		if lane.road>=0 and lane.index==index and (lane.start if start else lane.end)==point*4:
			return lane.id
	return -1

func mainline(road:Dictionary)->bool:
	return road.kind=="highway" and road.lanes==4 and Profile.travel_direction(road)==0

func connector(road:Dictionary)->bool:
	return road.kind=="highway" and road.lanes==2 and Profile.travel_direction(road)==0

func footprint(city,center:Vector2,expected:Rect2):
	# Ramp portals and flat-ended street ribbons delimit the interchange, not
	# the adjoining highway that runs all the way to the map edges.
	var bounds := Rect2()
	for road in city.roads:
		if mainline(road) or absf(road.points[0].x-center.x)>100:continue
		for rim in Geometry.ribbons(road.points,road.width,true,true):
			for point in rim:bounds=bounds.expand((point-center)*4)
	check(bounds.position.distance_to(expected.position)<.01 and bounds.end.distance_to(expected.end)<.01,
		"interchange at %s has footprint %s m, got %s" % [center,expected,bounds])

func trumpet_blueprint(city):
	var plan:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/interchanges/interchange-trumpet-05/blueprint.json"))
	var center := Vector2(1250,1050)
	footprint(city,center,Rect2(-116,-102.61642,408,190.61642))
	for item in plan.roads:
		if item.role=="mainline":continue
		var expected := PackedVector2Array()
		for p in item.points_m:
			if item.has("edge_sign") and absf(p[1])<2:continue
			if item.role in ["direct_exit","direct_entry"] and p[1]<-52:continue # Lane alignment at the local fan.
			expected.append(center+Vector2(p[0],-p[1]-8*item.get("edge_sign",0))/4)
		check(city.roads.any(func(r):
			if r.kind!=item.kind or r.lanes!=item.lanes or r.width*4!=item.width_m or Profile.travel_direction(r)!=item.travel_dir:return false
			var first:int=r.points.find(expected[0])
			return first>=0 and r.points.slice(first,first+expected.size())==expected
		),"trumpet-05 %s follows authored alignment" % item.role)

func diamond_blueprint(city):
	var blueprint:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/interchanges/interchange-diamond-04/blueprint.json"))
	var controls := preload("res://core/street_controls.gd").new()
	controls.build(city)
	for center in [Vector2(500,1050),Vector2(2000,1050)]:
		footprint(city,center,Rect2(-180,-64,360,128))
		for junction in blueprint.junctions:
			var at:Vector2 = center+Vector2(junction.position_m[0],-junction.position_m[1])/4
			check(city.junctions.any(func(j):
				return j.position==at and j.arms.size()==4 and controls.bars.filter(func(bar):return bar.junction==j.key).size()==4
			),"four-arm signal at %s %s" % [center,junction.id])
		for item in blueprint.roads:
			if item.role=="mainline":continue # Split at the slope toes; tested below.
			var expected := PackedVector2Array()
			for p in item.points_m:
				# The taper starts in a live highway lane, not on the pavement edge.
				if absf(p[0])>blueprint.footprint_m[0]/2-item.get("taper_m",0):continue
				expected.append(center+Vector2(p[0],-p[1]-8*item.get("edge_sign",0))/4)
			check(city.roads.any(func(r):
				if r.kind!=item.kind or r.lanes!=item.lanes or Profile.travel_direction(r)!=item.travel_dir:return false
				if item.role=="local":return r.points==expected and r.points.size()==4 and r.width*4==20
				var start:int = r.points.find(expected[0])
				return start>=0 and r.points.slice(start,start+expected.size())==expected
			),"diamond-04 %s at %s follows the authored alignment in travel order" % [item.role,center])

func interchanges(city,net):
	var ramps := 0
	var connectors := 0
	trumpet_blueprint(city)
	var decks := 0
	var crossings := [500.0,1250.0,2000.0]
	for road in city.roads:
		if not mainline(road):check(not Height.off_ground(road),"streets and one-lane highways stay at grade")
		if not mainline(road) and absf(road.points[0].x-1250)<=98:
			var inside := true
			for p in road.points:
				if p.distance_to(Vector2(1250,1250))+road.width/2>250:inside=false
			check(inside,"starter fits inside the initial 1 km radius")
		if Height.raised(road):
			decks += 1
			check(Height.validate(road,Vector2(2500,2500))=="" and not road.piers.is_empty(),"supported bridge with legal grades")
			var center:Vector2=(road.points[0]+road.points[-1])/2
			check(mainline(road) and center.y==1050 and center.x in crossings and Height.height_at(road,center)==10,"mainline 10m above the crossing")
			crossings.erase(center.x)
			for side in [-1,1]:
				var toe:Vector2=road.points[0 if side<0 else -1]
				check(toe==center+Vector2(21*side,0) and Height.height_at(road,toe)==0 and Height.height_at(road,toe-Vector2(8.5*side,0))==5 and Height.height_at(road,toe-Vector2(17*side,0))==10,"68m highway slope on each side of a 32m deck")
			var stations:=PackedFloat64Array()
			for pier in road.piers:
				check(pier.positions.size()==2,"paired supports on a four-lane highway")
				stations.append((Height.point_at(road.points,pier.distance).x-center.x)*4)
			check(stations==PackedFloat64Array([-50,-18,14,50]),"automatic stations stay within 2m of the authored supports: %s"%[stations])
			for other in city.roads:
				if other==road:continue
				if not Height.path_bounds(other.points).grow(other.width/2).intersects(Height.path_bounds(road.points).grow(road.width/2)):continue
				check(Height.overlap_error(road,other)=="" and not Height.intersects_support(other,road),"full ribbon and pier clearance %d/%d" % [road.parcel_id,other.parcel_id])
		if connector(road):connectors+=1
		if Profile.travel_direction(road)==0:continue
		ramps+=1
		check(road.kind=="highway" and road.lanes==1 and road.width==1 and road.travel_dir==1 and not road.has("road_variant") and Profile.valid_selection(road.kind,road.lanes,1,road.travel_dir),"standard one-lane 4m highway")
		check(road.points.size()>8 and Geometry.shoulder_marks(road).is_empty() and Geometry.lane_marks(road).is_empty(),"curved one-way ramp without white edges")
		var smooth := true
		for i in range(1,road.points.size()-1):
			if (road.points[i]-road.points[i-1]).normalized().dot((road.points[i+1]-road.points[i]).normalized())<.96:smooth=false
		check(smooth,"flowing curve %d" % road.parcel_id)
	check(decks==3 and crossings.is_empty(),"each interchange has its own raised mainline")
	check(ramps==12 and connectors==1,"four ramps per interchange with one two-way trumpet connector")
	check(city.junctions.size()==4,"only the diamond street junctions are controlled")
	for x:int in [500,1250,2000]:
		var local_ends := [Vector2(x,1072)] if x==1250 else [Vector2(x,1066),Vector2(x,1034)]
		for street in local_ends:
			for edge in [Vector2(0,1050),Vector2(2500,1050)]:
				for exit:bool in [true,false]:
					var via_loop:bool=x==1250 and exit==(edge.x==2500)
					var index:=1 if x==1250 and not via_loop else 0
					var path:Array = net.route(endpoint(net,edge,true,1),endpoint(net,street,false,index)) if exit else net.route(endpoint(net,street,true,index),endpoint(net,edge,false,1))
					var used := 0
					var shared := 0
					for id in path:
						var lane:Dictionary = net.lanes[id]
						if lane.road>=0 and connector(city.roads[lane.road]):shared+=1
						if lane.road>=0 and Profile.travel_direction(city.roads[lane.road])!=0:
							used+=1
							var west:=29 if x==1250 else 45
							var east:=73 if x==1250 else 45
							check(minf(lane.start.x,lane.end.x)/4>=x-west and maxf(lane.start.x,lane.end.x)/4<=x+east,"local ramp, not a detour")
					check(used==1 and shared==int(via_loop),"%s facing %s, exit=%s" % [street,edge,exit])
					check(not path.is_empty() and drive(net,city,path,exit),"vehicle traverses ramp and reaches receiver")
		if local_ends.size()==2:
			for i in [0,1]:
				check(not net.route(endpoint(net,local_ends[i],true),endpoint(net,local_ends[1-i],false)).is_empty(),"cross street through movement")
	var links := 0
	var fork_links := 0
	var direct_links := 0
	for a in net.lanes:
		for id in a.next:
			var b:Dictionary = net.lanes[id]
			if a.road<0 or b.road<0:continue
			check(not (Profile.is_one_way_highway(city.roads[a.road]) and Profile.is_one_way_highway(city.roads[b.road])),"no shared one-way tail")
			if Profile.travel_direction(city.roads[a.road])==Profile.travel_direction(city.roads[b.road]):continue
			check(net.sample(a.id,a.length).distance_to(net.sample(id,0))<.003 and net.tangent(a.id,a.length).dot(net.tangent(id,0))>.99,"physical ramp tangent and lane continuity")
			var trunk:Dictionary = a if Profile.travel_direction(city.roads[a.road])==0 else b
			if mainline(city.roads[trunk.road]):
				links += 1
				check(trunk.index==1,"outer lane only")
				var ramp:Dictionary=city.roads[b.road if trunk==a else a.road]
				var points:PackedVector2Array=ramp.points.duplicate()
				if trunk==b:points.reverse()
				var axis:=points[0].direction_to(points[1])
				var parallel:=Vector2(points[0].x+6*axis.x,1050+2.5*signf(points[0].y-1050))
				check(points.has(parallel) and points.has(parallel+axis*2),"24m taper and 8m parallel at each portal")
			elif connector(city.roads[trunk.road]):fork_links+=1
			elif city.roads[trunk.road].kind=="local" and trunk.index==1:direct_links+=1
	check(links==12,"all highway portals work without median crossings")
	check(fork_links==2 and direct_links==2,"two independent fork lanes and two outer street lanes")

func drive(net,city,path:Array,exit:bool)->bool:
	# Drive across the interchange itself, not kilometres of unrelated highway.
	var route := path.duplicate()
	if not exit:route.reverse()
	while route.size()>1 and net.lanes[route[1]].road>=0 and mainline(city.roads[net.lanes[route[1]].road]):route.pop_front()
	if not exit:route.reverse()
	var sim := Simulation.new(net)
	var car := sim.spawn({"id":"car-hatch-01","length_m":4.0,"max_speed":18.0},route,net.lanes[route[0]].length-12 if exit else 4)
	if car.is_empty():return false
	for second in range(100):
		sim.update(1.0)
		# On the 8 m starter stub the terminal stop is 4 m in (body + gap).
		if car.lane==route[-1] and (car.progress>5 or (car.arrived and car.progress>=3.98)):return true
	return false

# Godot's point-in-polygon ray misses points just inside the long (2500-cell)
# horizontal strip. Count crossings in the sample's own frame, with no padding.
func contains(poly:PackedVector2Array,point:Vector2)->bool:
	var inside := false
	for i in range(poly.size()):
		var a := poly[i-1]-point
		var b := poly[i]-point
		var cross := float(a.x)*b.y-float(a.y)*b.x
		if cross==0 and a.dot(b)<=0:return true
		if (a.y>0)!=(b.y>0) and (cross>0)==(b.y>a.y):inside=not inside
	return inside

func paint(city,net):
	var surfaces_for_driving:Array=city.road_asphalt+city.junction_asphalt
	for lane in net.lanes:
		if lane.road>=0 and Profile.travel_direction(city.roads[lane.road])==0 and not connector(city.roads[lane.road]):continue
		var supported := true
		for m in range(ceili(lane.length)):
			var sample:Vector2=net.sample(lane.id,m)/4
			if not surfaces_for_driving.any(func(poly):return contains(poly,sample)):
				supported=false
				break
		check(supported,"ramp or connector %s never leaves asphalt" % lane.id)
	for surfaces in [city.road_asphalt,city.road_pavement]:
		var distinct := true
		for i in range(surfaces.size()):
			for j in range(i):
				if Parcels.overlap(surfaces[i],surfaces[j]):
					print("overlap ",Parcels.bounds(surfaces[i])," / ",Parcels.bounds(surfaces[j]))
					distinct=false
		check(distinct,"merges have one surface owner")
	var clear := true
	for visual in city.road_visuals:
		if Profile.travel_direction(visual)==0:continue
		for rim in Geometry.ribbons(visual.points,visual.width-.01,true,true):
			var bounds := Parcels.bounds(rim)
			for line in city.road_lane_marks:
				if bounds.intersects(Parcels.bounds(line)) and not Geometry2D.intersect_polyline_with_polygon(line,rim).is_empty():clear=false
	check(clear,"no white edge from a host street runs across a ramp")
