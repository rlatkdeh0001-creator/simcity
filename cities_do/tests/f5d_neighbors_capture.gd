extends SceneTree
## F5d native captures (GL, not headless): neighbour silhouettes around the whole example map and
## the s2-A panel (Ironfield selected) at 1920x1080 and 1280x820, with pixel checks that the
## silhouettes never cover the map and the selected town has the blue outline.
## Usage: --script res://tests/f5d_neighbors_capture.gd -- --capture-dir=<absolute dir>
const Towns=preload("res://core/neighbor_towns.gd")
const SLATE:=Color("38515e")
const SHADE:=Color("2a3e48")
const BLUE:=Color("36b7ff")
const TERRAIN:=Color("7e9275")
var output:=""
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error(label);print("FAIL ",label)
	return ok
func near(a:Color,b:Color)->bool:return absf(a.r-b.r)<0.03 and absf(a.g-b.g)<0.03 and absf(a.b-b.b)<0.03
func shot(name:String)->Image:
	await process_frame;await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	var path:=output.path_join(name)
	check(image.save_png(path)==OK,"saved "+path)
	print("CAPTURE %s %dx%d"%[path,image.get_width(),image.get_height()])
	return image
func count(image:Image,rect:Rect2i,color:Color)->int:
	var n:=0
	rect=rect.intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	for y in range(rect.position.y,rect.end.y,2):
		for x in range(rect.position.x,rect.end.x,2):
			if near(image.get_pixel(x,y),color):n+=1
	return n
func _initialize():run.call_deferred()
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):output=arg.trim_prefix("--capture-dir=")
	if not check(DisplayServer.get_name()!="headless" and output.is_absolute_path(),"native run with absolute --capture-dir"):finish();return
	DirAccess.make_dir_recursive_absolute(output)
	for size in [Vector2i(1920,1080),Vector2i(1280,820)]:
		root.size=size
		var game=load("res://main.tscn").instantiate();game.paused=true
		root.add_child(game);current_scene=game
		for i in 6:await process_frame
		var city=game.city
		city.city_name="새봄시";city.funds=100000;city.set_meta(&"trade_demand",{"food":420,"coal":200})
		city.sign_trade_contract("neighbor_peer_a","food","buy",300,6);city.sign_trade_contract("neighbor_peer_a","coal","buy",80,6)
		var iron:Dictionary=city.neighbor_towns.towns["neighbor_peer_a"];iron.event=1;iron.event_months=2 # capture staging: 광산 노후화 warning
		var away:=InputEventMouseMotion.new();away.position=Vector2(size.x*0.5,8);root.push_input(away)
		# Whole map in view, silhouettes on all four sides.
		game.map_zoom=0.33 if size.x<1600 else 0.5
		var dock_top:float=game.dock.get_global_rect().position.y
		game.origin=Vector2(size.x*0.5,dock_top*0.5)-Vector2(0,float(city.height)*game.tile.y*game.map_zoom)
		game.queue_redraw()
		for i in 6:await process_frame
		var image:=await shot("neighbors-overview-%d.png"%size.x)
		var top:Vector2=game.screen(Vector2.ZERO);var left:Vector2=game.screen(Vector2(0,city.height));var right:Vector2=game.screen(Vector2(city.width,0));var bottom:Vector2=game.screen(Vector2(city.width,city.height))
		check(Rect2(Vector2.ZERO,Vector2(size.x,dock_top)).has_point(top) and left.x>=0 and right.x<=size.x and bottom.y<=dock_top,"whole map in view %s"%size)
		for edge in Towns.EDGES:
			var mid:Vector2=game.screen(Towns.world_corner(edge,float(city.width)/2-10,4,20,city.width,city.height)+Vector2(10,10))
			var n:=count(image,Rect2i(Vector2i(mid)-Vector2i(80,50),Vector2i(160,100)),SLATE)+count(image,Rect2i(Vector2i(mid)-Vector2i(80,50),Vector2i(160,100)),SHADE)
			check(n>40,"silhouette pixels outside %s: %d"%[edge,n])
		# Map ground right inside the 5 and 7 o'clock edges (where sprites rise toward the map) stays terrain.
		var inside:=0;var samples:=0
		for t in range(5,96,5):
			for p in [Vector2(t,city.height-0.6),Vector2(city.width-0.6,t)]:
				samples+=1
				if near(image.get_pixelv(Vector2i(game.screen(p))),TERRAIN):inside+=1
		check(inside==samples,"map edge ground never covered by silhouettes %d/%d"%[inside,samples])
		# Panel: press the 7 o'clock outside.
		var press:Vector2=game.screen(Vector2(city.width*0.3,city.height+12))
		for pressed in [true,false]:
			var e:=InputEventMouseButton.new();e.position=press;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=pressed;root.push_input(e);await process_frame
		root.push_input(away)
		for i in 6:await process_frame
		check(game.neighbor_panel.visible and game.neighbor_panel.town=="neighbor_peer_a","Ironfield panel open %s"%size)
		var panel_image:=await shot("neighbors-panel-%d.png"%size.x)
		var iron_mid:Vector2=game.screen(Vector2(city.width*0.3,city.height+12))
		var blue:=count(panel_image,Rect2i(Vector2i(iron_mid)-Vector2i(220,120),Vector2i(440,240)),BLUE)
		check(blue>30,"blue outline around the selected town: %d"%blue)
		var fair_mid:Vector2=game.screen(Vector2(-12,city.height*0.5))
		check(count(panel_image,Rect2i(Vector2i(fair_mid)-Vector2i(100,60),Vector2i(200,120)),BLUE)==0,"no outline on unselected Fairwater")
		print("LAYOUT %s panel=%s dock=%s"%[size,game.neighbor_panel.get_global_rect(),game.dock.get_global_rect()])
		if city.simulation!=null:city.simulation.shutdown()
		game.queue_free();current_scene=null
		for i in 5:await process_frame
	finish()
func finish():
	print("F5D_CAPTURE checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
