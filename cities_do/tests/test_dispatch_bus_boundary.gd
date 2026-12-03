extends SceneTree
## The end clock on an accepted worker tick is not the clock of every traffic substep.
const Fixture=preload("res://tests/test_scheduled_buses.gd")
const Ops=preload("res://core/transit_operations.gd")
const Worker=preload("res://core/city_simulation_worker.gd")
func _initialize():run.call_deferred()
func run():
 var checks:=0;var failed:=0
 var c=Fixture.fixture(4);var made:Dictionary=c.create_transit_line("bus",c.public_facilities.lots.map(func(x):return x.id));assert(made.ok)
 var ops=Ops.new();ops.advance(c,55.0)
 c.clock.game_seconds=3600.0-2.0*c.Clock.SCALE
 var edited:Dictionary=c.set_dispatch_hour(made.line.id,1,3);assert(edited.ok)
 var w=Worker.new();assert(w.boot(Worker.capture(c)).ok)
 var result:Dictionary=w.run_step({"base_tick":0,"base_revision":0},2.0,1);assert(result.ok)
 var state:Dictionary=result.transit_state.bus
 var valid:bool=result.clock_seconds==3600.0 and state.vehicles.size()==2 and state.dispatch[made.line.id].target==3
 checks+=1
 if not valid:failed+=1;printerr("FAIL real hour boundary and first available additional bus; count=",state.vehicles.size())
 if valid:
  var bus:Dictionary=state.vehicles[-1];var remaining:float=bus.dwell_until-state.elapsed
  checks+=1
  if bus.departures!=0 or remaining < made.line.dwell_seconds-1.0/30-.00001 or remaining>made.line.dwell_seconds+.00001:
   failed+=1;printerr("FAIL newly admitted bus must not spend dwell time before its scheduled hour; remaining=",remaining," of ",made.line.dwell_seconds)
 print("DISPATCH_BUS_BOUNDARY checks=%d failed=%d"%[checks,failed]);quit(1 if failed else 0)
