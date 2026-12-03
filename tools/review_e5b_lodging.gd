extends SceneTree
## Authored review city only. No tourism, population or demand is injected.
const City = preload("res://core/city_model.gd")
const STREET = [["small-2x2-inn-01",10], ["small-2x2-motel-01",15], ["medium-2x2-motel-02",20], ["medium-4x4-hotel-01",26]]
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok
func _initialize(): run.call_deferred()

func opaque_rect(game, building: Dictionary) -> Rect2:
	var visual: Dictionary = game.building_visual(building)
	if visual.is_empty(): return Rect2()
	var scale: Vector2 = visual.rect.size / Vector2(visual.image.get_size())
	var used := Rect2(visual.image.get_used_rect())
	return Rect2(visual.rect.position + used.position * scale, used.size * scale)

func run():
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if "--fixture-check" in OS.get_cmdline_user_args(): out = ""
	var city = City.new(100,100,42)
	var half_width: float = City.RoadProfile.width_for("local",4,city.config.road_width)/2.0
	var y := 38.0+half_width
	check(city.add_road(PackedVector2Array([Vector2(2,y),Vector2(51,y)]),"local",true,4).ok,"real supporting road")
	for row in STREET:
		var entry: Dictionary = city.catalog.get_asset(row[0])
		if not check(not entry.is_empty(),row[0]+" registry"): continue
		var placement: Dictionary = city.place_catalog_building(row[0],row[1],38-entry.footprint[0])
		check(placement.ok and city.front_direction(placement.building)==Vector2.DOWN,row[0]+" faces its road")
	var game = load("res://main.tscn").instantiate()
	game.city=city; game.paused=true
	root.add_child(game); current_scene=game
	for i in 6: await process_frame
	game.drawer.hide(); game.map_zoom=3.0; game.origin=Vector2.ZERO; game.refresh()
	var union := Rect2()
	for b: Dictionary in city.buildings:
		var rect := opaque_rect(game,b)
		if check(rect.has_area(),b.asset_id+" has rendered opaque facade"):
			union = rect if not union.has_area() else union.merge(rect)
	# Also exercise the real GLB path, used by non-default road orientations.
	var entries: Array = city.catalog.all_appearances().filter(func(e): return e.get("lodging",false))
	check(entries.size()==8,"eight distinct registered lodging assets")
	for entry in entries:
		var rotated: Dictionary = game.building_views.view(entry,Vector2.RIGHT)
		for i in 100:
			if not rotated.is_empty(): break
			await process_frame
			rotated=game.building_views.view(entry,Vector2.RIGHT)
		check(not rotated.is_empty() and rotated.image.get_used_rect().has_area(),entry.id+" real rotated directional view")
	var field := Rect2(0,0,root.size.x,game.dock.get_global_rect().position.y).grow(-16)
	game.origin+=field.get_center()-union.get_center(); game.refresh()
	for i in 8: await process_frame
	check(root.size==Vector2i(1440,900) and is_equal_approx(game.map_zoom,3.0),"actual viewport and player zoom cap")
	for b: Dictionary in city.buildings:
		var rect := opaque_rect(game,b)
		check(field.encloses(rect) and rect.size.x>150,"player-scale visible "+b.asset_id+" "+str(rect))
		var point := rect.get_center()
		for down: bool in [true, false]:
			var event := InputEventMouseButton.new()
			event.position=point; event.button_index=MOUSE_BUTTON_LEFT; event.pressed=down
			root.push_input(event,true)
		await process_frame
		check(game.selected==b.id, "native map press selects "+b.asset_id)
	game.selected=-1; game.refresh()
	check(city.buildings.size()==STREET.size(),"all requested review placements present")
	if not out.is_empty() and failures==0:
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(out)==OK,"native game capture saved")
	game.free(); await process_frame
	print("RESULT %d/%d lodging viewport checks passed" % [checks-failures,checks]); quit(1 if failures else 0)
