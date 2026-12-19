extends SceneTree
## F6a native captures (GL, not headless): the four painted views at 1920x1080 and 1280x820, plus the
## 1280 road drawer open with the traffic view (the bar never folds). Refuses to overwrite files.
## Usage: --script res://tests/f6a_views_capture.gd -- --capture-dir=<absolute dir>
const City=preload("res://core/city_model.gd")
const InfoView=preload("res://core/info_view.gd")
const Waste=preload("res://core/waste.gd")
const WasteRules=preload("res://data/waste.json")
const TERRAIN:=Color("7e9275")
const BLUE:=Color("36b7ff")
var output:=""
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error(label);print("FAIL ",label)
	return ok
func near(a:Color,b:Color)->bool:return absf(a.r-b.r)<0.03 and absf(a.g-b.g)<0.03 and absf(a.b-b.b)<0.03
func count(image:Image,rect:Rect2i,color:Color)->int:
	var n:=0
	rect=rect.intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	for y in range(rect.position.y,rect.end.y,2):
		for x in range(rect.position.x,rect.end.x,2):
			if near(image.get_pixel(x,y),color):n+=1
	return n
func shot(name:String)->Image:
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var path:=output.path_join(name)
	if check(not FileAccess.file_exists(path),"new file only "+path):
		check(image.save_png(path)==OK,"saved "+path)
	print("CAPTURE %s %dx%d"%[path,image.get_width(),image.get_height()])
	return image
func _initialize():run.call_deferred()

func make_city():
	var c=City.new(160,100,791)
	c.evaluate_milestones(100000);c.funds=2000000
	check(c.add_road(PackedVector2Array([Vector2(0,50.5),Vector2(150,50.5)])).ok,"east-west street")
	check(c.add_road(PackedVector2Array([Vector2(60.5,14),Vector2(60.5,92)])).ok,"north-south street")
	check(c.add_road(PackedVector2Array([Vector2(20,30.5),Vector2(110,30.5)])).ok,"north street")
	check(c.add_road(PackedVector2Array([Vector2(20,72.5),Vector2(110,72.5)])).ok,"south street")
	for x in range(24,57,4):c.add_building(x,47);c.add_building(x,52)
	for y in range(34,47,4):c.add_building(56,y)
	for x in [96,124]:c.add_building(x,52,"industrial")
	c.enable_taxation()
	return c

func stage(game,c):
	# Capture staging (like F5d): happiness and bins are set on the rows the views read.
	var values:=[85.0,62.0,41.0,18.0,74.0,55.0]
	var w:Dictionary=c.service_events.state.waste
	for i in range(c.buildings.size()):
		var b:Dictionary=c.buildings[i]
		b.happiness=values[i%values.size()]
		w.bins[b.id]=Waste.daily(b)*float(WasteRules.data.storage_days)*[.1,.4,.6,.9,.3][i%5]
	w.full.clear()
	if c.buildings.size()>3:w.full[c.buildings[3].id]=true
	# Real vehicles on real lanes, packed per road to different occupancies, then paused.
	check(game.traffic.rebuild(c.roads),"traffic network")
	var sim=game.traffic.simulation
	var asset:Dictionary=game.traffic.catalog.filter(func(a):return a.category=="civilian")[0].duplicate()
	var length:=float(asset.length_m)
	var targets:=[.3,.6,.82,1.0]
	for lane:Dictionary in sim.network.lanes:
		var road:=int(lane.get("road",-1))
		if road<0 or lane.get("junction",-1)>=0:continue
		var target:float=targets[road%targets.size()]
		var most:=int(floor((float(lane.length)-length)/(length+2.01)))+1
		var n:=mini(most,roundi(target*float(lane.length)/(length+2.0)))
		for k in n:sim.spawn(asset,[lane.id],length/2+.05+k*(length+2.01))
	sim.paused=true

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if not check(DisplayServer.get_name()!="headless" and output.is_absolute_path(),"native run with absolute --capture-dir"):finish();return
	DirAccess.make_dir_recursive_absolute(output)
	for size in [Vector2i(1920,1080),Vector2i(1280,820)]:
		root.size=size
		var c=make_city()
		var game=load("res://main.tscn").instantiate();game.city=c
		root.add_child(game);current_scene=game
		c.simulation.suspend()
		for i in 4:await process_frame
		stage(game,c)
		game.map_zoom=1.0 if size.x>1600 else 0.8
		game.origin=Vector2(size.x*.42,(size.y-196)*.5)-game.world_renderer.iso(Vector2(64,50))*game.map_zoom
		var away:=InputEventMouseMotion.new();away.position=Vector2(size.x*0.5,8);root.push_input(away)
		for id in ["happiness","traffic","pollution","waste"]:
			game.toggle_info_view(id)
			game.info_view.refresh_now()
			var image:=await shot("%s-%d.png"%[id,size.x])
			var bar:Rect2i=Rect2i(game.info_bar.get_global_rect())
			check(count(image,bar,BLUE)>40,"selected button blue %s %d"%[id,size.x])
			var map:=Rect2i(0,0,bar.position.x-260,size.y-200)
			var colours:=[]
			for k in 4:colours.append(count(image,map,InfoView.LEVEL_COLORS[k]))
			print("LEVEL_PIXELS %s %d %s"%[id,size.x,colours])
			for k in range(1 if id=="pollution" else 0,4):check(colours[k]>0,"%s %d shows level %d"%[id,size.x,k])
			if id=="pollution":check(colours[0]==0,"pollution never green")
			var empty:Vector2=game.screen(Vector2(12,75))
			if Rect2(map).has_point(empty) and id!="pollution":check(near(image.get_pixelv(Vector2i(empty)),TERRAIN),"empty land unpainted %s %d"%[id,size.x])
			print("LAYOUT %s %d bar=%s legend=%s"%[id,size.x,game.info_bar.get_global_rect(),game.info_bar.legend.get_global_rect()])
		if size.x==1280:
			game.select_category("road")
			game.toggle_info_view("traffic")
			for i in 4:await process_frame
			var image:=await shot("road-drawer-traffic-1280.png")
			check(not game.info_bar.get_global_rect().intersects(game.drawer.get_global_rect()),"bar clear of road drawer")
			check(count(image,Rect2i(game.info_bar.get_global_rect()),BLUE)>40,"traffic still selected with the drawer open")
		game.toggle_info_view(game.info_view.current)
		game.stop_traffic()
		if c.simulation!=null:c.simulation.shutdown()
		game.queue_free();current_scene=null
		for i in 5:await process_frame
	finish()
func finish():
	print("F6A_CAPTURE checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
