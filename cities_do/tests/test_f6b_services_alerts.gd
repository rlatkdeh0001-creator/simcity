extends SceneTree
## F6b service range views (police/fire/health/education) and problem notices.
## Both sides of the 2/4/6 km road-network boundaries (same score as HappinessCore.DistanceScore),
## refresh on facility add/remove (and no rebuild otherwise), road + lot paint, notices: appear after
## APPEAR_MS, merge per kind with a place count, clear, no repeat within REAPPEAR_MS, × dismiss,
## click → camera/ring/view (cycling), deficit → budget, coexistence with the F5b band, save -> load.
## Usage: godot --headless --path cities_do --script res://tests/test_f6b_services_alerts.gd
const City=preload("res://core/city_model.gd")
const InfoView=preload("res://core/info_view.gd")
const Alerts=preload("res://core/problem_alerts.gd")
const Save=preload("res://core/save_game.gd")
const SLOT:="user://test_f6b_services.cdsave"
var checks:=0
var failures:=0
var game

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error(label);print("FAIL ",label)
	return ok

func _initialize():run.call_deferred()

func frames(n:int=3):
	for i in n:await process_frame

func click(button:Control):
	await frames(2)
	var center:=button.get_global_rect().get_center()
	for pressed in [true,false]:
		var e:=InputEventMouseButton.new();e.position=center;e.global_position=center
		e.button_index=MOUSE_BUTTON_LEFT;e.pressed=pressed;root.push_input(e)
		await process_frame
	await frames(2)

func find_lot(c,asset:String)->Dictionary:
	for f in c.public_facilities.lots:
		if f.public_asset_id==asset:return f
	return {}

## A straight 1690-cell (6.76 km) street: distances along it are exact metres from the station.
func long_street()->void:
	for pair in [[0.0,10],[1000.0,10],[1000.00002,9],[2000.0,9],[2000.5,8],[4000.0,7],[4000.5,6],[6000.0,5],[6000.5,0],[INF,0]]:
		check(InfoView.distance_score(pair[0])==pair[1],"score %.5f m -> %d"%pair)
	var c=City.new(1700,40,791)
	c.evaluate_milestones(100000);c.funds=50000000
	for pair in [[0.0,0],[2000.0,0],[2000.5,1],[4000.0,1],[4000.5,2],[6000.0,2],[6000.5,3],[INF,3]]:
		check(InfoView.service_level(pair[0])==pair[1],"level %.1f m -> %d"%pair)
		if is_finite(pair[0]):check(InfoView.distance_score(pair[0])==int(c.happiness.core.DistanceScore(pair[0])),"same score as HappinessCore at %.1f m"%pair[0])
	for pair in [["fire-station","fire"],["small-police-station","police"],["medical-clinic","health"],["elementary-school","education"],["university","education"],["park-small","" ]]:
		check(InfoView.service_kind(pair[0])==pair[1],"kind of %s"%pair[0])
	check(c.add_road(PackedVector2Array([Vector2(2,20.5),Vector2(1695,20.5)])).ok,"long street")
	var placed:Dictionary=c.public_facilities.place("fire-station",Vector2(20,16),0,true)
	if not check(placed.ok,"fire station placed: %s"%placed.get("code","")):return
	var station:=find_lot(c,"fire-station")
	check(int(station.get("front_road_id",-1))>=0,"station faces the street")
	var state:=InfoView.service_state(c,"fire")
	check(state.anchors.size()==1,"one fire anchor")
	var a0:Array=state.anchors[0]
	var road_id:int=state.edges[a0[0]].road
	var x0:float=float(state.edges[a0[0]].p0.x)+float(a0[1])/4.0
	var level_at_m:=func(m:float,s:Dictionary)->int:
		var anchor:=InfoView.service_attach(s,road_id,Vector2(x0+m/4.0,20.5))
		return InfoView.service_level(InfoView.service_distance(s,anchor[0],anchor[1]))
	for pair in [[0.0,0],[1999.9,0],[2000.6,1],[3999.9,1],[4000.6,2],[5999.9,2],[6000.6,3]]:
		check(level_at_m.call(pair[0],state)==pair[1],"street %.1f m from the station -> %d"%pair)
	var dist:=func(m:float)->float:
		var anchor:=InfoView.service_attach(state,road_id,Vector2(x0+m/4.0,20.5))
		return InfoView.service_distance(state,anchor[0],anchor[1])
	check(absf(dist.call(3000.0)-3000.0)<.01,"road metres along the street: %.3f"%dist.call(3000.0))
	# Paint pieces are cut exactly at the boundaries.
	var cuts:={}
	for piece in InfoView.service_pieces(state):
		var e:Dictionary=state.edges[piece[0]]
		var start_x:float=float(e.p0.x)+float(piece[1])/4.0;var end_x:float=float(e.p0.x)+float(piece[2])/4.0
		for x in [start_x,end_x]:
			var m:float=(x-x0)*4.0
			for limit in [2000.0,4000.0,6000.0]:
				if absf(m-limit)<.05:cuts[limit]=true
	check(cuts.size()==3,"paint cut at 2/4/6 km: %s"%[cuts.keys()])
	var levels_seen:={}
	for piece in InfoView.service_pieces(state):levels_seen[piece[3]]=true
	check(levels_seen.size()==4,"all four levels on the long street")
	# Another kind sees nothing (every road point is 없음).
	var police:=InfoView.service_state(c,"police")
	check(police.anchors.is_empty() and InfoView.service_pieces(police).all(func(p):return p[3]==3),"no police station: all red")
	# Add a second station near the far end: that end turns green; remove it: back to red.
	var far:Dictionary=c.public_facilities.place("fire-station",Vector2(1600,16),0,true)
	if check(far.ok,"second fire station placed"):
		state=InfoView.service_state(c,"fire")
		check(state.anchors.size()==2 and level_at_m.call((1600-x0)*4.0,state)==0,"added station turns its street green")
		var lots:Array=c.public_facilities.lots.filter(func(f):return f.public_asset_id=="fire-station")
		check(c.public_facilities.remove(lots[-1].id),"remove second station")
		state=InfoView.service_state(c,"fire")
		check(state.anchors.size()==1 and level_at_m.call((1600-x0)*4.0,state)==3,"removed station: far end red again")
	# A disabled facility does not serve (effect_enabled, as happiness.gd).
	station.effect_enabled=false
	check(InfoView.service_state(c,"fire").anchors.is_empty(),"disabled station has no range")
	station.erase("effect_enabled")

func make_city():
	var c=City.new(160,100,791)
	c.evaluate_milestones(100000);c.funds=5000000
	check(c.add_road(PackedVector2Array([Vector2(0,50.5),Vector2(150,50.5)])).ok,"street")
	check(c.add_road(PackedVector2Array([Vector2(0,85.5),Vector2(150,85.5)])).ok,"separate street (no station reach)")
	for x in [32,36,40,44]:check(c.add_building(x,47).ok,"home %d"%x)
	for x in [32,36]:check(c.add_building(x,82).ok,"far home %d"%x)
	check(c.public_facilities.place("fire-station",Vector2(20,46),0,true).ok,"fire station")
	c.enable_taxation()
	return c

func open(c,size:Vector2i=Vector2i(1280,820)):
	root.size=size
	game=load("res://main.tscn").instantiate()
	game.city=c
	root.add_child(game);current_scene=game
	if c.simulation!=null:c.simulation.suspend()
	game.map_zoom=1.2
	game.origin=Vector2(size.x*.45,size.y*.35)-game.world_renderer.iso(Vector2(38,60))*game.map_zoom
	game.problem_alerts.auto=false
	await frames(4)

func close():
	if game==null:return
	if game.city.simulation!=null:game.city.simulation.shutdown()
	game.queue_free();current_scene=null;game=null
	await frames(4)

func service_view(c):
	var view=game.info_view;var bar=game.info_bar
	await click(bar.buttons.fire)
	check(view.current=="fire" and bar.buttons.fire.button_pressed,"click turns the fire range on")
	check(bar.legend.visible and bar.legend_title.text=="소방 범위" and bar.legend_rows.get_child_count()==4,"fire legend 4 rows")
	for i in 4:
		var swatch:Panel=bar.legend_rows.get_child(i).get_child(0)
		check((swatch.get_theme_stylebox("panel") as StyleBoxFlat).bg_color==InfoView.LEVEL_COLORS[i],"legend row %d colour"%i)
	var near:Array=c.buildings.filter(func(b):return b.y<60)
	var far:Array=c.buildings.filter(func(b):return b.y>60)
	check(near.size()==4 and far.size()==2,"fixture homes")
	check(near.all(func(b):return view.levels.get(b.id,-9)==0),"homes on the station street are 충분")
	check(far.all(func(b):return view.levels.get(b.id,-9)==3),"homes on the unreached street are 없음")
	var station:=find_lot(c,"fire-station")
	check(view.levels.get(station.id,-9)==0,"station lot is green")
	var by_level:=[0,0,0,0]
	for entry in view._service_paint:by_level[entry[1]]+=1
	check(by_level[0]>0 and by_level[3]>0 and by_level[1]==0 and by_level[2]==0,"road paint: green street, red street %s"%[by_level])
	check(view.level_at(Vector2(near[0].x,near[0].y)+Vector2.ONE*.5)==0,"lot point painted green")
	check(view.level_at(Vector2(100,20))==-1,"empty land unpainted")
	# No rebuild while nothing changes.
	var builds:int=view.service_builds
	for i in 3:view.refresh_now()
	check(view.service_builds==builds,"no graph rebuild without a change (%d)"%view.service_builds)
	# Facility removal and return (raw lot edit: the worker is suspended in this headless game).
	var index:int=c.public_facilities.lots.find(station)
	c.public_facilities.lots.remove_at(index)
	view.refresh_now()
	check(view.service_builds==builds+1 and near.all(func(b):return view.levels.get(b.id,-9)==3),"station removed: rebuilt, homes 없음")
	c.public_facilities.lots.insert(index,station)
	view.refresh_now()
	check(view.service_builds==builds+2 and near.all(func(b):return view.levels.get(b.id,-9)==0),"station back: homes 충분")
	await click(bar.buttons.police)
	check(view.current=="police" and bar.legend_title.text=="경찰 범위","switch to police")
	check(view.levels.values().all(func(l):return l==3),"no police station: every lot 없음")
	for id in ["health","education"]:
		await click(bar.buttons[id])
		check(view.current==id and bar.legend_rows.get_child_count()==4,"%s range on"%id)
	await click(bar.buttons.education)
	check(view.current=="" and not bar.legend.visible,"second click turns it off")
	var screen:=Rect2(Vector2.ZERO,Vector2(root.size))
	check(screen.encloses(bar.get_global_rect()),"bar inside the window")

func rows()->Array:return game.problem_alerts.get_children()
func row_kinds()->Array:return rows().map(func(r):return r.get_meta("kind"))

func set_supply(c,power:bool,water:bool):
	for b in c.buildings:b.has_power=power;b.has_water=water

func alerts(c):
	var alerts=game.problem_alerts
	var w:Dictionary=c.service_events.state.waste
	w.full.clear();game.monthly_balance=null
	set_supply(c,true,true)
	alerts.sync(0,true)
	check(rows().is_empty() and not alerts.visible,"no problem, no notice")
	c.buildings[0].has_power=false
	alerts.sync(1000,true)
	check(rows().is_empty(),"a new problem waits APPEAR_MS")
	alerts.sync(1000+Alerts.APPEAR_MS-1,true)
	check(rows().is_empty(),"still waiting just before APPEAR_MS")
	alerts.sync(1000+Alerts.APPEAR_MS,true)
	check(row_kinds()==["power"] and alerts.visible,"power notice appears")
	var row:Button=rows()[0]
	check(row.get_node("Content/Title").text=="전기 부족" and not row.get_node("Count").visible,"title, no count for one place")
	c.buildings[1].has_power=false;c.buildings[4].has_power=false
	alerts.sync(5000,true)
	check(row_kinds()==["power"] and row.get_node("Count").text=="3곳","same kind merges: one row, 3곳")
	alerts.sync(6000,true);alerts.sync(9000,true)
	check(rows().size()==1,"no duplicate rows over time")
	w.full[c.buildings[2].id]=true
	alerts.sync(10000,true);alerts.sync(10000+Alerts.APPEAR_MS,true)
	check(row_kinds()==["waste","power"],"newest on top: %s"%[row_kinds()])
	await frames(3)
	# Sizes and palette rules.
	for r:Button in rows():
		check(r.size.y>=40 and r.get_node("Close").size==Vector2(40,40),"row and × at least 40 px")
		check(r.get_node("Content/Title").get_theme_font_size("font_size")>=18 and r.get_node("Count").get_theme_font_size("font_size")>=18,"fonts >= 18")
		var face:StyleBoxFlat=r.get_theme_stylebox("normal")
		check(face.bg_color==Color("142b37") and face.bg_color.a==1.0,"opaque navy row")
	var column:Rect2=alerts.get_global_rect()
	check(column.position==Vector2(16,16) and Rect2(Vector2.ZERO,Vector2(root.size)).encloses(column),"column at (16,16) inside the window: %s"%column)
	check(not column.intersects(game.info_bar.get_global_rect()),"column clear of the view bar")
	# Press: camera, ring, view; press again: next place.
	var origin:Vector2=game.origin
	await click(rows()[1])
	check(alerts.selected=="power" and alerts.focus_id==c.buildings[0].id,"press focuses the first place")
	check(game.origin!=origin and game.info_view.current=="power","camera moved and power view opened")
	check(not alerts.focus_polygon().is_empty(),"ring around the place")
	var face:StyleBoxFlat=rows()[1].get_theme_stylebox("normal")
	check(face.border_color==Color("36b7ff") and face.border_width_left==3,"pressed row has a 3 px blue border")
	await click(rows()[1])
	check(alerts.focus_id==c.buildings[1].id,"second press moves to the next place")
	await click(rows()[0])
	check(alerts.selected=="waste" and alerts.focus_id==c.buildings[2].id and game.info_view.current=="waste","waste notice opens the waste view")
	# Clear: the row leaves; a recurring problem stays away for REAPPEAR_MS.
	w.full.clear()
	alerts.sync(20000,true)
	check(row_kinds()==["power"] and alerts.focus_id==-1,"cleared problem removes its row and ring")
	w.full[c.buildings[2].id]=true
	alerts.sync(21000,true);alerts.sync(25000,true)
	check(not row_kinds().has("waste"),"recurring problem waits REAPPEAR_MS (no spam)")
	alerts.sync(20000+Alerts.REAPPEAR_MS,true);alerts.sync(20000+Alerts.REAPPEAR_MS+Alerts.APPEAR_MS,true)
	check(row_kinds().has("waste"),"after REAPPEAR_MS it shows again")
	# × closes until the problem clears.
	var power_row:Button=rows()[row_kinds().find("power")]
	await click(power_row.get_node("Close"))
	check(not row_kinds().has("power"),"× closes the notice")
	alerts.sync(60000,true);alerts.sync(70000,true)
	check(not row_kinds().has("power"),"closed notice stays closed while the problem lasts")
	set_supply(c,true,true);alerts.sync(71000,true)
	c.buildings[0].has_power=false
	alerts.sync(71000+Alerts.REAPPEAR_MS,true);alerts.sync(71000+Alerts.REAPPEAR_MS+Alerts.APPEAR_MS,true)
	check(row_kinds().has("power"),"after it cleared, a new shortage notices again")
	# Deficit: opens the budget; the F5b band takes over when it shows.
	w.full.clear();set_supply(c,true,true);alerts.sync(200000,true)
	check(rows().is_empty(),"all clear")
	game.monthly_balance=-500
	alerts.sync(201000,true);alerts.sync(201000+Alerts.APPEAR_MS,true)
	check(row_kinds()==["deficit"] and rows()[0].get_node("Content/Title").text=="적자","deficit notice")
	await click(rows()[0])
	check(game.budget_window.visible,"deficit press opens the budget")
	game.budget_window.close()
	await frames(2)
	c.loans.negative_days=int(c.loans.config.warning_days)
	game.sync_bankruptcy()
	alerts.sync(210000,true)
	await frames(3)
	check(game.bankruptcy.warning_visible(),"F5b band shows")
	check(not row_kinds().has("deficit"),"band takes over the deficit notice")
	c.buildings[0].has_power=false
	alerts.sync(240000,true);alerts.sync(240000+Alerts.APPEAR_MS,true)
	await frames(3)
	check(row_kinds()==["power"],"other notices stay with the band")
	check(not alerts.get_global_rect().intersects(game.bankruptcy.band.get_global_rect()),"column clear of the band: %s vs %s"%[alerts.get_global_rect(),game.bankruptcy.band.get_global_rect()])
	c.loans.negative_days=0;game.sync_bankruptcy();game.monthly_balance=null
	await frames(2)

func save_load(c):
	game.toggle_info_view("fire")
	var before:Dictionary=game.info_view.levels.duplicate()
	set_supply(c,false,true)
	var problems_before:Array=Alerts.problems(c,null,false).keys()
	var saved:Dictionary=Save.save(c,SLOT,{"map_zoom":game.map_zoom,"origin":game.origin,"simulation_speed":1.0})
	check(saved.ok,"save %s"%saved.get("error",""))
	var loaded:Dictionary=Save.load_game(SLOT,true)
	check(loaded.ok,"load %s"%loaded.get("error",""))
	if not loaded.ok:return
	await close()
	await open(loaded.city)
	check(game.info_view.current=="" and game.problem_alerts.get_child_count()==0,"loaded city opens with no view and no rows")
	game.toggle_info_view("fire")
	check(game.info_view.levels==before,"fire levels survive save -> load")
	var problems_after:Array=Alerts.problems(loaded.city,null,false).keys()
	check(problems_after.has("power"),"power shortage still a problem after load: %s (before %s)"%[problems_after,problems_before])
	game.problem_alerts.sync(0,true);game.problem_alerts.sync(Alerts.APPEAR_MS,true)
	check(row_kinds().has("power"),"notice comes back after load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT))

func wide():
	var c=make_city()
	await open(c,Vector2i(1920,1080))
	set_supply(c,false,false)
	game.problem_alerts.sync(0,true);game.problem_alerts.sync(Alerts.APPEAR_MS,true)
	await frames(3)
	check(is_equal_approx(game.problem_alerts.get_global_rect().size.x,360),"1920: rows 360 wide")
	game.toggle_info_view("health")
	check(game.info_view.current=="health","1920 health view")
	await close()

func run():
	long_street()
	var c=make_city()
	await open(c)
	await service_view(c)
	await alerts(c)
	await save_load(c)
	await close()
	await wide()
	print("F6B_SERVICES checks=%d failures=%d"%[checks,failures])
	quit(1 if failures else 0)
