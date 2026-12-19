extends "res://tests/test_underground_road_ui.gd"
## Exercise the configured startup scene, not a separate map showcase.
var directory := ""

func frame(label: String) -> Image:
	await settle()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.get_size() == Vector2i(1920,1080),label+" native viewport")
	if not directory.is_empty() and not label.is_empty():
		var path := directory.path_join(label+".png")
		check(not FileAccess.file_exists(path) and image.save_png(path)==OK,label+" saved")
	return image

func near_color(value: Color, expected: Color) -> bool:
	return abs(value.r8-expected.r8)<=2 and abs(value.g8-expected.g8)<=2 and abs(value.b8-expected.b8)<=2 and value.a8==255

func focus(point: Vector2, zoom: float):
	game.map_zoom = zoom
	game.origin = Vector2(960,430) - game.world_renderer.iso(point)*zoom
	game.refresh()

func await_commit(before: int):
	for i in range(180):
		if game.city.roads.size()>before or not game.city.simulation.get_fault().is_empty(): break
		await process_frame
	await settle()

# Inspect both retained faces, including the ends outside the camera.
func check_approaches(highway:bool, expected_ends:int):
	var renderer = game.world_renderer.elevated
	var ends := {}
	var raised_sides := 0
	var raised_caps := 0
	var profile_ok := true
	var sampled := [false,false,false]
	for piece in renderer.decks:
		if (piece.road.get("kind")=="highway") != highway: continue
		var f:PackedVector2Array = piece.footprint
		if f.size()!=4: continue
		var centers := [(f[0]+f[3])/2,(f[1]+f[2])/2]
		var near_left:bool = renderer.project(f[0],0).y > renderer.project(f[3],0).y
		var edge := [f[0],f[1]] if near_left==piece.front_face else [f[3],f[2]]
		var heights := [Height.height_at(piece.road,centers[0]),Height.height_at(piece.road,centers[1])]
		var sides:Array = piece.commands.filter(func(c):return c.has("uv"))
		var caps:Array = piece.commands.filter(func(c):return c.get("color")==Color("ced0c7"))
		if maxf(heights[0],heights[1])<=Height.EPS:
			raised_sides += sides.size()
			raised_caps += caps.size()
			continue
		for j in [0,1]:
			var h:float = heights[j]
			if h<=Height.EPS:
				ends[centers[j]] = ends.get(centers[j],0)+1
				var ground:Vector2 = renderer.project(edge[j],0)
				for c in sides:
					if c.polygon.size()!=3 or c.polygon[j]!=ground or c.uv[j].y!=0: raised_sides+=1
				for c in caps:
					if c.polygon.size()!=3 or c.polygon[j]!=ground: raised_caps+=1
				profile_ok = profile_ok and sides.size()==1 and caps.size()==1
			elif highway:
				var scale := minf(h/5.0,1.0)
				var inner:Vector2 = edge[j].move_toward(centers[j],.1*scale)
				var outer_top:Vector2 = renderer.project(edge[j],h+1.1*scale)
				var inner_top:Vector2 = renderer.project(inner,h+1.1*scale)
				sampled[0 if h<5 else (1 if h==5 else 2)] = true
				profile_ok = profile_ok and caps.size()==1 and caps[0].polygon.has(outer_top) and caps[0].polygon.has(inner_top)
				profile_ok = profile_ok and sides.any(func(c):return c.polygon.has(outer_top if piece.front_face else inner_top) and c.uv.size()==c.polygon.size())
	print("APPROACH highway=",highway," ends=",ends," raised sides=",raised_sides," caps=",raised_caps)
	check(ends.size()==expected_ends and ends.values().all(func(n):return n==2),"both faces at every ramp end")
	check(raised_sides==0 and raised_caps==0,"zero extent at ground: sides=%d caps=%d"%[raised_sides,raised_caps])
	check(profile_ok and (not highway or not sampled.has(false)),"tapered sides meet caps below, at and above 5m")

func run():
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="): directory = argument.trim_prefix("--capture-dir=")
	if not directory.is_empty():
		if DirAccess.dir_exists_absolute(directory) or DirAccess.make_dir_recursive_absolute(directory)!=OK:
			quit(1); return
	if DisplayServer.get_name()=="headless": quit(1); return
	root.size = Vector2i(1920,1080)
	game = load("res://new_game.tscn").instantiate() # F7a: start scene is the main menu; 새 도시 = new_game.tscn
	root.add_child(game); current_scene = game
	check(game.city.get("map_id") == 1, "official new game")
	if failures:
		quit(1); return
	check(game.city.width==2500 and game.city.height==2500 and game.city.unlock_radius_m==1000,"dimensions and unlock")
	check(not game.city.roads.is_empty(),"starter road network")
	check(game.screen(Vector2(1250,1050)).distance_to(Vector2(960,430))<190,"initial interchange visible")
	await frame("01-start")
	check_approaches(true,6)
	var button: Button = game.find_child("MapButton",true,false)
	check(button != null and button.size.y >= 40,"existing status button opens a separate screen")
	if not button:
		quit(1); return
	var saved_origin: Vector2 = game.origin
	var saved_zoom: float = game.map_zoom
	var button_center := button.get_global_rect().get_center()
	await click(button_center)
	var overview := await frame("02-overview")
	check(button.button_pressed and game.overview.visible, "selected map button")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = Vector2(960,430)
	root.push_input(wheel,true)
	await key(KEY_D)
	check(game.origin == saved_origin and game.map_zoom == saved_zoom,"overview does not move camera")
	for corner in [Vector2.ZERO,Vector2(2500,0),Vector2(0,2500),Vector2(2500,2500)]:
		check(Rect2(0,0,1920,game.dock.global_position.y).has_point(game.overview.screen(corner)),"corner "+str(corner))
	var sea := overview.get_pixelv(Vector2i(game.overview.screen(Vector2(1250,2350))))
	check(sea.b>sea.r,"sea visible")
	check(near_color(sea,Color("34718a").lerp(Color("142b37"),0.6)),"overview darkens deep water once")
	var marker: Rect2 = game.overview.camera_rect()
	check(marker.has_point(game.overview.screen(game.world(Vector2(960,430)))),"camera marker at current position")
	check(near_color(overview.get_pixelv(Vector2i(marker.position+Vector2(marker.size.x/2,0))),Color("36b7ff")),"camera outline")
	await click(button_center)
	check(not button.button_pressed and not game.overview.visible,"same button closes overview")
	await click(button_center)
	await key(KEY_ESCAPE)
	check(not game.overview.visible and not button.button_pressed and game.origin==saved_origin and game.map_zoom==saved_zoom,"Escape restores camera")
	game.map_zoom=0.15
	root.push_input(wheel,true)
	check(is_equal_approx(game.map_zoom,0.15),"wheel zoom minimum unchanged")
	focus(Vector2(1250,1330),0.64)
	game.activate_tool("road"); game.road_grid_enabled=false
	game.road_drawer.set_kind("straight"); game.road_drawer.set_height(0)
	await settle()
	await click(game.screen(Vector2(1250,1260)))
	var motion:=InputEventMouseMotion.new()
	motion.position=game.screen(Vector2(1250,1400)); motion.global_position=motion.position
	root.push_input(motion,true)
	var preview := await frame("")
	var plan: Dictionary=game.road_drawer.preview()
	check(not plan.ok and plan.reason.contains("다리"),"ground path rejected by water")
	var red:=preview.get_pixelv(Vector2i(game.screen(Vector2(1250,1346))))
	check(red.r>red.g and red.r>red.b,"red ground stroke")
	# Re-use the same initial anchor and the real height controls.
	var count: int=game.city.roads.size()
	await key(KEY_PAGEUP); await key(KEY_PAGEUP)
	await click(game.screen(Vector2(1250,1368))-Vector2(0,10*metre()*game.map_zoom))
	await await_commit(count)
	check(game.city.roads.size()>count,"bridge deck committed "+str(game.road_drawer.last_result.get("reason","")))
	count=game.city.roads.size()
	await key(KEY_PAGEDOWN); await key(KEY_PAGEDOWN)
	await click(game.screen(Vector2(1250,1400)))
	await await_commit(count)
	check(game.city.roads.size()>count,"far ramp committed "+str(game.road_drawer.last_result.get("reason","")))
	game.road_drawer.cancel(); game.mode="select"
	game.refresh()
	var view := await frame("03-bridge")
	check_approaches(false,2)
	for bridge:Dictionary in game.city.roads.slice(count-1):
		check(bridge.points.size()>=3 and is_equal_approx(bridge.points[0].distance_to(bridge.points[1])*4,68.0) and absf(bridge.heights_m[1]-bridge.heights_m[0])==10,"bridge ramp changes height by 10m in 68m")
	var water := view.get_pixelv(Vector2i(game.screen(Vector2(1265,1338))))
	check(water.b>water.g and water.g>water.r,"river surface")
	var deck := view.get_pixelv(Vector2i(game.screen(Vector2(1250,1338))-Vector2(0,10*metre()*game.map_zoom)))
	check(deck!=water,"bridge deck visible")
	focus(Vector2(1500,1250),0.23)
	var edge := await frame("")
	var inside := edge.get_pixelv(Vector2i(game.screen(Vector2(1475,1250))))
	var outside := edge.get_pixelv(Vector2i(game.screen(Vector2(1525,1250))))
	print("Boundary pixels ",inside," / ",outside," radius=",game.city.unlock_radius_m)
	check(near_color(outside,inside.lerp(Color("142b37"),.60)),"opaque 60% locked land")
	var normal := Vector2(1,2).normalized()
	for delta in [-5,-3,-1,1,3,5]:
		var observed := edge.get_pixelv(Vector2i((game.screen(Vector2(1500,1250))+normal*delta).floor()))
		var expected := Color("36b7ff") if abs(delta)<2 else Color("142b37")
		if abs(delta)>4: expected=inside if delta<0 else outside
		check(near_color(observed,expected),"4px blue edge with dark casing "+str(delta))
	game.activate_tool("road")
	game.road_grid_enabled=false
	game.road_drawer.set_kind("straight")
	game.road_drawer.set_height(0)
	await settle()
	motion.position=game.screen(Vector2(1580,1250))
	motion.global_position=motion.position
	root.push_input(motion,true)
	var hover := await frame("")
	check(near_color(hover.get_pixelv(Vector2i(motion.position+Vector2(28,-24))),Color("d63a2f")),"locked start cursor has prohibition slash")
	await click(game.screen(Vector2(1420,1250)))
	motion.position=game.screen(Vector2(1580,1250))
	motion.global_position=motion.position
	root.push_input(motion,true)
	var blocked := await frame("04-boundary")
	var attempt: Dictionary = game.road_drawer.preview()
	check(not attempt.ok and attempt.reason.contains("해금"),"locked endpoint invalidates whole stroke")
	for x in [1450,1500,1550]:
		var pixel := blocked.get_pixelv(Vector2i(game.screen(Vector2(x,1250))))
		check(near_color(pixel,Color("d63a2f")),"opaque red on both sides and over boundary "+str(x))
	game.road_drawer.cancel()
	game.road_drawer.set_kind("legacy")
	game.stroke=PackedVector2Array([Vector2(1420,1250),Vector2(1580,1250)])
	game.queue_redraw()
	var drag := await frame("")
	check(near_color(drag.get_pixelv(Vector2i(game.screen(Vector2(1550,1250)))),Color("d63a2f")),"legacy stroke uses the same lock red")
	game.stroke.clear()
	game.mode="select"
	game.refresh()
	game.city.update_unlock_radius(1000)
	var grown := await frame("")
	check(grown.get_pixelv(Vector2i(game.screen(Vector2(1525,1250))))==inside,"unlock redraw")
	check(game.city.simulation.get_fault().is_empty(),"healthy worker")
	print("F1_SCREEN checks=",checks," failures=",failures)
	quit(int(failures != 0))
