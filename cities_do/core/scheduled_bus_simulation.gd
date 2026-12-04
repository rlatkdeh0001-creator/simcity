extends "res://core/traffic_simulation.gd"
## Scheduled buses add body collision protection to ordinary ACC and reservations.
var _proposed_entries:Array[int]=[]
# Primitive per-line timetable survives a worker restart. Plans/assets and live
# inventory counts are derived on the current graph, never saved as resources.
const DispatchCurve=preload("res://core/dispatch_curve.gd")
const Clock=preload("res://core/city_clock.gd")
var dispatch:Dictionary={}
var services:Dictionary={}
var _bus_asset:Dictionary={}
var _end_game_seconds:=-1.0
var _prepared_hour:=-1
var _street_sample:=Callable()

func configure_service(city,line:Dictionary,plan:Dictionary,config:Dictionary):
 if _bus_asset.is_empty():
  for item:Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://assets/vehicles/catalog.json")).vehicles:
   if item.id=="bus-city-01":_bus_asset=item.duplicate(true);break
 _bus_asset.max_speed=config.bus_speed_mps
 var timetable:Dictionary=dispatch.get(line.id,{"last_departure":-1.0,"retired_departures":0,"retired_stops":0})
 dispatch[line.id]=timetable
 var lap:=DispatchCurve.lap_seconds(line,plan,config,network)
 services[line.id]={"line":line,"plan":plan,"lap":lap,"curve":DispatchCurve.counts(line,DispatchCurve.maximum(lap,config)),"count":0,"interval":lap,"surplus":{}}
 if not city._detached_worker:_prepare_hour(line.id,DispatchCurve.absolute_hour(city.clock))

func _prepare_hour(id:int,hour:int):
 var service:Dictionary=services[id];var timetable:Dictionary=dispatch[id]
 if timetable.get("hour",-1)!=hour:
  timetable.hour=hour;timetable.target=service.curve[posmod(hour,24)]
 var count:=0;var surplus:Dictionary={}
 for vehicle:Dictionary in vehicles:
  if vehicle.get("line_id",-1)!=id:continue
  count+=1
  if count>timetable.target:surplus[vehicle.id]=true # Stable insertion order: keep the incumbents.
  # Seed a legacy checkpoint's dispatch history from its occupied bus.
  timetable.last_departure=maxf(timetable.last_departure,vehicle.last_departure)
 service.count=count;service.surplus=surplus;service.interval=service.lap/timetable.target

func advance_service_clock(city,seconds:float,street_sample:=Callable()):
 # The detached worker has already advanced the clock to the END of the interval.
 # Substeps before a new hour keep its predecessor's target and berth occupancy.
 _prepared_hour=-1
 _street_sample=street_sample
 _end_game_seconds=city.clock.game_seconds if city._detached_worker else -1.0
 update(seconds)
 _end_game_seconds=-1.0
 _street_sample=Callable()

func _admit_buses():
 for id:int in services:
  var service:Dictionary=services[id];var timetable:Dictionary=dispatch[id]
  if service.count>=timetable.target:continue
  # Allow initial dwell before the departure slot, but never catch up a backlog
  # of missed slots. All origins still go through the real traffic spawn guard.
  if service.count>0 and (timetable.last_departure<0 or elapsed+service.line.dwell_seconds+0.0000001<timetable.last_departure+service.interval):continue
  if not spawn_line(_bus_asset,service.plan,service.line).is_empty():service.count+=1
func footprint(vehicle:Dictionary)->PackedVector2Array:
 var p:Vector2=position(vehicle);var h:Vector2=heading(vehicle)
 var a:Vector2=h*(float(vehicle.length)/2+.05);var b:=Vector2(-h.y,h.x)*(float(vehicle.get("width",2.5))/2+.025)
 return PackedVector2Array([p-a-b,p+a-b,p+a+b,p-a+b])
func overlaps(a:Dictionary,b:Dictionary)->bool:
 if position(a).distance_to(position(b))>(a.length+b.length)/2+4:return false
 return not Geometry2D.intersect_polygons(footprint(a),footprint(b)).is_empty()
func spawn(asset:Dictionary,route:Array,progress:float=0.0,loop:bool=false)->Dictionary:
 if route.is_empty():return {}
 var candidate:Dictionary={"lane":route[0],"progress":progress,"length":float(asset.length_m),"width":float(asset.get("width_m",2.5))}
 for other:Dictionary in vehicles:
  if _blocks_pair_exit(candidate,other) or overlaps(candidate,other):return {}
 var result:Dictionary=super.spawn(asset,route,progress,loop)
 if not result.is_empty():result.width=candidate.width
 return result
func _blocks_pair_exit(candidate:Dictionary,owner:Dictionary)->bool:
 if not owner.has("short_pair"):return false
 var pair:Dictionary=owner.short_pair
 if reservations.get(pair.second,-1)!=owner.id:return false
 if _short_pair_step(owner,pair)>=4 and not _rear_clearing(owner,pair.second):return false
 var exit_id:int=owner.route[(int(pair.approach)+4)%owner.route.size()]
 # Match the exit-room test at grant time. A newly dispatched body's rear
 # must leave room for the owner's front when its rear clears the connector.
 return candidate.lane==exit_id and candidate.progress-candidate.length/2.0<owner.length+2.0*owner.min_gap
func _constraint(vehicle:Dictionary,occupancy:Dictionary)->Dictionary:
 var constraint:Dictionary=super._constraint(vehicle,occupancy)
 if vehicle.has("stop_distance"):
  var gap:float=maxf(0.0,float(vehicle.stop_distance)-float(vehicle.distance))+float(vehicle.min_gap)
  if gap<constraint.gap:constraint={"gap":gap,"speed":0.0}
 return constraint
func _tick(delta:float):
 if _street_sample.is_valid():_street_sample.call(accumulator-delta)
 if _end_game_seconds>=0 and not services.is_empty():
  var hour:=maxi(0,floori((_end_game_seconds-(accumulator-delta)*Clock.SCALE+0.0000001)/3600.0))
  if hour!=_prepared_hour:
   for id:int in services:_prepare_hour(id,hour)
   _prepared_hour=hour
 _admit_buses()
 var completed:Array[Dictionary]=[]
 for vehicle:Dictionary in vehicles:
  if not vehicle.has("schedule"):continue
  if vehicle.stop_distance-vehicle.distance<.02 and vehicle.speed<.05:
   if not vehicle.get("at_stop",false):
    vehicle.at_stop=true;vehicle.dwell_until=elapsed+vehicle.dwell_seconds;vehicle.stops_served+=1
    if vehicle.stop_index==0 and not services.has(vehicle.line_id):vehicle.dwell_until=maxf(vehicle.dwell_until,ceil(elapsed/vehicle.headway_seconds)*vehicle.headway_seconds)
   var due:float=vehicle.dwell_until
   if vehicle.stop_index==0 and services.has(vehicle.line_id):
    if services[vehicle.line_id].surplus.has(vehicle.id) and vehicle.stop_distance>0:
     completed.append(vehicle);continue
    due=maxf(due,_next_departure(vehicle.line_id))
   if elapsed+delta+0.0000001>=due:
    vehicle.at_stop=false
    if vehicle.stop_index==0:vehicle.departure_pending=true
    vehicle.stop_index=(vehicle.stop_index+1)%vehicle.schedule.size()
    var target:float=vehicle.schedule[vehicle.stop_index]
    var lap:float=floor(vehicle.stop_distance/vehicle.cycle_length)
    target+=lap*vehicle.cycle_length
    if target<=vehicle.stop_distance+.001:target+=vehicle.cycle_length
    vehicle.stop_distance=target
 for vehicle:Dictionary in completed:
  var timetable:Dictionary=dispatch[vehicle.line_id]
  timetable.retired_departures+=vehicle.departures;timetable.retired_stops+=vehicle.stops_served
  services[vehicle.line_id].count-=1
  vehicles.erase(vehicle)
  for junction:int in reservations.keys():
   if reservations[junction]==vehicle.id:reservations.erase(junction)
  for key:String in waiting.keys():
   if int(key.get_slice(":",0))==vehicle.id:waiting.erase(key)
 super._tick(delta)
func _next_departure(id:int)->float:
 var last:float=dispatch[id].last_departure
 return last+services[id].interval if last>=0 else -1.0
func _commit_moves(moves:Array):
 # Shared pocket diverges/merges are different lane IDs over the same pavement.
 # Arbitration is already accepted. Propose only motion; a body veto must not
 # roll back the pair token or commit tentative entry/rear-clearance effects.
 for i in range(vehicles.size()):
  var vehicle:Dictionary=vehicles[i]
  # A stop edit can leave this line with two different occupied origins.
  # A green light at both must still consume only one actual departure slot.
  if vehicle.get("departure_pending",false) and services.has(vehicle.line_id) and elapsed+0.0000001<_next_departure(vehicle.line_id):
   vehicle.speed=0.0;vehicle.state="stopped";continue
  var proposed:Dictionary=vehicle.duplicate(true)
  _apply_move(proposed,moves[i])
  var allowed:=true
  for j in range(vehicles.size()):
   if i!=j and overlaps(proposed,vehicles[j]):allowed=false;break
  if allowed:
   vehicle.clear();vehicle.merge(proposed,true)
   if vehicle.get("departure_pending",false) and moves[i].distance>0:
    vehicle.erase("departure_pending");vehicle.departures+=1;vehicle.last_departure=elapsed
    if dispatch.has(vehicle.line_id):dispatch[vehicle.line_id].last_departure=elapsed
   for junction:int in _proposed_entries:super._on_junction_entry(vehicle,junction)
  else:vehicle.speed=0.0;vehicle.state="stopped"
  _proposed_entries.clear()
func _on_junction_entry(_vehicle:Dictionary,junction:int):
 _proposed_entries.append(junction)
func spawn_line(asset:Dictionary,plan:Dictionary,line:Dictionary)->Dictionary:
 var vehicle:Dictionary=spawn(asset,plan.route,float(plan.stops[0].progress),true)
 if vehicle.is_empty():return {}
 var offsets:Array=[];var total:=0.0
 for lane:int in plan.route:offsets.append(total);total+=float(network.lanes[lane].length)
 var schedule:Array=[]
 for stop:Dictionary in plan.stops:schedule.append(float(offsets[stop.route_index])+float(stop.progress)-float(plan.stops[0].progress))
 vehicle.merge({"line_id":line.id,"schedule":schedule,"cycle_length":total,"stop_distance":0.0,"stop_index":0,"at_stop":true,"dwell_until":elapsed+line.dwell_seconds,"dwell_seconds":line.dwell_seconds,"headway_seconds":line.headway_seconds,"stops_served":1,"departures":0,"last_departure":-1.0})
 return vehicle
func checkpoint()->Dictionary:
 return {"dispatch":dispatch.duplicate(true),"vehicles":vehicles.duplicate(true),"reservations":reservations.duplicate(true),"waiting":waiting.duplicate(true),"signals":signals.duplicate(true),"elapsed":elapsed,"accumulator":accumulator,"next_id":next_id,"safety_clamps":safety_clamps}
func restore(state:Dictionary):
 services.clear();dispatch=state.get("dispatch",{}).duplicate(true)
 for key:String in ["vehicles","reservations","waiting","signals","elapsed","accumulator","next_id","safety_clamps"]:
  if not state.has(key):continue
  if key=="vehicles":vehicles.assign(state[key].duplicate(true))
  elif state[key] is Dictionary:set(key,state[key].duplicate(true))
  else:set(key,state[key])
