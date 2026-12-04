extends SceneTree

const Fixture = preload("res://tests/transit_operations_fixture.gd")
const Ops = preload("res://core/transit_operations.gd")
const Adapter = preload("res://core/city_simulation_worker.gd")
const STEP := 1.0/30.0
var checks := 0
var failures := 0

func check(ok: bool, label: String):
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL "+label)

func _initialize():
 run.call_deferred()

func run():
 for kind: String in ["rail", "metro", "freight"]:
  test_service(kind)
 for kind:String in ["rail","metro"]:test_turnback(kind)
 test_short_turnback()
 test_cut_and_restore()
 test_checkpoint()
 print("DISPATCH_RAIL checks=%d failed=%d" % [checks, failures])
 quit(1 if failures else 0)

func fixture(kind:String,turnback:=false,extend_metro:=false):
 var city = Fixture.rail_city("metro" if kind=="metro" else "rail")
 if turnback:city.remove_transit_route(city.transit_routes[-1].id)
 if extend_metro:
  var far:Dictionary=city.public_facilities.place("subway-entrance-01",Vector2(99,36.5),0,true)
  check(far.ok,"long metro turnback adds a real third station")
  if not far.ok:return null
  var b:PackedVector2Array=city.public_facilities.lots[1].internal_points.duplicate()
  var c:PackedVector2Array=far.record.internal_points.duplicate()
  if b[0].x>b[-1].x:b.reverse()
  if c[0].x>c[-1].x:c.reverse()
  check(city.add_transit_route(PackedVector2Array([b[-1],c[0]]),"metro").ok,"long metro turnback connects stations on double track")
 var ids: Array = city.public_facilities.lots.map(func(lot):return lot.id)
 var made: Dictionary = city.create_transit_line(kind, ids, {"dwell_seconds":2.0})
 check(made.ok and made.line.get("turnback",false)==turnback, kind+" real stations and operating path")
 if not made.ok:return null
 var curve: Array = [];curve.resize(24);curve.fill(1);curve[0]=2;curve[2]=2
 city.transit_lines[0].dispatch_curve=curve
 return city

# Independent check of every pair of car bodies, without filtering by line ID.
func separated(trains:Dictionary)->bool:
 if trains.size()!=2:return true
 var pair:Array=trains.values()
 for a:Dictionary in pair[0].visible:
  if a.get("cargo",false):continue
  for b:Dictionary in pair[1].visible:
   if not b.get("cargo",false) and not Geometry2D.intersect_polygons(Ops.body(a),Ops.body(b)).is_empty():return false
 return true

func nominal(train:Dictionary)->float:
 var speed:float={"rail":12.0,"metro":16.0,"freight":10.0}[train.kind]
 return float(train.plan.length)/speed+train.plan.stops.size()*(2.0+speed/2.0+speed/4.0)

func test_service(kind:String):
 var city=fixture(kind)
 if city==null:return
 var ops:=Ops.new();ops.advance(city,STEP)
 var trains:Dictionary=city.transit_state.trains
 check(trains.size()==1 and trains.has(1) and trains[1].distance==0,kind+" only the primary occupies the first berth")
 if not trains.has(1):return
 var lap:=nominal(trains[1]);var interval:=lap/2.0
 ops.advance(city,1.0);check(trains[1].departures==0 and trains[1].distance==0,kind+" honors initial dwell")
 ops.advance(city,interval+3.0)
 check(trains.size()==2 and trains.values().all(func(t):return t.distance>0 and t.departures==1),kind+" two physical departures in one accepted interval")
 if trains.size()!=2:return
 var extra:Dictionary=trains.values()[1];var key:int=extra.consist_id
 check(absf(extra.last_departure-trains[1].last_departure-interval)<STEP*2.1,kind+" actual departures separated by lap/target")
 var ids:Dictionary={}
 for p:Dictionary in city.transit_state.visible:ids[p.id]=true
 var per_train:=6 if kind=="rail" else 4
 check(ids.size()==2*per_train and city.transit_state.visible.size()==ids.size() and city.transit_state.visible.all(func(p):return p.line_id==1 and trains.has(p.consist_id)),kind+" distinct car/cargo IDs and truthful line owner")
 check(trains[1].visible[0].id=="1:0" and extra.visible[0].id!=trains[1].visible[0].id,kind+" preserves legacy pose IDs")
 city.transit_lines[0].dispatch_curve[0]=1;ops.advance(city,1.0)
 check(city.transit_state.lines[1].target_count==2 and trains.has(key),kind+" same-hour edit leaves service unchanged")
 city.clock.game_seconds=3600.0;ops.advance(city,STEP)
 check(city.transit_state.lines[1].target_count==1 and trains.has(key) and extra.distance>0.0,kind+" off-peak target drops without erasing busy consist")
 var safe:=true;var dwell_samples:=0;var stable:=true;var first_id:String=extra.visible[0].id
 for i in range(ceili(5*lap)):
  ops.advance(city,.25)
  if not trains.has(key):break
  if not separated(trains):safe=false
  if extra.visible[0].id!=first_id:stable=false
  if absf(extra.distance-extra.plan.stops[1].distance)<.001 and extra.speed==0:dwell_samples+=1
 check(dwell_samples>=7,kind+" surplus serves 2s intermediate dwell")
 check(safe and stable,kind+" no overlapping bodies or identity changes on return")
 check(not trains.has(key) and is_equal_approx(extra.distance,extra.plan.length) and extra.departures==1 and trains.has(1),kind+" surplus physically returns to origin and never departs again")
 city.clock.game_seconds=7200.0;ops.advance(city,lap+5.0)
 check(trains.size()==2 and not trains.has(key) and trains.has(1),kind+" later peak allocates fresh ID and keeps primary")
 city.remove_transit_line(1);ops.advance(city,STEP)
 check(trains.is_empty() and city.transit_state.visible.is_empty() and not city.transit_state.lines.has(1),kind+" deletion removes every consist and timer")

func test_turnback(kind:String):
 var city=fixture(kind,true,kind=="metro")
 if city==null:return
 var ops:=Ops.new();ops.advance(city,STEP)
 var trains:Dictionary=city.transit_state.trains;var lap:=nominal(trains[1])
 var safe:=true;var met:=false;var zones_ok:=true
 for i in range(ceili(7*lap)):
  ops.advance(city,.5)
  if trains.size()!=2:continue
  var other:Dictionary=trains.values()[1]
  if floori(trains[1].distance/trains[1].plan.legs[0].length)%2!=floori(other.distance/other.plan.legs[0].length)%2:met=true
  if not separated(trains):safe=false
  for z:Dictionary in ops.conflict_zones:
   if Ops._occupies_zone(trains[1].visible,z) and Ops._occupies_zone(other.visible,z):zones_ok=false
 check(met and safe and zones_ok,kind+" opposing legs and shared crossover never double-occupied")
 check(trains.size()==2 and trains.values().all(func(t):return t.departures>=2 and t.distance>t.plan.length),kind+" both consists stop, reverse and run subsequent laps")

func test_short_turnback():
 var city=fixture("metro",true)
 if city==null:return
 var ops:=Ops.new();ops.advance(city,150.0)
 var trains:Dictionary=city.transit_state.trains
 check(city.transit_state.lines[1].target_count==2 and trains.size()==1 and trains[1].departures>=2,"a 64m metro cannot pass between X zones only 56m apart; hold the extra off-map rather than gridlocking both")

func test_cut_and_restore():
 var city=fixture("freight")
 if city==null:return
 var ops:=Ops.new();ops.advance(city,80.0)
 var trains:Dictionary=city.transit_state.trains
 check(trains.size()==2,"two active consists before cutting track")
 if trains.size()!=2:return
 var before:Dictionary=trains.duplicate(true)
 var loop:PackedVector2Array=city.transit_routes[-1].points.duplicate()
 var cut:=Ops.draft(city);cut.transit_routes.pop_back()
 check(Ops.reset_lines(city,cut)==[1],"multi-consist route edit warns once for its actual operating line")
 city.remove_transit_route(city.transit_routes[-1].id);ops.advance(city,2.0)
 check(city.transit_state.lines[1].status=="blocked" and trains.keys().all(func(k):return trains[k].visible==before[k].visible and trains[k].distance==before[k].distance),"cut path freezes all consists in place")
 check(city.add_transit_route(loop,"rail").ok,"real connection restored")
 ops.advance(city,STEP)
 check(trains.keys()==before.keys() and trains.values().all(func(t):return t.distance==0.0) and trains.values().filter(func(t):return not t.visible.is_empty()).size()==1,"all repaired consists reset; only one admitted to first berth")
 ops.advance(city,nominal(trains[1])+5.0)
 check(trains.keys()==before.keys() and trains.keys().all(func(k):return trains[k].distance>0.0 and trains[k].departures>before[k].departures),"each original consist departs on the repaired plan")

func worker_step(adapter,world:Dictionary={})->Dictionary:
 return adapter.run_step({"base_tick":adapter.logical_tick,"base_revision":adapter.edit_revision,"world":world},adapter.city.config.development_interval_seconds,adapter.logical_tick+1)

func test_checkpoint():
 var city=fixture("freight")
 if city==null:return
 city.transit_lines[0].erase("dispatch_curve")
 var ops:=Ops.new();ops.advance(city,8.01)
 var old:Dictionary=city.transit_state.trains[1]
 var distance:float=old.distance;var ids:Array=old.visible.map(func(p):return p.id)
 old.erase("consist_id");old.erase("line_id")
 for p:Dictionary in old.visible:p.erase("consist_id")
 city.transit_state.visible=old.visible.duplicate(true)
 city.transit_state.lines[1]={"departures":old.departures,"status":"running"}
 city.clock.game_seconds=3.0*86400.0-3.0*48.0
 var worker:=Adapter.new();worker.boot(Adapter.capture(city))
 var first:=worker_step(worker)
 check(first.ok and first.transit_state.lines[1].target_count==1 and first.transit_state.trains.size()==1 and first.transit_state.trains[1].distance>distance and first.transit_state.trains[1].departures==old.departures and first.transit_state.visible.map(func(p):return p.id)==ids,"legacy save continues mid-leg with default one and stable pose IDs")
 var curve:Array=[];curve.resize(24);curve.fill(1);curve[0]=2;curve[23]=2
 var rows:Array=worker.city.transit_lines.duplicate(true);rows[0].dispatch_curve=curve
 check(worker_step(worker,{"transit_lines":rows}).transit_state.lines[1].target_count==1,"worker edit waits for next hour")
 worker_step(worker) # The 0.01s remainder puts the last fixed step just before midnight.
 check(worker_step(worker).transit_state.lines[1].target_count==2,"accepted worker time latches next day's midnight bin")
 for i in range(35):worker_step(worker)
 check(worker.city.transit_state.trains.size()==2 and worker.city.transit_state.trains.values().all(func(t):return t.distance>0.0),"real worker publishes two moving trains before checkpoint")
 var resumed:=Adapter.new();resumed.boot(Adapter.capture(worker.city))
 var exact:=true
 for i in range(8):
  var next:=worker_step(worker);var restored:=worker_step(resumed)
  if not next.ok or not restored.ok or next.transit_state!=restored.transit_state:exact=false
 check(exact,"checkpoint preserves timer phase, fractional fixed step, occupancy, IDs and poses")
