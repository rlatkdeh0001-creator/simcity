extends SceneTree
## F5c native captures (GL, not headless): budget window trade tab at 1920x1080 and 1280x820.
## Usage: --script res://tests/f5c_trade_capture.gd -- --capture-dir=<absolute dir>
const Trade=preload("res://core/trade_contracts.gd")
var output:=""
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures+=1;push_error(label)
 return ok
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
 for size in [Vector2i(1920,1080),Vector2i(1280,820)]:
  root.size=size
  var city=preload("res://tests/budget_fixture.gd").create()
  city.city_name="새봄시"
  city.set_meta(&"trade_demand",{"food":260,"coal":60,"oil":100,"med":30})
  city.set_meta(&"trade_supply",{"power":40})
  for deal in [["neighbor_peer_a","food","buy",300,6],["neighbor_peer_a","coal","buy",80,6],["neighbor_peer_b","oil","buy",120,4],["neighbor_advanced","med","buy",40,8],["neighbor_developed","power","sell",30,12]]:
   check(city.sign_trade_contract(deal[0],deal[1],deal[2],deal[3],deal[4]).ok,"sample contract "+str(deal))
  city.clock.game_seconds=2*86400.0 # one settled month for the totals
  var game=load("res://main.tscn").instantiate()
  game.city=city;game.paused=true
  root.add_child(game);current_scene=game
  for i in 240:
   await process_frame
   if city.simulation!=null and city.simulation.is_ready():break
  game.set_process(false);city.simulation.worker.Suspend()
  game.open_budget()
  for i in 3:await process_frame
  var budget=game.budget_window
  budget.show_tab("교역")
  var trade=budget.trade_panel
  trade.select("neighbor_peer_b","coal");trade.quantity.value=100;trade.months.value=6
  trade.cancel_pressed(city.trade.contracts[1].id) # red confirmation state on Ironfield coal
  var away:=InputEventMouseMotion.new();away.position=Vector2(size.x*0.4,50);root.push_input(away) # no hover outline in the capture
  for i in 6:await process_frame
  check(trade.cards.size()==5 and trade.cards[city.trade.contracts[1].id].button.text=="확인","five contracts, one awaiting confirmation")
  var heads:Array=trade.headers.map(func(h):return h.get_global_rect())
  var cols:Array=Trade.neighbors().map(func(n):return trade.cells[n.id+"/water"].get_global_rect())
  print("LAYOUT %s panel=%s heads=%s last_row=%s edit=%s edit_right=%s list=%s"%[size,budget.panel.get_global_rect(),heads,cols,trade.edit.get_global_rect(),trade.edit_right.get_global_rect(),trade.list_column.get_global_rect()])
  await shot("trade-%d.png"%size.x)
  city.simulation.shutdown()
  game.queue_free();current_scene=null
  for i in 5:await process_frame
 finish()
func finish():
 print("F5C_CAPTURE checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
