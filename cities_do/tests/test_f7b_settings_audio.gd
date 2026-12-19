extends SceneTree
## F7b settings card (s2-B) and background music. Values change only on [적용]; [취소] and
## Esc throw them away; the file is read back on the next start; the autosave interval and
## the language table follow the applied values; the six user tracks load, shuffle without
## repeating a track back to back (same seed = same order) and keep playing from the menu
## into the game and under the Esc menu; bus gains (dB) follow the volume sliders.
## Saves and the settings file go to user://f7b-settings-test only. Native run with
## -- --capture-dir=<abs dir> also writes the 1920x1080 / 1280x820 captures.
const Slots=preload("res://core/save_slots.gd")
const Text=preload("res://core/menu_text.gd")
const Settings=preload("res://core/game_settings.gd")
const Music=preload("res://core/music_player.gd")
const DIR:="user://f7b-settings-test"
const PALETTE:=["142b37","38515e","edf4f5","36b7ff","d63a2f"]
var checks:=0
var failures:=0
var output:=""
func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures+=1;push_error(label)
 return ok
func near(a:float,b:float)->bool:return absf(a-b)<0.01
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
 if is_instance_valid(b):
  if b is BaseButton and b.toggle_mode:b.button_pressed=true
  b.pressed.emit()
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
## UI rules on every visible Control under `top`: inside the window, text >=18px, buttons
## and slider grabbers >=40px, opaque palette faces.
func layout_checks(top:Control,what:String):
 for size in [Vector2i(1280,820),Vector2i(1920,1080)]:
  root.size=size
  await frames(4)
  var view:=Rect2(Vector2.ZERO,Vector2(size))
  var bad:=[]
  var seen:=0
  for node in descendants(top):
   if not node is Control or not node.is_visible_in_tree():continue
   seen+=1
   if node is Label or node is Button or node is LineEdit or node is HSlider:
    if not node is HSlider and node.get_theme_font_size("font_size")<18:bad.append("font %s"%node.name)
    if not view.grow(0.5).encloses(node.get_global_rect()):bad.append("outside %s %s"%[node.name,node.get_global_rect()])
   if node is Button and (node.size.y<40 or node.size.x<40):bad.append("button %s %s"%[node.text,node.size])
   if node is HSlider:
    var grab:Texture2D=node.get_theme_icon("grabber")
    if node.size.y<40 or grab==null or grab.get_width()<40 or grab.get_height()<40:bad.append("slider %s %s"%[node.name,node.size])
    for box in ["slider","grabber_area"]:
     var f=node.get_theme_stylebox(box)
     if not (f is StyleBoxFlat and f.bg_color.a==1.0 and f.bg_color.to_html(false) in PALETTE):bad.append("slider face %s"%box)
   if node is ColorRect and not (node.color.a==1.0 and node.color.to_html(false) in PALETTE):bad.append("colour %s"%node.color.to_html())
   if node is PanelContainer:
    var face=node.get_theme_stylebox("panel")
    if face is StyleBoxFlat and not (face.bg_color.a==1.0 and face.bg_color.to_html(false) in PALETTE and face.border_color.to_html(false) in PALETTE):bad.append("face %s"%node.name)
   if node is Button:
    for state in ["normal","pressed","hover"]:
     var f=node.get_theme_stylebox(state)
     if f is StyleBoxFlat and not (f.bg_color.a==1.0 and f.bg_color.to_html(false) in PALETTE):bad.append("button face %s %s"%[node.name,state])
  check(bad.is_empty() and seen>5,"%s UI rules at %s: %s"%[what,size,bad])
 root.size=Vector2i(1920,1080);await frames(3)
func capture_both(top_name:String):
 if output.is_empty():return
 for size in [Vector2i(1920,1080),Vector2i(1280,820)]:
  root.size=size;await frames(6)
  await shot("%s-%d.png"%[top_name,size.x])
 root.size=Vector2i(1920,1080);await frames(3)
func bus_db(bus:String)->float:return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))
func segment_button(panel,key_name:String,value)->Button:
 for pair in panel.segments[key_name]:
  if pair[0]==value:return pair[1]
 return null
func pressed_value(panel,key_name:String):
 for pair in panel.segments[key_name]:
  if pair[1].button_pressed:return pair[0]
 return null

func _initialize():run.call_deferred()
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
 if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
 root.size=Vector2i(1920,1080)
 Slots.directory=DIR
 Settings.path=DIR.path_join("settings.cfg");Settings.loaded=false;Settings.started=false;Settings.current={}
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR));clean()
 # --- translation frame: per-language tables, Korean filled, English falls back ---
 check(Text.T.has("ko") and Text.T.has("en") and Text.T.ko==Text.KO,"text tables keyed by language (ko, en)")
 var all_strings:=true
 for k in Text.KO:all_strings=all_strings and Text.KO[k] is String and not Text.KO[k].is_empty()
 check(all_strings and Text.KO.has("apply") and Text.KO.has("volume_music") and Text.KO.has("autosave"),"Korean table filled, settings strings included")
 # --- music files: six user tracks ---
 check(Music.TRACKS==["nocturnal_pulse","quiet_city_night","steady_motif","steady_motif_2","warm_districts","city_rhythm"],"six tracks in the music list")
 for i in Music.TRACKS.size():
  var stream:=Music.load_track(i)
  check(stream is AudioStreamOggVorbis and stream.get_length()>170.0 and stream.get_length()<200.0 and not stream.loop,"%s loads (ogg, %.1fs, no loop)"%[Music.TRACKS[i],stream.get_length() if stream!=null else -1.0])
 # --- shuffle: no back-to-back repeat, each round plays all six, same seed = same order ---
 var a=Music.new();var b=Music.new();var c=Music.new()
 a.reseed(42);b.reseed(42);c.reseed(7)
 var seq_a:=[];var seq_b:=[];var seq_c:=[]
 for i in 60:
  a.current=a.next_index();seq_a.append(a.current)
  b.current=b.next_index();seq_b.append(b.current)
  c.current=c.next_index();seq_c.append(c.current)
 var repeats:=0
 for i in range(1,seq_a.size()):if seq_a[i]==seq_a[i-1]:repeats+=1
 for i in range(1,seq_c.size()):if seq_c[i]==seq_c[i-1]:repeats+=1
 check(repeats==0,"no track twice in a row over 2x60 picks")
 var rounds_ok:=true
 for r in 10:
  var block:Array=seq_a.slice(r*6,r*6+6);block.sort()
  rounds_ok=rounds_ok and block==[0,1,2,3,4,5]
 check(rounds_ok,"every round of six plays each track once")
 check(seq_a==seq_b and seq_a!=seq_c,"same seed repeats the order, another seed differs: %s"%[seq_a.slice(0,12)])
 a.free();b.free();c.free()
 check(Music.fade_gain(0.0,180.0)==0.0 and near(Music.fade_gain(1.0,180.0),0.5) and Music.fade_gain(90.0,180.0)==1.0 and near(Music.fade_gain(179.0,180.0),0.5),"2-second fade in and out at the track edges")
 # --- main menu start: buses, defaults, music playing, file not written yet ---
 change_scene_to_file("res://main_menu.tscn")
 var menu=await wait_menu(null)
 if not check(menu!=null,"main menu opens"):finish();return
 await frames(3)
 for bus in ["Master","Music","SFX"]:check(AudioServer.get_bus_index(bus)>=0,"bus %s exists"%bus)
 check(AudioServer.get_bus_send(AudioServer.get_bus_index("Music"))=="Master" and AudioServer.get_bus_send(AudioServer.get_bus_index("SFX"))=="Master","Music and SFX send to Master")
 check(near(bus_db("Master"),linear_to_db(0.8)) and near(bus_db("Music"),linear_to_db(0.7)) and near(bus_db("SFX"),linear_to_db(0.8)),"default volumes 80/70/80 -> %.2f/%.2f/%.2f dB"%[bus_db("Master"),bus_db("Music"),bus_db("SFX")])
 check(not FileAccess.file_exists(Settings.path),"starting does not write the settings file")
 var music:Node=root.get_node_or_null(Music.NODE_NAME)
 if not check(music!=null and music.get_parent()==root,"music player sits under the root (outlives scenes)"):finish();return
 check(music.player.bus=="Music" and music.player.stream!=null and music.player.playing and music.current>=0,"menu music is playing on the Music bus (track %d)"%music.current)
 var music_id:=music.get_instance_id();var first_track:int=music.current;var started_count:int=music.history.size()
 # --- settings card: nothing changes before [적용] ---
 check(not menu.settings_button.disabled,"설정 is enabled")
 await press(menu.settings_button)
 var s=menu.settings
 if not check(s.visible and not menu.get_node("Stack").visible,"설정 opens the settings card over the hidden menu"):finish();return
 check(s.card.size==Vector2(1000,680),"settings card 1000x680: %s"%s.card.size)
 check(s.tabs.map(func(t):return t.text)==["화면","소리","게임"] and s.pages[0].visible,"tabs 화면 · 소리 · 게임, 화면 first")
 check(s.apply_button.disabled,"적용 inactive while nothing changed")
 check(s.resolution_option.item_count==4 and s.resolution_option.get_item_text(s.resolution_option.selected)=="1280 × 820","resolution list, 1280 × 820 selected")
 check(pressed_value(s,"fullscreen")==false and pressed_value(s,"fps_limit")==0,"창 모드 and 제한 없음 selected")
 await layout_checks(s,"settings 화면 tab")
 await capture_both("settings-display")
 s.resolution_option.select(2);s.resolution_option.item_selected.emit(2)
 await press(segment_button(s,"fps_limit",60))
 await press(segment_button(s,"fullscreen",true))
 await press(s.tabs[1])
 check(s.pages[1].visible and not s.pages[0].visible,"소리 tab shows the volume sliders")
 s.sliders.volume_music.value=30
 check(s.slider_values.volume_music.text=="30","slider value label follows")
 await layout_checks(s,"settings 소리 tab")
 await capture_both("settings-sound")
 await press(s.tabs[2])
 await press(segment_button(s,"autosave_minutes",5))
 check(segment_button(s,"language","en").disabled and not segment_button(s,"language","ko").disabled and pressed_value(s,"language")=="ko","언어: 한국어 active, English disabled")
 await layout_checks(s,"settings 게임 tab")
 await capture_both("settings-game")
 check(not s.apply_button.disabled,"적용 active after changes")
 check(Settings.values().volume_music==70 and Settings.values().autosave_minutes==10 and Settings.values().fps_limit==0 and not Settings.values().fullscreen,"not applied before 적용: %s"%[Settings.values()])
 check(near(bus_db("Music"),linear_to_db(0.7)) and Engine.max_fps==0 and not FileAccess.file_exists(Settings.path),"engine untouched before 적용 (music %.2f dB, fps %d)"%[bus_db("Music"),Engine.max_fps])
 # [취소] throws the changes away.
 await press(s.cancel_button)
 check(not s.visible and menu.get_node("Stack").visible and menu.settings_button.has_focus(),"취소 closes back to the menu")
 check(Settings.values().volume_music==70 and near(bus_db("Music"),linear_to_db(0.7)) and Engine.max_fps==0,"취소 keeps the applied values")
 await press(menu.settings_button)
 check(s.sliders.volume_music.value==70 and pressed_value(s,"fps_limit")==0 and pressed_value(s,"autosave_minutes")==10 and s.resolution_option.selected==0,"reopened card shows the applied values again")
 # Esc = 취소.
 await press(s.tabs[1]);s.sliders.volume_music.value=10
 await key(KEY_ESCAPE)
 check(not s.visible and Settings.values().volume_music==70 and near(bus_db("Music"),linear_to_db(0.7)),"Esc closes the card without applying")
 # --- [적용] ---
 await press(menu.settings_button)
 await press(s.tabs[1])
 s.sliders.volume_master.value=50;s.sliders.volume_music.value=30;s.sliders.volume_sfx.value=0
 await press(s.tabs[0])
 await press(segment_button(s,"fps_limit",60))
 await press(segment_button(s,"vsync",false))
 await press(s.tabs[2])
 await press(segment_button(s,"autosave_minutes",5))
 check(near(bus_db("Master"),linear_to_db(0.8)),"still unapplied right before 적용")
 await press(s.apply_button)
 var v:=Settings.values()
 check(v.volume_master==50 and v.volume_music==30 and v.volume_sfx==0 and v.fps_limit==60 and v.vsync==false and v.autosave_minutes==5,"적용 makes the values current: %s"%[v])
 check(near(bus_db("Master"),-6.02) and near(bus_db("Music"),linear_to_db(0.3)) and bus_db("SFX")<=-80.0 and AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")),
  "bus gains after 적용: master %.2f music %.2f sfx %.2f dB (sfx muted)"%[bus_db("Master"),bus_db("Music"),bus_db("SFX")])
 check(Engine.max_fps==60,"FPS limit 60 applied")
 check(Settings.autosave_seconds()==300.0,"autosave interval now 5 min")
 check(FileAccess.file_exists(Settings.path) and s.visible and s.apply_button.disabled and not s.status_label.visible,"적용 writes the file, card stays open, 적용 inactive again, no toast")
 # 기본값 also waits for 적용.
 await press(s.defaults_button)
 check(s.pending==Settings.DEFAULTS and not s.apply_button.disabled and Settings.values().volume_music==30,"기본값 only fills the card")
 await press(s.cancel_button)
 check(Settings.values().volume_music==30 and near(bus_db("Music"),linear_to_db(0.3)),"취소 after 기본값 keeps the applied values")
 # --- next start reads the file back ---
 var cfg:=ConfigFile.new()
 check(cfg.load(Settings.path)==OK and cfg.get_value("settings","volume_music")==30 and cfg.get_value("settings","autosave_minutes")==5 and cfg.get_value("settings","fps_limit")==60,"settings.cfg holds the applied values")
 var saved:Dictionary=Settings.values().duplicate()
 Settings.loaded=false;Settings.started=false;Settings.current={}
 for bus in ["Master","Music","SFX"]:AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus),0.0)
 Engine.max_fps=0
 Settings.startup(self)
 check(Settings.values()==saved and near(bus_db("Master"),-6.02) and near(bus_db("Music"),linear_to_db(0.3)) and Engine.max_fps==60,"restart restores the saved values onto the engine")
 var odd:=Settings.sanitize({"resolution":"1x1","volume_music":500,"autosave_minutes":7,"language":"fr","fullscreen":"yes"})
 check(odd.resolution=="1280x820" and odd.volume_music==100 and odd.autosave_minutes==10 and odd.language=="ko" and odd.fullscreen==false,"broken file values fall back to safe ones")
 # --- language value picks the table ---
 var en:=saved.duplicate();en.language="en"
 Settings.apply(en,self)
 check(Text.language=="en" and Text.table()==Text.EN and Text.text("settings")=="설정","language en picks the English table (empty -> Korean text)")
 Settings.apply(saved,self)
 check(Text.language=="ko" and Text.table()==Text.KO and Text.text("apply")=="적용","language ko picks the Korean table")
 # --- game: autosave follows the applied interval; music keeps playing ---
 await press(menu.new_button)
 var game=await wait_game(menu)
 if not check(game!=null,"새 도시 opens the game"):finish();return
 music=root.get_node_or_null(Music.NODE_NAME)
 check(music!=null and music.get_instance_id()==music_id and music.current==first_track and music.history.size()==started_count and music.player.playing,"same track keeps playing from the menu into the game")
 if game.paused:game.toggle_pause()
 game.autosave_elapsed=290.0
 game._process(0.01)
 check(not FileAccess.file_exists(Slots.path_for("auto-1")),"no autosave before 5 minutes")
 game.autosave_elapsed=301.0
 game._process(0.01)
 check(FileAccess.file_exists(Slots.path_for("auto-1")),"autosave at the applied 5-minute interval")
 var off:=saved.duplicate();off.autosave_minutes=0
 Settings.apply(off,self)
 game.autosave_elapsed=100000.0
 game._process(0.01)
 check(not FileAccess.file_exists(Slots.path_for("auto-2")),"autosave 끔 never saves")
 Settings.apply(saved,self)
 # --- Esc menu: settings card, music under the menu ---
 await key(KEY_ESCAPE)
 check(game.pause_menu_open() and music.player.playing and not music.player.stream_paused,"music keeps playing under the Esc menu")
 check(not game.pause_menu.settings_button.disabled,"Esc menu 설정 enabled")
 await press(game.pause_menu.settings_button)
 var gs=game.pause_menu.settings
 check(gs.visible and not game.pause_menu.card.visible and gs.sliders.volume_music.value==30,"Esc menu 설정 opens the card with the applied values")
 await press(gs.tabs[1])
 await layout_checks(gs,"in-game settings")
 await capture_both("settings-esc")
 gs.sliders.volume_music.value=90
 await key(KEY_ESCAPE)
 check(not gs.visible and game.pause_menu.card.visible and game.pause_menu_open() and Settings.values().volume_music==30,"Esc closes the card back to the Esc menu, unapplied")
 await key(KEY_ESCAPE)
 check(not game.pause_menu_open(),"second Esc resumes")
 # --- track change: next track differs, fades in ---
 var before:int=music.current
 music.play_next()
 check(music.current!=before and music.player.playing and music.history.size()==started_count+1,"next track starts and differs (%d -> %d)"%[before,music.current])
 finish()

func finish():
 clean();DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR))
 print("F7B_SETTINGS checks=%d failed=%d native_click_misses=%d"%[checks,failures,missed]);quit(1 if failures else 0)
