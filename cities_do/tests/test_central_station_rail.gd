extends SceneTree
## Use the real landmark catalogue, price and unlocks; supply the qualifying
## census and first passenger-line publication in this bounded rail fixture.
const Model=preload("res://core/city_model.gd")
const Planner=preload("res://core/transit_line_planner.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures+=1;printerr("FAIL "+label)
 return ok
func _initialize():run.call_deferred()
class Census extends "res://core/population.gd":
 func stats()->Dictionary:
  var result:=super.stats();result.population=25000;return result
func fund_city(city):
 city.population=Census.new()
 city.evaluate_milestones(city.population.stats().population)
 city.funds=1000000
func place_initial(city,cursor:Vector2)->Dictionary:
 var prerequisite:Dictionary={"id":99,"kind":"bus"}
 city.transit_lines.append(prerequisite)
 var placement:Dictionary=city.public_facilities.place("central-station",cursor,0,true)
 city.transit_lines.erase(prerequisite)
 return placement
func fixture(front:Vector2):
 var city=Model.new(120,120,42)
 city.population_enabled=false;city.happiness_enabled=false
 var side:=Vector2(front.y,-front.x)
 city.add_road(PackedVector2Array([Vector2(60,60)-side*50,Vector2(60,60)+side*50]),"local",true,4)
 fund_city(city)
 return city
func physical(front:Vector2):
 var city=fixture(front)
 var cursor:=Vector2(60,60)-front*11
 var placed:Dictionary=place_initial(city,cursor)
 if not check(placed.ok,"station placement"):return
 var lot:Dictionary=placed.record
 var ports:Array=lot.get("station_ports",[])
 if not check(city.transit_routes.size()==4 and ports.size()==8,"four routes, eight ports on placement"):return
 var saved:Array=city.transit_routes.duplicate(true)
 var side:=Vector2(front.y,-front.x)
 var extensions:Array=[]
 var wires:Array=preload("res://core/transit_view.gd").build_geometry(city).catenary
 for route:Dictionary in saved:
  var poles:Array=wires.filter(func(p):return p.route_id==route.id and p.kind=="pole")
  check(poles.size()==4 and poles.all(func(p):return is_equal_approx(absf((p.a-lot.position).dot(side)),4.25)),"v2 pole setback at both ends of each 32m through pair")
 # Independent oracle: bc03b69 central-station-v3/spec.json, native metres.
 var midlines:=[-12,0,12,24];var centres:=[-14,-10,-2,2,10,14,22,26]
 for i in range(4):
  var route:Dictionary=saved[i]
  var mid:Vector2=lot.position-front*midlines[i]/4.0
  check(route.kind=="rail" and route.get("station_id",-1)==lot.id and route.rail_top_z_m==0.0,"ground station-owned rail %d"%i)
  check(route.width*4==7.6 and route.track_offsets_m==PackedFloat64Array([-2,2]),"ordinary double-track profile")
  check(route.points==PackedVector2Array([mid-side*4,mid+side*4]),"v3 midline and through length %d"%i)
  for j in range(2):
   var outward:=side*(-1 if j==0 else 1)
   var end:=mid+outward*4
   var port:Dictionary=ports[2*i+j]
   check(mid-front*route.track_offsets_m[j]/4.0==lot.position-front*centres[i*2+j]/4.0,"approved running-track centre")
   check(port.point==end and port.kind=="rail" and port.outward==outward and port.rail_top_z_m==0,"outward port %d:%d"%[i,j])
   var snap:Dictionary=city.TransitRoutes.snap(city,end+outward*.2,"rail")
   check(snap.snapped and snap.point==end and snap.route_id==route.id and snap.tangent==outward,"snap to specific port")
   var plan:Dictionary=city.TransitRoutes.resolve(city,"rail","straight",PackedVector2Array([end+outward*.2]),end+outward*6)
   if not check(plan.ok,"ordinary rail draw resolves port"):continue
   var joined:Dictionary=city.add_transit_route(plan.points,"rail")
   if check(joined.ok,"ordinary rail committed"):extensions.append(joined.route.duplicate(true))
  check(city.update_transit_route(route.id,route.points).get("code")=="station_owned" and city.remove_transit_route(route.id).get("code")=="station_owned","internal track cannot be edited separately")
 var graph=Planner.new();graph.build_graph(city,"rail")
 # Traverse the real routing graph. Each component has exactly its own pair and two approaches.
 if extensions.size()==8:
  for i in range(4):
   var queue:Array=[graph.node(extensions[2*i].points[-1]*4)]
   var visited:Dictionary={};var hosts:Dictionary={}
   while not queue.is_empty():
    var n:int=queue.pop_back()
    if visited.has(n):continue
    visited[n]=true
    for e:int in graph.outgoing.get(n,[]):
     var edge:Dictionary=graph.edges[e];hosts[edge.host]=true;queue.append(edge.b)
   check(hosts.size()==3 and hosts.has(saved[i].id) and hosts.has(extensions[2*i].id) and hosts.has(extensions[2*i+1].id),"isolated through component %d"%i)
 check(city.terminal_crossovers().is_empty() and city.transit_lines.is_empty(),"no auto switch, train or line")
 var bad_mid:Vector2=lot.position-front*1.5
 check(not city.add_transit_route(PackedVector2Array([bad_mid-side*10,bad_mid+side*10]),"rail").ok,"platform not a track corridor")
 check(city.public_facilities.remove(lot.id) and city.transit_routes==extensions,"demolition retains all ordinary approaches byte-for-byte")
 var replacement:Dictionary=place_initial(city,cursor)
 check(replacement.ok and city.transit_routes.size()==12,"all eight approaches reconnect when station built last")
func operations():
 var city=Model.new(150,150,42)
 city.population_enabled=false;city.happiness_enabled=false
 fund_city(city)
 city.add_road(PackedVector2Array([Vector2(55,60),Vector2(85,60)]),"local",true,4)
 var placed:Dictionary=place_initial(city,Vector2(70,49))
 if not check(placed.ok,"central fixture"):return
 var central:Dictionary=placed.record
 if not check(central.get("internal_pairs",[]).size()==4,"four candidate platform pairs"):return
 var pair:PackedVector2Array=central.internal_pairs[3]
 var y:float=pair[0].y
 var regular:Array=[]
 for x:float in [30,110]:
  var road_y:=y+9.5
  if not check(city.add_road(PackedVector2Array([Vector2(x-12,road_y),Vector2(x+12,road_y)]),"local",true,4).ok,"regular station frontage"):return
  var r:Dictionary=city.public_facilities.place("train-station-01",Vector2(x,road_y-7),0,true)
  if not check(r.ok,"regular station placement"):return
  regular.append(r.record)
 var ids:Array=[regular[0].id,central.id,regular[1].id]
 check(not city.create_transit_line("rail",ids).ok,"station ID does not join disconnected pairs")
 for ends:Array in [[regular[0].internal_points[1],pair[0]],[pair[1],regular[1].internal_points[0]]]:
  if not check(city.add_transit_route(PackedVector2Array(ends)).ok,"ordinary fourth-pair connection"):return
 var created:Dictionary=city.create_transit_line("rail",ids,{"dwell_seconds":1.0})
 if not check(created.ok,"through line explicitly serves reachable fourth pair"):return
 var plan:Dictionary=Planner.new().rail_plan(city,created.line)
 check(plan.ok and plan.stops.map(func(s):return s.id)==[ids[0],ids[1],ids[2],ids[1]],"central stop in each travel direction")
 check(central.internal_route_ids[3] in plan.hosts and not plan.hosts.has(central.internal_route_ids[0]),"actual chosen pair is operating host")
 check(city.terminal_crossovers().values().all(func(x):return x.station_id!=central.id),"no central crossover even on operating line")
 city.enable_simulation_worker();city.simulation.worker.Suspend();city.simulation.resume()
 city.advance_society(2);city.simulation.validation_publish()
 var adapter=preload("res://core/city_simulation_worker.gd")
 var checkpoint:Dictionary=adapter.capture(city)
 var restored=adapter.new();var boot:Dictionary=restored.boot(checkpoint)
 check(boot.ok and restored.city.public_facilities.lots==city.public_facilities.lots and restored.city.transit_routes==city.transit_routes,"checkpoint restores real four-pair inventory and IDs")
 check(city.transit_state.visible.size()==6 and city.transit_state.trains[created.line.id].plan==plan,"native worker publishes six-car consist on planned route")
 city.simulation.worker.SetValidationGate(true);city.simulation.resume();city.advance_society(2)
 var survivors:Array=city.transit_routes.filter(func(r):return r.get("station_id",-1)!=central.id)
 city.public_facilities.remove(central.id)
 check(city.transit_routes.size()==survivors.size()+4,"gated demolition leaves all pairs installed until replay")
 city.simulation.validation_publish()
 for i in range(3):city.simulation.resume();city.advance_society(2);city.simulation.validation_publish()
 var state:Dictionary=city.simulation.export_validation_state()
 check(state.get("transit_routes",[])==survivors and city.transit_routes==survivors,"worker replay removes four and retains both regular stations and joined tracks")
 check(state.transit_state.lines[created.line.id].status=="blocked","removing central blocks the occupied line")
 city.simulation.worker.SetValidationGate(true);city.simulation.resume();city.advance_society(2)
 var next_id:int=city.next_transit_route_id
 var queued:Dictionary=city.public_facilities.place("central-station",Vector2(70,49),0,true)
 check(queued.get("queued",false) and city.transit_routes==survivors,"gated replacement does not publish a partial inventory")
 city.simulation.validation_publish()
 for i in range(3):city.simulation.resume();city.advance_society(2);city.simulation.validation_publish()
 state=city.simulation.export_validation_state()
 check(state.transit_routes==city.transit_routes and state.transit_routes.size()==survivors.size()+4 and state.next_transit_route_id==next_id+4,"worker receives four new route IDs atomically")
 city.simulation.shutdown()
func run():
 physical(Vector2.DOWN);physical(Vector2.RIGHT);operations()
 print("CENTRAL_STATION_RAIL checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
