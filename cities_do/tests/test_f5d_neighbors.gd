extends SceneTree
## F5d neighbour towns: outside-the-map silhouettes and the s2-A (revised) town panel.
## Model (edge regions, layouts, provisional state, dependency, deals, save/load) and the
## real main scene (click per edge, map clicks unchanged, Esc/close/trade tab, underground view).
const City=preload("res://core/city_model.gd")
const Towns=preload("res://core/neighbor_towns.gd")
const Trade=preload("res://core/trade_contracts.gd")
const Save=preload("res://core/save_game.gd")
const State=preload("res://core/save_state.gd")
const IRON:="neighbor_peer_a"
const FAIR:="neighbor_peer_b"
const BRIGHT:="neighbor_advanced"
const KIND:="neighbor_developed"
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error(label);print("FAIL ",label)
	return ok
func plain(seed_value:int=42):
	var c=City.new(40,40,seed_value);c.funds=100000
	return c
func month(c,day:int):c.clock.game_seconds=float(day)*86400.0

func _initialize():run.call_deferred()
func run():
	regions()
	layouts()
	state()
	dependency()
	deals()
	saves()
	await screen()
	print("F5D_NEIGHBORS checks=",checks," failures=",failures)
	quit(int(failures>0))

func regions():
	check(Towns.id_for_edge("y_min")==BRIGHT and Towns.id_for_edge("x_max")==KIND and Towns.id_for_edge("y_max")==IRON and Towns.id_for_edge("x_min")==FAIR,"edges = 1/5/7/11 o'clock towns (NEIGHBOR_TOWNS_KO)")
	check(Towns.edge_at(Vector2(50,50),100,100)=="" and Towns.edge_at(Vector2(0,0),100,100)=="" and Towns.edge_at(Vector2(100,100),100,100)=="","inside and on the edge = no town")
	check(Towns.edge_at(Vector2(50,-0.01),100,100)=="y_min" and Towns.edge_at(Vector2(100.01,50),100,100)=="x_max" and Towns.edge_at(Vector2(50,100.01),100,100)=="y_max" and Towns.edge_at(Vector2(-0.01,50),100,100)=="x_min","just outside each edge")
	check(Towns.edge_at(Vector2(-3,-9),100,100)=="y_min" and Towns.edge_at(Vector2(-9,-3),100,100)=="x_min","beyond a corner the larger overshoot wins")

func layouts():
	var a:=Towns.layout(Towns.def(IRON),100,123);var b:=Towns.layout(Towns.def(IRON),100,123);var c:=Towns.layout(Towns.def(IRON),100,124)
	check(not a.is_empty() and a==b,"same seed, same silhouette layout")
	check(a!=c,"another seed, another layout")
	var stats:={}
	for id in [BRIGHT,KIND,IRON]:
		var list:=Towns.layout(Towns.def(id),300,7)
		var storeys:=0;var area:=0
		for row in list:storeys+=int(row.storeys);area+=int(row.size)*int(row.size)
		stats[id]=[float(storeys)/list.size(),area]
		for row in list:
			if not check(row.has_all(["along","out","size","storeys"]) and int(row.out)>=Towns.MARGIN and int(row.along)+int(row.size)<=300,"layout rows use the shared format inside the band"):break
	check(stats[BRIGHT][0]>stats[KIND][0] and stats[KIND][0]>stats[IRON][0],"higher development, taller buildings %s"%str(stats))
	check(stats[BRIGHT][1]>stats[KIND][1] and stats[KIND][1]>stats[IRON][1],"higher development, denser and bigger lots %s"%str(stats))
	var real:={"id":"x","development":"peer","buildings":[{"along":3,"out":2,"size":4,"storeys":9,"asset":"large-4x4-a"}]}
	check(Towns.layout(real,100,1)==real.buildings,"a town with a real building list is drawn from that list")
	check(Towns.world_corner("y_max",3,2,4,100,100)==Vector2(3,102) and Towns.world_corner("y_min",3,2,4,100,100)==Vector2(3,-6) and Towns.world_corner("x_max",3,2,4,100,100)==Vector2(102,3) and Towns.world_corner("x_min",3,2,4,100,100)==Vector2(-6,3),"edge cells map outside the right edge")

func state():
	var a=plain(5);var b=plain(5);var c=plain(6)
	check(a.neighbor_towns==b.neighbor_towns and a.neighbor_towns!=c.neighbor_towns,"seeded start values")
	check(Towns.valid(a.neighbor_towns),"start state valid")
	var start:Dictionary=a.neighbor_towns.duplicate(true)
	for d in range(1,13):month(a,d);month(b,d)
	check(a.neighbor_towns==b.neighbor_towns and a.neighbor_towns.day==12,"same seed, same twelve months")
	for id in start.towns:
		var s:Dictionary=start.towns[id];var e:Dictionary=a.neighbor_towns.towns[id]
		check(absi(int(e.health)-int(s.health))<=12 and absi(int(e.relation)-int(s.relation))<=12,"health/relation move at most 1 a month "+id)
	var before:Dictionary=a.neighbor_towns.duplicate(true)
	check(not Towns.settle(a,a.neighbor_towns,0,12) and a.neighbor_towns==before,"a restore replaying day_changed(0,N) settles nothing twice")
	var grow=plain(9);grow.set_meta(&"trade_demand",{})
	var pop0:int=grow.neighbor_towns.towns[BRIGHT].population
	for d in range(1,40):month(grow,d)
	check(int(grow.neighbor_towns.towns[BRIGHT].population)>=pop0 or int(grow.neighbor_towns.towns[BRIGHT].population)>=8000,"town eases toward its growth target")
	check(Towns.state_name(0)=="붕괴" and Towns.state_name(44)=="침체" and Towns.state_name(45)=="안정" and Towns.state_name(74)=="안정" and Towns.state_name(75)=="호황","state bands")
	var bad:Dictionary=a.neighbor_towns.duplicate(true);bad.towns[IRON].health=101
	check(not Towns.valid(bad),"out-of-range health rejected")

func dependency():
	for q in [60,61]:
		var c=plain();c.set_meta(&"trade_demand",{"food":100})
		check(c.sign_trade_contract(IRON,"food","buy",q,6).ok,"sign food %d"%q)
		var rows:=Towns.dependencies(c,IRON)
		if q==60:check(rows.is_empty(),"exactly 60% is not dependent")
		else:check(rows.size()==1 and rows[0].percent==61 and rows[0].text=="종속 · 식량 61%","61% is dependent")
		check(Towns.dependencies(c,FAIR).is_empty(),"other towns unaffected")
	var s=plain();s.set_meta(&"trade_demand",{"appl":10});s.set_meta(&"trade_supply",{"appl":500})
	s.sign_trade_contract(IRON,"appl","sell",100,3)
	check(Towns.dependencies(s,IRON).is_empty(),"selling never makes us dependent")

func deals():
	var c=plain()
	c.sign_trade_contract(IRON,"food","buy",300,6);c.sign_trade_contract(IRON,"coal","buy",80,6);c.sign_trade_contract(FAIR,"oil","buy",20,6)
	var rows:=Towns.deals(c,IRON)
	check(rows.size()==2,"two Ironfield contracts only")
	for i in 2:
		var k:Dictionary=c.trade.contracts[i]
		check(rows[i].monthly10==int(k.quantity)*int(k.price10) and rows[i].id==int(k.id),"panel amount = contract quantity x price "+k.good)
	check(rows[0].text=="식량 사기 300 × 4.4" and rows[0].amount==Towns.Economy.format_amount(1320),"s2-A row text: food 300 x 4.4 = 1,320")
	check(rows[1].text=="석탄 사기 80 × 6.6" and rows[1].amount==Towns.Economy.format_amount(528),"coal 80 x 6.6 = 528")
	check(Towns.specialties(IRON)==["식량","석탄"] and Towns.specialties(FAIR)==["식량","석유"],"specialties from the town's cheap goods")

func saves():
	var c=plain(11)
	for d in range(1,5):month(c,d)
	var saved:Dictionary=c.neighbor_towns.duplicate(true)
	var sections:=Save.capture_sections(c)
	if not check(not sections.is_empty() and sections.model.has("neighbor_towns"),"capture carries neighbour state"):return
	var r:=State.restore(sections,false)
	if check(r.ok,"restore"):check(r.city.neighbor_towns==saved,"save -> load keeps neighbour state")
	var old:=Save.capture_sections(c);old.model.erase("neighbor_towns")
	var o:=State.restore(old,false)
	check(o.ok and Towns.valid(o.city.neighbor_towns),"a save without neighbour state still opens")
	var bad:=Save.capture_sections(c);bad.model.neighbor_towns.towns[KIND].relation=-1
	check(not State.restore(bad,false).ok,"tampered neighbour state rejected")

func click(point:Vector2):
	var motion:=InputEventMouseMotion.new();motion.position=point;root.push_input(motion);await process_frame
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new();event.position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed;root.push_input(event);await process_frame
func key(code:int):
	for pressed in [true,false]:
		var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=pressed;root.push_input(event);await process_frame
func frames(n:int=3):
	for i in n:await process_frame
func fit(game,size:Vector2):
	game.map_zoom=0.35 if size.x<1600 else 0.5
	var center:=Vector2(size.x*0.5,(size.y-200)*0.5)
	game.origin=center-Vector2(0,float(game.city.height)*game.tile.y*game.map_zoom)
	game.queue_redraw()

func screen():
	var points:={BRIGHT:Vector2(50,-10),KIND:Vector2(110,50),IRON:Vector2(50,110),FAIR:Vector2(-10,50)}
	root.size=Vector2i(1280,820)
	var game=load("res://main.tscn").instantiate();game.paused=true;root.add_child(game)
	await frames(4)
	var view=game.neighbor_view;var panel=game.neighbor_panel;var city=game.city
	check(view!=null and panel!=null and not panel.visible,"silhouette view and hidden panel exist")
	for id in points:check(int(view.counts.get(id,0))>0 and view.layouts[id]==Towns.layout(Towns.def(id),100,Towns.layout_seed(id,100,100,city.map_id)),"silhouette drawn from the seeded layout "+id)
	city.funds=100000;city.set_meta(&"trade_demand",{"food":420})
	city.sign_trade_contract(IRON,"food","buy",300,6);city.sign_trade_contract(IRON,"coal","buy",80,6)
	for size in [Vector2i(1280,820),Vector2i(1920,1080)]:
		root.size=size;fit(game,Vector2(size));await frames(4)
		for id in points:
			await click(game.screen(points[id]));await frames(3)
			check(panel.visible and panel.town==id and view.selected==id,"outside %s click opens %s %s"%[points[id],id,size])
			for other in view.outlines:check(view.outlines[other].visible==(other==id),"outline only on the pressed town %s"%other)
			check(panel.title.text==Towns.def(id).development_name and panel.icon.corner==preload("res://core/trade_panel.gd").corner_of(Towns.def(id).edge),"name and place icon corner "+id)
			layout(game,panel,size)
			await key(KEY_ESCAPE);await frames()
			check(not panel.visible and view.selected=="","Esc closes the panel and outline "+id)
	# Panel trade rows equal the contracts; dependency warning (300 of 420 = 71%).
	root.size=Vector2i(1280,820);fit(game,Vector2(1280,820));await frames(4)
	await click(game.screen(points[IRON]));await frames(3)
	var rows:=Towns.deals(city,IRON)
	check(panel.deal_rows.size()==2 and panel.deal_rows[0][0].text==rows[0].text and panel.deal_rows[0][1].text==rows[0].amount and panel.deal_rows[1][0].text=="석탄 사기 80 × 6.6","panel deal rows = contracts")
	check("종속 · 식량 71%" in panel.texts() and panel.warning_list.get_child(0).name.begins_with("Dependency"),"dependency warning shown above 60%")
	check(panel.population_value.text==city.Economy.format_number(int(city.neighbor_towns.towns[IRON].population)) and panel.state_value.text in Towns.STATES,"population and state from the town state")
	await click(panel.close_button.get_global_rect().get_center());await frames()
	check(not panel.visible and view.selected=="","close button closes")
	await click(game.screen(points[IRON]));await frames(3)
	await click(panel.trade_button.get_global_rect().get_center());await frames(3)
	check(not panel.visible and game.budget_window.visible and game.budget_window.trade_panel.is_visible_in_tree(),"[교역 탭] opens the budget window on the trade tab")
	game.budget_window.close();await frames()
	# Map clicks keep their behaviour: empty land selects nothing, a building is selected, roads draw.
	await click(game.screen(Vector2(30,30)));await frames()
	check(not panel.visible and game.selected==-1 and game.neighbor_at(game.screen(Vector2(30,30)))=="" and game.neighbor_at(game.screen(Vector2(0.5,99.5)))=="","inside-map click opens no panel")
	game.activate_tool("road");await frames()
	await click(game.screen(Vector2(30,40)));await frames()
	check(game.mode=="road" and not game.road_drawer.anchors.is_empty() and not panel.visible,"road tool click starts a road, no panel")
	await click(game.screen(points[FAIR]));await frames()
	check(not panel.visible,"road tool outside the map opens no panel")
	game.road_drawer.cancel();game.activate_tool("select");await frames()
	# Underground view: silhouettes hidden and not pickable.
	game.transit_view.underground=true;game.transit_view.sync_visibility();await frames(3)
	check(not view.visible and game.neighbor_at(game.screen(points[IRON]))=="","underground view hides the silhouettes")
	await click(game.screen(points[IRON]));await frames()
	check(not panel.visible,"no panel from the underground view")
	game.transit_view.underground=false;game.transit_view.sync_visibility();await frames(3)
	check(view.visible,"ground view shows them again")
	# Camera: the silhouettes move and scale with the map.
	game.origin+=Vector2(37,-12);game.map_zoom=0.42;await frames(2)
	check(view.position==game.origin and view.scale==Vector2.ONE*0.42,"silhouettes follow camera pan and zoom")
	game.queue_free();await frames()

func layout(game,panel,size:Vector2i):
	var rect:Rect2=panel.get_global_rect()
	var dock:Rect2=game.dock.get_global_rect()
	check(Rect2(Vector2.ZERO,Vector2(size)).encloses(rect) and rect.end.y<=dock.position.y,"panel inside the window, above the bottom menu %s %s"%[rect,size])
	check(rect.end.x>=size.x-30 and rect.size.x>=430,"right column %s"%rect)
	check(panel.trade_button.get_global_rect().end.y<=rect.end.y and panel.icon.size.x>=40,"trade button inside, icon >=40px")
	for btn in panel.find_children("*","Button",true,false):
		if btn.is_visible_in_tree():check(btn.get_global_rect().size.y>=40 and btn.get_global_rect().size.x>=40,"button >=40px "+btn.name)
	for l in panel.find_children("*","Label",true,false):check(l.get_theme_font_size("font_size")>=18,"label >=18px "+l.text)
