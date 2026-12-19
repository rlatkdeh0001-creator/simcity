extends SceneTree
## F7a menus (DECISION_KO.md B): start scene = main menu, 새 도시, Esc menu (tool cancel first,
## time stop), save/load card (save, overwrite, rename, delete confirm), 3-slot autosave
## rotation, exit save -> 이어하기 restores the same city, bankruptcy flow kept.
## Saves go to user://f7a-menus-test only. Native run with -- --capture-dir=<abs dir> also
## writes the 1920x1080 / 1280x820 captures.
const Slots=preload("res://core/save_slots.gd")
const Text=preload("res://core/menu_text.gd")
const Settings=preload("res://core/game_settings.gd")
const DIR:="user://f7a-menus-test"
const PALETTE:=["142b37","38515e","edf4f5","36b7ff","d63a2f"]
var checks:=0
var failures:=0
var output:=""
func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures+=1;push_error(label)
 return ok
func frames(n:int=3):
 for i in n:await process_frame
func click(point:Vector2):
 var motion:=InputEventMouseMotion.new();motion.position=point;root.push_input(motion);await process_frame
 for pressed in [true,false]:
  var event:=InputEventMouseButton.new();event.position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed;root.push_input(event);await process_frame
var missed:=0
func press(b:Control):
 await frames(2)
 var hit:=[false]
 var mark:=func():hit[0]=true
 b.pressed.connect(mark,CONNECT_ONE_SHOT)
 await click(b.get_global_rect().get_center())
 if hit[0]:return
 if is_instance_valid(b) and b.pressed.is_connected(mark):b.pressed.disconnect(mark)
 # Headless: a missed click is a failure. Native capture runs share the desktop with other
 # windows (focus/cursor), so a missed synthetic click is counted and the button fired.
 if output.is_empty():check(false,"click reached %s"%b.name);return
 missed+=1;print("DEBUG native click missed %s (fired directly)"%b.name)
 if is_instance_valid(b):b.pressed.emit()
 await frames(2)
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
func wait_game(old)->Node:
 var started:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-started<180000:
  await process_frame
  if current_scene!=null and current_scene!=old and current_scene.get("city")!=null and current_scene.city.simulation!=null and current_scene.city.simulation.is_ready():
   await frames(3);return current_scene
 return null
func wait_menu(old)->Node:
 var started:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-started<60000:
  await process_frame
  if current_scene!=null and current_scene!=old and current_scene.scene_file_path=="res://main_menu.tscn":
   await frames(3);return current_scene
 return null
func shot(name:String):
 if output.is_empty():return
 await frames(2)
 await RenderingServer.frame_post_draw
 var path:=output.path_join(name)
 var image:=root.get_texture().get_image()
 check(image.save_png(path)==OK,"saved "+path)
 print("CAPTURE %s %dx%d"%[path,image.get_width(),image.get_height()])
## UI rules on every visible Control under `top`: inside the window, text >=18px,
## buttons >=40px, opaque palette faces.
func layout_checks(top:Control,what:String):
 for size in [Vector2i(1280,820),Vector2i(1920,1080)]:
  root.size=size
  await frames(4)
  var view:=Rect2(Vector2.ZERO,Vector2(size))
  var bad:=[]
  for node in descendants(top):
   if not node is Control or not node.is_visible_in_tree():continue
   if node is Label or node is Button or node is LineEdit:
    if node.get_theme_font_size("font_size")<18:bad.append("font %s"%node.name)
    if not view.grow(0.5).encloses(node.get_global_rect()):bad.append("outside %s %s"%[node.name,node.get_global_rect()])
   if node is Button and (node.size.y<40 or node.size.x<40):bad.append("button %s %s"%[node.text,node.size])
   if node is ColorRect and not (node.color.a==1.0 and node.color.to_html(false) in PALETTE):bad.append("colour %s"%node.color.to_html())
   if node is PanelContainer:
    var face=node.get_theme_stylebox("panel")
    if face is StyleBoxFlat and not (face.bg_color.a==1.0 and face.bg_color.to_html(false) in PALETTE and face.border_color.to_html(false) in PALETTE):bad.append("face %s"%node.name)
  check(bad.is_empty(),"%s UI rules at %s: %s"%[what,size,bad])
 root.size=Vector2i(1920,1080);await frames(3)
func capture_both(top_name:String):
 if output.is_empty():return
 for size in [Vector2i(1920,1080),Vector2i(1280,820)]:
  root.size=size;await frames(6)
  await shot("%s-%d.png"%[top_name,size.x])
 root.size=Vector2i(1920,1080);await frames(3)

func _initialize():run.call_deferred()
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
 if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
 root.size=Vector2i(1920,1080)
 Slots.directory=DIR
 # F7b: settings file in the test folder too (the real user://settings.cfg is never read or written).
 Settings.path=DIR.path_join("settings.cfg");Settings.loaded=false;Settings.started=false
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR));clean()
 # --- start scene: main menu, empty saves ---
 var start:String=ProjectSettings.get_setting("application/run/main_scene")
 check(start=="res://main_menu.tscn","start scene is the main menu: %s"%start)
 change_scene_to_file(start)
 var menu=await wait_menu(null)
 if not check(menu!=null,"main menu opens"):finish();return
 check(Slots.menu_session,"main menu enables the menu session")
 var order:Array=menu.new_button.get_parent().get_children().map(func(b):return b.text)
 check(order==["새 도시","이어하기","불러오기","설정","종료"],"menu order 새 도시 first: %s"%[order])
 check(menu.continue_button.disabled and menu.new_button.has_focus(),"no save: 이어하기 disabled, focus on 새 도시")
 check(not menu.settings_button.disabled,"설정 is enabled (F7b settings card)")
 check(menu.logo.text=="CITIES_DO","logo is the text CITIES_DO")
 check(menu.card.size==Vector2(880,416),"menu card 880x416: %s"%menu.card.size)
 await layout_checks(menu,"main menu (empty)")
 for key_name in Text.KO:check(Text.KO[key_name] is String,"text table entry "+key_name)
 # --- 새 도시 -> official-map game scene ---
 await press(menu.new_button)
 var game=await wait_game(menu)
 if not check(game!=null,"새 도시 opens the game"):finish();return
 check(game.scene_file_path=="res://new_game.tscn" and game.city.map_id==1,"new city uses new_game.tscn (official map): %s"%game.scene_file_path)
 check(not game.pause_menu_open(),"game starts without the Esc menu")
 # --- Esc: tool cancel first ---
 game.activate_tool("road");await frames(2)
 check(game.esc_has_work(),"road tool counts as something to cancel")
 await key(KEY_ESCAPE)
 check(game.mode=="select" and not game.pause_menu_open(),"first Esc cancels the road tool, no menu (mode=%s)"%game.mode)
 var presses:=0
 while game.esc_has_work() and presses<3:
  await key(KEY_ESCAPE);presses+=1
  check(not game.pause_menu_open(),"Esc with something to cancel never opens the menu")
 check(not game.esc_has_work(),"nothing left to cancel")
 game.city.city_name="강변시"
 if game.paused:game.toggle_pause()
 var t0:float=game.city.clock.game_seconds
 var waited:=Time.get_ticks_msec()
 while game.city.clock.game_seconds<=t0 and Time.get_ticks_msec()-waited<60000:
  game._process(0.2);await process_frame
 check(game.city.clock.game_seconds>t0,"time runs before the menu")
 await key(KEY_ESCAPE)
 if not game.pause_menu_open():
  print("DEBUG esc: work=%s milestone=%s overview=%s budget=%s focus=%s paused=%s"%[game.esc_has_work(),game.milestone_notice.visible,game.overview!=null and game.overview.visible,game.budget_window.visible,root.gui_get_focus_owner(),game.paused])
 check(game.pause_menu_open(),"Esc with nothing to cancel opens the Esc menu")
 var menu_titles:Array=game.pause_menu.resume_button.get_parent().get_children().filter(func(n):return n is Button).map(func(b):return b.text)
 check(menu_titles==["계속","저장","불러오기","설정","메인 메뉴로","종료"],"Esc menu buttons: %s"%[menu_titles])
 check(not game.pause_menu.settings_button.disabled,"Esc menu 설정 is enabled (F7b settings card)")
 var frozen:float=game.city.clock.game_seconds
 game._process(100.0);await frames(5)
 check(game.city.clock.game_seconds==frozen and not game.paused,"Esc menu stops time without touching the pause button")
 var zoom:float=game.map_zoom;var origin:Vector2=game.origin
 await key(KEY_W);await click(Vector2(200,200))
 for pressed in [true,false]:
  var wheel:=InputEventMouseButton.new();wheel.position=Vector2(200,200);wheel.button_index=MOUSE_BUTTON_WHEEL_UP;wheel.pressed=pressed;root.push_input(wheel);await process_frame
 check(game.map_zoom==zoom and game.origin==origin and game.pause_menu_open(),"map input is blocked under the Esc menu")
 await layout_checks(game.pause_menu.root,"Esc menu")
 for size in [Vector2i(1280,820),Vector2i(1920,1080)]:
  root.size=size;await frames(4)
  var card_rect:Rect2=game.pause_menu.card.get_global_rect()
  check(card_rect.end.y<=game.dock.global_position.y and absf(card_rect.get_center().x-size.x/2.0)<1.0,"Esc card centred above the dock at %s: %s dock=%s"%[size,card_rect,game.dock.global_position.y])
 root.size=Vector2i(1920,1080);await frames(3)
 await capture_both("esc-menu")
 await key(KEY_ESCAPE)
 check(not game.pause_menu_open(),"Esc closes the Esc menu")
 await key(KEY_ESCAPE)
 check(game.pause_menu_open(),"Esc reopens it")
 await press(game.pause_menu.resume_button)
 check(not game.pause_menu_open(),"계속 closes the menu")
 # --- F6 views and notices under Esc (F9 base: F7 menus + F6 views) ---
 game.toggle_info_view("traffic");await frames(2)
 check(game.info_view.current=="traffic" and game.esc_has_work(),"an open info view counts as something to cancel")
 game.activate_tool("road");await frames(2)
 await key(KEY_ESCAPE)
 check(game.mode=="select" and game.info_view.current=="traffic" and not game.pause_menu_open(),"Esc cancels the tool first and keeps the view (mode=%s view=%s)"%[game.mode,game.info_view.current])
 var cancels:=0
 while game.esc_has_cancel() and cancels<3:
  await key(KEY_ESCAPE);cancels+=1
 await key(KEY_ESCAPE)
 check(game.info_view.current=="" and not game.pause_menu_open(),"next Esc closes the view without opening the menu")
 check(not game.esc_has_work(),"nothing left to cancel after the view closes")
 game.toggle_info_view("traffic");await frames(2)
 var alerts=game.problem_alerts
 alerts.auto=false;alerts._add("deficit",[]);alerts.visible=true;alerts.layout();await frames(2)
 game.open_pause_menu();await frames(2)
 check(game.pause_menu_open() and game.info_view.current=="traffic","the menu can open over a view")
 await click(game.info_bar.buttons["happiness"].get_global_rect().get_center());await frames(2)
 check(game.info_view.current=="traffic","view bar click is blocked under the Esc menu")
 await click(alerts.alerts["deficit"].row.get_global_rect().get_center());await frames(2)
 check(not game.budget_window.visible and alerts.selected=="","notice click is blocked under the Esc menu")
 await key(KEY_ESCAPE)
 check(not game.pause_menu_open() and game.info_view.current=="traffic","Esc closes the menu and leaves the view on")
 await press(game.info_bar.buttons["happiness"])
 check(game.info_view.current=="happiness","without the menu the same view bar click switches the view")
 await press(alerts.alerts["deficit"].row)
 check(game.budget_window.visible and alerts.selected=="deficit","without the menu the same notice click opens the budget")
 await key(KEY_ESCAPE)
 check(not game.budget_window.visible and game.info_view.current=="happiness" and not game.pause_menu_open(),"Esc closes the budget first")
 alerts.dismiss("deficit");alerts.auto=true
 await key(KEY_ESCAPE)
 check(game.info_view.current=="" and not game.pause_menu_open(),"then Esc closes the view")
 # --- save card: save new, overwrite, rename, delete ---
 await key(KEY_ESCAPE)
 await press(game.pause_menu.save_button)
 var card=game.pause_menu.save_load
 check(card.visible and not game.pause_menu.card.visible and card.name_edit.is_visible_in_tree(),"저장 opens the save/load card with the name field")
 check(card.empty_label.visible and card.rows.is_empty(),"empty list says there are no saves")
 card.name_edit.text="강변시 수동"
 await press(card.save_button)
 check(card.entries.size()==1 and card.entries[0].label=="강변시 수동" and card.entries[0].kind=="manual" and not card.status_label.visible,"manual save appears in the list: %s"%[card.entries])
 var manual_path:String=card.entries[0].path
 check(FileAccess.file_exists(manual_path) and FileAccess.file_exists(Slots.meta_path(manual_path)),"manual save writes the container and its sidecar")
 if DisplayServer.get_name()!="headless":
  var thumb:=Image.load_from_file(Slots.thumb_path(manual_path))
  check(thumb!=null and thumb.get_size()==Slots.THUMB_SIZE,"native run stores a 528x297 thumbnail")
 else:check(not FileAccess.file_exists(Slots.thumb_path(manual_path)),"headless run skips the thumbnail")
 check(card.detail_population.text.begins_with("인구 ") and card.detail_date.text.begins_with("게임 날짜 ") and card.detail_time.text.begins_with("저장 시각 "),"detail shows population, game date and real save time")
 var first_time:float=card.entries[0].saved_unix
 await press(card.rows[0]);OS.delay_msec(20)
 await press(card.overwrite_button)
 check(card.entries.size()==1 and card.entries[0].path==manual_path and card.entries[0].saved_unix>first_time and card.entries[0].label=="강변시 수동","덮어쓰기 rewrites the same slot")
 await press(card.rename_button)
 check(card.dialog_open() and card.dialog_edit.visible and card.dialog_edit.text=="강변시 수동","이름 바꾸기 opens the name box")
 card.dialog_edit.text="강변시 봄"
 await press(card.dialog_ok)
 check(not card.dialog_open() and card.entries[0].label=="강변시 봄" and card.entries[0].path==manual_path,"rename keeps the file and changes the label")
 card.name_edit.text="지울 도시"
 await press(card.save_button)
 check(card.entries.size()==2 and card.entries[0].label=="지울 도시" and card.selected==0,"second save is newest and selected")
 var doomed:String=card.entries[0].path
 await press(card.delete_button)
 check(card.dialog_open() and card.dialog_text.text=="‘지울 도시’를 삭제할까요?" and not card.dialog_edit.visible,"삭제 asks first: %s"%card.dialog_text.text)
 var ok_face:StyleBoxFlat=card.dialog_ok.get_theme_stylebox("normal")
 var dialog_face:StyleBoxFlat=card.dialog.get_theme_stylebox("panel")
 check(ok_face.bg_color.to_html(false)=="d63a2f" and dialog_face.border_color.to_html(false)=="36b7ff" and card.dialog.size==Vector2(520,220),"confirm box 520x220 with accent border and red 삭제")
 await layout_checks(card,"save/load card + delete confirm")
 await capture_both("save-load-confirm")
 await press(card.dialog_cancel)
 check(not card.dialog_open() and FileAccess.file_exists(doomed),"취소 keeps the save")
 await press(card.delete_button)
 await press(card.dialog_ok)
 check(not FileAccess.file_exists(doomed) and not FileAccess.file_exists(Slots.meta_path(doomed)) and card.entries.size()==1,"confirmed 삭제 removes the save and its sidecars")
 await layout_checks(card,"save/load card")
 await capture_both("save-load")
 await key(KEY_ESCAPE)
 check(not card.visible and game.pause_menu.card.visible and game.pause_menu_open(),"Esc closes the card back to the Esc menu")
 await key(KEY_ESCAPE)
 check(not game.pause_menu_open(),"second Esc resumes")
 # --- autosave: interval, deferral and 3-slot rotation ---
 game.autosave_elapsed=Slots.AUTOSAVE_SECONDS+1.0;game.drawing=true
 game._process(0.01)
 check(not FileAccess.file_exists(Slots.path_for("auto-1")) and game.autosave_elapsed>=Slots.AUTOSAVE_SECONDS,"autosave waits while a road is being drawn")
 game.drawing=false
 game._process(0.01)
 check(FileAccess.file_exists(Slots.path_for("auto-1")) and game.autosave_elapsed<1.0,"10-minute autosave writes auto-1 when drawing ends")
 for i in 3:
  OS.delay_msec(20)
  check(game.autosave_now().ok,"autosave %d"%(i+2))
 var autos:Array=Slots.list().filter(func(e):return e.kind=="auto")
 check(autos.size()==3,"autosave keeps exactly 3 slots: %d"%autos.size())
 check(autos[0].slot=="auto-1" and Slots.next_auto_slot()=="auto-2","4th autosave overwrote the oldest (auto-1); next is auto-2: %s"%[autos.map(func(e):return e.slot)])
 # --- 메인 메뉴로 writes the exit slot; 이어하기 restores the same city ---
 game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
 var exits:Array=Slots.list().filter(func(e):return e.kind=="exit")
 check(exits.size()==1,"window close request writes the exit (이어하기) slot")
 var close_time:float=exits[0].saved_unix if not exits.is_empty() else 0.0
 OS.delay_msec(20)
 if game.paused:game.toggle_pause()
 await frames(10)
 await key(KEY_ESCAPE)
 check(game.pause_menu_open(),"menu open before leaving")
 var saved_funds:int=game.city.funds
 var saved_seconds:float=game.city.clock.game_seconds
 var saved_people:int=game.city.population.stats().population
 var saved_roads:int=game.city.roads.size()
 await press(game.pause_menu.menu_button)
 menu=await wait_menu(game)
 if not check(menu!=null,"메인 메뉴로 returns to the main menu"):finish();return
 check(FileAccess.file_exists(Slots.path_for(Slots.EXIT_SLOT)) and Slots.latest().saved_unix>close_time,"leaving the game rewrites the exit (이어하기) slot")
 check(not menu.continue_button.disabled and menu.continue_button.has_focus() and menu.latest.slot==Slots.EXIT_SLOT,"이어하기 enabled and focused on the newest save: %s"%[menu.latest.get("slot")])
 check(menu.preview_name.text=="강변시" and menu.preview_line.text.begins_with("인구 "),"preview shows the city: %s / %s"%[menu.preview_name.text,menu.preview_line.text])
 await layout_checks(menu,"main menu")
 await capture_both("main-menu")
 # Load card from the menu is load-only.
 await press(menu.load_button)
 if not menu.save_load.visible:
  print("DEBUG load button %s root=%s stack=%s"%[menu.load_button.get_global_rect(),root.size,menu.get_node("Stack").get_global_rect()])
  await frames(10);await press(menu.load_button)
 check(menu.save_load.visible and not menu.save_load.name_edit.is_visible_in_tree() and not menu.save_load.overwrite_button.visible,"menu 불러오기 opens a load-only card")
 await key(KEY_ESCAPE)
 check(not menu.save_load.visible,"Esc closes the menu's load card")
 await press(menu.continue_button)
 var restored=await wait_game(menu)
 if not check(restored!=null,"이어하기 opens the saved city"):finish();return
 check(restored.city.city_name=="강변시" and restored.city.funds==saved_funds and restored.city.clock.game_seconds==saved_seconds and restored.city.population.stats().population==saved_people and restored.city.roads.size()==saved_roads,
  "이어하기 restores name/funds/date/population/roads: %s %s/%s %s/%s %s/%s"%[restored.city.city_name,restored.city.funds,saved_funds,restored.city.clock.game_seconds,saved_seconds,restored.city.population.stats().population,saved_people])
 game=restored
 # Load a manual save from the Esc menu.
 await key(KEY_ESCAPE)
 await press(game.pause_menu.load_button)
 card=game.pause_menu.save_load
 var manual_index:=-1
 for i in card.entries.size():
  if card.entries[i].path==manual_path:manual_index=i
 check(manual_index>=0,"manual save listed in game")
 await press(card.rows[manual_index])
 await press(card.load_button)
 var loaded=await wait_game(game)
 if not check(loaded!=null,"불러오기 opens the chosen save"):finish();return
 game=loaded
 # --- bankruptcy flow kept: Esc menu over the face, [새 게임] still new_game.tscn ---
 game.city.simulation.shutdown()
 var failed=fixture(5)
 publish_next_month(game,failed)
 await frames(3)
 check(failed.loan_status().bankrupt and game.bankruptcy.screen_visible(),"bankruptcy face appears")
 check(game.bankruptcy.save_dir==DIR,"bankruptcy list reads the same save folder")
 await key(KEY_ESCAPE)
 check(game.pause_menu_open() and game.bankruptcy.screen_visible(),"Esc over the bankruptcy face opens the Esc menu (메인 메뉴로 path)")
 await key(KEY_ESCAPE)
 check(not game.pause_menu_open() and game.bankruptcy.screen_visible(),"Esc again returns to the unchanged face")
 await press(game.bankruptcy.new_game_button)
 var fresh=await wait_game(game)
 check(fresh!=null and fresh.scene_file_path=="res://new_game.tscn" and not fresh.city.loans.bankrupt,"face [새 게임] still starts a new city")
 finish()

func fixture(negative:int):
 var model=load("res://core/city_model.gd").new();model.happiness_enabled=false;model.population_enabled=false
 model.funds=-1;model.loans.negative_days=negative;model.loans.evaluated_day=negative;model.loans.last_day=negative
 model.clock.game_seconds=(negative+1)*86400.0-48;model.utilities.elapsed=(negative+1)*86400.0-48
 model.enable_simulation_worker();model.simulation.worker.Suspend()
 return model
func publish_next_month(game,model):
 game.city=model;game.bind_status_events();game.budget_window.bind_model(model)
 model.advance_society(2);model.simulation.validation_publish();model.advance_utilities(2)
 model.simulation.resume();model.advance_society(2);model.simulation.validation_publish()
func finish():
 clean();DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR))
 print("F7A_MENUS checks=%d failed=%d native_click_misses=%d"%[checks,failures,missed]);quit(1 if failures else 0)
