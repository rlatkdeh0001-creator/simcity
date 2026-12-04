extends SceneTree
## Integration at the native accepted-step boundary: no direct fleet edits or synthetic poses.
const Adapter=preload("res://core/city_simulation_worker.gd")
const Rail=preload("res://tests/transit_operations_fixture.gd")
const Bus=preload("res://tests/test_scheduled_buses.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",label)
func _initialize():run.call_deferred()
func run():
 for kind:String in ["bus","rail"]:exercise(kind)
 print("DISPATCH_FLEET_PUBLICATION checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
func tick(city):
 city.simulation.resume();city.advance_society(2.0);city.simulation.validation_publish()
func exercise(kind:String):
 var city=Bus.fixture(4) if kind=="bus" else Rail.rail_city()
 var row:Dictionary=city.create_transit_line(kind,city.public_facilities.lots.map(func(lot):return lot.id))
 check(row.ok,kind+" creates a real route")
 if not row.ok:return
 var edit:Dictionary=city.set_dispatch_hour(row.line.id,0,2)
 check(edit.ok and edit.line.dispatch_curve[23]==1 and edit.line.dispatch_curve[0]==2,kind+" schedules extra service after midnight only")
 city.clock.game_seconds=86300.0
 city.enable_simulation_worker();city.simulation.suspend() # Join boot; boot itself accepts no time.
 tick(city)
 var single:int=1 if kind=="bus" else 6
 check(city.clock.game_seconds<86400.0 and city.transit_snapshot().visible.size()==single,kind+" one physical unit before midnight")
 var reached:=false
 for i in 68:
  tick(city)
  if city.transit_snapshot().visible.size()==2*single:
   reached=city.clock.day()==1 and city.clock.hour()<1;break
 check(reached,kind+" native worker publishes a second whole vehicle in the scheduled hour")
 if reached:
  var now:Dictionary=city.transit_snapshot();var ids:Array=now.visible.map(func(p):return p.id)
  var distinct:Dictionary={}
  for id:Variant in ids:distinct[id]=true
  check(distinct.size()==ids.size() and now.visible.all(func(p):return p.line_id==row.line.id),kind+" distinct rendered IDs all retain the real line ID")
  var restored=Adapter.new();var saved:Dictionary=bytes_to_var(var_to_bytes(Adapter.capture(city)))
  check(restored.boot(saved).ok,kind+" primitive checkpoint with two actual units restores")
  var equal:=true
  for i in 4:
   tick(city)
   var expected:Dictionary=restored.run_step({"base_tick":i,"base_revision":0},2.0,i+1)
   if city.transit_snapshot()!=expected.transit_state or city.clock.game_seconds!=expected.clock_seconds:equal=false
  check(equal and city.transit_snapshot().visible!=now.visible,kind+" restored multi-fleet positions/stops/IDs/reservations match four moving publications")
 city.simulation.shutdown()
