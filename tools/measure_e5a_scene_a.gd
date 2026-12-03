extends SceneTree
## D27 Scene A only. Run this same file on both revisions, through run_dotnet.py.
## --fixture-check verifies the native fixture without gathering frame intervals.
const City = preload("res://core/city_model.gd")
const SEED := 20261114
const VIEW := Vector2i(1920, 1080)
const WARM_US := 1_000_000
const SAMPLE_US := 4_000_000
const LAYOUT_SHA := "15cc0ec9a47c7d9af2e559adf9f0950f8d5d23a59dcead092e733fd63eb1d14c"
var game

func _initialize() -> void:
	run.call_deferred()

func finish(error: String = "") -> void:
	if not error.is_empty():
		printerr("FAIL D27 Scene A: ", error)
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
	quit(0 if error.is_empty() else 1)

func fixture():
	# The insertion order and parcel iteration are part of capture_perf_cadence.fixture().
	var city = City.new(100, 100, SEED)
	for y in [28, 48, 68]:
		if not city.add_road(PackedVector2Array([Vector2(24, y), Vector2(72, y)])).ok:
			return null
	for x in [28, 48, 68]:
		if not city.add_road(PackedVector2Array([Vector2(x, 24), Vector2(x, 72)])).ok:
			return null
	for parcel in city.zoning_grid.parcels.values():
		if parcel.v == 0 and parcel.u % 4 == 0:
			city.add_building_at(parcel.center)
			if city.buildings.size() >= 24:
				break
	return city if city.buildings.size() == 24 else null

func sha(value: Array) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(value))
	return digest.finish().hex_encode()

func layout_hash() -> String:
	# Preserve E4's Variant serialization exactly. Also verify the real asset_id below.
	var cars: Array = game.traffic.simulation.vehicles
	return sha([game.city.roads, game.city.buildings, cars.map(func(c): return [c.id, c.get("asset"), c.get("route"), c.get("progress")]), game.map_zoom, game.origin])

func actor_hash() -> String:
	var sim = game.traffic.simulation
	var actors: Array = []
	for car: Dictionary in sim.vehicles:
		actors.append([car.id, car.asset_id, car.route, car.progress, sim.position(car), sim.heading(car)])
	return sha(actors)

func held_count() -> int:
	var held := 0
	for car in game.traffic.simulation.vehicles:
		if car.speed == 0.0 and car.distance == 0.0:
			held += 1
	return held

func settle() -> void:
	for i in range(8):
		await process_frame

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var check_only := args.size() == 1 and args[0] == "--fixture-check"
	var destination := ""
	if not check_only:
		if args.size() != 1 or not args[0].begins_with("--frames-json="):
			await finish("use --fixture-check or --frames-json=<unused absolute path>"); return
		destination = args[0].trim_prefix("--frames-json=")
		if not destination.is_absolute_path() or FileAccess.file_exists(destination):
			await finish("frame output must be a fresh absolute path"); return
	var method := RenderingServer.get_current_rendering_method()
	var driver := RenderingServer.get_current_rendering_driver_name()
	if method != "gl_compatibility" or driver != "opengl3" or DisplayServer.get_name() == "headless":
		await finish("native GL Compatibility required"); return
	if root.size != VIEW or DisplayServer.window_get_size() != VIEW or root.mode not in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		await finish("1920×1080 fullscreen required"); return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var city = fixture()
	if city == null:
		await finish("could not construct six-road, 24-building city"); return
	game = load("res://main.tscn").instantiate()
	game.city = city
	game.paused = true
	root.add_child(game)
	current_scene = game
	await settle()
	if not game.traffic.rebuild(city.roads):
		await finish("traffic graph rejected fixture"); return
	game.traffic.seed_traffic()
	game.traffic.simulation.paused = true
	game.mode = "select"
	game.drawer.hide()
	game.map_zoom = 0.9
	game.origin = Vector2.ZERO
	game.origin = Vector2(960, 410) - game.screen(Vector2(48, 48))
	game.queue_redraw()
	await settle()
	var deadline := Time.get_ticks_msec() + 30_000
	while game.building_views.busy or not game.building_views.queue.is_empty():
		if Time.get_ticks_msec() >= deadline:
			await finish("building viewports did not settle"); return
		await process_frame
	var cars: Array = game.traffic.simulation.vehicles
	var layout := layout_hash()
	var actors := actor_hash()
	var initial_clock: float = city.clock.game_seconds
	var initial_tick: int = city.simulation.get_published_tick()
	if layout != LAYOUT_SHA or city.roads.size() != 6 or cars.size() != 24 or held_count() != 24 or not game.paused or not game.traffic.simulation.paused or game.traffic.simulation.elapsed != 0.0:
		await finish("Scene A layout/fleet/pause mismatch: " + layout); return
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED or Engine.max_fps != 0:
		await finish("VSync or FPS limit is active"); return
	if check_only:
		print("D27_FIXTURE_PASS E5a scene=A layout=", layout, " actors=", actors)
		await finish(); return

	var warm_end := Time.get_ticks_usec() + WARM_US
	while Time.get_ticks_usec() < warm_end:
		await RenderingServer.frame_post_draw
	var start := Time.get_ticks_usec()
	var previous := start
	var intervals: Array[int] = []
	while previous - start < SAMPLE_US:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append(now - previous)
		previous = now
	var simulation_ticks: int = city.simulation.get_published_tick() - initial_tick
	if layout_hash() != layout or actor_hash() != actors or held_count() != 24 or not game.paused or not game.traffic.simulation.paused or city.clock.game_seconds != initial_clock or simulation_ticks != 0 or game.traffic.simulation.elapsed != 0.0:
		await finish("city or vehicles advanced in paused Scene A"); return
	var result := {"scene":"A", "method":method, "driver":driver, "width":root.size.x, "height":root.size.y,
		"fullscreen":true, "vsync":false, "max_fps":Engine.max_fps, "paused":game.paused, "seed":SEED,
		"roads":city.roads.size(), "buildings":city.buildings.size(), "vehicles":cars.size(), "held_vehicles":held_count(), "moving_vehicles":cars.size()-held_count(),
		"warmup_usec":WARM_US, "sample_min_usec":SAMPLE_US, "zoom":game.map_zoom, "camera_world_cell":[48,48], "camera_screen_point":[960,410],
		"branch_widths_m":[], "moving_by_branch":[], "layout_sha256":layout, "actors_sha256":actors,
		"simulation_ticks":simulation_ticks, "frames":intervals.size(), "elapsed_usec":previous-start, "frame_usec":intervals}
	var file := FileAccess.open(destination, FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(result)):
		await finish("frame JSON write failed"); return
	file.close()
	print("D27_PASS E5a scene=A method=", method, " driver=", driver)
	await finish()
