extends SceneTree
## Real main scene, scheduled worker publication and ordinary road traffic. PNGs opt-in only.
var failures:=0
var checks:=0
var game
var capture:=false
var out:String
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL "+label)
func _initialize():run.call_deferred()
func frame(name_:String,centre:Vector2):
 game.map_zoom=3.0;game.origin+=Vector2(640,305)-game.screen(centre)
 await process_frame;await process_frame;await RenderingServer.frame_post_draw
 if capture and failures==0:
  var file:=out.path_join(name_+".png")
  if FileAccess.file_exists(file):check(false,"refusing to overwrite "+file);return
  check(root.get_texture().get_image().save_png(file)==OK,"save genuine framebuffer")
func run():
 root.size=Vector2i(1280,820)
 var args:=OS.get_cmdline_user_args();capture="--capture" in args and not "--fixture-check" in args
 out=ProjectSettings.globalize_path("res://../artifacts/e5b-asset-intake-20261204/P2")
 game=load("res://main.tscn").instantiate();root.add_child(game);game.paused=true;await process_frame
 game.city.simulation.shutdown();game.city=preload("res://tests/transit_operations_fixture.gd").rail_city()
 # Direct, shorter terminal service through this crossing; no test clock, fake train or override of stop state.
 game.city.remove_transit_route(game.city.transit_routes[-1].id)
 var road:Dictionary=game.city.add_road(PackedVector2Array([Vector2(50,8),Vector2(50,46)]),"local",true,2)
 var line:Dictionary=game.city.create_transit_line("rail",game.city.public_facilities.lots.map(func(l):return l.id),{"dwell_seconds":1.0})
 check(road.ok and line.ok,"two real stations, running line and crossing road")
 game.refresh();game.world_renderer.synchronize();game.city.enable_simulation_worker();game.city.simulation.worker.Suspend()
 var props=game.world_renderer.street_props;var key:String=props.layout.crossings.keys()[0];var point:Vector2=props.layout.crossings[key].point/4
 var gates:Array=props.poles.filter(func(p):return p.data.id==key)
 var peds:Array=props.poles.filter(func(p):return p.data.kind=="ped-signal-01")
 check(gates.size()==2 and peds.size()==8,"expected retained prop count")
 check(props.ground_marks.size()>=2,"approach stop bars actually emitted on asphalt")
 game.traffic.rebuild(game.city.roads);game.traffic.update_city(game.city,0)
 var asset:Dictionary=game.traffic.catalog.filter(func(a):return a.id=="car-sedan-03")[0]
 var lane_id:=-1;var stop:=0.0
 for id:int in game.traffic.street_bindings:
  for bar:Dictionary in game.traffic.street_bindings[id]:
   if bar.id==key and game.traffic.network.lanes[id].direction==1:lane_id=id;stop=bar.progress
 var driver:Dictionary={};var held:=false;var opened:=false;var blink:Dictionary={};var ped_blink:=false
 var lights:Dictionary={};var partial:=false
 for i in range(45):
  game.city.simulation.resume();game.city.advance_society(2.0);game.city.simulation.validation_publish()
  var state:Dictionary=game.city.transit_state
  if not state.get("street_controls",{}).has(key):check(false,"worker published crossing phase");break
  var phase:Dictionary=state.street_controls[key];props.update(game.world_renderer,0.0)
  if phase.stop and driver.is_empty():
   driver=game.traffic.simulation.spawn(asset,[lane_id],stop-asset.length_m*.5-5);driver.speed=4.0
  game.traffic.update_city(game.city,2.0);await process_frame
  if phase.stop:
   blink[gates[0].image_state]=true;partial=partial or (gates[0].raised>0.0 and gates[0].raised<1.0)
  for p in peds:
   var ph:Dictionary=state.street_controls[p.data.id];lights[p.image_state]=true
   if ph.vehicle_red:
    check(p.image_state in ["green","off"] and ph.stop,"walk sign linked to same restrictive vehicle approach")
   else:check(p.image_state=="red","no walk against moving or clearing traffic")
   if p.image_state=="off" and ph.vehicle_red and ph.red_remaining<=5.0:ped_blink=true
  # Exercise fractional display time within the published phase, including the final 5s.
  props.update(game.world_renderer,.65)
  for p in peds:
   if p.image_state=="off" and state.street_controls[p.data.id].vehicle_red:ped_blink=true
  if phase.stop:blink[gates[0].image_state]=true
  var occupied:bool=state.visible.any(func(p):return p.position.distance_to(point*4)<8)
  if not held and occupied and phase.raised<.001:
   check(driver.speed<.1 and driver.progress+driver.length*.5<=stop+.01,"ordinary car held before the passing train")
   check(gates.all(func(p):return p.sprite.texture!=null and p.get_parent()==game.world_renderer.actors),"original sprite textures in actual sorted world")
   await frame("crossing-held",point);held=true
  if held and not phase.stop and driver.progress>stop:
   check(gates[0].image_state=="off" and is_equal_approx(gates[0].raised,1.0),"gate fully raised after release")
   if not opened:await frame("crosswalk-released",Vector2(50,39));opened=true
  if opened and ped_blink and blink.size()==2:break
 check(held and opened and partial,"lowering, held and released views reached")
 check(blink.has("left") and blink.has("right"),"alternating original warning textures")
 check(lights.has("red") and lights.has("green") and ped_blink,"real red/walk and end-of-walk blinking")
 game.city.simulation.shutdown();game.queue_free();await process_frame;await process_frame
 print("STREET_NATIVE checks=%d failed=%d capture=%s"%[checks,failures,capture]);quit(1 if failures else 0)
