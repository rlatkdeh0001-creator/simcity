extends SceneTree
## Default: functional checks. --fixture-check rehearses both views without writes.
## --capture alone requires a graphical 1920x1080 viewport and two unused filenames.

const SIZE := Vector2i(1920, 1080)
const OUTPUT := "D:/tools/validation/f3-service-events/"
const KINDS := ["fire", "crime", "illness", "corpse"]
const LOTS := [12, 13, 22, 23]
var view
var checks := 0
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + description)
	return ok

func run():
	var args := OS.get_cmdline_user_args()
	var capture := args.has("--capture") and not args.has("--fixture-check")
	if capture and (DisplayServer.get_name() == "headless" or FileAccess.file_exists(OUTPUT + "close.png") or FileAccess.file_exists(OUTPUT + "far.png")):
		printerr("Capture requires a graphical viewport and unused close.png, far.png")
		quit(1)
		return
	root.size = SIZE
	var town = preload("res://bottom_ui_preview.gd").new()
	town.make_town()
	view = preload("res://main.tscn").instantiate()
	view.city = town.city
	town.free()
	root.add_child(view)
	view.set_process(false)
	await process_frame
	await process_frame
	check(view.city.buildings.size() == 34 and view.dock.visible, "catalog town in playable HUD")
	if capture or args.has("--fixture-check"):
		await fixture(capture)
	elif failures == 0:
		await test_live_feed()
		test_markers()
		await test_notices()
		await test_target()
	view.free()
	print("F3 UI: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func event(kind: String, id: int, slot: int) -> Dictionary:
	return {"kind": kind, "building_id": view.city.buildings[slot].id, "id": id}

func test_live_feed():
	var city = view.city
	var feed = city.service_events
	var stack = view.event_notices
	feed.markers.append(event("fire", 1, 12))
	for kind in ["fire", "crime", "illness", "corpse", "shortage"]:
		feed.notices.append(event(kind, feed.notices.size() + 1, 12))
	view._process(0)
	await process_frame
	await process_frame
	check(view.event_markers.items.size() == 1 and stack.get_child_count() == 4, "production frame receives feed")
	check(feed.markers.size() == 1 and feed.notices.size() == 5, "model feed not consumed")
	var before: float = city.clock.game_seconds
	city.simulation.worker.Suspend()
	view.simulation_speed = 3.0
	view._process(2.0)
	check(city.simulation.validation_publish() and city.clock.game_seconds > before, "clock advances through notices")
	check(stack.visible and not view.paused, "notice timing independent of game speed")
	view.city = view.Model.new(100, 100, 123)
	view.bind_status_events()
	check(not stack.visible and view.event_markers.items.is_empty() and stack.waiting.is_empty(), "city change clears all rows and markers")
	stack.sync([{"kind": "fire", "id": 1, "building_id": -1}], 1000)
	check(stack.get_child_count() == 1 and stack.get_child(0).get_node("Content/Count").text == "", "new city can reuse notice IDs")
	view.city = city
	feed.markers.clear()
	feed.notices.clear()
	view.bind_status_events()

func matches_symbol(icon: Texture2D, original: Texture2D) -> bool:
	var actual := icon.get_image()
	var expected := original.get_image()
	if not expected.get_used_rect().has_area() or actual.get_size() != expected.get_size():
		return false
	for y in expected.get_height():
		for x in expected.get_width():
			var pixel := actual.get_pixel(x, y)
			if pixel.a8 != expected.get_pixel(x, y).a8 or (pixel.a8 == 255 and pixel.to_html(false) != "edf4f5"):
				return false
	return true

func test_markers():
	var rows: Array[Dictionary] = []
	for i in KINDS.size():
		rows.append(event(KINDS[i], i + 1, LOTS[i]))
	var layer = view.get("event_markers")
	if not check(layer != null, "live HUD projects service events above buildings"):
		return
	for zoom in [3.0, 1.0, 0.999, 0.9, 0.15]:
		view.map_zoom = zoom
		layer.sync(rows)
		if not check(layer.items.size() == 4, "one marker per incident at zoom %s" % zoom):
			continue
		for i in KINDS.size():
			var marker: Dictionary = layer.items[i]
			var b: Dictionary = view.city.buildings[LOTS[i]]
			var center: Vector2 = view.city.Parcels.bounds(view.city.footprint(b)).get_center()
			var roof: Vector2 = view.screen(center) + Vector2.UP * view.visual_lift(b) * zoom
			check(marker.rect.size == Vector2.ONE * (48 if zoom >= 1 else 16), "fixed screen size")
			check(marker.rect.get_center().distance_to(roof) < 1.0, "marker follows roof")
			check(marker.color == Color("d63a2f" if i == 0 else "36b7ff"), "fire alone is red")
			var expected = view.icon(["fire", "police", "health", "coffin"][i])
			check(matches_symbol(marker.icon, expected) if zoom >= 1 else marker.icon == null, "original silhouette with approved ink or dot")
	for zoom in [2.0, 0.9]:
		view.map_zoom = zoom
		layer.sync([rows[0], event("crime", 5, LOTS[0])])
		check(layer.items.size() == 2 and not layer.items[0].rect.intersects(layer.items[1].rect), "simultaneous events at one address remain distinct")
	layer.sync(rows)
	var previous: Dictionary = layer.items[0]
	layer.sync(rows)
	check(is_same(previous, layer.items[0]), "unchanged frame retains marker layout")
	view.origin += Vector2(20, 5)
	layer.sync(rows)
	check(layer.items[0].rect.position == previous.rect.position + Vector2(20, 5), "pan reprojects marker")
	rows[0].kind = "crime"
	layer.sync(rows)
	check(layer.items[0].color == Color("36b7ff"), "in-place change updates marker")
	rows.clear()
	layer.sync(rows)
	check(layer.items.is_empty(), "resolved markers removed")

func test_notices():
	var stack = view.get("event_notices")
	if not check(stack != null, "live HUD has top event stack"):
		return
	var history := [event("fire", 1, 12)]
	stack.sync(history, 0)
	stack.sync(history, 4000)
	await process_frame
	await process_frame
	check(stack.get_global_rect() == Rect2(660, 16, 600, 56), "centered single row")
	var row = stack.get_child(0)
	check(row.get_node("Content/Title").text == "화재 발생" and row.get_node("Content/Count").text == "", "one row per new ID")
	check(row.get_node("Time").size.x == 294, "8s blue bar at halfway")
	history.append(event("fire", 2, 13))
	stack.sync(history, 7000)
	check(stack.get_child_count() == 1 and row.get_node("Content/Count").text == "×2", "repeat merges and restarts")
	stack.sync(history, 14999)
	check(stack.visible, "merged row gets a full eight seconds")
	stack.sync(history, 15000)
	check(not stack.visible, "hidden after eight seconds")
	history.append(event("fire", 3, 22))
	stack.sync(history, 17000)
	check(stack.get_child(0).get_node("Content/Count").text == "×3", "merge history survives gap through ten seconds")
	history = [event("fire", 4, 22)]
	stack.sync(history, 27001)
	check(stack.get_child(0).get_node("Content/Count").text == "", "fresh count after ten seconds, bounded feed")
	for kind in ["crime", "shortage", "burnout", "illness", "corpse", "illness"]:
		history.append(event(kind, history.back().id + 1, 23))
	stack.sync(history, 28000)
	await process_frame
	await process_frame
	check(stack.get_global_rect() == Rect2(660, 16, 600, 242), "four 56px rows, 6px gaps")
	check(stack.get_child_count() == 4, "overflow waits")
	for i in 4:
		row = stack.get_child(i)
		check(row.get_node("Content/Title").text == ["건물 소실", "화장터 부족", "범죄 발생", "화재 발생"][i], "newest first")
		check(row.get_node("Stripe").color == Color("36b7ff" if i == 2 else "d63a2f"), "approved stripe")
		check(row.get_node("Content/Title").get_theme_font_size("font_size") >= 18 and row.get_node("Locate").size == Vector2(44, 44), "legible row")
	stack.sync(history, 35001)
	check(stack.get_child_count() == 4 and stack.get_child(0).get_node("Content/Title").text == "환자 발생" and stack.get_child(0).get_node("Content/Count").text == "×2", "FIFO and repeats while waiting")
	stack.sync(history, 36000)
	check(stack.get_child_count() == 2 and stack.get_child(0).get_node("Stripe").color == Color("36b7ff"), "corpse is blue, not shortage red")
	stack.sync(history, 43999)
	check(stack.get_child_count() == 1, "waiting time not charged to display")
	root.size = Vector2i(1280, 820)
	await process_frame
	await process_frame
	check(stack.get_global_rect() == Rect2(340, 16, 600, 56), "stack shrinks to current rows at default resolution")
	root.size = SIZE
	stack.sync(history, 44000)
	check(not stack.visible and not view.paused and not paused, "drained, no pause")

func click(point: Vector2, button := MOUSE_BUTTON_LEFT):
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = button
		press.position = point
		press.pressed = down
		root.push_input(press, true)

func test_target():
	var stack = view.event_notices
	var history := [event("crime", 50, 13), event("crime", 51, 23)]
	view.map_zoom = 2.0
	stack.sync(history, 60000)
	await process_frame
	await process_frame
	var row = stack.get_child(0)
	view.selected = view.city.buildings[13].id
	click(row.get_global_rect().get_center())
	click(row.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
	check(view.selected == view.city.buildings[13].id and view.map_zoom == 2.0, "row blocks map gestures")
	click(row.get_node("Locate").get_global_rect().get_center())
	var center: Vector2 = view.city.Parcels.bounds(view.city.footprint(view.city.buildings[23])).get_center()
	check(view.screen(center).is_equal_approx(root.get_visible_rect().get_center()), "target click centers latest incident")
	var original: Vector2 = view.origin
	history.append({"kind": "burnout", "id": 52, "building_id": -1})
	stack.sync(history, 60001)
	var locate = stack.get_child(0).get_node("Locate")
	locate.pressed.emit()
	check(not locate.visible and original == view.origin, "missing target never navigates")
	view.selected = -1
	stack.reset()
	stack.sync(history, -9000)
	view.milestone_notice.show()
	view._process(0)
	check(not stack.visible, "wall clock expires notices even behind a milestone")
	view.milestone_notice.hide()

func fixture(capture: bool):
	var feed = view.city.service_events
	var frames := {}
	for i in 600:
		if view.building_views.pending.is_empty():
			break
		await process_frame
	check(view.building_views.pending.is_empty(), "catalog facades settled")
	for key in ["close", "far"]:
		var close: bool = key == "close"
		view.map_zoom = 3.0 if close else 0.9
		var focus := Vector2(39, 50) if close else Vector2(50, 50)
		view.origin = Vector2(960, 550) - view.world_renderer.iso(focus) * view.map_zoom
		view.queue_redraw()
		if close:
			for i in KINDS.size():
				feed.markers.append(event(KINDS[i], i + 1, LOTS[i]))
		else:
			for entry in [["fire", 10], ["fire", 11], ["crime", 16], ["corpse", 17], ["corpse", 28], ["corpse", 30]]:
				feed.markers.append(event(entry[0], feed.markers.size() + 1, entry[1]))
			for batch in [["shortage", [17, 23, 28, 30]], ["crime", [13, 16]], ["fire", [10, 11, 12]], ["burnout", [9]], ["illness", [22]]]:
				for slot in batch[1]:
					feed.notices.append(event(batch[0], feed.notices.size() + 1, slot))
		view._process(0)
		await process_frame
		await process_frame
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
		check_frame(close)
		if not close and failures == 0 and DisplayServer.get_name() != "headless":
			check_dot_edges(root.get_texture().get_image())
		print("F3 fixture ", key, ": ", root.size, " markers=", view.event_markers.items.size(), " rows=", view.event_notices.get_child_count())
		if failures:
			return
		if capture:
			var image := root.get_texture().get_image()
			if not check(image != null and image.get_size() == SIZE, "native framebuffer dimensions"):
				return
			frames[key] = image
	if capture and frames.size() == 2 and failures == 0:
		if not check(DirAccess.make_dir_recursive_absolute(OUTPUT) == OK, "capture directory"):
			return
		for key in frames:
			var path: String = OUTPUT + key + ".png"
			check(not FileAccess.file_exists(path) and frames[key].save_png(path) == OK, "save " + path)

func check_dot_edges(image: Image):
	# Probe the two centerlines of each 16px dot: only the outermost pixel is white.
	for marker in view.event_markers.items:
		var center := Vector2i(marker.rect.get_center())
		for offset in [-8, 7]:
			for axis in [Vector2i.RIGHT, Vector2i.DOWN]:
				var edge: Vector2i = center + axis * offset
				var inner: Vector2i = edge - axis * signi(offset)
				check(image.get_pixelv(edge).to_html() == "edf4f5ff" and image.get_pixelv(inner).to_html() == marker.color.to_html(), "opaque 1px event dot rim at %s" % edge)

func check_frame(close: bool):
	var stack = view.event_notices
	var area := Rect2(Vector2.ZERO, Vector2(SIZE.x, view.dock.global_position.y))
	check(root.size == SIZE and root.get_visible_rect().size == Vector2(SIZE), "1920x1080 viewport")
	check(view.dock.is_visible_in_tree() and not view.drawer.visible and not view.paused, "real unobstructed HUD")
	check(stack.visible != close and stack.get_child_count() == (0 if close else 4), "expected notice stack")
	if not close:
		check(stack.get_global_rect() == Rect2(660, 16, 600, 242), "approved top-center bounds")
		for i in stack.get_child_count():
			var row = stack.get_child(i)
			check(row.get_node("Content/Count").text == ["", "×3", "×2", "×4"][i], "merged stack")
			check(row.get_node("Locate").is_visible_in_tree(), "live camera target")
	var markers: Array = view.event_markers.items
	check(markers.size() == (4 if close else 10), "expected visible incidents")
	var occupied: Array[Rect2] = []
	for i in markers.size():
		var rect: Rect2 = markers[i].rect
		var id: int = view.city.service_events.markers[i].building_id
		var building = view.world_renderer.buildings[id]
		check(building.is_visible_in_tree() and (DisplayServer.get_name() == "headless" or building.texture != null), "real visible building %d" % id)
		check(rect.size == Vector2.ONE * (48 if close else 16) and (markers[i].icon != null) == close, "expected badge or dot")
		check(area.encloses(rect) and (not stack.visible or not rect.intersects(stack.get_global_rect())), "marker unobstructed %s" % rect)
		check(not occupied.any(func(other): return other.intersects(rect)), "distinct marker %s" % rect)
		occupied.append(rect)
