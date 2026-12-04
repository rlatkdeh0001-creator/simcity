extends SceneTree
## One-off c120586 baseline observation, not a renderer or a permanent no-walkers test.
const OUTPUT := "res://../artifacts/e5b-asset-intake-20261204/P3/main-child-baseline.png"
var checks := 0
var failures := 0

func expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr("FAIL ", label)
		failures += 1
	return ok

func _initialize():
	run.call_deferred()

func run():
	var args := OS.get_cmdline_user_args()
	var capture := "--capture" in args and not "--fixture-check" in args
	if capture and FileAccess.file_exists(OUTPUT):
		printerr("Refusing a second capture")
		quit(1)
		return
	var game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	game.paused = true
	var city = game.city
	var road: Dictionary = city.add_road(PackedVector2Array([Vector2(20,40),Vector2(56,40)]))
	if expect(road.ok, "fixture road accepted"):
		var f: Dictionary = city.zoning_grid.frames.values()[0]
		for u in [6,10,14,18,22]:
			var center: Vector2 = Vector2(f.origin) + Vector2(f.along) * (float(u) + 0.5) + Vector2(f.outward) * 0.5
			expect(city.add_building_at(center, "residential").ok, "real road-front home %d" % u)
	if failures == 0:
		city.advance_society(2)
	if not expect(city.population.households.size() > 0, "ordinary immigrants occupy a home"):
		game.free(); quit(1); return
	var child: Dictionary = city.population.birth(city.population.households[0].id)
	if not expect(child.get("origin") == "local" and child.get("age_years",-1) == 0, "production birth, no invented actor"):
		game.free(); quit(1); return
	var child_id: int = child.id
	city.population.release_compatibility_views()
	root.add_child(game)
	current_scene = game
	await process_frame
	# Main's worker owns the people. Inspect an idle validation checkpoint only.
	city.simulation.worker.Suspend()
	var checkpoint: Dictionary = city.simulation.export_validation_state().get("checkpoint",{})
	var people: Array = checkpoint.get("population",{}).get("people",[])
	var kids := people.filter(func(p): return p.age_years >= 0 and p.age_years < 12)
	expect(kids.size() == 1 and kids[0].id == child_id, "child preserved in actual worker state")
	expect(people.size() > 1 and game.population_label.text == str(people.size()), "HUD reflects published population")
	game.map_zoom = 2.25
	var center := Vector2(35,40)
	game.origin = root.get_visible_rect().size * Vector2(0.47,0.46) - game.world_renderer.iso(center) * game.map_zoom
	game.refresh()
	for i in range(180):
		await process_frame
		if i >= 4 and not game.building_views.busy and game.building_views.queue.is_empty(): break
	var render = game.world_renderer
	expect(render.buildings.size() == 5 and render.actors.is_visible_in_tree(), "normal surface actor layer and homes are present")
	var other := []
	for actor in render.actors.get_children():
		if not (actor in render.buildings.values() or actor in render.cars.values() or actor in render.transit_cars.values()):
			other.append(str(actor.name))
	print("MAIN_BASELINE population=", people.size(), " children_0_to_11=", kids.size(), " world_actor_count=", render.actors.get_child_count(), " buildings=", render.buildings.size(), " cars=", render.cars.size(), " transit_cars=", render.transit_cars.size(), " other_actors=", other)
	expect(other.is_empty(), "baseline: no separate child actor is bound in this street")
	expect(DisplayServer.get_name() != "headless", "native display")
	expect(root.get_visible_rect().size == Vector2(1280,820), "native viewport size")
	if capture and failures == 0:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if expect(image.get_size() == Vector2i(1280,820), "framebuffer size"):
			expect(image.save_png(OUTPUT) == OK, "single unmodified viewport PNG")
	game.queue_free()
	await process_frame
	print("P3_MAIN checks=%d failed=%d capture=%s" % [checks,failures,capture])
	quit(1 if failures else 0)
