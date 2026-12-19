extends SceneTree
## F9 first goals card (docs/concepts/f9-tutorial-20261219/DECISION_KO.md, B):
## both sides of every step condition (a road off the highway group is not step 1), order and
## skipping, the blue ring target (menu button / drawer tool card), × -> settings file -> not
## shown after a restart, back on from the settings card, closes after the 500 milestone notice,
## a save past 500 never shows it, save -> load re-judges the same steps, no overlap with the
## 4-row notice column / F5b band / view bar / drawer, hidden under the bankruptcy face and in a
## game scene opened without the main menu. Settings and saves go to user://f9-tutorial-test only.
## Native run with -- --capture-dir=<abs dir> also writes step-2 captures at 1920x1080 / 1280x820.
const City=preload("res://core/city_model.gd")
const Goals=preload("res://core/tutorial_goals.gd")
const Alerts=preload("res://core/problem_alerts.gd")
const Save=preload("res://core/save_game.gd")
const Slots=preload("res://core/save_slots.gd")
const Settings=preload("res://core/game_settings.gd")
const SettingsPanel=preload("res://core/settings_panel.gd")
const Text=preload("res://core/menu_text.gd")
const DIR:="user://f9-tutorial-test"
const SLOT:="user://f9-tutorial-test/f9.cdsave"
const PALETTE:=["142b37","38515e","edf4f5","36b7ff"]
var checks:=0
var failures:=0
var game
var output:=""

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error(label);print("FAIL ",label)
	return ok

func _initialize():run.call_deferred()

func frames(n:int=3):
	for i in n:await process_frame

func click(button:Control)->bool:
	await frames(2)
	var hit:=[false]
	var mark:=func():hit[0]=true
	if button is BaseButton:button.pressed.connect(mark,CONNECT_ONE_SHOT)
	var center:=button.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new();motion.position=center;motion.global_position=center;root.push_input(motion)
	await process_frame
	for pressed in [true,false]:
		var e:=InputEventMouseButton.new();e.position=center;e.global_position=center
		e.button_index=MOUSE_BUTTON_LEFT;e.pressed=pressed;root.push_input(e)
		await process_frame
	await frames(2)
	if hit[0]:return true
	if button is BaseButton and button.pressed.is_connected(mark):button.pressed.disconnect(mark)
	# Native capture runs share the desktop with other windows: count and fire directly there.
	if output.is_empty():return check(false,"click reached %s"%button.name)
	print("DEBUG native click missed %s (fired directly)"%button.name)
	if button is BaseButton:button.pressed.emit()
	await frames(2)
	return true

func descendants(node:Node)->Array:
	var found:Array=[node]
	for child in node.get_children():found.append_array(descendants(child))
	return found

func clean():
	var dir:=DirAccess.open(DIR)
	if dir==null:return
	for file in dir.get_files():dir.remove(file)

func reset_settings():
	Settings.loaded=false;Settings.current={}

## ---------------------------------------------------------------- pure step judging

func square(x:float,y:float,w:float,h:float)->PackedVector2Array:
	return PackedVector2Array([Vector2(x,y),Vector2(x+w,y),Vector2(x+w,y+h),Vector2(x,y+h)])

## The official map ships interchange streets joined to the highway: they are not the player's road.
func official():
	var data:Dictionary=preload("res://core/city_map.gd").data
	var c=City.new(int(data.size_cells),int(data.size_cells),int(data.seed))
	if not check(preload("res://core/map_highway.gd").install(c,data),"official map highway installed"):return
	c.map_id=int(data.map_id) # as main.gd does right after install
	c.update_unlock_radius(0)
	c.funds=50000000
	check(c.roads.size()==preload("res://core/map_highway.gd").plan(c.width,c.height,data).size(),"plan() gives the installed roads")
	var stubs:Array=c.roads.filter(func(r):return r.kind!="highway")
	check(not stubs.is_empty() and Goals.authored_streets(c).size()>=1,"map has its own interchange streets (%d)"%stubs.size())
	var cache:={}
	check(not Goals.road_linked(c,cache),"new official city: step 1 open (map streets do not count)")
	# Extend an interchange street from one of its free ends.
	var joined:=false
	for road in stubs:
		for end in [0,-1]:
			var pts:PackedVector2Array=road.points
			var tip:Vector2=pts[end];var inner:Vector2=pts[1 if end==0 else -2]
			var r:Dictionary=c.add_road(PackedVector2Array([tip,tip+(tip-inner).normalized()*24.0]))
			print("DEBUG extend street %s -> %s"%[tip,r.get("ok",false) if r.get("ok",false) else r.get("reason","")])
			if r.get("ok",false):joined=true;break
		if joined:break
	check(joined,"a player street extends an interchange street")
	check(Goals.road_linked(c,cache),"player street joined through the interchange: step 1 done")

func judge():
	var c=City.new(160,100,791)
	c.funds=50000000
	var cache:={}
	check(Goals.evaluate(c,cache)==[false,false,false,false,false,false],"empty city: no step done")
	check(Goals.first_open(Goals.evaluate(c))==0,"empty city: current step is 1")
	# Step 1: a highway alone, a separate street, then a street joined to the highway.
	var hw:Dictionary=c.add_road(PackedVector2Array([Vector2(0,20.5),Vector2(90,20.5)]),"highway",true,2)
	check(hw.ok,"highway placed: %s"%hw.get("reason",""))
	check(not Goals.road_linked(c,cache),"highway alone: step 1 open")
	check(c.add_road(PackedVector2Array([Vector2(0,50.5),Vector2(150,50.5)])).ok,"street placed")
	check(not Goals.road_linked(c,cache),"street not joined to the highway: step 1 open")
	check(not Goals.evaluate(c,cache)[0],"evaluate agrees (step 1 open)")
	var joined:=false
	for points in [[Vector2(90,20.5),Vector2(130,20.5)],[Vector2(45,20.5),Vector2(45,40.5)]]:
		var r:Dictionary=c.add_road(PackedVector2Array(points))
		print("DEBUG connector %s -> %s"%[points,r.get("ok",false) if r.get("ok",false) else r.get("reason","")])
		if r.get("ok",false):joined=true;break
	check(joined,"a street joined to the highway is accepted")
	check(Goals.road_linked(c,cache),"street joined to the highway: step 1 done")
	check(Goals.roads_linked([])==false,"no roads: not linked")
	# Cache follows the road topology revision.
	var before:int=cache.get("key",[0])[0]
	check(Goals.road_linked(c,cache) and int(cache.key[0])==before,"cached per topology revision")
	# Steps 2/3: zone paint (both sides).
	var res:Dictionary=c.paint_zones(square(10,44,12,6),"residential")
	check(res.ok and int(res.changed)>=1,"residential paint: %s"%[res])
	var s:=Goals.evaluate(c,cache)
	check(s[1] and not s[2],"residential: step 2 done, step 3 open")
	var com:Dictionary=c.paint_zones(square(30,44,12,6),"commercial")
	check(com.ok and int(com.changed)>=1,"commercial paint")
	check(not Goals.evaluate(c,cache)[2],"commercial only: step 3 open")
	var ind:Dictionary=c.paint_zones(square(50,44,12,6),"industrial")
	check(ind.ok and int(ind.changed)>=1,"industrial paint")
	check(Goals.evaluate(c,cache)[2],"commercial + industrial: step 3 done")
	# Steps 4/5: a plant/intake alone is not enough; a served building is needed.
	for x in [70,74]:check(c.add_building(x,47).ok,"home %d"%x)
	for b in c.buildings:b.has_power=false;b.has_water=false
	var plant:Dictionary=c.add_power_plant(Vector2(100,47))
	check(plant.ok,"power plant: %s"%plant.get("reason",""))
	check(not Goals.evaluate(c,cache)[3],"plant without a powered building: step 4 open")
	c.buildings[0].has_power=true
	check(Goals.evaluate(c,cache)[3],"plant + powered building: step 4 done")
	var plants:Array=c.power.plants.duplicate();c.power.plants.clear()
	check(not Goals.evaluate(c,cache)[3],"powered building without a plant: step 4 open")
	c.power.plants.assign(plants)
	c.buildings[0].has_water=true
	check(not Goals.evaluate(c,cache)[4],"water without an intake: step 5 open")
	check(c.add_water_facility(Vector2(110,47),"sewage").ok,"sewage plant")
	check(not Goals.evaluate(c,cache)[4],"sewage plant is not a water source: step 5 open")
	check(c.add_water_facility(Vector2(120,47),"water").ok,"intake")
	check(Goals.evaluate(c,cache)[4],"intake + watered building: step 5 done")
	c.buildings[0].has_water=false
	check(not Goals.evaluate(c,cache)[4],"intake without a watered building: step 5 open")
	c.buildings[0].has_water=true
	# Step 6: milestone 1 (500 residents).
	check(not Goals.evaluate(c,cache)[5] and int(c.progress.stage)==0,"stage 0: step 6 open")
	check(Goals.first_open(Goals.evaluate(c,cache))==5,"steps 1-5 done: current is 6")
	# Save -> load: the loaded city is judged the same (step 1 included).
	var path:=DIR.path_join("judge.cdsave")
	if check(Save.save(c,path,{"map_zoom":1.0,"origin":Vector2.ZERO,"simulation_speed":1.0}).ok,"judge save"):
		var loaded:Dictionary=Save.load_game(path,true)
		if check(loaded.ok,"judge load %s"%loaded.get("error","")):
			check(Goals.evaluate(loaded.city,{})==Goals.evaluate(c,{}),"save -> load re-judges steps 1-6 the same: %s"%[Goals.evaluate(loaded.city,{})])
			if loaded.city.simulation!=null:loaded.city.simulation.shutdown()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	# Order / skipping.
	check(Goals.first_open([true,false,true,true,false,false])==1,"first unfinished step is current (later ones done early)")
	check(Goals.first_open([true,true,true,true,false,false])==4,"done steps are skipped")
	check(Goals.first_open([true,true,true,true,true,true])==6,"all done")

## ---------------------------------------------------------------- HUD

var parcels:={} # parcel id -> zone painted in the HUD fixture
var hud_plants:Array=[]
var hud_water:Array=[]

func make_city():
	var c=City.new(160,100,791)
	c.funds=5000000
	check(c.add_road(PackedVector2Array([Vector2(0,20.5),Vector2(90,20.5)]),"highway",true,2).ok,"fixture highway")
	check(c.add_road(PackedVector2Array([Vector2(0,50.5),Vector2(150,50.5)])).ok,"fixture street (off the highway)")
	for x in [32,36,40,44]:check(c.add_building(x,47).ok,"home %d"%x)
	for pair in [["residential",10],["commercial",60],["industrial",80]]:
		var before:Dictionary=c.zone_designations.duplicate()
		c.paint_zones(square(pair[1],44,12,6),pair[0])
		for id in c.zone_designations:
			if not before.has(id):parcels[id]=pair[0]
	c.add_power_plant(Vector2(100,47))
	c.add_water_facility(Vector2(120,47),"water")
	check(c.power.plants.size()==1 and c.water.facilities.size()==1,"fixture plant and intake placed")
	hud_plants=c.power.plants.duplicate();hud_water=c.water.facilities.duplicate()
	c.zone_designations.clear();c.power.plants.clear();c.water.facilities.clear()
	for b in c.buildings:b.has_power=false;b.has_water=false
	c.enable_taxation()
	return c

func set_zone(c,zone:String,on:bool):
	for id in parcels:
		if parcels[id]!=zone:continue
		if on:c.zone_designations[id]=zone
		else:c.zone_designations.erase(id)

func open(c,size:Vector2i=Vector2i(1280,820)):
	root.size=size
	game=load("res://main.tscn").instantiate()
	game.city=c
	root.add_child(game);current_scene=game
	if c.simulation!=null:c.simulation.suspend()
	game.map_zoom=1.2
	game.origin=Vector2(size.x*.45,size.y*.35)-game.world_renderer.iso(Vector2(38,48))*game.map_zoom
	game.problem_alerts.auto=false
	game.tutorial_goals.auto=false
	await frames(4)

func close():
	if game==null:return
	if game.city.simulation!=null:game.city.simulation.shutdown()
	game.queue_free();current_scene=null;game=null
	await frames(4)

var clock:=0
func tick():
	clock+=Goals.CHECK_MS
	game.tutorial_goals.sync(clock,true)
	await frames(3)
	game.tutorial_goals.place_highlight()

## Pretend step 1 is done (the HUD city's worker is suspended, so no road edit lands; the road
## predicate itself is covered by judge()).
func link_roads(c,on:bool):
	game.tutorial_goals.road_cache={"key":[int(c.road_topology_revision),c.roads.size(),int(c.map_id)],"linked":on}

func ring_on(target:Control,label:String):
	var tg=game.tutorial_goals
	check(tg.highlight_target==target,"%s: ring target %s (got %s)"%[label,target.name if target!=null else "none",tg.highlight_target.name if tg.highlight_target!=null else "none"])
	if target==null:
		check(not tg.highlight.visible,"%s: no ring"%label);return
	check(tg.highlight.visible,"%s: ring shown"%label)
	var ring:Rect2=tg.highlight.get_global_rect()
	check(ring.is_equal_approx(target.get_global_rect().grow(4)),"%s: ring 4 px outside %s (%s vs %s)"%[label,target.name,ring,target.get_global_rect()])
	var face:StyleBoxFlat=tg.highlight.get_theme_stylebox("panel")
	check(face.border_color==Color("36b7ff") and face.border_width_top==4 and not face.draw_center,"%s: 4 px #36b7ff border, no fill"%label)

func ui_rules(what:String):
	var tg=game.tutorial_goals
	var view:=Rect2(Vector2.ZERO,Vector2(root.size))
	var bad:=[]
	for node in descendants(tg):
		if not node is Control or not node.is_visible_in_tree():continue
		if node is Label or node is Button:
			if node.get_theme_font_size("font_size")<18:bad.append("font %s"%node.name)
			if not view.encloses(node.get_global_rect()):bad.append("outside %s"%node.name)
		if node is Button and (node.size.x<40 or node.size.y<40):bad.append("button %s %s"%[node.name,node.size])
		for key in ["panel","normal"]:
			var face=node.get_theme_stylebox(key) if node.has_theme_stylebox_override(key) else null
			if face is StyleBoxFlat and not (face.bg_color.a==1.0 and face.bg_color.to_html(false) in PALETTE and face.border_color.to_html(false) in PALETTE):bad.append("face %s"%node.name)
	var goal:Label=tg.goal_label
	if goal.get_minimum_size().x>0 and goal.get_theme_font("font").get_string_size(goal.text,HORIZONTAL_ALIGNMENT_LEFT,-1,goal.get_theme_font_size("font_size")).x>goal.size.x+0.5:bad.append("goal text cut: %s"%goal.text)
	check(bad.is_empty(),"%s UI rules: %s"%[what,bad])

func card_layout(size:Vector2i):
	var tg=game.tutorial_goals
	var rect:Rect2=tg.get_global_rect()
	var wide:=size.x>=1920
	check(rect.is_equal_approx(Rect2(16,280 if wide else 272,360 if wide else 316,118)),"%s: card at %s"%[size,rect])
	check(Rect2(Vector2.ZERO,Vector2(size)).encloses(rect),"%s: card inside the window"%size)
	check(rect.end.y<=size.y-330,"%s: card above the drawer line"%size)
	check(not rect.intersects(game.info_bar.get_global_rect()),"%s: clear of the view bar"%size)
	ui_rules("card %s"%size)

func hud():
	Slots.menu_session=true
	var c=make_city()
	await open(c)
	var tg=game.tutorial_goals
	await tick()
	check(tg.visible,"menu session, setting on, stage 0: card shown")
	check(tg.current==0 and tg.count_label.text=="1 / 6" and tg.goal_label.text==Text.text("tutorial_step_1"),"step 1 first: %s %s"%[tg.count_label.text,tg.goal_label.text])
	ring_on(game.categories[game.NAMES.keys().find("road")],"step 1")
	game.select_category("road");await frames(3);await tick()
	var lane:Control=game.road_lane_cards[0] if not game.road_lane_cards.is_empty() else null
	check(lane!=null,"road drawer has lane cards")
	ring_on(lane,"step 1 road drawer")
	game.drawer.hide();await frames(2)
	# Skipping: zones painted before the road link do not move the current step.
	set_zone(c,"residential",true);await tick()
	check(tg.current==0 and tg.done[1],"residential before the road link: step 1 stays current, step 2 checked")
	link_roads(c,true);await tick()
	check(tg.current==2 and tg.count_label.text=="3 / 6","road linked: step 2 already done -> step 3 (%s)"%tg.count_label.text)
	set_zone(c,"residential",false);await tick()
	check(tg.current==1 and tg.goal_label.text==Text.text("tutorial_step_2"),"residential gone: back to step 2 (no latch)")
	ring_on(game.categories[game.NAMES.keys().find("build")],"step 2")
	card_layout(Vector2i(1280,820))
	# Step 2 with the notice column at 4 rows and the build drawer.
	await alerts_full(c)
	game.select_category("build");await frames(3);await tick()
	ring_on(game.drawer_box.get_node("Tool_build"),"step 2 build drawer")
	check(not tg.get_global_rect().intersects(game.drawer.get_global_rect()),"card clear of the open drawer")
	await capture("f9-step2-drawer-1280.png")
	root.size=Vector2i(1920,1080);await frames(6);await tick()
	card_layout(Vector2i(1920,1080))
	check(not tg.get_global_rect().intersects(game.problem_alerts.get_global_rect()),"1920: card clear of the 4-row column")
	ring_on(game.drawer_box.get_node("Tool_build"),"1920 step 2 build drawer")
	await capture("f9-step2-drawer-1920.png")
	game.drawer.hide();await frames(3);await tick()
	await capture("f9-step2-1920.png")
	root.size=Vector2i(1280,820);await frames(6);await tick()
	await capture("f9-step2-1280.png")
	game.select_category("build");await frames(3)
	set_zone(c,"residential",true);await tick()
	ring_on(game.drawer_box.get_node("Tool_build_commercial"),"step 3 (no commercial yet)")
	set_zone(c,"commercial",true);await tick()
	check(tg.current==2,"commercial only: step 3 stays")
	ring_on(game.drawer_box.get_node("Tool_build_industrial"),"step 3 (commercial done)")
	set_zone(c,"industrial",true);await tick()
	check(tg.current==3 and tg.goal_label.text==Text.text("tutorial_step_4"),"step 4")
	ring_on(game.categories[game.NAMES.keys().find("power")],"step 4 (build drawer open)")
	game.select_category("power");await frames(3);await tick()
	var plant_card:Control=tg.highlight_target
	check(plant_card!=null and str(plant_card.get_meta("registered_asset_id","")).begins_with("power-"),"step 4 power drawer: ring on a power plant card (%s)"%[plant_card.name if plant_card!=null else "none"])
	if plant_card!=null and tg.highlight.visible:ring_on(plant_card,"step 4 plant card")
	c.power.plants.assign(hud_plants);await tick()
	ring_on(game.drawer_box.get_node("Tool_power_wire"),"step 4 plant built: wire tool")
	c.buildings[0].has_power=true;await tick()
	check(tg.current==4,"step 5")
	ring_on(game.categories[game.NAMES.keys().find("water")],"step 5 (power drawer open)")
	game.select_category("water");await frames(3);await tick()
	ring_on(game.drawer_box.get_node_or_null("Registered_water-intake"),"step 5 water drawer: intake card")
	c.water.facilities.assign(hud_water);await tick()
	ring_on(game.drawer_box.get_node("Tool_water_pipe"),"step 5 intake built: pipe tool")
	c.buildings[0].has_water=true;await tick()
	check(tg.current==5 and tg.people_label.visible and tg.people_label.text.ends_with("500"),"step 6 shows residents / 500: %s"%tg.people_label.text)
	ring_on(null,"step 6")
	game.drawer.hide();await frames(2)
	ui_rules("step 6 1280")
	# Save -> load re-judging is covered in judge() (this city's worker is suspended, so a save
	# here would hold the worker snapshot, not the raw test edits).
	check(not FileAccess.get_file_as_string("res://core/save_fields.gd").contains("tutorial"),"no tutorial field in the save")
	# Milestone 1: the card stays under the notice and closes once it is confirmed.
	c.progress.stage=0
	preload("res://core/city_progress.gd").advance(c.progress,600)
	c.announce_milestones(0)
	await frames(3)
	check(int(c.progress.stage)>=1 and game.milestone_notice.visible,"milestone 1 notice shows (stage %d)"%int(c.progress.stage))
	# No tick yet: the milestone signal itself re-judges the card (smoke showed '490 / 500').
	check(tg.visible and tg.done[5] and tg.count_label.text=="6 / 6" and tg.people_label.text.begins_with("500") and tg.people_label.text.ends_with("500"),"milestone signal updates the card at once: %s %s"%[tg.count_label.text,tg.people_label.text])
	await tick()
	check(tg.visible and tg.done[5] and tg.count_label.text=="6 / 6","under the notice: all six checked")
	await click(game.milestone_notice.confirm)
	check(not game.milestone_notice.visible,"notice confirmed")
	await tick()
	check(not tg.visible and not tg.highlight.visible,"after the 500 notice the card closes")
	await tick();await tick()
	check(not tg.visible,"and stays closed")
	await close()
	# A save already past 500 (made without a running worker, so the stage is in the file).
	var past_city=make_city()
	past_city.evaluate_milestones(600)
	check(int(past_city.progress.stage)>=1,"fixture past 500 (stage %d)"%int(past_city.progress.stage))
	var past:Dictionary=Save.save(past_city,SLOT,{"map_zoom":1.2,"origin":Vector2.ZERO,"simulation_speed":1.0})
	check(past.ok,"save past 500")
	var reload:Dictionary=Save.load_game(SLOT,true)
	if check(reload.ok,"load past 500"):
		await open(reload.city)
		await tick()
		check(int(reload.city.progress.stage)>=1 and not game.tutorial_goals.visible,"a save past 500 never shows the card")
		await close()
	for f in [SLOT,SLOT+".tmp"]:DirAccess.remove_absolute(ProjectSettings.globalize_path(f))

func alerts_full(c):
	var alerts=game.problem_alerts
	c.service_events.state.waste.full[c.buildings[2].id]=true
	game.monthly_balance=-500
	alerts.sync(0,true);alerts.sync(Alerts.APPEAR_MS,true)
	await frames(3)
	check(alerts.get_child_count()==4,"notice column at its 4-row maximum (%d)"%alerts.get_child_count())
	check(not game.tutorial_goals.get_global_rect().intersects(alerts.get_global_rect()),"card clear of the 4-row column: %s vs %s"%[game.tutorial_goals.get_global_rect(),alerts.get_global_rect()])
	check(game.tutorial_goals.get_global_rect().position.y-alerts.get_global_rect().end.y>=8,"card gap under the column >= 8 px")

func band_and_face():
	Slots.menu_session=true
	var c=make_city()
	await open(c)
	var tg=game.tutorial_goals
	await tick()
	check(tg.visible,"band fixture: card shown")
	c.loans.negative_days=int(c.loans.config.warning_days)
	game.sync_bankruptcy();await frames(3);await tick()
	check(game.bankruptcy.warning_visible(),"F5b band shows")
	check(tg.visible and not tg.get_global_rect().intersects(game.bankruptcy.band.get_global_rect()),"card clear of the F5b band: %s vs %s"%[tg.get_global_rect(),game.bankruptcy.band.get_global_rect()])
	root.size=Vector2i(1920,1080);await frames(6);await tick()
	check(not tg.get_global_rect().intersects(game.bankruptcy.band.get_global_rect()),"1920: card clear of the band")
	root.size=Vector2i(1280,820);await frames(4)
	c.loans.bankrupt=true
	game.sync_bankruptcy();await frames(3);await tick()
	check(game.bankruptcy.screen_visible() and not tg.visible and not tg.highlight.visible,"bankruptcy face: card hidden")
	await close()

func settings_flow():
	Slots.menu_session=true
	var c=make_city()
	await open(c)
	var tg=game.tutorial_goals
	await tick()
	check(tg.visible,"default setting: card shown")
	await click(tg.close_button)
	check(not tg.visible and not tg.highlight.visible,"× hides the card")
	await tick()
	check(not tg.visible,"× keeps it off")
	var cfg:=ConfigFile.new()
	check(cfg.load(Settings.path)==OK and cfg.get_value("settings","tutorial_goals",true)==false,"× writes tutorial_goals=false to the settings file")
	await close()
	# Restart: the value comes from the file.
	reset_settings()
	await open(make_city())
	await tick()
	check(Settings.get_value("tutorial_goals")==false and not game.tutorial_goals.visible,"after a restart the card stays off")
	# Back on from the settings card (game tab, apply rule kept).
	# Like the in-game Esc menu, the card sits on its own layer above the HUD.
	var layer:=CanvasLayer.new();layer.layer=20;root.add_child(layer)
	var panel=SettingsPanel.new();layer.add_child(panel)
	panel.open();await frames(2)
	await click(panel.tabs[2])
	var on_button:Button=panel.get_node("SettingsPanel").find_child("tutorial_goals_true",true,false)
	check(on_button!=null and on_button.is_visible_in_tree(),"game tab has the 튜토리얼 안내 켬 button")
	var row_label:=false
	for l in panel.pages[2].get_children():
		if l is Label and l.text==Text.text("tutorial_goals"):row_label=true
	check(row_label,"game tab row label '%s'"%Text.text("tutorial_goals"))
	check(panel.apply_button.disabled,"nothing pending yet")
	if on_button!=null:await click(on_button)
	await tick()
	check(not game.tutorial_goals.visible and not panel.apply_button.disabled,"켬 pending only: card still off until 적용")
	await click(panel.apply_button)
	check(Settings.get_value("tutorial_goals")==true and cfg.load(Settings.path)==OK and cfg.get_value("settings","tutorial_goals")==true,"적용 writes tutorial_goals=true")
	panel.close();layer.queue_free();await frames(2)
	await tick()
	check(game.tutorial_goals.visible,"turned back on from the settings card")
	await close()
	# Sanitize: a hand-edited value falls back to on.
	check(Settings.sanitize({"tutorial_goals":"no"}).tutorial_goals==true and Settings.DEFAULTS.tutorial_goals==true,"default on, bad value -> default")

func direct_open():
	Slots.menu_session=false
	await open(make_city())
	await tick()
	check(not game.tutorial_goals.visible and not game.tutorial_goals.highlight.visible,"game scene opened without the main menu: no card (old tests / editor)")
	await close()

func capture(name:String):
	if output.is_empty():return
	await frames(3)
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var path:=output.path_join(name)
	check(image.save_png(path)==OK,"saved "+path)
	print("CAPTURE %s %dx%d"%[path,image.get_width(),image.get_height()])

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	Slots.directory=DIR
	Settings.path=DIR.path_join("settings.cfg");Settings.touch_window=false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR));clean()
	reset_settings()
	judge()
	official()
	await hud()
	await band_and_face()
	await settings_flow()
	await direct_open()
	clean()
	Slots.menu_session=false
	print("F9_TUTORIAL checks=%d failures=%d"%[checks,failures])
	quit(1 if failures else 0)
