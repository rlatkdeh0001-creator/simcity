extends SceneTree
## Native only. In a disposable project copy use override.cfg with
## [application] followed by config/name="S1Screen-<unique>" and an unused developer slot.
## -- --developer-tools --capture-dir=D:/... [--fixture-check]
const Save = preload("res://core/save_game.gd")
const SLOT := "user://saves/dev.cdsave"
var checks := 0
var failures := 0
var output := ""

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + description)
	return ok

func key(code: Key):
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)

func click(point: Vector2):
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)

func setup_city(city) -> bool:
	var corners := [Vector2(30,30), Vector2(70,30), Vector2(70,70), Vector2(30,70)]
	for i in 4:
		var points := PackedVector2Array([corners[i], corners[(i+1)%4]])
		if not check(city.add_road(points, "local", true, 4).ok, "bus loop road"): return false
	var curb: float = city.RoadProfile.asphalt_width(city.roads[0])/2
	for point in [Vector2(43,30+curb), Vector2(57,70-curb)]:
		if not check(city.public_facilities.place("bus-stop-01", point).ok, "bus stop"): return false
	var ids: Array = city.public_facilities.lots.map(func(lot): return lot.id)
	if not check(city.create_transit_line("bus", ids).ok, "connected bus line"): return false
	for x in [39,43,47,51,55,59]:
		if not check(city.add_building_at(Vector2(x+.5,27)).ok, "occupied frontage"): return false
		if not check(city.add_building_at(Vector2(x+.5,73), "commercial").ok, "opposite frontage"): return false
	city.population.sync(city.buildings)
	if not check(city.set_loan_amount(1000).ok, "nonzero loan"): return false
	# One real publication after F5 will cross midnight.
	city.clock.game_seconds = city.Clock.GAME_SECONDS_PER_DAY - 1.0
	if not check(city.power.add_wire(PackedVector2Array([Vector2(0,city.power.bounds.y/2),Vector2(240,108)])).ok, "connected feeder"): return false
	city.advance_utilities(city.clock.game_seconds / city.Clock.SCALE)
	return true

func state(game) -> Dictionary:
	var c = game.city
	return {"city_name":c.city_name, "buildings":c.buildings.size(), "roads":c.roads.size(), "facilities":c.public_facilities.lots.size(),
		"lines":c.transit_lines.size(), "funds":c.funds, "date":c.clock.caption(), "loan":c.loan_status().principal,
		"map_zoom":game.map_zoom, "origin":game.origin, "simulation_speed":game.simulation_speed}

func draw_frame() -> Image:
	# Capture the city, not the placeholders while the GLB queue is still baking.
	var views = current_scene.building_views
	for i in 240:
		await process_frame
		if i >= 3 and views.pending.is_empty() and not views.busy: break
	check(views.pending.is_empty() and not views.busy, "building views settled")
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(frame != null and not frame.is_empty() and frame.get_size() == root.size, "native viewport readback")
	return frame

func edit_city(game):
	var c = game.city
	if not check(c.remove_transit_line(c.transit_lines[0].id).ok, "remove saved line"): return
	if not check(c.add_road(PackedVector2Array([Vector2(35,50), Vector2(65,50)]), "local", true, 4).ok, "new road"): return
	var curb: float = c.RoadProfile.asphalt_width(c.roads[-1])/2
	if not check(c.public_facilities.place("bus-stop-01", Vector2(50,50+curb)).ok, "third bus stop"): return
	game.refresh()
	click(game.bulldozer.get_global_rect().get_center())
	if not check(game.mode == "demolish", "HUD bulldozer"): return
	var lot: Dictionary = c.buildings[0]
	var center: Vector2 = c.Parcels.bounds(c.footprint(lot)).get_center()
	click(game.screen(center))
	game.toggle_speed()
	game.map_zoom *= 0.8
	game.origin += Vector2(90,65)
	c.advance_society(c.config.development_interval_seconds)
	if not check(c.simulation.validation_publish(), "publish edited city across day boundary"): return
	c.simulation.resume()
	game.refresh()

func run():
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--capture-dir="): output = arg.trim_prefix("--capture-dir=")
	var rehearsal := args.has("--fixture-check")
	check(DisplayServer.get_name() != "headless" and args.has("--developer-tools"), "native --developer-tools required")
	var dir := OS.get_user_data_dir().replace("\\", "/")
	check(dir.get_file().begins_with("S1Screen-") and ProjectSettings.globalize_path(SLOT).replace("\\", "/") == dir.path_join("saves/dev.cdsave"), "isolated S1Screen- user directory required: " + dir)
	for suffix in ["", ".tmp", ".bak"]: check(not FileAccess.file_exists(SLOT + suffix), "unused developer slot " + suffix)
	var before_path := output.path_join("before-f5.png")
	var after_path := output.path_join("after-f9.png")
	if not rehearsal:
		check(output.is_absolute_path() and DirAccess.make_dir_recursive_absolute(output) == OK and not FileAccess.file_exists(before_path) and not FileAccess.file_exists(after_path), "unused --capture-dir destinations required")
	if failures: quit(1); return
	root.size = Vector2i(1280,820)
	var game = load("res://main.tscn").instantiate()
	if not check(game.developer_tools_enabled(), "developer tools enabled") or not setup_city(game.city):
		game.free(); quit(1); return
	root.add_child(game)
	current_scene = game
	game.toggle_pause()
	game.toggle_speed()
	game.map_zoom = 1.0
	game.origin = Vector2(640,-348)
	game.refresh()
	for i in 120:
		if game.city.simulation.is_ready(): break
		await process_frame
	if not check(game.city.simulation.is_ready(), "worker boot"): quit(1); return
	game.begin_city_name_edit()
	game.city_name_edit.text = "새봄시"
	game.finish_city_name_edit(true)
	check(game.city.city_name == "새봄시", "rename after boot")
	var imported: float = game.city.utilities.power_snapshot.import_kw
	check(imported > 0 and game.city.power.remove_wire(game.city.power.wires[0].id), "remove feeder before next solve")
	var before := await draw_frame()
	var saved := state(game)
	var old_sim = game.city.simulation
	print("SAVED ", saved)
	key(KEY_F5)
	check(Save.calls == 1 and FileAccess.file_exists(SLOT), "F5 creates exactly one developer save")
	check(Save.ContainerFile.read_one(SLOT).header.city_name == saved.city_name,"header reflects rename")
	edit_city(game)
	await process_frame
	var edited := state(game)
	print("EDITED ", edited)
	for field in ["buildings", "roads", "facilities", "lines", "funds", "date", "origin", "map_zoom", "simulation_speed"]:
		check(edited[field] != saved[field], "changed " + field)
	if failures: quit(1); return
	game.toggle_pause()
	key(KEY_F9)
	for i in 120:
		await process_frame
		if current_scene != null and current_scene != game and current_scene.city.simulation.is_ready(): break
	if not check(current_scene != null and current_scene != game, "F9 swaps the main scene"): quit(1); return
	game = current_scene
	var after := await draw_frame()
	var restored := state(game)
	print("RESTORED ", restored)
	check(Save.calls == 2 and restored == saved, "one load restores counts, cash, date, loan and camera/speed")
	check(game.paused and game.pause_button.button_pressed and game.speed_button.text == "3×", "paused on load with saved speed")
	check(game.money.text == game.city.Economy.format_amount(saved.funds) and game.date_label.text == saved.date, "HUD reads loaded cash and date")
	check(old_sim._stopped and game.city.simulation.is_ready() and not game.city.simulation.has_pending(), "old worker joined, fresh worker ready and paused")
	check(game.observed_city == game.city and game.world_renderer.view == game and game.mode == "select", "fresh HUD, renderer and tools")
	check(game.city_name_button.text == saved.city_name, "HUD reflects rename")
	game.power_overlay.tab_open = true
	game.power_overlay.update_state(0.0)
	check(game.power_overlay.summary.text.contains("수입 %.1f kW" % imported),"paused power tab after disconnect")
	check(game.city.population.core.GetGeometryCount() == saved.buildings and game._building_slots.size() == saved.buildings and not game.world_renderer.road_shapes.is_empty(), "loaded geometry in simulation and renderer")
	if not failures and rehearsal:
		check(DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT)) == OK, "release the rehearsal's own slot")
	elif not failures:
		check(before.save_png(before_path) == OK and after.save_png(after_path) == OK, "two native captures")
	print("RESULT %d/%d save S1 screen checks passed" % [checks-failures, checks])
	quit(1 if failures else 0)
