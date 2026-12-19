extends SceneTree
## Play smoke (2026-12-19): the real start scene (main menu) -> 새 도시 (official map) -> tutorial
## steps 1-5 with the game's own tool calls (road = finish_road's add_road, zones = finish_zoning's
## paint_zones, plant/intake = public_controller's public_facilities.place, wire/pipe = the overlays'
## power.add_wire / water.add_pipe) -> speed button (3x) + extra simulated frames -> 500 residents
## (milestone 마을) -> one trade contract, every info view, a neighbour panel -> Esc -> save ->
## 메인 메뉴로 -> 이어하기 (funds/population/date restored, building art re-rendered) -> one more month.
## Every engine error/warning (push_error, SCRIPT ERROR, C# errors) is collected through an
## OS logger and must stay at 0. Saves/settings go to user://play-smoke only.
## Native run with -- --capture-dir=<abs dir> writes 1920x1080 captures.
const Slots=preload("res://core/save_slots.gd")
const Settings=preload("res://core/game_settings.gd")
const Trade=preload("res://core/trade_contracts.gd")
const InfoView=preload("res://core/info_view.gd")
const DIR:="user://play-smoke"
const MAX_GROW_MONTHS:=240
const MAX_GROW_REAL_MS:=1200000

class Collector extends Logger:
	var mutex:=Mutex.new()
	var rows:Array=[]
	func _log_error(function:String,file:String,line:int,code:String,rationale:String,_editor_notify:bool,error_type:int,_backtraces:Array[ScriptBacktrace])->void:
		var kinds:=["ERROR","WARNING","SCRIPT ERROR","SHADER ERROR"]
		mutex.lock()
		rows.append("%s %s (%s:%d) %s %s"%[kinds[error_type] if error_type<kinds.size() else str(error_type),function,file,line,code,rationale])
		mutex.unlock()
	func _log_message(message:String,error:bool)->void:
		if not error:return
		mutex.lock();rows.append("STDERR "+message.strip_edges());mutex.unlock()
	func count()->int:
		mutex.lock();var n:=rows.size();mutex.unlock();return n
	func since(n:int)->Array:
		mutex.lock();var r:=rows.slice(n);mutex.unlock();return r

var log_sink:=Collector.new()
var checks:=0
var failures:=0
var output:=""
var missed:=0
var stage_mark:=0
var report:Array=[]
var months:Array=[]

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;print("FAIL ",label) # print, not push_error: the logger counts engine errors
	return ok

func stage(name:String):
	var errors:=log_sink.since(stage_mark)
	stage_mark=log_sink.count()
	for e in errors:print("ENGINE_LOG [%s] %s"%[name,e])
	check(errors.is_empty(),"stage '%s': no engine errors/warnings (%d)"%[name,errors.size()])
	report.append({"stage":name,"errors":errors.size()})
	print("STAGE %s errors=%d"%[name,errors.size()])

func frames(n:int=3):
	for i in n:await process_frame

func click(point:Vector2):
	var motion:=InputEventMouseMotion.new();motion.position=point;root.push_input(motion);await process_frame
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new();event.position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed;root.push_input(event);await process_frame

func press(b:Control):
	await frames(2)
	var hit:=[false]
	var mark:=func():hit[0]=true
	b.pressed.connect(mark,CONNECT_ONE_SHOT)
	await click(b.get_global_rect().get_center())
	if hit[0]:return
	if is_instance_valid(b) and b.pressed.is_connected(mark):b.pressed.disconnect(mark)
	# Native runs share the desktop with other windows: count the miss and fire the button.
	missed+=1;print("DEBUG click missed %s (fired directly)"%b.name)
	if is_instance_valid(b):b.pressed.emit()
	await frames(2)

func key(code:Key):
	for pressed in [true,false]:
		var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=pressed;root.push_input(event);await process_frame

func clean():
	var dir:=DirAccess.open(DIR)
	if dir==null:return
	for file in dir.get_files():dir.remove(file)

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
	await frames(4)
	await RenderingServer.frame_post_draw
	var path:=output.path_join(name)
	var image:=root.get_texture().get_image()
	check(image.save_png(path)==OK,"saved "+path)
	print("CAPTURE %s %dx%d"%[path,image.get_width(),image.get_height()])

func people(g)->int:return int(g.city.population.stats().population)

## Zone buildings the renderer still draws as plain fallback boxes (no art yet). Art comes from
## building_views, which renders each asset/facing lazily (two frames each), so right after a
## city opens many buildings are boxes until the queue drains.
func fallback_boxes(g)->int:
	var n:=0
	for node in g.world_renderer.buildings.values():
		if is_instance_valid(node) and node.visible and node.texture==null and not node.record.has("public_asset_id"):n+=1
	return n

func settle_views(g,label:String)->int:
	var first:=fallback_boxes(g)
	var views=g.building_views
	var started:=Time.get_ticks_msec()
	while (views.busy or not views.queue.is_empty()) and Time.get_ticks_msec()-started<120000:await process_frame
	await frames(4)
	var left:=fallback_boxes(g)
	print("VIEWS %s boxes_at_once=%d boxes_after_render=%d buildings=%d waited_ms=%d"%[label,first,left,g.city.buildings.size(),Time.get_ticks_msec()-started])
	return left

## Extra simulated time on top of the engine's own frame (test speed-up). Only fed while the worker
## is idle, so every extra 2 s becomes a real development tick (a busy worker drops attempts and the
## calendar would run ahead of growth, which normal 3x play never does).
func pump(g,n:int):
	for i in n:
		for k in 3:
			if not is_instance_valid(g) or g.milestone_notice.visible:return
			if g.city.simulation.is_busy():break
			g._process(0.7)
		await process_frame

## Run until every queued edit of the worker has been submitted, then let it publish.
func settle(g,label:String):
	var started:=Time.get_ticks_msec()
	await pump(g,2)
	while Time.get_ticks_msec()-started<60000 and g.city.simulation.queued_edit_count()>0:
		await pump(g,1)
	await pump(g,8)
	check(g.city.simulation.queued_edit_count()==0,"%s: edits published"%label)

func tutorial(g)->Array:
	g.tutorial_goals.sync(Time.get_ticks_msec(),true)
	return g.tutorial_goals.done

## ---------------------------------------------------------------- town layout
var T:=Vector2.ZERO
var D:=Vector2.RIGHT
var N:=Vector2.DOWN
func W(t:float,n:float)->Vector2:return T+D*t+N*n
func rect(t0:float,t1:float,n0:float,n1:float)->PackedVector2Array:
	return PackedVector2Array([W(t0,n0),W(t1,n0),W(t1,n1),W(t0,n1)])

func choose_start(g)->bool:
	var c=g.city
	var center:=Vector2(c.width,c.height)/2
	var best:=-INF
	for road in c.roads:
		if road.kind=="highway":continue
		var pts:PackedVector2Array=road.points
		for end in [0,-1]:
			var tip:Vector2=pts[end];var inner:Vector2=pts[1 if end==0 else -2]
			var dir:=(tip-inner).normalized()
			var probe:Dictionary=c.add_road(PackedVector2Array([tip,tip+dir*130.0]),"local",false,2,true)
			var score:=dir.dot((center-tip).normalized())
			print("DEBUG stub tip %s dir %s toward-centre %.2f dry-run %s"%[tip,dir,score,probe.get("ok",false) if probe.get("ok",false) else probe.get("reason","")])
			if probe.get("ok",false) and score>best:best=score;T=tip;D=dir
	N=D.orthogonal()
	return best>-INF

var spent:={}
func spend(g,what:String,before:int):
	spent[what]=int(spent.get(what,0))+before-int(g.city.funds)
	print("SPEND %s %d (funds now %d)"%[what,before-int(g.city.funds),g.city.funds])

func build_roads(g):
	var c=g.city
	var before:int=c.funds
	var plan:=[[W(0,0),W(130,0)],[W(45,0),W(45,40)],[W(45,0),W(45,-40)],[W(90,0),W(90,40)],[W(90,0),W(90,-40)]]
	var cost:=0
	for p in plan:
		var dry:Dictionary=c.add_road(PackedVector2Array(p),"local",false,2,true)
		cost+=int(dry.get("construction_cost",0))
		check(dry.get("ok",false),"road %s dry run: %s"%[p,dry.get("reason","")])
		c.add_road(PackedVector2Array(p),"local",true,g.road_lanes,true) # finish_road's call
		await settle(g,"road")
	print("DEBUG road plan cost %d"%cost)
	spend(g,"roads",before)
	check(c.roads.filter(func(r):return r.kind!="highway").size()>=7,"player roads placed (%d roads)"%c.roads.size())

func zone(g,kind:String,poly:PackedVector2Array)->int:
	var before:int=g.city.zone_designations.size()
	g.zoning_brush=kind
	g.city.paint_zones(poly,kind) # finish_zoning's call
	await settle(g,"zone "+kind)
	return g.city.zone_designations.size()-before

func place_facility(g,id:String,spots:Array)->Dictionary:
	var pf=g.city.public_facilities
	g.public_controller.begin(id)
	for p in spots:
		var pre:Dictionary=pf.preview(id,p,0,true)
		if not pre.ok:continue
		var before:int=g.city.funds
		g.pointer=p
		pf.place(id,p,0,true) # public_controller's click call
		await settle(g,id)
		spend(g,id,before)
		g.public_controller.cancel()
		return pre.record
	var last:Dictionary=pf.preview(id,spots[0],0,true)
	check(false,"%s: no valid spot (%s %s)"%[id,last.get("code",""),last.get("reason","")])
	g.public_controller.cancel()
	return {}

func spots_near(t:float,n_from:float,n_to:float)->Array:
	var out:=[]
	var n:=n_from
	while (n<=n_to if n_to>=n_from else n>=n_to):
		for dt in [3.0,-3.0,5.0,-5.0,8.0,-8.0]:out.append(W(t+dt,n))
		n+=2.0 if n_to>=n_from else -2.0
	return out

## ---------------------------------------------------------------- growth
var grow_started_month:=-1
func month_row(g)->Dictionary:
	var c=g.city
	var counts:={"residential":0,"commercial":0,"industrial":0}
	var powered:=0;var watered:=0
	for b in c.buildings:
		var z:String=str(b.get("zone",b.get("kind","")))
		if counts.has(z):counts[z]+=1
		if b.get("has_power",false):powered+=1
		if b.get("has_water",false):watered+=1
	return {"month":c.clock.day(),"funds":int(c.funds),"people":people(g),"balance":g.monthly_balance,"buildings":c.buildings.size(),
		"res":counts.residential,"com":counts.commercial,"ind":counts.industrial,"powered":powered,"watered":watered,
		"upkeep_roads":int(c.infrastructure_upkeep()),"upkeep_public":int(c.public_facilities.monthly_upkeep()),"stage":int(c.progress.stage)}

func grow(g,until:Callable,max_months:int,label:String)->bool:
	var started:=Time.get_ticks_msec()
	var start_month:int=g.city.clock.day()
	var last:=start_month
	while Time.get_ticks_msec()-started<MAX_GROW_REAL_MS:
		if until.call():return true
		if g.milestone_notice.visible:return until.call()
		if g.bankruptcy.screen_visible():check(false,"%s: bankruptcy screen"%label);return false
		await pump(g,10)
		var m:int=g.city.clock.day()
		if m!=last:
			last=m
			var row:=month_row(g)
			row.real_s=snappedf((Time.get_ticks_msec()-started)/1000.0,0.1);row.fps=Engine.get_frames_per_second();row.frozen=int(g.city.society_frozen_cycles)
			months.append(row)
			print("MONTH %s"%JSON.stringify(row))
		if m-start_month>=max_months:break
	return until.call()

## ---------------------------------------------------------------- flow
func _initialize():run.call_deferred()

func run():
	OS.add_logger(log_sink)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	root.size=Vector2i(1920,1080)
	Slots.directory=DIR
	Settings.path=DIR.path_join("settings.cfg");Settings.loaded=false;Settings.started=false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR));clean()
	var start:String=ProjectSettings.get_setting("application/run/main_scene")
	check(start=="res://main_menu.tscn","start scene is the main menu: %s"%start)
	change_scene_to_file(start)
	var menu=await wait_menu(null)
	if not check(menu!=null,"main menu opens"):finish();return
	await shot("01-menu-1920.png")
	stage("main menu")
	# ---- 새 도시
	await press(menu.new_button)
	var g=await wait_game(menu)
	if not check(g!=null,"새 도시 opens the game"):finish();return
	check(g.city.map_id==1,"official map")
	var funds0:int=g.city.funds
	print("START funds=%d month=%d roads=%d upkeep_roads=%d"%[funds0,g.city.clock.day(),g.city.roads.size(),g.city.infrastructure_upkeep()])
	check(funds0==g.city.Economy.NORMAL_STARTING_FUNDS,"start funds %d"%funds0)
	check(g.tutorial_goals.visible and tutorial(g)==[false,false,false,false,false,false],"tutorial card shows, no step done: %s"%[g.tutorial_goals.done])
	if g.paused:g.toggle_pause()
	stage("new city")
	# ---- ① road joined to the interchange street
	g.select_category("road");await frames(3)
	g.activate_tool("road");await frames(2)
	if not check(choose_start(g),"found an interchange street end to extend"):finish();return
	print("DEBUG town start %s dir %s"%[T,D])
	await build_roads(g)
	g.activate_tool("select");g.drawer.hide()
	check(tutorial(g)[0],"step 1 done (road joined to the highway)")
	stage("step 1 roads")
	# ---- ② residential, ③ commercial + industrial
	g.select_category("build");await frames(2)
	var before:int=g.city.funds
	var res:=await zone(g,"residential",rect(1,78,-30,30))
	check(res>0,"residential parcels painted: %d"%res)
	check(tutorial(g)[1],"step 2 done")
	var com:=await zone(g,"commercial",rect(80,100,-30,30))
	var ind:=await zone(g,"industrial",rect(102,129,-30,30))
	check(com>0 and ind>0,"commercial %d / industrial %d parcels"%[com,ind])
	check(tutorial(g)[2],"step 3 done")
	spend(g,"zones",before)
	g.drawer.hide()
	stage("steps 2-3 zones")
	# ---- ④ power plant + wire
	g.select_category("power");await frames(3)
	var plant:=await place_facility(g,"power-solar",spots_near(90,32,44)+spots_near(90,-32,-44)+spots_near(130,6,20))
	check(not plant.is_empty(),"solar plant placed")
	if not plant.is_empty():
		var p0:Vector2=plant.position
		var path:=PackedVector2Array([p0*4,W(130,15)*4,W(0,15)*4,W(0,-15)*4,W(130,-15)*4])
		var dry:Dictionary=g.city.power.add_wire(path,false)
		print("DEBUG wire dry %s"%[dry.get("ok",false) if dry.get("ok",false) else dry.get("reason","")])
		before=g.city.funds
		g.mode="power_wire"
		var wired:Dictionary=g.city.power.add_wire(path) # power_overlay's commit call
		print("DEBUG wire %s"%[wired.get("ok",false) if wired.get("ok",false) else wired.get("reason","")])
		await settle(g,"wire")
		spend(g,"power wire",before)
		g.mode="select"
	var waited:=0
	while not tutorial(g)[3] and waited<400:
		await pump(g,5);waited+=5
	check(tutorial(g)[3],"step 4 done (plant + powered building) powered=%d/%d after %d frames"%[month_row(g).powered,g.city.buildings.size(),waited])
	g.origin=Vector2(960,520)-g.world_renderer.iso(W(65,0))*g.map_zoom
	g.select_category("power");await frames(3)
	await shot("02-step4-1920.png")
	g.drawer.hide()
	stage("step 4 power")
	# ---- ⑤ intake + pipes (+ sewage outfall if affordable)
	g.select_category("water");await frames(3)
	var intake:=await place_facility(g,"water-intake",spots_near(45,32,44)+spots_near(45,-32,-44)+spots_near(0,-6,-20))
	check(not intake.is_empty(),"water intake placed")
	var outfall:={}
	if g.city.funds>=int(g.city.public_facilities.price("water-sewage-outfall"))+3000:
		outfall=await place_facility(g,"water-sewage-outfall",spots_near(45,-32,-44)+spots_near(90,-32,-44)+spots_near(130,-6,-20))
	check(not outfall.is_empty(),"sewage outfall placed (funds %d)"%g.city.funds)
	if not intake.is_empty():
		var q0:Vector2=intake.position
		var pipe:=PackedVector2Array([q0*4,W(0,13)*4,W(130,13)*4,W(130,-13)*4,W(0,-13)*4])
		before=g.city.funds
		g.mode="water_pipe"
		var piped:Dictionary=g.city.water.add_pipe(pipe) # water_overlay's commit call
		print("DEBUG pipe %s"%[piped.get("ok",false) if piped.get("ok",false) else piped.get("reason","")])
		await settle(g,"pipe")
		if not outfall.is_empty():
			var o0:Vector2=outfall.position
			var sewer:Dictionary=g.city.water.add_pipe(PackedVector2Array([o0*4,W(0,-13)*4]))
			print("DEBUG outfall pipe %s"%[sewer.get("ok",false) if sewer.get("ok",false) else sewer.get("reason","")])
			await settle(g,"outfall pipe")
		spend(g,"pipes",before)
		g.mode="select"
	var waited_water:=0
	while not tutorial(g)[4] and waited_water<400:
		await pump(g,5);waited_water+=5
	check(tutorial(g)[4],"step 5 done (intake + watered building) watered=%d after %d frames"%[month_row(g).watered,waited_water])
	g.drawer.hide()
	var built:=month_row(g)
	print("BUILT funds=%d spent=%s row=%s"%[g.city.funds,JSON.stringify(spent),JSON.stringify(built)])
	check(g.city.funds>=0,"basic town built within the starting funds (left %d)"%g.city.funds)
	stage("step 5 water")
	# ---- speed max, grow to 500 (milestone 마을)
	if g.simulation_speed<3.0:await press(g.speed_button)
	check(g.simulation_speed==3.0,"speed button -> 3x")
	var grow_start:int=g.city.clock.day()
	var grow_real:=Time.get_ticks_msec()
	var reached:bool=await grow(g,func():return int(g.city.progress.stage)>=1,MAX_GROW_MONTHS,"to 500")
	var grow_months:int=g.city.clock.day()-grow_start
	print("GROW reached=%s months=%d real_s=%.0f people=%d funds=%d"%[reached,grow_months,(Time.get_ticks_msec()-grow_real)/1000.0,people(g),g.city.funds])
	check(reached,"500 residents / milestone 마을 reached (people %d after %d months)"%[people(g),grow_months])
	# Start-deficit guard (highway upkeep 2026-12-19): the basic town's monthly balance. Month 1
	# only has the first ~30 residents (income about 450), so it stays a small deficit (about
	# -1,600) whatever the highway price short of free; month 2 (the first lived-in month) must
	# not lose money any more (was -4,960 before the change).
	for i in mini(2,months.size()):
		var row:Dictionary=months[i]
		print("BALANCE month %d: %s (upkeep roads %d, public %d, people %d)"%[i+1,row.balance,row.upkeep_roads,row.upkeep_public,row.people])
	check(months.size()>=2 and months[1].balance!=null and int(months[1].balance)>=0,"month 2 balance >= 0 with the basic town: %s"%[months[1].balance if months.size()>=2 else "-"])
	check(months.size()>=1 and months[0].balance!=null and int(months[0].balance)>-2500,"month 1 deficit small (> -2,500, was -8,683): %s"%[months[0].balance if months.size()>=1 else "-"])
	if reached:
		await frames(3)
		check(g.milestone_notice.visible,"milestone notice shows")
		await shot("03-pop500-1920.png")
		await press(g.milestone_notice.confirm)
		check(not g.milestone_notice.visible,"milestone notice confirmed")
		await frames(3)
		g.tutorial_goals.sync(Time.get_ticks_msec(),true)
		check(not g.tutorial_goals.visible,"tutorial card closes after 500")
	stage("grow to 500")
	# ---- trade contract, info views, neighbour panel
	var signed:={}
	for n in Trade.neighbors():
		for side in ["sell","buy"]:
			for good in Trade.goods():
				if not signed.is_empty():break
				if g.city.trade_contract_error(n.id,good.id,side,1,3).is_empty():
					signed=g.city.sign_trade_contract(n.id,good.id,side,1,3)
					print("DEBUG trade %s %s %s -> %s"%[n.id,good.id,side,signed.get("ok",false)])
	check(signed.get("ok",false),"one trade contract signed: %s"%[signed])
	for id in InfoView.VIEWS:
		g.toggle_info_view(id);await frames(4)
		check(g.info_view.current==id,"info view %s on"%id)
		stage("view "+id)
	g.toggle_info_view(g.info_view.current);await frames(2)
	check(g.info_view.current=="","info views off")
	var nid:String=Trade.neighbors()[0].id
	g.open_neighbor(nid);await frames(4)
	check(g.neighbor_panel!=null and g.neighbor_panel.visible,"neighbour panel opens (%s)"%nid)
	g.close_neighbor();await frames(2)
	await pump(g,40)
	stage("trade, views, neighbour")
	var boxes_new:int=await settle_views(g,"new city")
	g.origin=Vector2(960,520)-g.world_renderer.iso(W(65,0))*g.map_zoom
	await shot("03b-before-save-1920.png")
	stage("building art (new city)")
	# ---- Esc -> save -> 메인 메뉴로 -> 이어하기
	g.activate_tool("select");g.drawer.hide();await frames(2)
	while g.esc_has_work():await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	if not check(g.pause_menu_open(),"Esc opens the Esc menu"):finish();return
	await press(g.pause_menu.save_button)
	var card=g.pause_menu.save_load
	card.name_edit.text="스모크 마을"
	await press(card.save_button)
	check(card.entries.size()>=1 and card.entries[0].label=="스모크 마을","manual save listed: %s"%[card.entries.map(func(e):return e.label)])
	await key(KEY_ESCAPE)
	var saved_funds:int=g.city.funds
	var saved_seconds:float=g.city.clock.game_seconds
	var saved_people:int=people(g)
	var saved_contracts:int=g.city.trade.contracts.size()
	await press(g.pause_menu.menu_button)
	menu=await wait_menu(g)
	if not check(menu!=null,"메인 메뉴로 returns to the main menu"):finish();return
	check(not menu.continue_button.disabled,"이어하기 enabled")
	stage("save and menu")
	await press(menu.continue_button)
	var restored=await wait_game(menu)
	if not check(restored!=null,"이어하기 opens the city"):finish();return
	g=restored
	check(g.city.funds==saved_funds and g.city.clock.game_seconds==saved_seconds and people(g)==saved_people and g.city.trade.contracts.size()==saved_contracts,
		"이어하기 restores funds %d/%d date %.0f/%.0f people %d/%d contracts %d/%d"%[g.city.funds,saved_funds,g.city.clock.game_seconds,saved_seconds,people(g),saved_people,g.city.trade.contracts.size(),saved_contracts])
	check(not g.tutorial_goals.visible,"tutorial card stays closed after loading a 500+ city")
	g.origin=Vector2(960,520)-g.world_renderer.iso(W(65,0))*g.map_zoom
	await shot("04-continue-1920.png")
	# Boxes right after loading are building_views still rendering; once its queue drains the
	# loaded city must look like the saved one (no more boxes than the new city had).
	var boxes_loaded:int=await settle_views(g,"continue")
	check(boxes_loaded<=boxes_new,"이어하기: building art restored once rendered (boxes %d, new city %d)"%[boxes_loaded,boxes_new])
	await shot("05-continue-rendered-1920.png")
	stage("continue")
	# ---- one more month
	if g.paused:g.toggle_pause()
	var m0:int=g.city.clock.day()
	await grow(g,func():return g.city.clock.day()-m0>=1,2,"after continue")
	check(g.city.clock.day()-m0>=1,"1 more month runs after 이어하기 (%d)"%(g.city.clock.day()-m0))
	print("AFTER funds=%d people=%d month=%d balance=%s"%[g.city.funds,people(g),g.city.clock.day(),g.monthly_balance])
	stage("month after continue")
	finish()

func finish():
	stage("finish")
	print("REPORT %s"%JSON.stringify(report))
	print("SPENT %s"%JSON.stringify(spent))
	clean();DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR))
	print("PLAY_SMOKE checks=%d failed=%d native_click_misses=%d engine_errors=%d"%[checks,failures,missed,log_sink.count()])
	OS.remove_logger(log_sink)
	quit(1 if failures else 0)
