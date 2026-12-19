extends "res://tests/test_underground_road_ui.gd"
## Native framebuffer checks only. Never write captures from this test.
const Map = preload("res://core/city_map.gd")
const RED := Color("d63a2f")

func aim(position: Vector2) -> Image:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	root.push_input(motion, true)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func focus(point: Vector2, zoom: float):
	game.road_drawer.cancel()
	game.map_zoom = zoom
	game.origin = Vector2(640, 300) - game.world_renderer.iso(point) * zoom
	game.refresh()
	await settle()

func check_red(frame: Image, pixel: Vector2, label: String):
	var actual := frame.get_pixelv(Vector2i(pixel))
	check(actual == RED, label + " #" + actual.to_html())

func locked_stroke():
	await focus(Vector2(1496, 1250), 1.0)
	await click(game.screen(Vector2(1476, 1250)))
	var cursor: Vector2 = game.screen(Vector2(1516.4, 1250))
	var frame := await aim(cursor)
	var plan: Dictionary = game.road_drawer.preview()
	check(not plan.ok and plan.reason == Map.LOCKED, "road rejected by unlock radius")
	check(plan.points[-1] == Vector2(1516, 1250), "quantized endpoint is not the cursor")
	for x in [1476, 1484, 1496, 1500, 1508, 1516]:
		check_red(frame, game.screen(Vector2(x, 1250)), "solid road through mask at x=%d" % x)
	var icon := cursor + Vector2(28, -24)
	check_red(frame, icon, "prohibition slash at cursor")
	check_red(frame, icon + Vector2(12, 0), "prohibition ring")
	check(frame.get_pixelv(Vector2i(icon + Vector2(4, 4))) == Color.WHITE, "white backing")
	game.city.update_unlock_radius(1000)
	var grown := await aim(cursor)
	check(game.road_drawer.preview().ok, "same stroke valid after expansion")
	check(grown.get_pixelv(Vector2i(icon)) != RED, "prohibition clears after expansion")

func water_stroke():
	await focus(Vector2(1250, 1340), 1.0)
	await click(game.screen(Vector2(1250, 1322)))
	var end: Vector2 = game.screen(Vector2(1250, 1360))
	var frame := await aim(end)
	var plan: Dictionary = game.road_drawer.preview()
	check(not plan.ok and plan.reason == Map.WATER, "ground road rejected by river")
	check_red(frame, game.screen(Vector2(1250, 1323)), "dry approach")
	check_red(frame, game.screen(Vector2(1250, 1330)), "in river")
	check_red(frame, game.screen(Vector2(1250, 1358)), "far bank")
	await key(KEY_PAGEUP)
	await key(KEY_PAGEUP)
	frame = await aim(end - Vector2(0, 10 * metre()))
	plan = game.road_drawer.preview()
	var wet := Vector2(1250, 1330)
	var height := Height.height_at(plan, wet)
	check(height > 0 and Height.retaining_section(height, height) and plan.heights_m[-1] == 10, "retaining wall before deck")
	check(not plan.ok and plan.reason == Map.WATER, "retaining wall rejected by river")
	check_red(frame, game.screen(wet) - Vector2(0, height * metre()), "raised earth fill")
	check_red(frame, game.screen(Vector2(1250, 1358)) - Vector2(0, 10 * metre()), "deck of invalid ramp")

func run():
	if DisplayServer.get_name() == "headless": quit(1); return
	root.size = Vector2i(1280, 820)
	game = load("res://new_game.tscn").instantiate() # F7a: start scene is the main menu; 새 도시 = new_game.tscn
	root.add_child(game)
	current_scene = game
	game.activate_tool("road")
	game.road_grid_enabled = false
	game.road_drawer.set_kind("straight")
	await locked_stroke()
	await water_stroke()
	print("F1_LOCKED_PREVIEW checks=", checks, " failures=", failures)
	quit(int(failures != 0))
