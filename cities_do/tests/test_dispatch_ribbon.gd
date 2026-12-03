extends "res://tests/test_transport_tabs.gd"
## Native actual-main fixture; --fixture-check takes precedence over --capture-dir=.
const Buses=preload("res://tests/test_scheduled_buses.gd")
const Trains=preload("res://tests/test_review_fix_dialog.gd")
var game
var band
var target_point:=Vector2.ZERO
var capture_dir:=""
var frames:Dictionary={}
var native:=false

func move_at(p:Vector2,down:bool=false):
 var e:=InputEventMouseMotion.new();e.position=p;e.global_position=p
 e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0;root.push_input(e,true)

func mouse(p:Vector2,down:bool):
 var e:=InputEventMouseButton.new();e.position=p;e.global_position=p;e.pressed=down;e.button_index=MOUSE_BUTTON_LEFT
 e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0;root.push_input(e,true)

func escape():
 for down in [true,false]:
  var e:=InputEventKey.new();e.pressed=down;e.keycode=KEY_ESCAPE;root.push_input(e,true)

func hold(h:int,delta:int):
 var start:Vector2=band.global_position+band.point_at(h+.5,band.bars[h])
 move_at(start);mouse(start,true)
 var step:float=band.plot().size.y/band.ceiling_count()
 target_point=start-Vector2(0,delta*step)
 move_at(start.lerp(target_point,.5),true);move_at(target_point,true)

func change(h:int,delta:int):
 hold(h,delta);mouse(target_point,false)

func model_counts()->Array:
 return game.city.DispatchCurve.counts(game.route_overlay.line_at(band.line_id),band.maximum)

func layout_ok():
 var rect:Rect2=band.get_global_rect();var list:Rect2=game.route_overlay.panel.get_global_rect()
 check(root.get_visible_rect().encloses(rect) and list.end.y+7<=rect.position.y and rect.end.y+10<=game.transport_tabs.global_position.y and band.plot().size.x/24>=40,"24 full-width hour targets between list and tray at %s"%root.size)

func settle():
 for i in range(4):await process_frame

func open_city(city,mode:int,center:Vector2,zoom:float):
 if game!=null:
  game.queue_free();await settle()
 game=load("res://main.tscn").instantiate();game.city=city;game.paused=true
 root.add_child(game);current_scene=game
 game.paused=true;game.map_zoom=zoom
 game.origin=Vector2(990,350)-game.world_renderer.iso(center)*zoom
 game.world_renderer.synchronize();game.refresh();await settle()
 click(game.find_child("Bottom_transport",true,false));await settle()
 click(game.transport_tabs.get_child(mode));await settle()
 click(game.drawer_box.get_node("Tool_transit_line"));await settle()
 check(game.route_overlay.visible,"real transport category, tab and route card open the line list")
 click(game.route_overlay.rows.get_child(0).get_child(1));await settle()
 band=game.route_overlay.get_node_or_null("DispatchRibbon")
 check(band!=null and band.is_visible_in_tree(),"clicking the route row opens the dispatch ribbon in main.tscn")
 for i in range(120):
  if city.simulation.is_ready():break
  await process_frame
 check(city.simulation.is_ready(),"actual worker ready for UI edits")

func verify_frame(tag:String):
 layout_ok()
 var overlay=game.route_overlay
 check(game.date_label.text.ends_with(band.clock_text(band.minute)) and band.size==Vector2(1232,224),tag+" HUD and ribbon use the same actual clock and approved native size")
 check(overlay.stroke_primitives.any(func(seg):return seg.id==band.line_id and root.get_visible_rect().has_point(seg.a) and seg.a.y<band.position.y),tag+" selected real route drawn above ribbon")
 var metrics:Dictionary=game.city.dispatch_metrics(band.line_id)
 check(metrics.ok and metrics.maximum==band.maximum and is_equal_approx(band.lap_seconds,metrics.lap_seconds),tag+" readouts use the live line plan")
 var k:int=band.bars[band.current_hour]
 check(absf(float(band.headway(k))-metrics.lap_seconds/2.5/k)<=.051,tag+" current headway in game minutes")
 if band.held>=0:
  check(absf(float(band.headway(band.bars[band.held]))-metrics.lap_seconds/2.5/3)<=.051,tag+" held headway in game minutes")
 print(tag," hour=",band.marker_hour," current=",k," headway=",band.headway(k)," lap_seconds=",band.lap_seconds," held=",band.held," counts=",band.bars," rect=",band.get_global_rect())
 if not native:return
 await RenderingServer.frame_post_draw
 var image:=root.get_texture().get_image();check(image.get_size()==Vector2i(1920,1080),tag+" native 1920x1080 framebuffer")
 if image.get_size()!=Vector2i(1920,1080):return
 for pair in [[Vector2(8,8),band.PAPER],[band.point_at(.4,.2),band.tint],[band.point_at(band.marker_hour,.45),band.BLUE]]:
  var at:=Vector2i((band.global_position+pair[0]).round());var actual:=image.get_pixelv(at)
  check(actual.to_html(false)==pair[1].to_html(false),tag+" framebuffer plot pixel at %s = %s"%[at,actual.to_html(false)])
 if band.held>=0:
  var at:=Vector2i((band.global_position+band.point_at(12.5,3)+Vector2(11,0)).round())
  check(image.get_pixelv(at).to_html(false)==band.PAPER.to_html(false),"S2 visible held handle over curve")
 if not capture_dir.is_empty():frames[tag]=image

func run():
 native=DisplayServer.get_name()!="headless"
 var args:=OS.get_cmdline_user_args()
 if not args.has("--fixture-check"):
  for arg in args:
   if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
 if not capture_dir.is_empty():
  check(native and not FileAccess.file_exists(capture_dir.path_join("s1.png")) and not FileAccess.file_exists(capture_dir.path_join("s2.png")),"capture requires native display and two unused destinations")
  if failures:await finish();return
 root.size=Vector2i(1920,1080)
 var city=Buses.fixture(4)
 var ids:Array=city.public_facilities.lots.map(func(lot):return lot.id)
 check(city.create_transit_line("bus",ids).ok,"real two-stop bus loop")
 check(city.add_road(PackedVector2Array([Vector2(10,50),Vector2(90,50)]),"local",true,4).ok,"second route uses a connected cross street")
 var curb:float=city.RoadProfile.asphalt_width(city.roads[0])/2
 var stop:Dictionary=city.public_facilities.place("bus-stop-01",Vector2(55,50+curb))
 check(stop.ok and city.create_transit_line("bus",[ids[0],stop.record.id]).ok,"second independent bus schedule")
 if failures:await finish();return
 city.clock.game_seconds=7.5*3600
 await open_city(city,0,Vector2(50,50),.65)
 if failures:await finish();return
 if not native:
  for res in [Vector2i(1280,720),Vector2i(1280,820),Vector2i(2560,1440),Vector2i(1920,1080)]:
   root.size=res;await settle();layout_ok()
 var flat:Array=band.bars.duplicate();check(flat.size()==24 and flat.count(1)==24,"all bins initially one")
 for h in range(24):
  hold(h,0);check(band.held==h,"real hit reaches hour %d"%h);mouse(target_point,false)
 hold(0,2);check(band.bars.slice(0,3)==[3,2,1] and band.bars[23]==1 and model_counts()==flat,"midnight preview changes only the next hour without committing")
 escape();mouse(target_point,false);check(band.bars==flat and model_counts()==flat and band.visible,"Escape cancels held edit, release cannot commit")
 change(23,3);check(model_counts().slice(21)==[1,3,4] and band.bars[0]==1,"positive odd delta rounds up at end without wrapping")
 change(23,-3);check(model_counts()==flat,"negative odd delta rounds away from zero")
 hold(3,100);check(band.bars[3]==band.maximum and band.bars[1]==1,"drag clamps at live route maximum without spreading to ±2h")
 escape();mouse(target_point,false)
 # Exercise queued worker FIFO with a drag in each direction on the same bin.
 city.simulation.suspend();change(3,2);change(3,-2)
 check(city.simulation.queued_edit_count()==2 and band.bars==flat and model_counts()==flat,"held preview compared to last intent; exactly one queued edit per release")
 city.simulation.resume();city.advance_society(city.config.development_interval_seconds);city.simulation.validation_publish();city.simulation.resume()
 check(city.simulation.queued_edit_count()==0 and band.pending.is_empty() and model_counts()==flat,"real FIFO replay reconciles to final plan")
 for h in range(1,24,3):change(h,1)
 for h in [7,8,17,18]:change(h,1)
 var peaks:=[2,2,2,2,2,2,3,4,4,3,2,2,2,2,2,2,3,4,4,3,2,2,2,2]
 check(model_counts()==peaks and band.bars==peaks,"S1 exact morning and evening integer peaks authored through drags")
 click(game.route_overlay.rows.get_child(1).get_child(1));check(band.line_id==2 and band.bars==flat,"second line has isolated settings")
 escape();check(not band.visible and game.route_overlay.visible,"Escape dismisses only the editor")
 click(game.route_overlay.rows.get_child(0).get_child(1));check(band.bars==peaks,"reselect restores stored real schedule")
 city.clock.game_seconds=(400*24+6)*3600-1
 check(band.current_hour==5 and band.bars[band.current_hour]==2,"integer bin before later-day boundary")
 city.clock.game_seconds+=1
 check(band.current_hour==6 and band.bars[band.current_hour]==3,"integer bin flips exactly at later-day hour")
 city.clock.game_seconds=7.5*3600;move_at(Vector2(1510,310));await settle()
 check(band.held<0 and band.current_hour==7 and band.marker_hour==7.5 and game.route_overlay.opacity(2)<1,"S1 selected bus at genuine 07:30")
 await verify_frame("s1")
 click(game.transport_tabs.get_child(2));check(not band.is_visible_in_tree(),"switching tabs closes the ribbon")
 var train_fixture:=Trains.new();var rail:=train_fixture.row_city();train_fixture.free()
 check(not rail.is_empty() and rail.city.create_transit_line("rail",rail.ids).ok,"three real passenger stations joined by track")
 if failures:await finish();return
 rail.city.clock.game_seconds=(10*60+40)*60
 await open_city(rail.city,2,Vector2(70,35),1.0)
 if failures:await finish();return
 if not native:
  root.size=Vector2i(1280,720);await settle();layout_ok();root.size=Vector2i(1920,1080);await settle()
 # A viewport re-hover (e.g. after layout) may carry the desktop location
 # but no held mouse button. It is not another player drag displacement.
 hold(12,2)
 move_at(Vector2(960,900),false)
 await settle()
 check(band.unit=="편성" and band.held==12 and band.bars.slice(10,15)==[1,2,3,2,1] and band.bars.count(1)==21 and model_counts()==flat,"S2 held multi-motion preview: 11/12/13 = 2/3/2, unchanged model")
 check(band.minute==640 and band.current_hour==10 and is_equal_approx(band.marker_hour,10+40.0/60),"S2 genuine 10:40 current marker")
 await verify_frame("s2")
 mouse(target_point,false)
 check(model_counts().slice(10,15)==[1,2,3,2,1] and band.held<0 and not game.route_warning_open(),"rail release commits the schedule without changing stops or triggering reset")
 click(game.route_overlay.rows.get_child(0).get_node("DeleteRoute"));await settle()
 check(game.route_warning_open(),"delete X still opens actual confirmation")
 for down in [true,false]:
  var e:=InputEventKey.new();e.keycode=KEY_ENTER;e.pressed=down;root.push_input(e,true)
 await settle();check(rail.city.transit_lines.is_empty() and not band.visible,"confirmed removal closes the selected ribbon")
 if not capture_dir.is_empty() and failures==0:
  check(frames.has("s1") and frames.has("s2"),"both frames passed before either save")
  if not failures:
   for tag in ["s1","s2"]:check(frames[tag].save_png(capture_dir.path_join(tag+".png"))==OK,"write requested "+tag)
 await finish()

func finish():
 if game!=null:game.queue_free();await settle()
 print("DISPATCH_RIBBON checks=%d passed=%d failed=%d"%[checks,checks-failures,failures]);quit(1 if failures else 0)
