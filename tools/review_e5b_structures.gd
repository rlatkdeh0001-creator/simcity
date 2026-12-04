extends SceneTree
## Native review of the existing procedural tools; no inspection GLB is instantiated.
const City=preload("res://core/city_model.gd")
var checks:=0
var failed:=0
func expect(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failed+=1;printerr("FAIL ",label)
 return ok
func _initialize():run.call_deferred()
func run():
 var out:=""
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 for level:float in [10.0,-10.0]:
  var game=load("res://main.tscn").instantiate();var city=City.new(160,160,42)
  game.city=city;game.paused=true;city.funds=1000000;city.population_enabled=false
  var asc:Dictionary=city.add_center_flyover(PackedVector2Array([Vector2(24,68),Vector2(72,68)]),PackedFloat64Array([0,level]),true,8)
  var desc:Dictionary=city.add_center_flyover(PackedVector2Array([Vector2(72,68),Vector2(120,68)]),PackedFloat64Array([level,0]),true,8)
  expect(asc.ok and desc.ok,"both compound strokes accepted: "+str([asc.get('reason'),desc.get('reason')]))
  var variant:="center-underpass" if level<0 else "center-flyover-deck"
  expect(city.roads.any(func(r):return r.get("road_variant",r.get("variant",""))==variant),"procedural structural corridor "+variant)
  expect(city.roads.any(func(r):return int(r.get("travel_dir",0))!=0),"independent surface side lanes")
  expect(city.public_facilities.lots.is_empty(),"no fixed inspection object registered or placed")
  root.add_child(game);current_scene=game
  game.map_zoom=0.81;game.origin=Vector2.ZERO
  game.origin=Vector2(root.size.x*.5,root.size.y*.48)-game.screen(Vector2(72,68));game.refresh()
  for i in 12:await process_frame
  if not out.is_empty() and failed==0:
   await RenderingServer.frame_post_draw
   var image:Image=root.get_texture().get_image();var file:=out.path_join("underpass.png" if level<0 else "flyover.png")
   expect(image.get_size()==root.size and image.save_png(file)==OK,"native capture")
  game.free();await process_frame
 print("RESULT %d/%d procedural structure checks passed"%[checks-failed,checks]);quit(1 if failed else 0)
