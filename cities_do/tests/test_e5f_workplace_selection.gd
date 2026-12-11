extends SceneTree
## Run with --headless --script res://tests/test_e5f_workplace_selection.gd.
## The scene, its HUD, its process callbacks and its drawing code are unmodified.
const MainScene = preload("res://main.tscn")
const Model = preload("res://core/city_model.gd")

class CountedCity extends Model:
	var scans := 0
	func find_building(id: int) -> Dictionary:
		scans += 1
		return super.find_building(id)

var game
var draws := 0
var checks := 0
var failures := 0

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)

func town(x: int) -> CountedCity:
	var c := CountedCity.new(48, 48, 42)
	var road := c.add_road(PackedVector2Array([Vector2(1,20.5), Vector2(45,20.5)]))
	var home := c.add_building(8, 17, "residential")
	var job := c.add_building(x, 17, "commercial", 30)
	check(road.ok and home.ok and job.ok, "real road, home and commercial lot")
	c.population.sync(c.buildings)
	return c

func info_text(b: Dictionary) -> String:
	if b.is_empty(): return "선택 없음"
	var text := "#%d · %d×%d · 레벨 %d\n성장 수치 %.0f / %.0f" % [b.id, b.size, b.size, b.level, b.score, game.city.config.score_threshold]
	var asset: Dictionary = game.city.catalog.get_asset(b.asset_id)
	if not asset.is_empty(): text += "\n%s · %s · 지상 %d층" % [asset.category_name, asset.name, asset.storeys]
	return text

func outline_matches(b: Dictionary) -> bool:
	# Only the selected outline draws on the root item in idle ground/select mode.
	# Read the submitted command bounds, not the retained building sprite's rect.
	var actual := RenderingServer.debug_canvas_item_get_rect(game.get_canvas_item())
	if b.is_empty(): return actual == Rect2()
	var points: PackedVector2Array = game.projected_footprint(b)
	if game.building_visual(b).is_empty():
		points = game.lifted_footprint(b, game.visual_lift(b))
	var expected := Rect2(points[0], Vector2.ZERO)
	for p in points: expected = expected.expand(p)
	# Allow the 2px polyline's join extent at the isometric diamond's corners.
	return actual.has_area() and actual.position.distance_to(expected.position) < 4 and actual.end.distance_to(expected.end) < 4

func fresh_selection(b: Dictionary, label: String):
	var before: int = game.city.scans
	game.refresh() # Do not prime the renderer or repair its order from the test.
	check(game.city.scans == before, label + ": no linear selected-ID scan on refresh (%d)" % (game.city.scans - before))
	check(game.info.text == info_text(b) and game.has_selected_building == not b.is_empty(), label + ": first refresh reflects current geometry")

func frames(b: Dictionary, label: String):
	var work: Dictionary = game.city.population.workplace_info(b.id)
	check(work.get("slots", []).size() == 5, label + ": actual workplace staffing")
	for i in range(3):
		# Nothing calls refresh/queue_redraw here: the open workplace inspector must
		# trigger both on EACH production frame. A stale label cannot pass twice.
		b.score += 1
		var before: int = game.city.scans
		var last_draw := draws
		await process_frame
		var phase := "%s frame %d" % [label, i + 1]
		check(game.city.scans == before, phase + ": no linear selected-ID scan (%d)" % (game.city.scans - before))
		# An explicit edit refresh just before this frame can queue an additional draw.
		check(draws > last_draw, phase + ": scene redrawn")
		check(game.info.is_visible_in_tree() and game.info.text == info_text(b), phase + ": visible current building label")
		check(game.labor_panel.is_visible_in_tree() and game.labor_rings.work == work, phase + ": visible current labor inspector")
		check(outline_matches(b), phase + ": actual selected outline bounds")

func _initialize(): run.call_deferred()

func run():
	root.size = Vector2i(1280, 820)
	game = MainScene.instantiate()
	game.paused = true
	var c := town(24)
	if failures: finish(); return
	game.city = c
	root.add_child(game)
	game.draw.connect(func(): draws += 1)
	await process_frame
	game.origin = Vector2(410, 70); game.map_zoom = 1.0
	var b: Dictionary = c.buildings.back()
	game.selected = b.id
	fresh_selection(b, "last workplace")
	await frames(b, "worker city")

	# Same ID at a different position in a synchronous city, then real demolition
	# shifts its array slot. The first refresh after each edit must already agree.
	c.simulation.shutdown()
	c = town(33)
	if c.buildings.size() != 2: finish(); return
	game.city = c
	b = c.buildings.back()
	fresh_selection(b, "replacement city")
	await frames(b, "non-worker city")
	check(c.demolish("building", c.buildings[0].id).ok, "demolished lot before selected slot")
	fresh_selection(b, "shifted slot")
	await frames(b, "post-demolition survivor")
	var replacement := b.duplicate(true)
	replacement.score = 81
	c.buildings[0] = replacement # Identical renderer signature; read the live row.
	fresh_selection(replacement, "same-slot replacement")
	await frames(replacement, "replaced row")
	check(c.demolish("building", game.selected).ok, "demolished selected workplace")
	var last_draw := draws
	var before := c.scans
	fresh_selection({}, "selected ID removed")
	await process_frame
	check(c.scans == before, "removed workplace: no linear selected-ID scan")
	check(not game.info.is_visible_in_tree() and not game.labor_panel.is_visible_in_tree(), "removed workplace hides both inspectors")
	check(draws == last_draw + 1 and outline_matches({}), "removed workplace clears actual outline")
	var added := c.add_building(16, 17, "commercial", 52)
	check(added.ok, "placed a new workplace")
	if added.ok:
		c.population.sync(c.buildings)
		game.selected = added.building.id
		fresh_selection(added.building, "new ID")
		await frames(added.building, "post-placement")
	finish()

func finish():
	game.free()
	print("RESULT %d/%d E5f workplace selection checks passed" % [checks - failures, checks])
	quit(1 if failures else 0)
