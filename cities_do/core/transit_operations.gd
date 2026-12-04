extends RefCounted
## Worker-only fixed-step operations. Persisted state contains primitives, not Curve/scene objects.
const Planner=preload("res://core/transit_line_planner.gd")
const Crossover=preload("res://core/terminal_crossover.gd")
const RoadProfile=preload("res://core/road_profile.gd")
const RoadHeight=preload("res://core/road_height.gd")
const Junctions=preload("res://core/road_junctions.gd")
const Dispatch = preload("res://core/dispatch_curve.gd")
const Clock = preload("res://core/city_clock.gd")
const STEP:=1.0/30.0
var config:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://core/transit_operation_config.json"))
var signature:int=0
var plans:Dictionary={}
var conflict_zones:Array=[]
var short_turnbacks:Dictionary={}
var street=preload("res://core/street_controls.gd").new()
var bus_bindings:Dictionary={}
var street_timeline:Array=[]
func rebuild(city):
 var key:int=hash([city.transit_routes,city.roads,city.public_facilities.lots,city.transit_lines])
 if key==signature:return
 signature=key;plans.clear()
 street.build(city);bus_bindings.clear()
 conflict_zones.clear();short_turnbacks.clear()
 var zones:Dictionary={}
 for x:Dictionary in Crossover.owned(city).values():
  var zone:=Crossover.conflict_zone(x)
  zones[x.key]=zone;conflict_zones.append(zone)
 for line:Dictionary in city.transit_lines:
  if line.kind=="bus":continue
  var plan:=Planner.new().rail_plan(city,line);plans[line.id]=plan
  var half_length:=0.0
  for car:Array in consist(line.kind):half_length+=float(car[1])*.5
  street.index_plan(line.id,plan,half_length)
  if plan.get("turnback",false):
   var block:=_short_turnback(plan,line.kind,zones)
   if not block.is_empty():short_turnbacks[line.id]=block

# If neither directed track fits a whole train between the two exclusive X
# zones, opposing trains can't pass: each rear would hold the other's exit.
# Keep that terminal pair single-occupancy rather than spawning a gridlock.
static func _short_turnback(plan:Dictionary,kind:String,zones:Dictionary)->String:
 var ports:Array[String]=[]
 for pair:Array in plan.terminal_ports:ports.append("%d:%d"%[pair[0],pair[1]])
 if not zones.has(ports[0]) or not zones.has(ports[1]):return "" # No committed pair in a draft.
 var length:=2.0 # body() adds one metre beyond each nose
 for car:Array in consist(kind):length+=float(car[1])
 for i in range(2):
  var leg:Dictionary=plan.legs[i]
  var departure:=_protected_span(leg,zones[ports[i]].polygon)
  var arrival:=_protected_span(leg,zones[ports[1-i]].polygon)
  if arrival.x-departure.y>=length:return ""
 ports.sort();return "|".join(ports)

# Entry and exit chainages of a crossover on one actual offset rail.
static func _protected_span(leg:Dictionary,polygon:PackedVector2Array)->Vector2:
 var span:=Vector2(INF,-INF)
 for i in range(1,leg.points.size()):
  var a:Vector2=leg.points[i-1];var b:Vector2=leg.points[i]
  for j in polygon.size():
   var p:Variant=Geometry2D.segment_intersects_segment(a,b,polygon[j-1],polygon[j])
   if p!=null:
    var s:float=leg.distances[i-1]+a.distance_to(p)
    span.x=minf(span.x,s);span.y=maxf(span.y,s)
 return span

func advance(city,seconds:float):
 if seconds<=0 or not is_finite(seconds):return
 rebuild(city)
 var state:Dictionary=city.transit_state
 var accumulator:float=state.get("accumulator",0.0)+seconds
 street_timeline.clear()
 var sample_streets:bool=not street.bars.is_empty() and city.transit_lines.any(func(line):return line.kind=="bus")
 if sample_streets:street_timeline.append(state.get("street_controls",{}))
 var services:Array=[]
 if accumulator+.0000001>=STEP:services=_rail_services(city,state)
 var end_hour:=Dispatch.absolute_hour(city.clock)
 var seconds_into_hour:float=city.clock.game_seconds-end_hour*3600.0
 while accumulator+.0000001>=STEP:
  accumulator-=STEP
  state.seconds+=STEP
  # run_step has already credited this interval to the detached city's clock.
  # Sample each fixed step, not just the final hour of a worker publication.
  var hour:=end_hour
  if city._detached_worker:hour=maxi(0,end_hour+floori((seconds_into_hour-accumulator*Clock.SCALE+.0000001)/3600.0))
  for service:Dictionary in services:_step_service(service,state,hour)
  street.step(state,STEP,config)
  if sample_streets:street_timeline.append(state.street_controls)
 state.accumulator=accumulator
 state.visible=[]
 for train:Dictionary in state.trains.values():state.visible.append_array(train.visible.duplicate(true))
 advance_buses(city,seconds)

# Build transient membership once per accepted interval, in dispatch order.
# The primary always has the original positive line ID; extra keys come from
# a persistent, disjoint negative namespace. No shadow copies of live trains.
func _rail_services(city,state:Dictionary)->Array:
 var keep:Dictionary={};var groups:Dictionary={};var services:Array=[]
 for line:Dictionary in city.transit_lines:
  keep[line.id]=true
  if line.kind!="bus":groups[line.id]=[]
 for key:int in state.trains.keys():
  var train:Dictionary=state.trains[key]
  var owner:int=train.get("line_id",key) # pre-E6: one record keyed by line ID
  if not groups.has(owner):state.trains.erase(key);continue
  groups[owner].append(key);train.line_id=owner;train.consist_id=key
 for key:Variant in state.lines.keys():
  if not keep.has(key):state.lines.erase(key)
 for line:Dictionary in city.transit_lines:
  if line.kind=="bus":continue
  var plan:Dictionary=plans[line.id]
  var keys:Array=groups[line.id]
  var info:Dictionary=state.lines.get(line.id,{})
  var primary:Dictionary=state.trains.get(line.id,{})
  if not info.has("last_departure"):
   info.last_departure=primary.get("last_departure",-INF);info.departures=primary.get("departures",0)
  state.lines[line.id]=info
  for key:int in keys:_replan_train(state.trains[key],plan)
  if not plan.get("ok",false):info.status="blocked";continue
  var lap:=Dispatch.lap_seconds(line,plan,config)
  services.append({"line":line,"plan":plan,"keys":keys,"info":info,"lap":lap})
 return services

func _replan_train(train:Dictionary,plan:Dictionary):
 if not plan.get("ok",false):train.restart=true;return # Freeze in place until reconnected.
 if not train.get("restart",false) and train.plan==plan:return
 if train.get("restart",false) or route_changed(train.plan,plan):
  # Preserve the train object, load, IDs and history. All obsolete occupancies
  # are withdrawn before the first consist competes for its new start berth.
  train.merge({"distance":0.0,"speed":0.0,"next_stop":1,"target":float(plan.stops[1].distance),"departure_pending":true,"visible":[]},true)
  train.erase("restart")
 train.plan=plan

func _step_service(service:Dictionary,state:Dictionary,hour:int):
 var line:Dictionary=service.line;var info:Dictionary=service.info;var keys:Array=service.keys
 if info.get("dispatch_hour",-1)!=hour:
  info.dispatch_hour=hour
  var counts:=Dispatch.counts(line,Dispatch.maximum(service.lap,config))
  info.target_count=counts[posmod(hour,24)]
  # Old scripted scenarios may set an explicit single-consist timetable.
  # It does not override an hourly fleet request.
  info.custom_slots=float(line.headway_seconds)!=float(config.headway_seconds) and counts.max()==1
 info.headway_seconds=float(service.lap)/int(info.target_count)
 var status:="waiting"
 var origin_taken:=false
 for i in range(keys.size()-1,-1,-1):
  var train:Dictionary=state.trains[keys[i]]
  # Newest surplus services finish their lap; never remove a moving train,
  # or a train dwelling at an intermediate stop. A renewed peak cancels this.
  if i>=int(info.target_count) and train.departure_pending:
   state.trains.erase(keys[i]);keys.remove_at(i)
 for key:int in keys:
  var train:Dictionary=state.trains[key]
  var outcome:=_step_train(train,service,state)
  if train.departure_pending:origin_taken=true
  if outcome=="running" or (outcome=="dwelling" and status!="running"):status=outcome
 # Approach the next slot in time to dwell. Never accrue 'missed slots' that
 # can depart together when a blocked berth becomes free.
 if keys.size()<int(info.target_count) and not origin_taken and state.seconds+line.dwell_seconds+.0000001>=info.last_departure+info.headway_seconds:
  var key:int=line.id if keys.is_empty() else -int(state.get("next_rail_consist_id",1))
  var train:={"line_id":line.id,"consist_id":key,"plan":service.plan,"distance":0.0,"speed":0.0,"next_stop":1,"target":float(service.plan.stops[1].distance),"departures":0,"departure_pending":true,"last_departure":-INF,"kind":line.kind,"visible":[]}
  if _place_at_origin(train,service,state,false):
   keys.append(key);state.trains[key]=train
   if key<0:state.next_rail_consist_id=1-key
   if status!="running":status="dwelling"
 info.status=status
 info.active_count=keys.size()

func _place_at_origin(train:Dictionary,service:Dictionary,state:Dictionary,reset:bool)->bool:
 if short_turnbacks.has(train.line_id):
  for other:Dictionary in state.trains.values():
   if other.consist_id!=train.consist_id and not other.visible.is_empty() and short_turnbacks.get(other.line_id,"")==short_turnbacks[train.line_id]:return false
 var initial:=poses(train.consist_id,train)
 if not clear(initial,state.trains,train.consist_id,conflict_zones):return false
 train.visible=initial
 _start_dwell(train,service,state.seconds,reset)
 return true

func _start_dwell(train:Dictionary,service:Dictionary,now:float,terminal_slot:bool):
 train.dwell_until=now+service.line.dwell_seconds
 if terminal_slot and service.info.custom_slots:
  var interval:float=service.line.headway_seconds
  train.dwell_until=maxf(train.dwell_until,ceil(now/interval)*interval)

func _step_train(train:Dictionary,service:Dictionary,state:Dictionary)->String:
 var plan:Dictionary=service.plan;var info:Dictionary=service.info
 if train.visible.is_empty() and not _place_at_origin(train,service,state,true):return "waiting"
 if state.seconds<train.dwell_until:return "dwelling"
 # A legacy one-train timetable is already gated by its explicit departure
 # slots in _start_dwell; do not add an entire circuit after a route edit.
 if train.departure_pending and not info.custom_slots and state.seconds+.0000001<info.last_departure+info.headway_seconds:return "dwelling"
 var remaining:float=train.target-train.distance
 if remaining<.0001:
  train.speed=0.0;train.next_stop=(train.next_stop+1)%plan.stops.size()
  var lap:float=floor(train.distance/plan.length)
  train.target=lap*plan.length+float(plan.stops[train.next_stop].distance)
  if train.target<=train.distance+.001:train.target+=plan.length
  train.departure_pending=train.next_stop==1
  _start_dwell(train,service,state.seconds,train.departure_pending)
  return "dwelling"
 var target:float=minf(float(config[train.kind+"_speed_mps"]),sqrt(2*float(config.rail_braking_mps2)*remaining))
 var speed:float=move_toward(train.speed,target,float(config.rail_acceleration_mps2 if target>train.speed else config.rail_braking_mps2)*STEP)
 var old:float=train.distance
 train.distance+=minf(remaining,speed*STEP)
 var candidate:=poses(train.consist_id,train)
 if not clear(candidate,state.trains,train.consist_id,conflict_zones):
  train.distance=old;train.speed=0.0;return "waiting"
 train.visible=candidate;train.speed=speed
 if train.departure_pending and train.distance>old:
  train.departures+=1;train.last_departure=state.seconds;train.departure_pending=false
  info.departures+=1;info.last_departure=state.seconds
 return "running"
## Route change (user rule 2026-11-19, cities-claude definition): a line's route changed only when
## the line its consist runs (positions) or its stop order changed, or when its plan turns blocked or
## runs again. Track pieces split or merged under the same path (a branch laid on the line) are no
## change. advance() and the edit warning (main.gd guard_route_edit) both decide with this function.
const PATH_EPS:=0.01
static func route_changed(before:Dictionary,after:Dictionary)->bool:
 if before.get("ok",false)!=after.get("ok",false):return true
 if not after.get("ok",false):return false
 if str(before.get("kind",""))!=str(after.get("kind","")) or bool(before.get("turnback",false))!=bool(after.get("turnback",false)):return true
 if before.stops.size()!=after.stops.size():return true
 for i in range(before.stops.size()):
  if int(before.stops[i].id)!=int(after.stops[i].id) or absf(float(before.stops[i].distance)-float(after.stops[i].distance))>PATH_EPS:return true
 var a:Array=before.legs if before.get("turnback",false) else [before]
 var b:Array=after.legs if after.get("turnback",false) else [after]
 if a.size()!=b.size():return true
 for i in range(a.size()):
  var p:=corners(a[i].points);var q:=corners(b[i].points)
  if p.size()!=q.size():return true
  for k in range(p.size()):
   if p[k].distance_to(q[k])>PATH_EPS:return true
 return false
## The polyline without repeated points and without points on the straight run between neighbours.
static func corners(points:PackedVector2Array)->PackedVector2Array:
 var kept:=PackedVector2Array()
 for p:Vector2 in points:
  if not kept.is_empty() and kept[kept.size()-1].distance_to(p)<=PATH_EPS:continue
  if kept.size()>=2 and Geometry2D.get_closest_point_to_segment(kept[kept.size()-1],kept[kept.size()-2],p).distance_to(kept[kept.size()-1])<=PATH_EPS:kept[kept.size()-1]=p
  else:kept.append(p)
 return kept
## Plain copy of every input rail_plan reads, to plan an edit before it is applied.
static func draft(city)->Dictionary:
 return {"transit_routes":city.transit_routes.duplicate(),"transit_lines":city.transit_lines.duplicate(true),"public_facilities":{"lots":city.public_facilities.lots.duplicate()},"road_pavement":city.road_pavement,"junction_pavement":city.junction_pavement}
## Edit warning: IDs of the rail, metro and freight lines with a consist whose route changes when the
## city becomes `after` (a draft()).
static func reset_lines(city,after:Dictionary)->Array:
 var ids:Array=[]
 var occupied:Dictionary={}
 for key:int in city.transit_state.trains:
  var train:Dictionary=city.transit_state.trains[key]
  occupied[train.get("line_id",key)]=true
 var planner=Planner.new()
 for line:Dictionary in after.transit_lines:
  if line.kind=="bus" or not occupied.has(line.id):continue
  var before:Dictionary={}
  for row:Dictionary in city.transit_lines:
   if row.id==line.id:before=planner.rail_plan(city,row)
  if route_changed(before,planner.rail_plan(after,line)):ids.append(line.id)
 return ids
## The draft of a stop edit (same plan rules as update_transit_line). null when nothing would
## re-plan (bus, unchanged stops, unknown line) or the new stops are rejected.
static func line_edit_draft(city,id:int,stops:Array)->Variant:
 var after:=draft(city)
 for i in range(after.transit_lines.size()):
  var line:Dictionary=after.transit_lines[i]
  if line.id!=id:continue
  if line.kind=="bus" or line.stops==stops:return null
  var edited:Dictionary=line.duplicate(true);edited.stops=stops.duplicate()
  edited.erase("turnback");edited.erase("terminal_ports")
  if edited.kind in ["rail","metro"]:edited.allow_turnback=true
  if not Planner.new().rail_plan(after,edited).get("ok",false):return null
  after.transit_lines[i]=edited
  return after
 return null
var bus_network
var bus_simulation
var bus_key:int=0
var bus_sections:Array=[]
var checked_replacement:Array=[]
static func bus_topology_key(city)->int:
 return bus_topology_key_for(city.roads,city.public_facilities.lots)

static func bus_topology_key_for(roads_input:Array,lots:Array)->int:
 # Match TrafficNetwork/Junctions/Profile inputs and stable stop host lookup.
 # Preserve array order: lane IDs and curb branches are allocated in that order.
 var roads:Array=[]
 for road:Dictionary in roads_input:
  var inputs:Array=[road.parcel_id,road.points,road.kind,road.lanes,road.width,road.get("major_side",1)]
  var direction:=RoadProfile.travel_direction(road)
  # A two-way checkpoint predating E4a must still have the same key.
  if direction!=0:inputs.append(direction)
  roads.append(inputs)
 var stops:Array=[]
 for lot:Dictionary in lots:
  if lot.get("public_asset_id","")!="bus-stop-01":continue
  # All bus stops matter, not only scheduled ones: each can split the lane graph.
  # Include invalid bindings too so loss/restoration of a host remains detectable.
  stops.append([lot.id,lot.get("front_road_id",-1),lot.get("road_direction",0),lot.position,lot.front_direction])
 return hash([roads,stops])

func ensure_bus_network(city,key:int):
 if bus_network!=null and key==bus_key:return
 bus_network=preload("res://core/scheduled_bus_network.gd").new();bus_network.build_city(city);bus_key=key
 bus_simulation=preload("res://core/scheduled_bus_simulation.gd").new(bus_network)
 bus_sections=[]

func prepare_bus_provenance(city,world:Dictionary):
 # Call before replacing either array. Legacy lane IDs can only be decoded on
 # the graph that produced them, not on the edited world or from the last pose.
 if not world.has("roads") and not world.has("public_lots"):return
 var saved:Dictionary=city.transit_state.bus
 if not saved.has("topology_key"):return
 var paths:Dictionary=saved.get("route_paths",{})
 var missing:Array=saved.get("vehicles",[]).filter(func(vehicle):return not paths.has(vehicle.id))
 if missing.is_empty():return
 var key:int=bus_topology_key(city)
 if saved.topology_key!=key or bus_topology_key_for(world.get("roads",city.roads),world.get("public_lots",city.public_facilities.lots))==key:return
 ensure_bus_network(city,key)
 if not bus_network.errors.is_empty():return
 for vehicle:Dictionary in missing:
  var route:Array=vehicle.route
  if route.is_empty() or not route.all(func(id):return id is int and id>=0 and id<bus_network.lanes.size()):continue
  paths[vehicle.id]=bus_route_paths(city.roads,route)
 # Persist through a demolition-only freeze and a subsequent save/reload.
 if not paths.is_empty():saved.route_paths=paths

func bus_route_paths(roads:Array,route:Array)->Array:
 # Save directed at-grade centreline sections, not unstable lane IDs or offset curves.
 # This evidence also survives a checkpoint with the road already demolished.
 if bus_sections.is_empty():bus_sections=Junctions.analyze(roads).sections
 var paths:Array=[];var seen:Dictionary={}
 for id:int in route:
  var lane:Dictionary=bus_network.lanes[id]
  if lane.road<0 or seen.has(Vector2i(lane.section,lane.direction)):continue
  seen[Vector2i(lane.section,lane.direction)]=true
  var road:Dictionary=roads[lane.road];var points:PackedVector2Array=bus_sections[lane.section].points
  if lane.direction<0:points=points.duplicate();points.reverse()
  if not RoadHeight.off_ground(road):paths.append(points);continue
  for i in range(1,points.size()):
   if absf(RoadHeight.height_at(road,points[i-1]))<=RoadHeight.EPS and absf(RoadHeight.height_at(road,points[i]))<=RoadHeight.EPS:
    paths.append(PackedVector2Array([points[i-1],points[i]]))
 return paths

static func opposes_path(paths:Array,a:Vector2,b:Vector2)->bool:
 var flow:=b-a;var length:=flow.length()
 if length<=Junctions.EPS:return false
 var axis:=flow/length
 for points:PackedVector2Array in paths:
  for i in range(1,points.size()):
   var first:=points[i-1]-a;var last:=points[i]-a
   if absf(axis.cross(first))>Junctions.EPS or absf(axis.cross(last))>Junctions.EPS:continue
   # Positive overlap, not a crossing or a shared endpoint. Chainage is reversed.
   if minf(length,axis.dot(first))-maxf(0.0,axis.dot(last))>Junctions.EPS:return true
 return false

static func retire_wrong_way_buses(city,saved:Dictionary):
 var paths:Dictionary=saved.get("route_paths",{})
 if paths.is_empty():return # Already frozen legacy checkpoints may have lost their original graph.
 var retired:Dictionary={}
 for road:Dictionary in city.roads:
  var direction:=RoadProfile.travel_direction(road)
  if direction==0 or RoadHeight.off_ground(road):continue
  for i in range(1,road.points.size()):
   var a:Vector2=road.points[i-1 if direction>0 else i];var b:Vector2=road.points[i if direction>0 else i-1]
   for vehicle:Dictionary in saved.vehicles:
    if not retired.has(vehicle.id) and opposes_path(paths.get(vehicle.id,[]),a,b):retired[vehicle.id]=true
 if retired.is_empty():return
 remove_saved_buses(saved,retired)
 # Commuting plans are evaluated before operations; recheck on the next accepted tick.
 city._commuting_generation+=1

static func remove_saved_buses(saved:Dictionary,retired:Dictionary):
 # Occupied itineraries can differ even on one line after a stop edit.
 var pose_ids:Dictionary={};var emptied:Dictionary={}
 for vehicle:Dictionary in saved.vehicles:
  if not retired.has(vehicle.id):continue
  pose_ids["bus:%d"%vehicle.id]=true
  emptied[vehicle.line_id]=true
  saved.get("route_paths",{}).erase(vehicle.id)
  if saved.get("dispatch",{}).has(vehicle.line_id):
   var timetable:Dictionary=saved.dispatch[vehicle.line_id]
   timetable.retired_departures+=vehicle.departures;timetable.retired_stops+=vehicle.stops_served
 saved.vehicles=saved.vehicles.filter(func(vehicle):return not retired.has(vehicle.id))
 for vehicle:Dictionary in saved.vehicles:emptied.erase(vehicle.line_id)
 # A forced reroute with no surviving vehicle starts a fresh departure phase,
 # not a headway hold inherited from a bus that can no longer run here.
 for id:int in emptied:
  if saved.get("dispatch",{}).has(id):saved.dispatch[id].last_departure=-1.0
 saved.visible=saved.get("visible",[]).filter(func(pose):return not pose_ids.has(pose.id))
 for junction:Variant in saved.get("reservations",{}).keys():
  if retired.has(saved.reservations[junction]):saved.reservations.erase(junction)
 for request:String in saved.get("waiting",{}).keys():
  if retired.has(int(request.get_slice(":",0))):saved.waiting.erase(request)

# Bus and rail may retain different fractional remainders after a topology freeze.
# Look up the latest rail sample at or before this scheduled bus step (0 = prior state).
func _apply_bus_sample(seconds_left:float,rail_remainder:float):
 var later:=maxi(0,ceili((seconds_left-rail_remainder-0.0000001)/STEP))
 var index:=maxi(0,street_timeline.size()-1-later)
 street.apply(bus_simulation,bus_bindings,street_timeline[index])

func advance_buses(city,seconds:float):
 var state:Dictionary=city.transit_state
 var lines:Array=city.transit_lines.filter(func(line):return line.kind=="bus")
 var ids:Array=lines.map(func(line):return line.id)
 var saved:Dictionary=state.bus
 var removed:Dictionary={}
 for vehicle:Dictionary in saved.get("vehicles",[]):
  if vehicle.line_id not in ids:removed[vehicle.id]=true
 if not removed.is_empty():remove_saved_buses(saved,removed)
 for id:int in saved.get("dispatch",{}).keys():
  if id not in ids:saved.dispatch.erase(id)
 var key:int=bus_topology_key(city)
 var saved_key:int=saved.get("topology_key",key)
 if saved_key!=key:
  if not saved.get("vehicles",[]).is_empty() and checked_replacement!=[saved_key,key]:
   retire_wrong_way_buses(city,saved)
   checked_replacement=[saved_key,key]
  if not saved.get("vehicles",[]).is_empty():
   for line:Dictionary in lines:state.lines[line.id]={"status":"blocked"}
   var retained:Array=saved.get("visible",[]).filter(func(pose):return pose.line_id in ids)
   state.visible.append_array(retained.duplicate(true));return
  # IDs are only valid on the previous graph. Keep the schedule clock and next vehicle ID.
  saved=saved.duplicate();saved.reservations={};saved.waiting={};saved.signals={}
 checked_replacement=[]
 ensure_bus_network(city,key)
 bus_simulation.restore(saved)
 # Purge deleted line reservations as well as body occupancy.
 var vehicle_ids:Array=bus_simulation.vehicles.map(func(vehicle):return vehicle.id)
 for junction:Variant in bus_simulation.reservations.keys():
  if not bus_simulation.reservations[junction] in vehicle_ids:bus_simulation.reservations.erase(junction)
 for line:Dictionary in lines:
  var plan:Dictionary=bus_network.line_plan(line.stops)
  if not plan.ok:state.lines[line.id]={"status":"blocked"};continue
  bus_simulation.configure_service(city,line,plan,config)
  state.lines[line.id]={"status":"waiting","departures":0,"stops_served":0}
 if street_timeline.is_empty():
  bus_simulation.street_stops.clear();bus_simulation.advance_service_clock(city,seconds)
 else:
  if bus_bindings.is_empty():bus_bindings=street.bind(bus_network)
  bus_simulation.advance_service_clock(city,seconds,_apply_bus_sample.bind(state.accumulator))
 for id:int in bus_simulation.services:
  var timetable:Dictionary=bus_simulation.dispatch[id]
  state.lines[id].departures=timetable.retired_departures
  state.lines[id].stops_served=timetable.retired_stops
 var visible:Array=[];var paths:Dictionary={};var previous_paths:Dictionary=saved.get("route_paths",{})
 for vehicle:Dictionary in bus_simulation.vehicles:
  # Fill missing provenance on the first unchanged tick of a legacy checkpoint.
  paths[vehicle.id]=previous_paths[vehicle.id] if previous_paths.has(vehicle.id) else bus_route_paths(city.roads,vehicle.route)
  var pose:Dictionary={"id":"bus:%d"%vehicle.id,"line_id":vehicle.line_id,"asset_id":vehicle.asset_id,"position":bus_simulation.position(vehicle),"heading":bus_simulation.heading(vehicle),"height_m":0.0,"kind":"bus","length_m":vehicle.length,"width_m":2.5}
  visible.append(pose)
  var summary:Dictionary=state.lines[vehicle.line_id]
  if summary.status!="blocked":
   summary.departures+=vehicle.departures;summary.stops_served+=vehicle.stops_served
   if summary.status!="running":summary.status="dwelling" if vehicle.at_stop else "running"
 state.bus=bus_simulation.checkpoint();state.bus.topology_key=key;state.bus.visible=visible
 if not paths.is_empty():state.bus.route_paths=paths
 state.visible.append_array(visible.duplicate(true))
static func consist(kind:String)->Array:
 if kind=="metro":return [["subway-car-01",16.0],["subway-car-01",16.0],["subway-car-01",16.0],["subway-car-01",16.0]]
 if kind=="freight":return [["train-loco-freight-01",10.0],["train-flatcar-01",8.0],["train-flatcar-01",8.0]]
 return [["train-express-cab-01",5.5],["train-express-car-01",4.75],["train-express-car-01",4.75],["train-express-car-01",4.75],["train-express-car-01",4.75],["train-express-cab-01",5.5]]
static func poses(id:int,train:Dictionary)->Array:
 var cars:Array=consist(train.kind);var length:=0.0
 for car:Array in cars:length+=car[1]
 var offset:float=length/2;var result:Array=[]
 var leg:Dictionary=train.plan
 var position:float=train.distance
 var is_turnback:bool=train.plan.get("turnback",false)
 var reversed:=false
 if is_turnback:
  var phase:=fposmod(position,float(train.plan.length))
  var forward:Dictionary=train.plan.legs[0]
  reversed=phase>=forward.length
  leg=train.plan.legs[int(reversed)]
  position=phase-float(forward.length) if reversed else phase
 var line_id:int=train.get("line_id",id)
 if train.kind=="rail":return express_poses(id,cars,leg,position,is_turnback,reversed,line_id)
 for i in range(cars.size()):
  var car:Array=cars[i]
  var car_offset:=offset-float(car[1])/2
  var pose:=Planner.sample_leg(leg,position+(-car_offset if reversed else car_offset)) if is_turnback else Planner.sample(leg,position+car_offset)
  pose.merge({"id":"%d:%d"%[id,i],"line_id":line_id,"consist_id":id,"asset_id":car[0],"length_m":car[1],"width_m":3.0,"kind":train.kind,"height_m":-12.7 if train.kind=="metro" else 0.0})
  result.append(pose);offset-=float(car[1])
  if train.kind=="freight" and i==1:
   var cargo:Dictionary=pose.duplicate(true);cargo.id=str(pose.id)+":cargo";cargo.asset_id="container-20ft-01";cargo.height_m=1.2;cargo.cargo=true;result.append(cargo)
 return result
## The middle coupling is the timetable reference: a straight 32 m platform
## leaves 1 m beyond each nose. Work outwards so adjacent rigid cars share
## a contact even on bends. A reversal changes travel, never a car's identity.
static func express_poses(id:int,cars:Array,leg:Dictionary,position:float,open:bool,reversed:bool,line_id:int)->Array:
 var result:Array=[];result.resize(cars.size())
 for half:int in [1,-1]:
  var chainage:=position
  var contact:Vector2=(Planner.sample_leg(leg,chainage) if open else Planner.sample(leg,chainage)).position
  var direction:int=-half if reversed else half
  for i:int in (range(2,-1,-1) if half==1 else range(3,6)):
   var car:Array=cars[i];var pitch:float=car[1]
   var step:=pitch;var end:Vector2
   # Arc length is at least the chord. Close the small chord deficit, also
   # at track-piece seams. The straight case needs only one sample.
   for iteration in range(12):
    var s:=chainage+direction*step
    end=(Planner.sample_leg(leg,s) if open else Planner.sample(leg,s)).position
    var missing:=pitch-contact.distance_to(end)
    if absf(missing)<.0001 or iteration==11:break
    step+=missing
   var mid:=chainage+direction*step*.5
   var pose:=Planner.sample_leg(leg,mid) if open else Planner.sample(leg,mid)
   var forward:=contact.direction_to(end)*half
   pose.position=(contact+end)*.5;pose.heading=-forward if i==cars.size()-1 else forward
   pose.merge({"id":"%d:%d"%[id,i],"line_id":line_id,"consist_id":id,"asset_id":car[0],"length_m":pitch,"width_m":3.0,"kind":"rail","height_m":0.0})
   result[i]=pose;contact=end;chainage+=direction*step
 return result
static func body(pose:Dictionary)->PackedVector2Array:
 var along:Vector2=pose.heading*(float(pose.length_m)/2+1.0)
 var side:=Vector2(-pose.heading.y,pose.heading.x)*float(pose.width_m)/2
 var p:Vector2=pose.position
 return PackedVector2Array([p-along-side,p+along-side,p+along+side,p-along+side])
static func clear(candidate:Array,trains:Dictionary,own:int,zones:Array=[])->bool:
 var claimed:Array=[]
 for zone:Dictionary in zones:
  if _occupies_zone(candidate,zone):claimed.append(zone)
 for id:Variant in trains:
  if id==own:continue
  for zone:Dictionary in claimed:
   if _occupies_zone(trains[id].visible,zone):return false
  for other:Dictionary in trains[id].visible:
   if other.get("cargo",false):continue
   for pose:Dictionary in candidate:
    if pose.get("cargo",false) or absf(float(pose.height_m)-float(other.height_m))>2:continue
    if pose.position.distance_to(other.position)>(pose.length_m+other.length_m)/2+4:continue
    if not Geometry2D.intersect_polygons(body(pose),body(other)).is_empty():return false
 return true
static func _occupies_zone(poses:Array,zone:Dictionary)->bool:
 for pose:Dictionary in poses:
  if pose.get("cargo",false) or (pose.kind=="metro")!=(zone.kind=="metro"):continue
  if pose.position.distance_squared_to(zone.center)>pow(float(pose.length_m)/2+10,2):continue
  if not Geometry2D.intersect_polygons(body(pose),zone.polygon).is_empty():return true
 return false
