extends SceneTree

const City = preload("res://core/city_model.gd")
const Fire = preload("res://core/service_fire.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
	return ok

func _initialize():
	_parcel_growth(false)
	_parcel_growth(true)
	_grid_growth()
	_neighbor_rebuild()
	_blocked_rebuild()
	_blocked_rebuild(Rect2i(2, 0, 2, 2), 0) # Entire burned home.
	_blocked_rebuild(Rect2i(3, 1, 1, 1), 0) # Far corner of the 2x2.
	_blocked_rebuild(Rect2i(5, 3, 1, 1), 2) # Far corner of the 4x4 only.
	_player_edits()
	print("F3_CLEANUP checks=", checks, " failures=", failures)
	quit(int(failures > 0))

func _parcel_growth(manual: bool):
	var city = City.new(60, 60, 42)
	city.population_enabled = false
	if not check(city.add_road(PackedVector2Array([Vector2(10,30), Vector2(42,30)])).ok, "parcel road"): return
	var frame: Dictionary = city.zoning_grid.frames.values()[0]
	# Develop two small homes before filling in the back half of the 4x4 lot.
	for u in [0, 2]:
		city.paint_zones(City.Parcels.polygon(frame, u, 0, 2), "residential")
		if not check(city.advance_development(2).size() == 1, "develop adjacent 2x2 home"): return
	city.paint_zones(City.Parcels.polygon(frame, 0, 0, 4), "residential")
	var survivor: Dictionary = city.buildings[0]
	var lost: Dictionary = city.buildings[1]
	var site: PackedVector2Array = city.footprint(lost)
	var queue: Array = city.service_events.state.rebuild
	Fire.burn(city, queue, lost)
	if not check(queue.size() == 1 and city.zoned_lot_matches(frame, 0, 0, 4, "residential"), "fully zoned site in cleanup"): return
	check(city.advance_development(2).is_empty(), "new construction waits for cleanup")
	survivor.score = city.config.score_threshold
	var mode := "manual" if manual else "automatic"
	var grew: bool = city.upgrade_chain(survivor.id).ok if manual else city._upgrade(survivor)
	check(grew and survivor.level == 2 and survivor.size == 2 and city.footprint(survivor) == City.Parcels.polygon(frame, 0, 0, 2), mode + " growth stays beside cleanup")
	Fire.rebuild(city, queue, Fire.Rules.data.fire.rebuild_seconds)
	var replacement: Dictionary = city.building_at(site[0].lerp(site[2], 0.5))
	check(queue.is_empty() and not replacement.is_empty() and replacement.id not in [lost.id, survivor.id] and replacement.level == 1 and city.footprint(replacement) == site, mode + " growth leaves the exact site for rebuilding")

func _grid_growth():
	var city = City.new(60, 60, 42)
	if not check(city.add_road(PackedVector2Array([Vector2(2,13.5), Vector2(50,13.5)])).ok, "grid road"): return
	var survivor: Dictionary = city.add_building(10, 10)
	var lost: Dictionary = city.add_building(12, 10)
	if not check(survivor.ok and lost.ok, "adjacent grid homes"): return
	var queue: Array = city.service_events.state.rebuild
	Fire.burn(city, queue, lost.building)
	var b: Dictionary = survivor.building
	check(city._upgrade(b) and b.size == 4 and b.x == 8, "grid growth takes the alternative 4x4 touching but not overlapping cleanup")

func _neighbor_rebuild():
	var city = City.new(60, 60, 42)
	if not check(city.add_road(PackedVector2Array([Vector2(10,30), Vector2(42,30)])).ok, "rebuild road"): return
	var frame: Dictionary = city.zoning_grid.frames.values()[0]
	var queue: Array = city.service_events.state.rebuild
	var duration: float = Fire.Rules.data.fire.rebuild_seconds
	var first: Dictionary = city.add_building_at(frame.origin + (frame.along + frame.outward) * 0.5)
	var second: Dictionary = city.add_building_at(frame.origin + frame.along * 2.5 + frame.outward * 0.5)
	if not check(first.ok and second.ok, "adjacent parcel homes"): return
	Fire.burn(city, queue, first.building)
	Fire.rebuild(city, queue, 1.0)
	Fire.burn(city, queue, second.building)
	Fire.rebuild(city, queue, duration - 1.0)
	check(queue.size() == 1 and city.buildings.size() == 1 and city.footprint(city.buildings[0]) == city.footprint(first.building), "earlier rebuild cannot claim the adjacent pending site")
	Fire.rebuild(city, queue, 1.0)
	check(queue.is_empty() and city.buildings.size() == 2, "both staggered rebuilds succeed")

func _blocked_rebuild(rezone := Rect2i(), expected_size := 4):
	var city = City.new(60, 60, 42)
	city.population_enabled = false
	if not check(city.add_road(PackedVector2Array([Vector2(10,30), Vector2(42,30)])).ok, "retry road"): return
	var frame: Dictionary = city.zoning_grid.frames.values()[0]
	city.paint_zones(City.Parcels.polygon(frame, 0, 0, 4), "residential")
	var lost: Dictionary = city.add_building_at(frame.origin + frame.along * 2.5 + frame.outward * 0.5)
	if not check(lost.ok and city.advance_development(2).size() == 1, "home and automatic neighbor"): return
	# Reproduce a pre-fix snapshot with the neighbor already occupying the burned site.
	var pending: Array = []
	Fire.burn(city, pending, lost.building)
	var neighbor: Dictionary = city.buildings[0]
	if not check(city._upgrade(neighbor) and neighbor.size == 4, "legacy overlapping upgrade"): return
	city.service_events.state.rebuild = pending
	Fire.rebuild(city, pending, Fire.Rules.data.fire.rebuild_seconds)
	check(pending.size() == 1 and pending[0].remaining > 0 and city.buildings == [neighbor], "failed placement keeps a saveable ticket without evicting the neighbor")
	city.demolish("building", neighbor.id)
	if rezone.has_area():
		var edit := City.Parcels.polygon(frame, rezone.position.x, rezone.position.y, rezone.size.x)
		city.paint_zones(edit, "")
		if not check(city.paint_zones(edit, "commercial").changed == rezone.get_area(), "commercial edit before retry"): return
	Fire.rebuild(city, pending, city.config.development_interval_seconds)
	if expected_size == 0:
		check(pending.is_empty() and city.buildings.is_empty(), "retry yields to commercial zoning inside 2x2: " + str(rezone))
	else:
		check(pending.is_empty() and city.buildings.size() == 1 and city.buildings[0].level == 1 and city.footprint(city.buildings[0]) == City.Parcels.polygon(frame, 2, 0, expected_size), "retry uses largest compatible footprint: " + str(rezone))

func _player_edits():
	var city = City.new(60, 60, 42)
	city.population_enabled = false
	if not check(city.add_road(PackedVector2Array([Vector2(10,30), Vector2(42,30)])).ok, "edit road"): return
	var frame: Dictionary = city.zoning_grid.frames.values()[0]
	var site := City.Parcels.polygon(frame, 0, 0, 2)
	var queue: Array = city.service_events.state.rebuild
	city.paint_zones(site, "residential")
	if not check(city.advance_development(2).size() == 1, "zoned home for player edit"): return
	Fire.burn(city, queue, city.buildings[0])
	city.paint_zones(site, "")
	city.paint_zones(site, "commercial")
	Fire.rebuild(city, queue, Fire.Rules.data.fire.rebuild_seconds)
	check(queue.is_empty() and city.buildings.is_empty(), "rezoning cancels the old rebuild")
	if not check(city.advance_development(2).size() == 1 and city.buildings[0].zone == "commercial", "new designation can develop"): return
	Fire.burn(city, queue, city.buildings[0])
	var edit: Dictionary = city.add_building_at(queue[0].point, "industrial")
	if not check(edit.ok, "explicit construction can override cleanup"): return
	Fire.rebuild(city, queue, Fire.Rules.data.fire.rebuild_seconds)
	check(queue.is_empty() and city.buildings == [edit.building], "rebuild yields to explicit construction")
