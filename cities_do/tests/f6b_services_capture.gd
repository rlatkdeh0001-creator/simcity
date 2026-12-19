extends SceneTree
## F6b native captures (GL, not headless): the fire range on a serpentine street (all four levels,
## 2/4/6 km by road) with the problem notice column, at 1920x1080 and 1280x820, and a pressed
## '전기 부족' notice (camera moved, ring, power view). Refuses to overwrite files.
## Usage: --script res://tests/f6b_services_capture.gd -- --capture-dir=<absolute dir>
const City=preload("res://core/city_model.gd")
const InfoView=preload("res://core/info_view.gd")
const Alerts=preload("res://core/problem_alerts.gd")
const BLUE:=Color("36b7ff")
const ROWS:=8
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

func row_y(k:int)->float:return 20.5+k*36

## Serpentine: 8 east-west streets joined at alternating ends, ~10 km of road from end to end.
func make_city():
	var c=City.new(300,300,791)
	c.evaluate_milestones(100000);c.funds=50000000
	for k in ROWS:
		check(c.add_road(PackedVector2Array([Vector2(10,row_y(k)),Vector2(290,row_y(k))])).ok,"street %d"%k)
		if k<ROWS-1:
			var x:=290.0 if k%2==0 else 10.0
			check(c.add_road(PackedVector2Array([Vector2(x,row_y(k)),Vector2(x,row_y(k+1))])).ok,"link %d"%k)
	check(c.public_facilities.place("fire-station",Vector2(30,16),0,true).ok,"fire station")
	for k in ROWS:
		for x in range(20,280,10):c.add_building(x,int(row_y(k)-3.5))
	c.enable_taxation()
	print("BUILDINGS %d"%c.buildings.size())
	return c

func notices(game,c):
	print("UNPOWERED_BEFORE_STAGING %d of %d"%[c.buildings.filter(func(b):return not b.get("has_power",false)).size(),c.buildings.size()])
	# Capture staging (like F6a): supply flags and bins are set on the rows the notices read.
	for b in c.buildings:
		b.has_power=b.y<row_y(5);b.has_water=b.y<row_y(6) or b.x>100
	var w:Dictionary=c.service_events.state.waste
	for i in [5,40,90]:
		if i<c.buildings.size():w.full[c.buildings[i].id]=true
	game.monthly_balance=-1200
	var alerts=game.problem_alerts
	alerts.auto=false;alerts.reset()
	alerts.sync(0,true);alerts.sync(Alerts.APPEAR_MS,true)
	print("NOTICES %s"%[alerts.get_children().map(func(r):return r.get_meta("kind"))])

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
		if c.simulation!=null:c.simulation.suspend()
		for i in 4:await process_frame
		notices(game,c)
		game.map_zoom=0.2 if size.x>1600 else 0.13
		game.origin=Vector2(size.x*.42,(size.y-196)*.5)-game.world_renderer.iso(Vector2(150,150))*game.map_zoom
		var away:=InputEventMouseMotion.new();away.position=Vector2(size.x*0.6,8);root.push_input(away)
		game.toggle_info_view("fire")
		game.info_view.refresh_now()
		var image:=await shot("fire-%d.png"%size.x)
		var bar:Rect2i=Rect2i(game.info_bar.get_global_rect())
		check(count(image,bar,BLUE)>40,"fire button selected %d"%size.x)
		var column:Rect2i=Rect2i(game.problem_alerts.get_global_rect())
		check(game.problem_alerts.visible and column.size.y>=4*56,"notice column shown %d: %s"%[size.x,column])
		var map:=Rect2i(column.end.x+8,0,bar.position.x-260-column.end.x-8,size.y-200)
		var colours:=[]
		for k in 4:colours.append(count(image,map,InfoView.LEVEL_COLORS[k]))
		print("LEVEL_PIXELS fire %d %s"%[size.x,colours])
		for k in 4:check(colours[k]>0,"fire %d shows level %d"%[size.x,k])
		print("LAYOUT %d bar=%s legend=%s column=%s"%[size.x,game.info_bar.get_global_rect(),game.info_bar.legend.get_global_rect(),column])
		if size.x==1280:
			# Close-up where 충분 turns 보통 on the second street: lots take their road point's colour.
			game.map_zoom=1.0
			game.origin=Vector2(size.x*.42,(size.y-196)*.55)-game.world_renderer.iso(Vector2(86,row_y(1)))*game.map_zoom
			var close_image:=await shot("fire-close-1280.png")
			var close_map:=Rect2i(column.end.x+8,0,bar.position.x-260-column.end.x-8,size.y-200)
			var close_colours:=[]
			for k in 2:close_colours.append(count(close_image,close_map,InfoView.LEVEL_COLORS[k]))
			print("LEVEL_PIXELS fire-close %s"%[close_colours])
			check(close_colours[0]>0 and close_colours[1]>0,"close-up shows the green/yellow cut")
		# Press 전기 부족: camera to the first unpowered home, ring, power view.
		game.map_zoom=1.0
		game.problem_alerts.activate("power")
		for i in 3:await process_frame
		check(game.info_view.current=="power" and game.problem_alerts.focus_id>=0,"power notice pressed %d"%size.x)
		var image2:=await shot("notice-power-%d.png"%size.x)
		var target:Dictionary=game.event_building(game.problem_alerts.focus_id)
		var centre:Vector2=game.screen(c.Parcels.bounds(c.footprint(target)).get_center())
		var around:=Rect2i(Vector2i(centre)-Vector2i(90,70),Vector2i(180,140))
		check(count(image2,around,BLUE)>20,"ring drawn around the place %d (%d)"%[size.x,count(image2,around,BLUE)])
		check(count(image2,column,BLUE)>20,"pressed row has a blue border %d"%size.x)
		game.toggle_info_view(game.info_view.current)
		game.stop_traffic()
		if c.simulation!=null:c.simulation.shutdown()
		game.queue_free();current_scene=null
		for i in 5:await process_frame
	finish()
func finish():
	print("F6B_CAPTURE checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
