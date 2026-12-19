extends SceneTree
## F6a information views (DECISION_KO.md B2 bar, B3-2 paint): level thresholds on both sides,
## bar clicks (on/off/switch), vehicles hidden, empty land unpainted, the underground view relation,
## utility views from the bar, 1280 road drawer clearance and save -> load.
## Usage: godot --headless --path cities_do --script res://tests/test_f6a_views.gd
const City=preload("res://core/city_model.gd")
const InfoView=preload("res://core/info_view.gd")
const Bar=preload("res://core/info_view_bar.gd")
const Waste=preload("res://core/waste.gd")
const WasteRules=preload("res://data/waste.json")
const Save=preload("res://core/save_game.gd")
const SLOT:="user://test_f6a_views.cdsave"
const SAVED_RATIOS:=[.1,.3,.6,.9]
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

func make_city():
	var c=City.new(160,100,791)
	c.evaluate_milestones(100000);c.funds=2000000
	check(c.add_road(PackedVector2Array([Vector2(0,50.5),Vector2(150,50.5)])).ok,"street")
	for x in [32,36,40,44]:check(c.add_building(x,47).ok,"street home %d"%x)
	c.enable_taxation()
	# Saved waste fixture: set before the worker copies the city, so a save holds the same bins.
	var w:Dictionary=c.service_events.state.waste
	for i in 4:w.bins[c.buildings[i].id]=Waste.daily(c.buildings[i])*float(WasteRules.data.storage_days)*SAVED_RATIOS[i]
	return c

func open(c,size:Vector2i=Vector2i(1280,820)):
	root.size=size
	game=load("res://main.tscn").instantiate()
	game.city=c
	root.add_child(game);current_scene=game
	c.simulation.suspend()
	game.map_zoom=1.2
	game.origin=Vector2(size.x*.45,size.y*.35)-game.world_renderer.iso(Vector2(38,50))*game.map_zoom
	await frames(4)

func close():
	if game==null:return
	if game.city.simulation!=null:game.city.simulation.shutdown()
	game.queue_free();current_scene=null;game=null
	await frames(4)

func thresholds():
	for pair in [[0.0,0],[.499,0],[.5,1],[.749,1],[.75,2],[.899,2],[.9,3],[1.4,3]]:
		check(InfoView.traffic_level(pair[0])==pair[1],"traffic %.3f -> %d"%pair)
	for pair in [[100.0,0],[70.0,0],[69.99,1],[50.0,1],[49.99,2],[30.0,2],[29.99,3],[0.0,3]]:
		check(InfoView.happiness_level(pair[0])==pair[1],"happiness %.2f -> %d"%pair)
	for pair in [[0.0,-1],[.5,1],[5.0,1],[5.01,2],[10.0,2],[10.01,3],[15.0,3]]:
		check(InfoView.pollution_level(pair[0])==pair[1],"pollution %.2f -> %d"%pair)
	for pair in [[0.0,0],[.249,0],[.25,1],[.499,1],[.5,2],[.749,2],[.75,3],[1.0,3]]:
		check(InfoView.waste_level(pair[0]*8.0,8.0,false)==pair[1],"waste %.3f -> %d"%pair)
	check(InfoView.waste_level(.1,8.0,true)==3,"full bin is red at any amount")
	check(InfoView.waste_level(0,0,false)==-1,"no waste production is unpainted")
	# Straight-line distances (HappinessCore.World.cs Pollution), both sides of each ring.
	var light:=PackedVector2Array([Vector2(400,400)]);var heavy:=PackedVector2Array([Vector2(1400,400)])
	var none:=PackedVector2Array()
	for pair in [[100.0,10.0],[100.5,5.0],[200.0,5.0],[200.5,0.0]]:
		check(is_equal_approx(InfoView.pollution_at(Vector2(400,400)+Vector2(pair[0],0).rotated(.7),light,none),pair[1]),"light source at %.1f m = %.0f"%pair)
	for pair in [[300.0,15.0],[300.5,8.0],[600.0,8.0],[600.5,0.0]]:
		check(is_equal_approx(InfoView.pollution_at(Vector2(1400,400)+Vector2(0,pair[0]),none,heavy),pair[1]),"heavy source at %.1f m = %.0f"%pair)
	check(InfoView.pollution_at(Vector2(400,400),PackedVector2Array([Vector2(400,400),Vector2(450,400)]),none)==15.0,"sum caps at 15")
	# Painted rows: exact x spans of a straight-line circle (2:1 ellipse on screen), nothing outside.
	var rows:=InfoView.pollution_rows(light,none,Vector2(2000,2000))
	var at:=func(x:float,y:float)->int:
		for row in rows:
			if y>=row[0] and y<row[1] and x>=row[2] and x<=row[3]:return row[4]
		return -1
	check(at.call(400-99.0,400.2)==2 and at.call(400-101.0,400.2)==1,"100 m ring edge in the paint")
	check(at.call(400-199.0,400.2)==1 and at.call(400-201.0,400.2)==-1,"200 m ring edge in the paint")
	check(at.call(400,400-150.5)==1 and at.call(400,400-201.5)==-1,"vertical extent is the same radius (circle in metres)")
	check(rows.all(func(row):return row[4]>=1),"pollution paint has no green rows")

func bar_and_switching():
	var bar=game.info_bar
	check(bar!=null and bar.is_visible_in_tree(),"view bar visible")
	check(bar.buttons.size()==10,"ten view buttons (B2)")
	var screen:=Vector2(root.size)
	var rect:Rect2=bar.get_global_rect()
	check(Rect2(Vector2.ZERO,screen).encloses(rect),"bar inside %s: %s"%[screen,rect])
	check(rect.end.y<=screen.y-330-12+.5,"bar above the drawer line: %s"%rect)
	check(is_equal_approx(rect.end.x,screen.x-16),"right margin 16")
	for id in bar.buttons:
		var button:Button=bar.buttons[id]
		check(button.size.y>=40 and button.size.x>=40,"button %s >= 40 px: %s"%[id,button.size])
		check(button.get_theme_font_size("font_size")>=18,"button %s font >= 18"%id)
	check(bar.buttons.waste.icon==null and bar.buttons.pollution.icon==null,"waste/pollution are text buttons (no icon yet)")
	await click(bar.buttons.happiness)
	check(game.info_view.current=="happiness","click turns happiness on")
	check(bar.buttons.happiness.button_pressed and bar.legend.visible,"selected button and legend")
	check(bar.legend_rows.get_child_count()==4,"happiness legend 4 rows")
	await frames(2)
	var legend:Rect2=bar.legend.get_global_rect()
	check(not legend.intersects(bar.get_global_rect()) and Rect2(Vector2.ZERO,screen).encloses(legend),"legend beside the bar: %s"%legend)
	check(bar.legend_title.get_theme_font_size("font_size")>=18,"legend title >= 18")
	await click(bar.buttons.happiness)
	check(game.info_view.current=="" and not bar.legend.visible and not bar.buttons.happiness.button_pressed,"second click turns it off")
	await click(bar.buttons.traffic)
	await click(bar.buttons.pollution)
	check(game.info_view.current=="pollution" and not bar.buttons.traffic.button_pressed and bar.buttons.pollution.button_pressed,"switching keeps one view")
	check(bar.legend_rows.get_child_count()==3,"pollution legend 3 rows")
	var swatch:Panel=bar.legend_rows.get_child(0).get_child(0)
	check((swatch.get_theme_stylebox("panel") as StyleBoxFlat).bg_color==Color("f2c230"),"pollution legend starts at yellow")
	await click(bar.buttons.police)
	check(game.info_view.current=="police" and not bar.buttons.police.disabled and bar.legend_rows.get_child_count()==4,"F6b: service range buttons are live")
	game.info_view.set_view("")
	await frames(2)

func drawer_clearance():
	game.select_category("road")
	await frames(4)
	check(game.drawer.visible,"road drawer open")
	var bar:Rect2=game.info_bar.get_global_rect()
	for control:Control in [game.drawer,game.road_kind_tabs,game.road_modes]:
		if control.is_visible_in_tree():check(not control.get_global_rect().intersects(bar),"bar clear of %s: %s vs %s"%[control.name,bar,control.get_global_rect()])
	check(game.info_bar.is_visible_in_tree(),"bar does not fold with the road drawer")
	game.toggle_info_view("traffic")
	check(game.drawer.visible and game.info_view.current=="traffic","road drawer stays open with a view")
	game.info_view.set_view("")
	game.drawer.hide()
	await frames(2)

func lot_views(c):
	var view=game.info_view
	var values:=[70.0,69.99,30.0,29.99]
	for i in 4:c.buildings[i].happiness=values[i]
	view.set_view("happiness")
	var happy:=true
	for i in 4:
		var published:Dictionary=c.happiness.inspect(c.buildings[i].id)
		if published.get("initialized",false):happy=false
	if check(happy,"fixture uses row happiness (not yet scored)"):
		for i in 4:check(view.levels.get(c.buildings[i].id,-9)==[0,1,2,3][i],"happiness lot %d level"%i)
	check(view.shapes.size()==4,"one lot shape per building")
	check(view.level_at(Vector2(10,30))==-1 and view.level_at(Vector2(80,20))==-1,"empty land unpainted (happiness)")
	var b:Dictionary=c.buildings[0]
	check(view.level_at(Vector2(b.x,b.y)+Vector2.ONE*.5)==0,"lot itself painted")
	var w:Dictionary=c.service_events.state.waste
	w.full.clear()
	var ratios:=[.249,.25,.749,.75]
	for i in 4:
		var limit:float=Waste.daily(c.buildings[i])*float(WasteRules.data.storage_days)
		w.bins[c.buildings[i].id]=limit*ratios[i]
	view.set_view("waste")
	for i in 4:check(view.levels.get(c.buildings[i].id,-9)==[0,1,2,3][i],"waste lot %d level (%.3f)"%[i,ratios[i]])
	w.full[c.buildings[0].id]=true
	view.refresh_now()
	check(view.levels.get(c.buildings[0].id)==3,"full bin turns red on refresh")
	check(view.level_at(Vector2(10,30))==-1,"empty land unpainted (waste)")
	w.full.clear()
	c.buildings[3].zone="industrial"
	view.set_view("pollution")
	check(not view.pollution_runs.is_empty(),"industrial building paints pollution")
	var center:=Vector2.ZERO
	for p in c.footprint(c.buildings[3]):center+=p
	center/=4
	check(view.level_at(center)==2,"10 within 100 m is orange")
	check(view.level_at(center+Vector2(0,37.5))==1,"5 at 150 m is yellow")
	check(view.level_at(center+Vector2(0,-50.5))==-1 or center.y-50.5<0,"no paint past 200 m")
	check(view.level_at(Vector2(150,95))==-1,"far land unpainted")
	c.buildings[3].zone="residential"
	view.set_view("")

func vehicles(c):
	var view=game.info_view
	check(game.traffic.rebuild(c.roads),"traffic network")
	game.traffic.seed_traffic();game.traffic.simulation.paused=true
	var lanes:Array=game.traffic.simulation.network.lanes
	var capacity:=0.0;var lane_ids:=[]
	for lane in lanes:
		if int(lane.get("road",-1))==0 and lane.get("junction",-1)<0:capacity+=float(lane.length);lane_ids.append(lane.id)
	var used:=0.0
	for v in game.traffic.simulation.vehicles:
		if int(lanes[v.lane].get("road",-1))==0:used+=float(v.length)+2.0
	view.set_view("traffic")
	check(capacity>0 and is_equal_approx(float(view.traffic_ratios().get(0,-1.0)),used/capacity),"road 0 ratio = cars (length+gap) / lane length: %.3f"%(used/capacity))
	check(view.levels.get(0,-9)==InfoView.traffic_level(used/capacity),"road 0 level")
	check(view._road_shapes.get(0,[]).size()>0,"road 0 has paint shapes")
	view.set_view("")
	await frames(3)
	game.world_renderer._process(0)
	var shown:=func()->int:return game.world_renderer.cars.values().filter(func(s):return s.visible).size()
	var before:int=shown.call()
	check(before>0,"cars drawn without a view: %d"%before)
	view.set_view("happiness")
	game.world_renderer._process(0)
	check(shown.call()==0,"view on: no cars drawn")
	view.set_view("power")
	game.world_renderer._process(0)
	check(shown.call()==0,"utility view from the bar also hides cars")
	view.set_view("")
	game.world_renderer._process(0)
	check(shown.call()==before,"view off: cars back")
	game.stop_traffic()

func underground_and_utilities():
	var view=game.info_view
	game.toggle_info_view("happiness")
	game.select_category("transport")
	await frames(2)
	game.select_transport_tab(1)
	game.activate_tool("metro")
	print("UNDERGROUND after metro tool: ",game.transit_view.underground," view=",view.current," mode=",game.mode)
	await frames(2)
	check(game.transit_view.underground and view.current=="","entering the underground view closes the info view")
	game.toggle_info_view("waste")
	await frames(2)
	check(not game.transit_view.underground and view.current=="waste" and game.mode=="select","opening a view leaves the underground view")
	game.toggle_demolition()
	game.set_demolition_view(true)
	await frames(2)
	check(view.current=="","demolition below closes the info view")
	game.toggle_info_view("traffic")
	await frames(2)
	check(not game.transit_view.underground and view.current=="traffic","view from demolition below returns above ground")
	game.toggle_demolition()
	game.toggle_info_view("traffic")
	game.toggle_info_view("power")
	check(game.power_overlay.tab_open and game.power_overlay.show_ranges and not game.water_overlay.tab_open,"power view from the bar")
	game.toggle_info_view("water")
	check(game.water_overlay.tab_open and not game.power_overlay.tab_open,"water view replaces power")
	game.toggle_info_view("water")
	check(not game.water_overlay.tab_open and view.current=="","water view off")
	game.select_category("power")
	await frames(2)
	check(game.power_overlay.tab_open,"power drawer still shows ranges")
	game.toggle_info_view("happiness")
	await frames(2)
	check(not game.drawer.visible and not game.power_overlay.tab_open and view.current=="happiness","another view closes the power drawer")
	view.set_view("")

func save_load(c):
	var view=game.info_view
	var w:Dictionary=c.service_events.state.waste
	var ratios:=SAVED_RATIOS
	for i in 4:w.bins[c.buildings[i].id]=Waste.daily(c.buildings[i])*float(WasteRules.data.storage_days)*ratios[i]
	view.set_view("waste")
	var before:Dictionary=view.levels.duplicate()
	check(before.values()==[0,1,2,3],"waste fixture levels %s"%[before.values()])
	var saved:Dictionary=Save.save(c,SLOT,{"map_zoom":game.map_zoom,"origin":game.origin,"simulation_speed":1.0})
	check(saved.ok,"save %s"%saved.get("error",""))
	var loaded:Dictionary=Save.load_game(SLOT,true)
	check(loaded.ok,"load %s"%loaded.get("error",""))
	if not loaded.ok:return
	await close()
	root.size=Vector2i(1280,820)
	game=load("res://main.tscn").instantiate()
	game.city=loaded.city
	root.add_child(game);current_scene=game
	if loaded.city.simulation!=null:loaded.city.simulation.suspend()
	await frames(4)
	check(game.info_view.current=="" and not game.info_bar.legend.visible,"views are not saved: a loaded city opens with no view")
	check(game.info_bar.buttons.values().all(func(b):return not b.button_pressed),"no bar button pressed after load")
	game.toggle_info_view("waste")
	check(game.info_view.levels==before,"waste levels survive save -> load: %s"%[game.info_view.levels])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT))

func run():
	thresholds()
	var c=make_city()
	await open(c)
	await bar_and_switching()
	await drawer_clearance()
	lot_views(c)
	await vehicles(c)
	await underground_and_utilities()
	await save_load(c)
	await close()
	print("F6A_VIEWS checks=%d failures=%d"%[checks,failures])
	quit(1 if failures else 0)
