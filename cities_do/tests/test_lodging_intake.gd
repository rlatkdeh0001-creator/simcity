extends SceneTree

const City = preload("res://core/city_model.gd")
const Worker = preload("res://core/city_simulation_worker.gd")
# Requested identities and minimum stages, independent of the registration data.
const ROWS = [
	["small-2x2-inn-01", "inn", 2, 1], ["small-2x2-motel-01", "motel", 2, 1],
	["medium-2x2-motel-02", "motel", 2, 3], ["small-4x4-motel-03", "motel", 4, 1],
	["medium-4x4-motel-04", "motel", 4, 3], ["medium-4x4-hotel-01", "hotel", 4, 3],
	["large-4x4-hotel-02", "hotel", 4, 5], ["large-8x8-hotel-03", "hotel", 8, 5]
]
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok

func _initialize(): run.call_deferred()

func run():
	var city = City.new(140, 100, 42)
	city.population_enabled = false
	var half_width: float = City.RoadProfile.width_for("local", 4, city.config.road_width) / 2.0
	for y: float in [38.0 + half_width, 30.0 - half_width]:
		check(city.add_road(PackedVector2Array([Vector2(2,y),Vector2(120,y)]), "local", true, 4).ok, "valid opposing strips")
	for i in ROWS.size():
		var row: Array = ROWS[i]
		var id: String = row[0]
		var entry: Dictionary = city.catalog.get_asset(id)
		if not check(not entry.is_empty(), id + " is registered"): continue
		check(entry.zone == "commercial" and entry.get("lodging", false) and entry.get("lodging_type") == row[1], id + " lodging classification")
		check(entry.footprint == [row[2], row[2]] and entry.min_level == row[3] and city.catalog.appearance_density(entry) == city.catalog.target_density(row[3]), id + " authored lot and stage")
		var placed: Dictionary = city.place_catalog_building(id, 4+i*12, 38-row[2])
		check(placed.ok and placed.building.level == row[3] and city.front_direction(placed.building) == Vector2.DOWN, id + " legal road-facing authored placement")
		check(load(entry.texture) is Texture2D, id + " imported appearance")
		var packed = load(entry.model)
		if not check(packed is PackedScene, id + " imported directional model"): continue
		var model = packed.instantiate()
		root.add_child(model)
		var extent := AABB()
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var bounds: AABB = mesh.global_transform * mesh.get_aabb()
			extent = bounds if extent.size == Vector3.ZERO else extent.merge(bounds)
		check(extent.size.is_equal_approx(Vector3(row[2]*4, entry.height_m, row[2]*4)) and absf(extent.position.y) < .001, id + " model fits authored lot in metres")
		var front = model.find_child("RoadFront_BlenderMinusY", true, false)
		check(front != null and is_equal_approx(front.global_position.z, row[2]*2.0) and model.find_child("Lettering*", true, false) != null, id + " source frontage and sign meshes")
		model.free()
	for size in [2,4,8]:
		for level in range(1,6):
			var candidates: Array = city.catalog.eligible({"zone":"commercial", "size":size, "level":level})
			check(candidates.size() == 2 and candidates.all(func(id): return not city.catalog.get_asset(id).get("lodging", false)), "ordinary commercial pool unchanged %d/%d" % [size,level])
	check(not city.catalog.get_asset("large-2x2-boutique-hotel-02").get("lodging", false), "prior boutique facade not reclassified")
	check(city.catalog.get_asset("large-2x2-boutique-hotel-02").id in city.catalog.eligible({"zone":"commercial", "size":2, "level":5}), "original boutique stays eligible")
	var policy_path := "res://core/lodging_selection.json"
	if check(FileAccess.file_exists(policy_path), "dormant tourism selection proportion has a data definition"):
		var policy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(policy_path))
		check(policy.requires == "positive_tourism_demand" and policy.selection_ratio > 0 and policy.selection_ratio <= 1, "proposed proportion is conditional, not an ordinary development weight")
	var valid: Dictionary = {"zone":"commercial", "size":2, "level":2, "asset_id":"small-2x2-inn-01"}
	var rng_state: int = city.appearance_rng.state
	city.catalog.assign(valid, city.appearance_rng)
	check(valid.asset_id == "small-2x2-inn-01" and city.appearance_rng.state == rng_state, "existing compatible lodging keeps its appearance without drawing a new facade")
	valid.level = 3
	city.catalog.assign(valid, city.appearance_rng)
	check(valid.asset_id in city.catalog.eligible(valid) and city.catalog.get_asset(valid.asset_id).density == "medium", "no new lodging when density changes without tourism")
	check_legacy_and_growth(city)
	print("RESULT %d/%d lodging intake checks passed" % [checks-failures, checks])
	quit(1 if failures else 0)

func check_legacy_and_growth(authored):
	var restored = Worker.new()
	var pin: Dictionary = Worker.capture(authored)
	check(restored.boot(pin).ok and restored.city.buildings == authored.buildings, "worker checkpoint preserves eight requested asset IDs and footprints")
	var city = City.new(100, 100, 42)
	city.population_enabled = false
	var half_width: float = City.RoadProfile.width_for("local",4,city.config.road_width)/2.0
	city.add_road(PackedVector2Array([Vector2(2,38+half_width),Vector2(90,38+half_width)]), "local", true, 4)
	city.paint_zones(PackedVector2Array([Vector2(4,34),Vector2(8,34),Vector2(8,38),Vector2(4,38)]), "commercial")
	var built: Array = city.advance_development(city.config.development_interval_seconds)
	if not check(built.size() == 1 and built[0].level == 1 and built[0].size == 4 and not city.catalog.get_asset(built[0].asset_id).get("lodging", false), "actual 4x4 commercial zoning develops an ordinary commercial lot"): return
	var legacy: Dictionary = Worker.capture(city)
	# The pre-P6 checkpoint had only catalog.entries, with the previous IDs.
	legacy.model.values.catalog.values.erase("lodging_by_id")
	var old = Worker.new()
	if not check(old.boot(legacy).ok and old.city.buildings == city.buildings, "pre-P6 worker save boots without rewriting ordinary assets"): return
	check(not old.city.catalog.get_asset("small-2x2-inn-01").is_empty(), "old checkpoint still resolves the installed lodging registry")
	for level in range(2,6):
		for model in [city, old.city]:
			var b: Dictionary = model.buildings[0]
			b.score = model.config.score_threshold
			var result: Dictionary = model.upgrade_chain(b.id)
			check(result.ok and b.level == level and b.size == 4 and not model.catalog.get_asset(b.asset_id).get("lodging", false), "ordinary commercial growth at stage %d without lodging" % level)
		check(city.buildings == old.city.buildings and city.appearance_rng.state == old.city.appearance_rng.state and city.rng.state == old.city.rng.state and city.funds == old.city.funds, "restored city continues deterministic free commercial growth at stage %d" % level)
