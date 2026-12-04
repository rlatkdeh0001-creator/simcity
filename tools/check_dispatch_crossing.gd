extends SceneTree
## Extra integration regression, separate from the 207 headless / 55 native suites.
const Fixture=preload("res://tests/transit_operations_fixture.gd")
const Ops=preload("res://core/transit_operations.gd")
const STEP:=1.0/30.0
const LEAD:=6.0
var checks:=0
var failed:=0

func check(ok:bool,label:String):
 checks+=1
 if not ok:failed+=1;printerr("FAIL "+label)

func _initialize():run.call_deferred()
func run():
 scenario(false)
 scenario(true)
 print("DISPATCH_CROSSING checks=%d failed=%d"%[checks,failed]);quit(1 if failed else 0)

func scenario(increase:bool):
 var city=Fixture.rail_city();var ops:=Ops.new();var mode:="1->2" if increase else "2->1"
 var made:Dictionary=city.create_transit_line("rail",city.public_facilities.lots.map(func(lot):return lot.id),{"dwell_seconds":12.0 if increase else 2.0})
 check(made.ok,mode+" registered service");if not made.ok:return
 var lid:int=made.line.id;ops.rebuild(city)
 var at:Dictionary=Ops.Planner.sample(ops.plans[lid],32.0);var x:float=at.position.x/4
 var road:Dictionary=city.add_road(PackedVector2Array([Vector2(x,8),Vector2(x,46)]),"local",true,2)
 check(road.ok,mode+" physical road across the departure leg");if not road.ok:return
 var curve:Array=[];curve.resize(24);curve.fill(1);curve[1 if increase else 0]=2;city.transit_lines[0].dispatch_curve=curve
 ops.advance(city,STEP);var key:=""
 for id:String in ops.street.crossings:
  if is_equal_approx(ops.street.crossings[id].point.x,x*4):key=id
 check(not key.is_empty(),mode+" registered crossing");if key.is_empty():return
 var switched:=false;var saw_target:=false;var before:=false;var boundary:=false;var early:=false
 var missed:=false;var arm_down:=false;var occupied:=false;var unsafe:=false;var cleared:=false
 var observer:=0;var initial_departures:=-1;var actual:=-1.0;var warning:=-1.0
 var other_seen:=false;var other_unprotected:=false
 for i in 11000:
  ops.advance(city,STEP)
  var state:Dictionary=city.transit_state;var info:Dictionary=state.lines[lid];var now:float=state.seconds
  if not switched:
   if (increase and info.departures==1 and now-info.last_departure>10.0) or (not increase and info.departures>=2):
    city.clock.game_seconds=3600.0;switched=true
   continue
  var gate:Dictionary=state.street_controls[key];var trains:Dictionary=state.trains
  if info.target_count!=(2 if increase else 1):continue
  saw_target=true
  if observer==0:
   if increase:
    for id:int in trains:
     if id<0:observer=id;break
   elif trains[lid].departure_pending:observer=lid
   if observer!=0:initial_departures=trains[observer].departures
  var other_on_road:=false;var selected_on_road:=false
  for car:Dictionary in state.visible:
   if car.route_id not in ops.street.crossings[key].hosts:continue
   # A single authored return loop can cross this x coordinate again far from the road.
   var cross_:Dictionary=ops.street.crossings[key]
   if absf((car.position-cross_.point).cross(cross_.rail))>4.0:continue
   if absf(car.position.x-x*4)>float(cross_.width)*.5+float(car.length_m)*.5:continue
   if car.consist_id==observer:selected_on_road=true
   else:other_on_road=true
  if other_on_road:other_seen=true;other_unprotected=other_unprotected or not gate.stop or gate.raised>.001
  if observer==0 or not trains.has(observer):continue
  var train:Dictionary=trains[observer]
  if actual<0 and train.departures==initial_departures and train.departure_pending:
   var due:=maxf(train.dwell_until,info.last_departure+info.headway_seconds)
   var wait:=due-now
   # Only the observed train may account for a warning in these samples.
   var others:Dictionary=trains.duplicate();others.erase(observer)
   var rest:={"trains":others,"lines":state.lines,"seconds":now};ops.street.step(rest,0,ops.config)
   if rest.street_controls[key].closing:continue
   if wait>LEAD:
    before=true;early=early or gate.closing
   else:
    if warning<0 and gate.closing:warning=now
    boundary=boundary or wait>=LEAD-STEP-.000001
    missed=missed or not gate.closing
  if actual<0 and train.departures>initial_departures:
   actual=train.last_departure;arm_down=gate.stop and gate.raised<.001
  if actual>=0 and selected_on_road:
   occupied=true;unsafe=unsafe or not gate.stop or gate.raised>.001
  if occupied and not selected_on_road and not gate.stop:cleared=true
  if cleared and (not increase or other_seen):break
 print("CROSSING ",mode," warn=",warning," departed=",actual," lead=",actual-warning," other=",other_seen)
 check(switched and saw_target and observer!=0,mode+" real target change and identified assigned consist")
 check(before and not early,mode+" no premature warning before the six-second window")
 check(boundary and not missed,mode+" warning active from the first eligible fixed step")
 check(actual>=0 and warning>=0 and absf(actual-warning-LEAD)<=STEP+.000001,mode+" actual accepted departure followed warning by six seconds (one fixed-step resolution)")
 check(arm_down and occupied and not unsafe and cleared,mode+" train keeps moving through a closed crossing, then roadway reopens")
 if increase:check(other_seen and not other_unprotected,"independent moving consist remains protected while fleet increases")
