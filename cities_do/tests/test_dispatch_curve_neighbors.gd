extends SceneTree
## Exercise the public line editor, worker journal and old checkpoints; compare all 24 cells.
const Fixture=preload("res://tests/transit_operations_fixture.gd")
const Adapter=preload("res://core/city_simulation_worker.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",label)
func _initialize():run.call_deferred()
func flat()->Array:
 var a:Array=[];a.resize(24);a.fill(1);return a
func pattern(overrides:Dictionary)->Array:
 var a:=flat()
 for h:int in overrides:a[h]=overrides[h]
 return a
func run():
 var city=Fixture.rail_city();var stops:Array=city.public_facilities.lots.map(func(s):return s.id)
 var created:Dictionary=city.create_transit_line("rail",stops)
 check(created.ok,"real connected line created")
 if created.ok:
  check(created.line.get("dispatch_curve",[])==flat(),"new line has exactly 24 integer one-vehicle hours")
  check(city.has_method("set_dispatch_hour"),"public dispatch hour edit exists")
  if city.has_method("set_dispatch_hour"):exercise(city,stops)
 print("DISPATCH_CURVE_NEIGHBORS checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
func exercise(city,stops:Array):
 var id:int=city.transit_lines[0].id;var limit:int=city.dispatch_metrics(id).maximum
 check(limit>=4,"actual circuit supports multi-vehicle examples")
 # Separate all-ones starting curves: a delta of 1 and a delta of 2 both move each neighbour one.
 check(city.set_dispatch_hour(id,3,2).line.dispatch_curve==pattern({2:2,3:2,4:2}),"03:00 1 to 2: positive half rounds away, no ripple")
 check(city.set_dispatch_hour(id,3,1).line.dispatch_curve==flat(),"03:00 2 to 1: negative half rounds away")
 check(city.set_dispatch_hour(id,3,3).line.dispatch_curve==pattern({2:2,3:3,4:2}),"03:00 1 to 3: adjacent cells move only one")
 check(city.set_dispatch_hour(id,3,1).line.dispatch_curve==flat(),"03:00 3 to 1: neighbours return to baseline")
 check(city.set_dispatch_hour(id,0,4).line.dispatch_curve==pattern({0:4,1:3}),"+3 rounds half up; 00:00 never wraps to 23:00")
 check(city.set_dispatch_hour(id,1,4).line.dispatch_curve==pattern({0:mini(5,limit),1:4,2:2}),"add to a higher neighbour too, subject to maximum")
 check(city.set_dispatch_hour(id,1,-20).line.dispatch_curve==pattern({0:mini(5,limit)-2,1:1,2:1}),"negative odd delta uses actual clamped change; floor at one")
 var high:Dictionary=city.set_dispatch_hour(id,23,999999)
 check(high.ok and high.line.dispatch_curve[23]==limit and high.line.dispatch_curve[22]==1+ceili((limit-1)*.5) and high.line.dispatch_curve[0]==mini(5,limit)-2,"23:00 cap and nonwrapping left neighbour")
 var at_cap:Dictionary=city.set_dispatch_hour(id,22,limit);check(at_cap.line.dispatch_curve[23]==limit,"already high neighbour saturates")
 var before:Array=at_cap.line.dispatch_curve.duplicate();var count:int=city.transit_lines.size()
 check(not city.set_dispatch_hour(id,24,3).ok and not city.set_dispatch_hour(id,-1,3).ok and not city.set_dispatch_hour(id+100,3,3).ok and city.transit_lines[0].dispatch_curve==before,"bad hour/id rejected with no mutation")
 check(city.set_dispatch_hour(id,22,limit).line.dispatch_curve==before,"no-op never nudges adjacent counts")
 check(city.update_transit_line(id,stops,{"dwell_seconds":6.0}).ok and city.transit_lines[0].dispatch_curve==before,"schedule-only edit keeps the curve")
 check(city.update_transit_line(id,[stops[1],stops[0]]).ok and city.transit_lines[0].dispatch_curve==before,"changed stops keep the curve when still feasible")
 var second:Dictionary=city.create_transit_line("rail",stops)
 check(second.ok and second.line.dispatch_curve==flat() and city.transit_lines.size()==count+1,"independent route starts flat")
 var modern:Dictionary=Adapter.capture(city);var restored=Adapter.new();check(restored.boot(modern).ok and restored.city.transit_lines[0].dispatch_curve==before,"new checkpoint preserves 24 edited counts")
 var bad:Dictionary=modern.duplicate(true);bad.model.values.transit_lines[0].dispatch_curve=[1]
 check(not restored.boot(bad).ok and restored.city.transit_lines[0].dispatch_curve==before,"damaged schedule rejected before replacing a running checkpoint")
 var dwell:Dictionary=city.update_transit_line(second.line.id,stops,{"dwell_seconds":100.0})
 if dwell.ok:
  city.set_dispatch_hour(second.line.id,12,999999)
  var shorter:Dictionary=city.update_transit_line(second.line.id,stops,{"dwell_seconds":1.0});var shorter_limit:int=city.dispatch_metrics(second.line.id).maximum
  check(shorter.ok and shorter.line.dispatch_curve.max()==shorter_limit,"shorter dwell reduces cap in stored timetable, not just screen")
  city.set_dispatch_hour(second.line.id,12,1)
  city.set_dispatch_hour(second.line.id,11,1);city.set_dispatch_hour(second.line.id,13,1)
 else:check(false,"fixture extends real dwell")
 var old:Dictionary=modern.duplicate(true)
 for row:Dictionary in old.model.values.transit_lines:row.erase("dispatch_curve")
 var legacy=Adapter.new();check(legacy.boot(old).ok,"pre-curve checkpoint boots")
 var C=load("res://core/dispatch_curve.gd")
 check(C.counts(legacy.city.transit_lines[0],limit)==flat(),"pre-curve checkpoint interprets every hour as one vehicle")
 for invalid:Variant in [[1],pattern({2:0}),pattern({3:"3"}),pattern({4:2.5})]:
  var row:Dictionary=city.transit_lines[0].duplicate(true);row.dispatch_curve=invalid
  check(not city.validate_transit_lines([row]).is_empty(),"invalid schedule rejected before worker mutation")
 var cfg:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://core/transit_operation_config.json"))
 # Exact design examples in accepted sim seconds, not hard-coded UI times.
 check(is_equal_approx(C.lap_seconds({"kind":"bus","dwell_seconds":5.0},{"ok":true,"length":960.0,"stops":[{},{}]},cfg),90.0),"bus 960 m at 12 m/s plus two dwells = 36 game minutes")
 var rail_lap:float=C.lap_seconds({"kind":"rail","dwell_seconds":5.0},{"ok":true,"length":2208.0,"stops":[{},{},{},{}]},cfg)
 check(is_equal_approx(rail_lap,240.0) and C.maximum(rail_lap,cfg)==24 and C.maximum(9.99,cfg)==1,"rail four acceleration losses plus dwell = 96 game minutes; floor and minimum")
 var timed:Dictionary={"kind":"rail","dwell_seconds":5.0,"dispatch_curve":range(1,25)}
 var plan:Dictionary={"ok":true,"length":2208.0,"stops":[{},{},{},{}]}
 var clock_saved:float=city.clock.game_seconds;var exact_hours:=true
 for d:int in [0,1,12,48]:
  for h:int in 24:
   city.clock.game_seconds=d*86400.0+h*3600.0
   if C.target(city,timed,plan,cfg)!=h+1:exact_hours=false
   if city.clock.game_seconds>0.0:
    city.clock.game_seconds-=0.001
    if C.target(city,timed,plan,cfg)!=posmod(h-1,24)+1:exact_hours=false
 city.clock.game_seconds=clock_saved
 check(exact_hours,"hourly service uses exact accepted boundaries even on later game days")
 cfg.min_dispatch_interval_minutes=8.0;check(C.maximum(rail_lap,cfg)==12,"single configurable headway floor")
 city.enable_simulation_worker();city.simulation.worker.Suspend();city.simulation.worker.SetValidationGate(true);city.advance_society(2.0)
 check(city.set_dispatch_hour(second.line.id,3,3).get("queued",false) and city.transit_lines[1].dispatch_curve==flat(),"busy native worker queues edit without speculative changes")
 city.simulation.validation_publish()
 for i in 2:
  city.simulation.resume();city.advance_society(2.0);city.simulation.validation_publish()
 var published:Dictionary=city.simulation.export_validation_state();city.simulation.shutdown()
 check(published.transit_lines[1].dispatch_curve==pattern({2:2,3:3,4:2}) and published.transit_lines[0].dispatch_curve==before,"worker acknowledges only edited line's real 24 cells")
