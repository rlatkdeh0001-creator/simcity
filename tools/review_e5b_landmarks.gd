extends SceneTree
## Review fixture: threshold publications are pinned; the actual buildings and their charges are not staged.
const City=preload("res://core/city_model.gd")
class Census extends "res://core/population.gd":
 func stats()->Dictionary:
  var result:=super.stats();result.population=100000;return result
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",label)
 return ok
func _initialize():run.call_deferred()
func click(point:Vector2):
 var move:=InputEventMouseMotion.new();move.position=point;root.push_input(move,true)
 for down:bool in [true,false]:
  var evt:=InputEventMouseButton.new();evt.button_index=MOUSE_BUTTON_LEFT;evt.position=point;evt.pressed=down;root.push_input(evt,true)
 await process_frame
func snap(game,point:Vector2,at:Vector2,zoom:float):
 game.map_zoom=zoom;game.origin=Vector2.ZERO;game.origin=at-game.screen(point);game.refresh()
func art_rect(game,lot:Dictionary)->Rect2:
 var view:Dictionary=game.public_controller.visual(lot)
 if view.is_empty():return Rect2()
 var rect:Rect2=view.rect;var used:=Rect2(view.image.get_used_rect())
 var scale:Vector2=rect.size/Vector2(view.image.get_size())
 return Rect2(rect.position+used.position*scale,used.size*scale)
func run():
 var out:=""
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 if "--fixture-check" in OS.get_cmdline_user_args():out=""
 var city=City.new(160,130,42);city.funds=2000000;city.population=Census.new();city.population_enabled=false
 var game=load("res://main.tscn").instantiate();game.city=city;game.paused=true
 var pub=city.public_facilities
 city.add_road(PackedVector2Array([Vector2(4,65),Vector2(140,65)]),"local",true,4)
 for j in 5:check(pub.place("park-pocket-2x2",Vector2(9+4*j,61.5),0,true).ok,"fixture parks")
 # Use eligible, non-overlapping fixture lots for the growth threshold. Clear before starting normal rendering.
 for j in 20:city.buildings.append({"id":200+j,"level":5,"size":2,"x":5+j*4,"y":105,"zone":"commercial"})
 check(pub.place("sky-tower",Vector2(49,58.5),0,true).ok,"sky tower placed at its public frontage")
 city.buildings.clear()
 city.utilities.power_snapshot={"groups":[{"trade_port":{"id":"neighbor_peer_a"},"export_kw":5},{"trade_port":{"id":"neighbor_peer_b"},"import_kw":5},{"trade_port":{"id":"neighbor_developed"},"export_kw":3}]}
 check(pub.place("world-expo",Vector2(73,58.5),0,true).ok,"expo placed using three published trade flows")
 city.utilities.power_snapshot.clear();city.transit_lines.append({"id":9,"kind":"bus"})
 var station:Dictionary=pub.place("central-station",Vector2(89,54.5),0,true)
 check(station.ok,"central station placed using passenger line condition");city.transit_lines.clear()
 if station.ok and station.record.has("station_ports"):
  check(station.record.station_ports.size()==8,"four through-pairs have eight external ports")
  for port:Dictionary in station.record.station_ports:
   var point:Vector2=port.point;var axis:Vector2=port.outward
   var built:Dictionary=city.add_transit_route(PackedVector2Array([point,point+axis*5]),"rail")
   check(built.ok,"regular double track joins actual station port: "+str(built.get("reason")))
 root.add_child(game);current_scene=game
 for i in 10:await process_frame
 snap(game,Vector2(70,60),Vector2(root.size.x*.5,root.size.y*.5),1.25)
 game.select_category("park");await process_frame;await process_frame
 var card:Button=game.drawer_box.get_node("Landmark_clock-square")
 game.drawer_scroll.ensure_control_visible(card);await process_frame;await process_frame
 if check(not card.disabled and game.drawer_scroll.get_global_rect().has_point(card.get_global_rect().get_center()),"unlocked clock square card visible"):
  await click(card.get_global_rect().get_center())
  check(game.public_controller.asset_id=="clock-square","actual card press starts public placement")
  var cash:int=city.funds;await click(game.screen(Vector2(61,58.5)))
  check(pub.lots.any(func(l):return l.public_asset_id=="clock-square") and city.funds==cash-50000,"map press places and debits once")
 game.public_controller.cancel();game.drawer.hide();game.refresh()
 var landmarks:Array=pub.lots.filter(func(l):return pub.entries[l.public_asset_id].engine=="landmark")
 check(landmarks.size()==4,"all four landmarks are independent public lots")
 for lot:Dictionary in landmarks:
  var view:Dictionary=game.public_controller.visual(lot)
  for i in 240:
   if not view.is_empty():break
   await process_frame;view=game.public_controller.visual(lot)
  check(not view.is_empty() and view.image.get_used_rect().has_area(),"real directional model visible: "+str(lot.public_asset_id))
 for i in 5:await process_frame
 var field:=Rect2(0,0,root.size.x,game.dock.get_global_rect().position.y).grow(-4)
 check(root.size==Vector2i(1440,900),"native 1440x900 review viewport")
 # Fit the opaque rendered art, including the 92 m spire, above the real HUD.
 var bounds:=Rect2()
 for lot:Dictionary in landmarks:
  var box:=art_rect(game,lot)
  if box.has_area():bounds=box if not bounds.has_area() else bounds.merge(box)
 if bounds.has_area():
  for route:Dictionary in city.transit_routes:
   for p:Vector2 in route.points:bounds=bounds.expand(game.screen(p))
  var inner:=field.grow(-24)
  var ratio:=minf(inner.size.x/bounds.size.x,inner.size.y/bounds.size.y)
  game.origin=inner.get_center()-(bounds.get_center()-game.origin)*ratio
  game.map_zoom*=ratio;game.refresh()
  for i in 5:await process_frame
 for lot:Dictionary in landmarks:
  var rect:=art_rect(game,lot)
  check(rect.has_area() and field.encloses(rect),"overview contains full "+str(lot.public_asset_id)+" "+str(rect)+" field "+str(field))
 var connected:Array=city.transit_routes.filter(func(r):return not r.has("station_id"))
 check(station.ok and station.record.get("station_ports",[]).size()==8 and connected.size()==8,"all eight connected approaches required for both views")
 var overview:Image
 if not out.is_empty() and failures==0:
  await RenderingServer.frame_post_draw
  overview=root.get_texture().get_image()
 if station.ok:
  snap(game,station.record.position,Vector2(root.size.x*.5,root.size.y*.40),2.5)
  for i in 8:await process_frame
  var rect:=art_rect(game,station.record)
  check(rect.has_area() and field.encloses(rect),"detail contains full station: "+str(rect))
  for approach:Dictionary in connected:
   check(field.has_point(game.screen(approach.points[0])) and field.has_point(game.screen(approach.points[-1])),"detail contains full approach "+str(approach.id))
 if not out.is_empty() and failures==0:
  await RenderingServer.frame_post_draw
  check(overview.save_png(out.path_join("landmarks.png"))==OK,"save four landmarks")
  check(root.get_texture().get_image().save_png(out.path_join("central-station.png"))==OK,"save four connected track pairs")
 game.free();await process_frame
 print("RESULT %d/%d landmark viewport checks passed"%[checks-failures,checks]);quit(1 if failures else 0)
