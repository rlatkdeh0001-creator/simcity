extends SceneTree
## F5b bankruptcy UI (user choice s3-B). Verdicts come from the existing loan model
## (loan_account.gd / city_model.gd); this suite checks what the player sees and can do.
const Save=preload("res://core/save_game.gd")
const DIR:="user://f5b-bankruptcy-test"
const PALETTE:=["142b37","38515e","edf4f5","36b7ff","d63a2f"]
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures+=1;push_error(label)
 return ok
func click(point:Vector2):
 var motion:=InputEventMouseMotion.new();motion.position=point;root.push_input(motion);await process_frame
 for pressed in [true,false]:
  var event:=InputEventMouseButton.new();event.position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed;root.push_input(event);await process_frame
func key(code:Key):
 for pressed in [true,false]:
  var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=pressed;root.push_input(event);await process_frame
func clean():
 var dir:=DirAccess.open(DIR)
 if dir==null:return
 for file in dir.get_files():dir.remove(file)
func descendants(node:Node)->Array:
 var found:Array=[node]
 for child in node.get_children():found.append_array(descendants(child))
 return found
func wait_scene(old)->Node:
 var started:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-started<120000:
  await process_frame
  if current_scene!=null and current_scene!=old and current_scene.get("city")!=null and current_scene.city.simulation!=null and current_scene.city.simulation.is_ready():return current_scene
 return null
func fixture(negative:int):
 var model=load("res://core/city_model.gd").new();model.happiness_enabled=false;model.population_enabled=false
 model.funds=-1;model.loans.negative_days=negative;model.loans.evaluated_day=negative;model.loans.last_day=negative
 model.clock.game_seconds=(negative+1)*86400.0-48;model.utilities.elapsed=(negative+1)*86400.0-48
 model.enable_simulation_worker();model.simulation.worker.Suspend()
 return model
func publish_next_month(game,model):
 # Same real worker path as test_loan_ui: final main utility interval, then publication.
 game.city=model;game.bind_status_events();game.budget_window.bind_model(model)
 model.advance_society(2);model.simulation.validation_publish();model.advance_utilities(2)
 model.simulation.resume();model.advance_society(2);model.simulation.validation_publish()
func layout_checks(game,size:Vector2i,what:String):
 root.size=size
 for i in 3:await process_frame
 var bk=game.bankruptcy;var view:=Rect2(Vector2.ZERO,Vector2(size))
 var top:Control=bk.band if bk.warning_visible() else bk.panel
 check(view.encloses(top.get_global_rect()),"%s fits %s: %s"%[what,size,top.get_global_rect()])
 for node in descendants(top):
  if not node is Control or not node.is_visible_in_tree():continue
  if node is Label or node is Button:check(node.get_theme_font_size("font_size")>=18,"%s text >=18px: %s"%[what,node.name])
  if node is Button:check(node.size.y>=40 and node.size.x>=40,"%s button >=40px: %s %s"%[what,node.text,node.size])
  if node is Label or node is Button:check(view.encloses(node.get_global_rect()),"%s child inside window: %s"%[what,node.name])
  if node is ColorRect:check(node.color.a==1.0 and node.color.to_html(false) in PALETTE,"%s opaque palette colour %s"%[what,node.color.to_html()])
 var face:StyleBoxFlat=top.get_theme_stylebox("panel")
 check(face.bg_color.a==1.0 and face.bg_color.to_html(false) in PALETTE and face.border_color.to_html(false)=="d63a2f","%s opaque palette face with red border"%what)
func _initialize():run.call_deferred()
func run():
 root.size=Vector2i(1920,1080)
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR));clean()
 var game=load("res://main.tscn").instantiate();game.paused=true
 root.add_child(game);current_scene=game
 for i in 240:
  await process_frame
  if game.city.simulation.is_ready():break
 var bk=game.bankruptcy;bk.save_dir=DIR
 check(bk!=null and not bk.warning_visible() and not bk.screen_visible(),"healthy city shows neither band nor face")
 var healthy:String=DIR.path_join("healthy.cdsave")
 check(Save.save(game.city,healthy,{"map_zoom":game.map_zoom,"origin":game.origin,"simulation_speed":1.0}).ok,"pre-bankruptcy save through S1")
 game.city.simulation.shutdown()
 # --- 3-month warning band through the real published verdict ---
 var warning=fixture(2)
 game.city=warning;game.bind_status_events();game.budget_window.bind_model(warning);game.refresh_status()
 check(warning.loan_status().negative_days==2 and not bk.warning_visible(),"second deficit month: no band")
 publish_next_month(game,warning)
 check(warning.loan_status().negative_days==3 and bk.warning_visible() and not bk.screen_visible(),"third deficit month publishes the warning band")
 check(bk.band_title.text=="적자 3달째" and bk.band_detail.text=="파산까지 3달","band wording follows s3-B")
 check(not game.hud.visible and "경고" in game.hud.text,"band replaces the old HUD line (text kept for existing feedback)")
 var band_rect:Rect2=bk.band.get_global_rect()
 check(is_equal_approx(band_rect.get_center().x,960) and band_rect.position.y==14 and band_rect.size==Vector2(600,64),"band is 600x64 at the top centre: %s"%band_rect)
 await layout_checks(game,Vector2i(1280,820),"band");await layout_checks(game,Vector2i(1920,1080),"band")
 await click(bk.budget_button.get_global_rect().get_center())
 check(game.budget_window.visible and not bk.warning_visible(),"band [예산] opens the budget window and the band yields the top")
 game.budget_window.close();await process_frame
 check(bk.warning_visible(),"band returns after the budget window closes")
 await click(bk.loan_button.get_global_rect().get_center())
 check(game.budget_window.visible and game.budget_window.loan.has_focus(),"band [대출] opens the budget window on the loan gauge")
 game.budget_window.close();await process_frame
 # Recovery: the existing reset rule (balance >= 0) clears the streak and the band.
 warning.funds=1000;warning.loans.observe_balance(warning.treasury_balance());warning.economic_changed.emit()
 check(warning.loans.negative_days==0 and not bk.warning_visible(),"recovery above zero removes the band")
 warning.simulation.shutdown()
 # --- 6-month bankruptcy face through the real published verdict ---
 var failed=fixture(5)
 game.city=failed;game.bind_status_events();game.budget_window.bind_model(failed);game.refresh_status()
 check(not bk.screen_visible() and bk.warning_visible(),"fifth month still shows only the band")
 game.activate_tool("road")
 publish_next_month(game,failed)
 check(failed.loan_status().bankrupt and bk.screen_visible() and not bk.warning_visible(),"sixth deficit month opens the bankruptcy face")
 check(game.mode=="select" and not game.drawer.visible and not game.hud.visible,"bankruptcy closes tools and the old HUD line")
 var pips:Array=bk.pips.get_children().filter(func(n):return n is ColorRect)
 check(pips.size()==6 and bk.pip_caption.text=="6달 연속 적자","six red month pips")
 check(bk.date_label.text=="%d년 %d일"%[failed.clock.year(),failed.clock.day()%12+1] and bk.funds_label.text==failed.Economy.format_amount(failed.funds),"face shows date and funds: %s %s"%[bk.date_label.text,bk.funds_label.text])
 check(bk.save_paths==[healthy] and bk.save_buttons.size()==1,"face lists the existing S1 saves: %s"%[bk.save_paths])
 var face_rect:Rect2=bk.panel.get_global_rect()
 check(face_rect.position.x==1320 and face_rect.size==Vector2(600,1080),"face is the right 600px column at 1920: %s"%face_rect)
 # Time stop and input block.
 var frozen:float=failed.clock.game_seconds;var money:int=failed.funds;var zoom:float=game.map_zoom;var origin:Vector2=game.origin
 game.paused=false;game._process(100);await process_frame
 check(failed.clock.game_seconds==frozen and failed.funds==money,"bankruptcy keeps time stopped")
 var dock_buttons:Array=descendants(game.dock).filter(func(n):return n is Button and n.is_visible_in_tree() and n.get_global_rect().get_center().x<1200)
 check(not dock_buttons.is_empty(),"dock has buttons left of the face")
 for b in dock_buttons.slice(0,3):await click(b.get_global_rect().get_center())
 check(not game.budget_window.visible and not game.drawer.visible and bk.screen_visible(),"dock buttons are covered by the shade")
 var roads:int=failed.roads.size()
 await click(Vector2(400,500))
 for pressed in [true,false]:
  var wheel:=InputEventMouseButton.new();wheel.position=Vector2(400,500);wheel.button_index=MOUSE_BUTTON_WHEEL_UP;wheel.pressed=pressed;root.push_input(wheel);await process_frame
 await key(KEY_W);await key(KEY_RIGHT);await key(KEY_ESCAPE);game._process(0.5)
 check(failed.roads.size()==roads and game.map_zoom==zoom and game.origin==origin and bk.screen_visible(),"map clicks, wheel and keys cannot act while bankrupt")
 check(not failed.add_road(PackedVector2Array([Vector2(2,40),Vector2(60,40)]),"local",true,2,true).ok,"model still rejects edits (existing verdict)")
 await layout_checks(game,Vector2i(1280,820),"face")
 check(bk.panel.get_global_rect().size.x==540,"face narrows to 540px at 1280")
 await layout_checks(game,Vector2i(1920,1080),"face")
 # Bankrupt save -> load restores the face (chosen over forbidding the save).
 var broke:String=DIR.path_join("bankrupt.cdsave")
 var bankrupt_saved:Dictionary=Save.save(failed,broke,{"map_zoom":game.map_zoom,"origin":game.origin,"simulation_speed":1.0})
 check(bankrupt_saved.ok,"a bankrupt city can be saved through S1: %s"%[bankrupt_saved])
 bk.refresh_saves()
 for i in 3:await process_frame
 check(bk.save_paths.size()==2 and bk.save_paths.has(broke),"face refreshes the save list")
 var target:Button=bk.save_buttons[bk.save_paths.find(broke)]
 await click(target.get_global_rect().get_center())
 var restored=await wait_scene(game)
 if not check(restored!=null,"clicking a save loads it"):
  print("DEBUG scene=%s msg=%s status=%s sim_ready=%s"%[current_scene,game.message if is_instance_valid(game) else "freed",bk.status_label.text if is_instance_valid(bk) else "freed",current_scene.city.simulation.is_ready() if current_scene!=null and current_scene.get("city")!=null and current_scene.city.simulation!=null else "none"])
  finish();return
 for i in 3:await process_frame
 check(restored.city.loans.bankrupt and restored.bankruptcy.screen_visible(),"bankrupt save restores the bankruptcy face")
 game=restored;bk=game.bankruptcy;bk.save_dir=DIR;bk.refresh_saves()
 for i in 3:await process_frame
 # Load the pre-bankruptcy save: face disappears and play continues.
 await click(bk.save_buttons[bk.save_paths.find(healthy)].get_global_rect().get_center())
 var recovered=await wait_scene(game)
 if not check(recovered!=null,"pre-bankruptcy save loads from the face"):finish();return
 game=recovered;bk=game.bankruptcy;bk.save_dir=DIR
 for i in 3:await process_frame
 check(not game.city.loans.bankrupt and not bk.screen_visible() and not bk.warning_visible(),"loaded pre-bankruptcy city has no face or band")
 if game.paused:game.toggle_pause()
 var start:float=game.city.clock.game_seconds
 var waited:=Time.get_ticks_msec()
 while game.city.clock.game_seconds<=start and Time.get_ticks_msec()-waited<20000:await process_frame
 check(not game.paused and game.city.clock.game_seconds>start,"loaded city runs normally: %s -> %s"%[start,game.city.clock.game_seconds])
 # New game from the face (sixth month through the real worker publication).
 game.city.simulation.shutdown()
 var again=fixture(5)
 publish_next_month(game,again)
 check(again.loan_status().bankrupt and bk.screen_visible(),"face appears again at six months")
 for i in 3:await process_frame
 await click(bk.new_game_button.get_global_rect().get_center())
 var fresh=await wait_scene(game)
 if fresh==null:print("DEBUG new game: current=%s path=%s same=%s status=%s msg=%s"%[current_scene,current_scene.scene_file_path if current_scene!=null else "",current_scene==game,bk.status_label.text if is_instance_valid(bk) else "freed",game.message if is_instance_valid(game) else "freed"])
 if check(fresh!=null,"새 게임 opens the existing new-game scene"):
  check(fresh.scene_file_path=="res://new_game.tscn" and not fresh.city.loans.bankrupt and fresh.city.funds>0 and not fresh.bankruptcy.screen_visible(),"new game starts clean: %s funds=%s"%[fresh.scene_file_path,fresh.city.funds])
 finish()
func finish():
 clean();DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR))
 print("F5B_BANKRUPTCY checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
