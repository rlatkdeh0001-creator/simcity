extends RefCounted
## Metre-space stop bars shared by the worker and the ordinary road simulation.
const Paths=preload("res://core/road_junctions.gd")
const Profile=preload("res://core/road_profile.gd")
const Height=preload("res://core/road_height.gd")
const Dispatch=preload("res://core/dispatch_curve.gd")
const WARNING_LEAD:=6.0
const ARM_TIME:=3.0
const WARN_ONLY:=1.0
const GREEN:=15.0
const CHANGE:=4.0 # 3 seconds clearance/yellow plus 1 all-red.
var crossings:Dictionary={}
var approaches:Dictionary={}
var props:Array=[]
var bars:Array=[]
var passages:Dictionary={} # Physical passages per line; a line can have several live consists.

static func right(d:Vector2)->Vector2:return Vector2(-d.y,d.x)
func build(city):
 crossings.clear();approaches.clear();props.clear();bars.clear();passages.clear()
 for route:Dictionary in city.transit_routes:
  if route.kind!="rail":continue
  for road_index in range(city.roads.size()):
   var road:Dictionary=city.roads[road_index]
   if road.kind!="local":continue
   for i in range(1,road.points.size()):
    var a:Vector2=road.points[i-1];var b:Vector2=road.points[i]
    for j in range(1,route.points.size()):
     var c:Vector2=route.points[j-1];var d:Vector2=route.points[j]
     var hit:Variant=Paths.intersection(a,b,c,d)
     if hit==null or absf(Height.height_at(road,hit))>Height.EPS or absf(Height.height_at(route,hit))>Height.EPS:continue
     var road_axis:=a.direction_to(b);var rail_axis:=c.direction_to(d)
     if absf(road_axis.cross(rail_axis))<.001:continue
     var id:="x:%s:%s"%[road.parcel_id,Paths.key(hit)]
     if crossings.has(id):
      if route.id not in crossings[id].hosts:crossings[id].hosts.append(route.id)
      continue
     var p:Vector2=hit*4
     crossings[id]={"point":p,"axis":road_axis,"rail":rail_axis,"width":Profile.asphalt_width(road)*4,"hosts":[route.id]}
     for sign_dir:int in [1,-1]:
      if Profile.direction_count(road,sign_dir)==0:continue
      var axis:=road_axis*sign_dir;var side:=right(axis);var edge:=Profile.asphalt_edges(road)*4
      var outer:float=edge.y if sign_dir==1 else -edge.x
      var width:=outer-Profile.median_offset(road)*4*sign_dir if Profile.has_median(road) else edge.y-edge.x
      # Place the entire bar clear of the ballast even at an oblique intersection.
      var sine:=absf(axis.cross(rail_axis));var skew:=side.cross(rail_axis)/axis.cross(rail_axis)
      var back:=5.3/sine+maxf(outer*skew,(outer-width)*skew)
      var base:=p-axis*back+side*(outer+.5)
      var stop_edge:=base-side*.5-axis*.5
      bars.append({"id":id,"a":stop_edge,"b":stop_edge-side*width,"direction":axis,"road":road_index})
      var count:=2 if width>8 else 1
      for k in range(count):
       # Median-side pole faces traffic too; its arm reaches toward the outside.
       var inner:=k==1
       var pos:=base-side*(width+.5) if inner else base
       props.append({"id":id,"kind":"rail-crossing-signal-01","point":pos,"face":-axis,"arm":side if inner else -side,"length":width/count,"mirror":inner})
 for junction:Dictionary in city.junctions:
  if absf(junction.get("height_m",0.0))>Height.EPS or not junction.arms.any(func(a):return a.kind=="local" and a.lanes>=4):continue
  var axes:Array[Vector2]=[]
  for arm:Dictionary in junction.arms:
   var dir:Vector2=arm.direction;var group:=-1
   for k in range(axes.size()):
    if absf(axes[k].dot(dir))>.94:group=k;break
   if group<0:group=axes.size();axes.append(dir)
   var id:="j:%s:%d"%[junction.key,junction.arms.find(arm)]
   approaches[id]={"group":group,"junction":junction.key}
   var at:=Paths.crosswalk_distance(junction,arm)
   var n:=right(Paths.paint_tangent(arm,at));var edges:=Profile.asphalt_edges(arm)*4
   var shapes:=Paths.crosswalk_shapes(arm,at)
   if not shapes.is_empty() and Paths.marker_slot_clear(junction,arm,Paths.crosswalk_band(shapes)):
    var p:=Paths.sample(arm.points,at)*4
    for s:int in [-1,1]:props.append({"kind":"ped-signal-01","id":id,"point":p+n*(edges.y+.5 if s==1 else edges.x-.5),"face":-n*s})
   var line:=Paths.sample(arm.points,Paths.stop_line_distance(junction,arm))*4
   bars.append({"id":id,"a":line+n*(edges.x-.1),"b":line+n*(edges.y+.1),"direction":-dir,"junction":junction.key})
  for id:String in approaches:
   if approaches[id].junction==junction.key:approaches[id].groups=axes.size()

## Cache actual traversal chainages, including both offset tracks and turnback legs.
func index_plan(id:int,plan:Dictionary,half_length:float):
 if not plan.get("ok",false) or plan.kind=="metro":return
 var base:=0.0
 for leg:Dictionary in plan.get("legs",[plan]):
  for i in range(1,leg.points.size()):
   var a:Vector2=leg.points[i-1];var b:Vector2=leg.points[i];var heading:=a.direction_to(b)
   for key:String in crossings:
    var x:Dictionary=crossings[key]
    if leg.routes[i-1] not in x.hosts:continue
    var p:Vector2=x.point;var axis:Vector2=x.axis
    var hit:Variant=Paths.intersection(a,b,p-axis*16,p+axis*16)
    if hit==null:continue
    var distance:float=base+leg.distances[i-1]+a.distance_to(hit)
    var extent:=half_length+(float(x.width)*.5+1.5)/maxf(.001,absf(heading.cross(axis)))
    if not passages.has(id):passages[id]=[]
    passages[id].append({"id":key,"at":distance,"extent":extent})
  base+=float(leg.length)

func step(state:Dictionary,dt:float,config:Dictionary):
 var old:Dictionary=state.get("street_controls",{});var active:Dictionary={};var now:float=state.seconds
 for consist_id:int in state.trains:
  var train:Dictionary=state.trains[consist_id]
  var line_id:int=train.get("line_id",consist_id)
  if not passages.has(line_id) or train.visible.is_empty() or train.get("restart",false):continue
  var at_origin:bool=train.get("departure_pending",false)
  var release:float=train.dwell_until
  if at_origin:release=maxf(release,Dispatch.rail_slot_time(train,state.get("lines",{}).get(line_id,{})))
  for pass_:Dictionary in passages[line_id]:
   var lap:float=train.plan.length;var gap:=fposmod(pass_.at-train.distance,lap)
   var extent:float=pass_.extent
   if gap<=extent or lap-gap<=extent:active[pass_.id]=true;continue
   # A clear crossing on the first approach needs one full warning before the
   # scheduled departure. Distant crossings still wait for the moving train.
   if at_origin and release-now>WARNING_LEAD:continue
   var t:=WARNING_LEAD if at_origin else maxf(0,WARNING_LEAD-maxf(0,release-now))
   var speed:float=train.speed;var vmax:float=config[train.kind+"_speed_mps"]
   var accel:float=config.rail_acceleration_mps2;var up:=clampf((vmax-speed)/accel,0,t)
   var reach:=speed*up+.5*accel*up*up+vmax*(t-up)
   if gap-extent<=minf(reach,train.target-train.distance):active[pass_.id]=true
 # A consist frozen by an invalid route still occupies the roadway until actually removed.
 for train:Dictionary in state.trains.values():
  if not train.get("restart",false):continue
  for pose:Dictionary in train.visible:
   for key:String in crossings:
    var x:Dictionary=crossings[key];var displacement:Vector2=pose.position-x.point
    if pose.get("route_id",-1) in x.hosts and absf(displacement.cross(x.axis))<=x.width*.5+pose.length_m*.5 and absf(displacement.cross(x.rail))<4:active[key]=true
 var controls:Dictionary={}
 for key:String in crossings:
  var prev:Dictionary=old.get(key,{});var raised:float=prev.get("raised",1.0);var start:float=prev.get("since",now)
  if active.has(key):
   if not prev.get("stop",false):start=now
   if now-start>=WARN_ONLY or raised<1:raised=move_toward(raised,0.0,dt/ARM_TIME)
  else:raised=move_toward(raised,1.0,dt/ARM_TIME)
  var stop:=active.has(key) or raised<1.0
  controls[key]={"stop":stop,"raised":raised,"since":start if stop else 0.0,"closing":active.has(key)}
 for key:String in approaches:
  var arm:Dictionary=approaches[key];var slot:=GREEN+CHANGE
  var cycle:=slot*float(arm.groups);var phase:=fposmod(now-arm.group*slot,cycle)
  var red:=phase>=GREEN+3
  controls[key]={"stop":phase>=GREEN,"vehicle_red":red,"red_remaining":cycle-phase if red else 0.0}
 state.street_controls=controls

## Resolve to the actual lane curve, not to centerline chainage or a guessed lane ID.
func bind(network)->Dictionary:
 var result:Dictionary={}
 for lane:Dictionary in network.lanes:
  if lane.get("road",-1)<0:continue
  for bar:Dictionary in bars:
   if bar.has("road") and lane.road!=bar.road:continue
   if bar.has("junction") and lane.get("end_node","")!=bar.junction:continue
   var p:Vector2=(bar.a+bar.b)*.5
   var curve:Curve3D=lane.curve
   var progress:=curve.get_closest_offset(Vector3(p.x,0,p.y));var q:Vector2=network.sample(lane.id,progress)
   var hit:=Geometry2D.get_closest_point_to_segment(q,bar.a,bar.b)
   # Trimmed junction lanes may end before their painted stop bar; their end is
   # the existing reservation boundary. Pocket spurs must not inherit distant bars.
   var tolerance:=3.0 if bar.has("junction") else .5
   if hit.distance_to(q)>tolerance or network.tangent(lane.id,progress).dot(bar.direction)<.7:continue
   progress=curve.get_closest_offset(Vector3(hit.x,0,hit.y))
   if not result.has(lane.id):result[lane.id]=[]
   result[lane.id].append({"id":bar.id,"progress":progress})
 return result
static func apply(sim,bindings:Dictionary,controls:Dictionary):
 sim.street_stops.clear()
 for lane_id:Variant in bindings:
  for bar:Dictionary in bindings[lane_id]:
   if not controls.get(bar.id,{}).get("stop",false):continue
   if not sim.street_stops.has(lane_id):sim.street_stops[lane_id]=[]
   sim.street_stops[lane_id].append(bar.progress)
