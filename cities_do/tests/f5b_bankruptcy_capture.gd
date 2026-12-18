extends SceneTree
## F5b native captures (GL, not headless): deficit warning band and bankruptcy face at 1920x1080
## and 1280x820. Usage: --script res://tests/f5b_bankruptcy_capture.gd -- --capture-dir=<absolute dir>
const Save=preload("res://core/save_game.gd")
const DIR:="user://f5b-capture-saves"
var output:=""
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures+=1;push_error(label)
 return ok
func clean():
 var dir:=DirAccess.open(DIR)
 if dir==null:return
 for file in dir.get_files():dir.remove(file)
func shot(name:String)->String:
 await process_frame;await process_frame
 await RenderingServer.frame_post_draw
 var path:=output.path_join(name)
 var image:=root.get_texture().get_image()
 check(image.save_png(path)==OK,"saved "+path)
 print("CAPTURE %s %dx%d"%[path,image.get_width(),image.get_height()])
 return path
func _initialize():run.call_deferred()
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
 if not check(DisplayServer.get_name()!="headless" and output.is_absolute_path(),"native run with absolute --capture-dir"):finish();return
 DirAccess.make_dir_recursive_absolute(output)
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR));clean()
 for size in [Vector2i(1920,1080),Vector2i(1280,820)]:
  root.size=size
  var city=preload("res://tests/budget_fixture.gd").create()
  city.city_name="새봄시"
  var game=load("res://main.tscn").instantiate()
  game.city=city;game.paused=true
  root.add_child(game);current_scene=game
  for i in 240:
   await process_frame
   if city.simulation!=null and city.simulation.is_ready():break
  for slot in ["dev","f5b-sample"]:
   if not FileAccess.file_exists(DIR.path_join(slot+".cdsave")):
    check(Save.save(city,DIR.path_join(slot+".cdsave"),{"map_zoom":game.map_zoom,"origin":game.origin,"simulation_speed":1.0}).ok,"sample save "+slot)
    OS.delay_msec(1100) # distinct modified times -> stable newest-first order
  game.set_process(false);city.simulation.worker.Suspend()
  game.bankruptcy.save_dir=DIR
  city.funds=-12480;city.loans.negative_days=3;city.loans.evaluated_day=3
  game.refresh_status()
  for i in 10:await process_frame
  check(game.bankruptcy.warning_visible(),"band visible for capture")
  await shot("warning-%d.png"%size.x)
  city.funds=-19620;city.loans.negative_days=6;city.loans.evaluated_day=6;city.loans.bankrupt=true
  city.clock.game_seconds=6*86400.0+3600
  game.refresh_status()
  for i in 10:await process_frame
  check(game.bankruptcy.screen_visible() and game.bankruptcy.save_buttons.size()==2,"face visible with two saves for capture")
  var face:Rect2=game.bankruptcy.panel.get_global_rect()
  print("FACE %s %s new_game=%s saves=%s"%[size,face,game.bankruptcy.new_game_button.get_global_rect(),game.bankruptcy.save_buttons.map(func(b):return b.get_global_rect())])
  await shot("bankrupt-%d.png"%size.x)
  city.simulation.shutdown()
  game.queue_free();current_scene=null
  for i in 5:await process_frame
 finish()
func finish():
 clean();DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR))
 print("F5B_CAPTURE checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
