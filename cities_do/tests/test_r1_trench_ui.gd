extends "res://tests/test_underground_road_ui.gd"
## R1. Native viewport gestures; only save frames when an explicit directory is provided.
var frames:=""
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--capture-dir="):frames=arg.trim_prefix("--capture-dir=")
 root.size=Vector2i(1920,1080)
 game=load("res://main.tscn").instantiate()
 game.paused=true;root.add_child(game);current_scene=game
 await settle();game.select_category("road");await settle()
 await crossing()
 await connect_levels(0,-5)
 await connect_levels(-5,0)
 await connect_levels(-10,0)
 await connect_levels(-10,0,true)
 await connect_levels(-10,0,false,true)
 await connect_levels(0,-5,false,true)
 await connect_levels(0,-10)
 print("R1_UI checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
func scene_at(point:Vector2,h:float,zoom:float):
 fresh_city();game.activate_tool("road");game.road_grid_enabled=false;game.road_lanes=2
 game.road_drawer.set_kind("straight");game.road_drawer.set_height(h)
 game.map_zoom=zoom;game.origin=Vector2(960,330)-game.world_renderer.iso(point)*zoom
 game.refresh();await settle()
func at(point:Vector2,h:float)->Vector2:
 return game.screen(point)-Vector2(0,h*metre()*game.map_zoom)
func capture(label:String):
 if frames.is_empty():return
 var path:=frames.path_join(label+".png")
 if DisplayServer.get_name()=="headless" or FileAccess.file_exists(path):check(false,"new native capture "+label);return
 await settle();await RenderingServer.frame_post_draw
 var image:=root.get_texture().get_image()
 check(image!=null and image.get_size()==root.size and image.save_png(path)==OK,"native capture "+label)
func crossing():
 await scene_at(Vector2(60,60),-5,1.5)
 var ring:PackedVector2Array=game.road_drawer.cursor_ring(Vector2(60,60),1.5)
 check(ring[0].lerp(ring[32],.5).distance_to(at(Vector2(60,60),-5))<.001,"trench cursor matches its input plane")
 for axis in [Vector2.RIGHT,Vector2.DOWN]:
  await click(at(Vector2(60,60)-axis*18,-5));await click(at(Vector2(60,60)+axis*18,-5))
  check(game.road_drawer.last_result.get("ok",false),"flat trench placed: "+game.road_drawer.last_result.get("reason",""))
  game.road_drawer.cancel();await settle()
 check(game.city.roads.size()==2 and not game.transit_view.underground,"surface trench intersection")
 await RenderingServer.frame_post_draw
 var image:=root.get_texture().get_image()
 var grass:=image.get_pixelv(Vector2i(game.screen(Vector2(50,50))))
 for direction in [-1,1]:
  # Probe beyond both the rim and the narrow green verge.
  var outside:Vector2=game.screen(Vector2(60,60)+Vector2(2.4,-2.4)*direction)
  check(image.get_pixelv(Vector2i(outside))==grass,"no projected lane outside the trench lip: %d"%direction)
 await capture("intersection")
 game.road_drawer.set_height(0)
 await click(at(Vector2(70,48),0))
 var motion:=InputEventMouseMotion.new();motion.position=at(Vector2(70,72),0);motion.global_position=motion.position;root.push_input(motion,true)
 var drawer=game.road_drawer;var p:Dictionary=drawer.preview()
 check(not p.ok and p.reason=="수직 간격 부족" and drawer.preview_colors(p.ok).outline==Color("ef5350"),"surface over trench shows red: "+p.get("reason",""))
 await click(motion.position);check(game.city.roads.size()==2,"invalid crossing does not commit")
 game.road_drawer.cancel();await settle()
 var tunnel:Dictionary=game.city.add_elevated_road(PackedVector2Array([Vector2(37,53),Vector2(83,53)]),PackedFloat64Array([-20,-20]))
 check(tunnel.ok,"separate deep road for view comparison")
 game.refresh();await capture("surface")
 game.road_drawer.set_height(-20);await settle()
 check(game.transit_view.underground and game.transit_view.metro_layer.visible,"underground bands on")
 await capture("underground")
func connect_levels(h:float,dest:float,grid:bool=false,midpoint:bool=false):
 await scene_at(Vector2(55,60),h,1.0)
 game.road_grid_enabled=grid
 var a:=Vector2(35,60);var b:=Vector2(75,60)
 var source:Dictionary=game.city.add_elevated_road(PackedVector2Array([a-Vector2(12,0),a]),PackedFloat64Array([h,h]))
 var ends:=PackedVector2Array([b-Vector2(0,12),b+Vector2(0,12)]) if midpoint else PackedVector2Array([b,b+Vector2(12,0)])
 var host:Dictionary=game.city.add_elevated_road(ends,PackedFloat64Array([dest,dest]))
 var label:="%d -> %d grid=%s: "%[h,dest,grid]
 check(source.ok and host.ok,label+"hosts")
 game.refresh();await settle();await click(at(a,h))
 var end:=at(b,h if midpoint and h==-10 else (0 if dest==-10 else dest))
 await click(end);await settle()
 var drawer=game.road_drawer
 check(drawer.last_result.get("ok",false) and game.city.roads.size()==3,label+"commit "+drawer.last_result.get("reason",""))
 if game.city.roads.size()!=3:return
 var stroke:Dictionary=game.city.roads[-1]
 if dest==-10:
  check(not Height.sunken(stroke) and not game.transit_view.underground,label+"no hidden connection")
  return
 check(stroke.points[0].distance_to(a)<.001 and stroke.points[-1].distance_to(b)<.001,label+"both contacts fixed")
 check(Height.height_at(stroke,a)==h and Height.height_at(stroke,b)==dest and drawer.target_height_m==dest,label+"connected profile and next layer")
 var expected_m:=52.0 if absf(dest-h)==5.0 else 100.0
 check(stroke.points.size()>=3 and is_equal_approx(stroke.points[1].distance_to(a)*4,expected_m),label+"automatic ramp length")
 if h==-10:
  check(game.world_renderer.underground.portals.size()==1 and not game.transit_view.underground,"exit portal and surface view")
  if not grid and not midpoint:
   game.road_drawer.cancel();await settle();await capture("ramp")