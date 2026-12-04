extends SceneTree
const Fixture=preload("res://tests/transit_operations_fixture.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL "+label)
func _initialize():run.call_deferred()
func run():
 var city=Fixture.rail_city()
 var link=city.add_road(PackedVector2Array([Vector2(50,8),Vector2(50,46)]),"local",true,2)
 check(link.ok,"real road crosses the running track and station frontage road: "+str(link.get("reason","")))
 check(city.create_transit_line("rail",city.public_facilities.lots.map(func(lot):return lot.id),{"dwell_seconds":1.0}).ok,"scheduled train")
 var ops=load("res://core/transit_operations.gd").new()
 ops.advance(city,1.0)
 check(city.transit_state.has("street_controls"),"accepted transit step publishes physical crossings and junction approaches")
 if city.transit_state.has("street_controls"):exercise(city,ops)
 print("STREET_CONTROLS checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
func exercise(city,ops):
 var street=ops.street
 check(street.crossings.size()==3 and street.approaches.size()==4,"three real crossings (including both turnaround curves) and a four-arm junction")
 var key:=""
 for id:String in street.crossings:
  if is_equal_approx(street.crossings[id].point.x,200):key=id
 if key.is_empty():return
 var rails:Array=street.props.filter(func(p):return p.id==key)
 var peds:Array=street.props.filter(func(p):return p.kind=="ped-signal-01")
 check(rails.size()==2 and peds.size()==8,"opposed posts and both ends of all four crosswalks")
 for p:Dictionary in rails:
  check(is_equal_approx(p.length,5.25) and is_equal_approx(absf((p.point-street.crossings[key].point).dot(p.face)),5.3),"arm width and ballast setback")
 var net=preload("res://core/traffic_network.gd").new();check(net.build(city.roads),"real lane graph")
 var bindings:Dictionary=street.bind(net);var covered:Dictionary={};var road_lane:Dictionary={};var line:=0.0
 for lane_id:int in bindings:
  for bar:Dictionary in bindings[lane_id]:
   covered[bar.id]=true
   if bar.id==key and net.lanes[lane_id].direction==1:road_lane=net.lanes[lane_id];line=bar.progress
 check(street.approaches.keys().all(func(id):return covered.has(id)) and not road_lane.is_empty(),"all crosswalk approaches and crossing bind to real directed lanes: "+str(covered))
 if road_lane.is_empty():return
 var sim=preload("res://core/traffic_simulation.gd").new(net)
 var warned:=false;var halfway:=false;var closed:=false;var opening:=false;var released:=false;var crossing_safe:=true
 var driver:Dictionary={};var committed:Dictionary={};var when_warned:=0.0;var when_arrived:=-1.0;var passed:=false;var stopped:=false;var vehicle_red_seen:=false;var vehicle_green_seen:=false
 var phase_id:String=peds[0].id
 for i in range(1800):
  ops.advance(city,.1)
  var state:Dictionary=city.transit_state;var x:Dictionary=state.street_controls[key]
  street.apply(sim,bindings,state.street_controls)
  var phase:Dictionary=state.street_controls[phase_id]
  vehicle_red_seen=vehicle_red_seen or phase.vehicle_red and phase.stop
  vehicle_green_seen=vehicle_green_seen or not phase.stop and not phase.vehicle_red
  if x.stop and not warned:
   warned=true;when_warned=state.seconds
   driver=sim.spawn({"id":"car","length_m":4.0},[road_lane.id],line-8);driver.speed=5.0
   committed=sim.spawn({"id":"car","length_m":4.0},[road_lane.id],line+3);committed.speed=5.0
  sim.update(.1)
  var occupied:=false
  for car:Dictionary in state.visible:
   if car.get("route_id",-1) in street.crossings[key].hosts and absf(car.position.x-street.crossings[key].point.x)<=5.25+car.length_m*.5:occupied=true
  if occupied:
   if when_arrived<0:when_arrived=state.seconds
   if x.raised>.001 or not x.stop:crossing_safe=false
  halfway=halfway or (x.closing and x.raised>.1 and x.raised<.9)
  closed=closed or x.raised<.001
  opening=opening or (closed and not x.closing and x.raised>.1 and x.raised<.9)
  if warned and x.stop and not released:
   crossing_safe=crossing_safe and driver.progress+driver.length*.5<=line+.001
   stopped=stopped or driver.speed<.05
  if warned and not x.stop:released=true
  if released and driver.progress>line:passed=true
  if passed and vehicle_red_seen and vehicle_green_seen:break
 check(warned and when_arrived-when_warned>=4.0 and when_arrived-when_warned<=8.0,"actual scheduled nose warned in advance: "+str(when_arrived-when_warned))
 check(halfway and closed and opening and released,"closing, held, raising, fully clear")
 check(crossing_safe and stopped and passed and committed.progress>line+8,"physical ACC stops before line, committed vehicle clears, waiting car resumes")
 check(vehicle_red_seen and vehicle_green_seen,"pedestrian source goes red/green with road stop state")
 var snapshot:Dictionary=city.transit_state.duplicate(true);ops.advance(city,0.0);check(snapshot==city.transit_state,"paused state does not advance")
 var wide=load("res://core/city_model.gd").new(80,80,2)
 wide.add_road(PackedVector2Array([Vector2(2,30),Vector2(75,30)]),"local",true,4)
 wide.add_transit_route(PackedVector2Array([Vector2(35,8),Vector2(35,70)]),"rail");street.build(wide)
 check(street.props.size()==4 and street.props.all(func(p):return is_equal_approx(p.length,4.375)),"wide approaches split evenly with median poles")
 wide.transit_routes[0].heights_m=PackedFloat64Array([12,12]);street.build(wide);check(street.crossings.is_empty(),"grade-separated rail excluded")
 wide.transit_routes.clear();wide.roads.clear();wide.add_road(PackedVector2Array([Vector2(2,30),Vector2(75,30)]),"highway",true,2)
 check(not wide.add_transit_route(PackedVector2Array([Vector2(35,8),Vector2(35,70)]),"rail").ok,"no level highway crossing")
