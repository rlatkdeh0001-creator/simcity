extends SceneTree
## Render the delivered GLBs via the same directional view used for placed facilities.
func _initialize():run.call_deferred()
func run():
 var views:=preload("res://core/building_views.gd").new();root.add_child(views)
 var ctl:=preload("res://core/public_placement_controller.gd").new()
 var game:=GameContext.new();game.city=preload("res://core/city_model.gd").new();ctl.view=game
 for row:Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://assets/landmarks/catalog.json")).facilities:
  var entry:=ctl.asset(row.id)
  var rendered:=views.view(entry,Vector2.DOWN)
  for i in 120:
   if not rendered.is_empty():break
   await process_frame
   rendered=views.view(entry,Vector2.DOWN)
  if rendered.is_empty():printerr("Failed to render ",row.id);quit(1);return
  var image:Image=rendered.image;var bounds:=image.get_used_rect()
  if bounds.size.x<16 or bounds.size.y<16:printerr("Empty landmark ",row.id);quit(1);return
  var crop:=image.get_region(bounds);var scale:=minf(236.0/bounds.size.x,160.0/bounds.size.y)
  crop.resize(maxi(1,roundi(bounds.size.x*scale)),maxi(1,roundi(bounds.size.y*scale)),Image.INTERPOLATE_LANCZOS)
  var panel:=Image.create(256,224,false,Image.FORMAT_RGBA8);panel.fill(Color("243b47"))
  panel.blend_rect(crop,Rect2i(Vector2i.ZERO,crop.get_size()),Vector2i((256-crop.get_width())/2,12+(160-crop.get_height())/2))
  if panel.save_png(ProjectSettings.globalize_path(row.preview))!=OK:quit(1);return
  print("LANDMARK_PREVIEW ",row.id," ",entry.height_m,"m")
 ctl.free();game.free();views.queue_free();await process_frame;quit()
class GameContext extends Node:
 var city
