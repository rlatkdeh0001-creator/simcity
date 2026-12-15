extends SceneTree
## Approved backface models. Independent of both the catalog and the import cache.
const Buildings = preload("res://core/building_catalog.gd")
const Facilities = preload("res://core/public_facilities.gd")
const SIDEWALL_V3 := [
	"small-fire-station",
	"small-police-station",
	"small-4x4-logistics-01",
	"small-4x4-metalshop-02",
]
# ID, registration family, cells X/Z, audited top and minimum Y in metres.
# Lodging audit exports use source coordinates, unlike the bottom-zero game exports.
const ROWS := [
	["elementary-school", "education", 4, 4, 5.8700, -0.1200],
	["fire-station", "emergency", 6, 6, 10.0700, 0.0],
	["high-school", "education", 4, 4, 8.5700, -0.1200],
	["medical-hospital", "medical", 6, 6, 13.5000, -0.1200],
	["medical-large-hospital", "medical", 8, 8, 23.8775, -0.1200],
	["police-station", "emergency", 6, 6, 10.2700, 0.0],
	["regional-fire-station", "emergency", 8, 8, 22.1200, 0.0],
	["regional-police-station", "emergency", 8, 8, 22.4750, 0.0],
	["technical-college", "education", 8, 8, 8.5700, -0.1200],
	["university", "education", 8, 8, 8.5700, -0.1200],
	["large-2x2-boutique-hotel-02", "growth", 2, 2, 31.6900, 0.0],
	["large-2x2-slim-office-01", "growth", 2, 2, 25.5900, 0.0],
	["large-4x4-department-07", "registered", 4, 4, 27.2700, 0.0],
	["large-4x4-office-nova-08", "registered", 4, 4, 30.8500, 0.0],
	["large-8x8-grand-department-09", "registered", 8, 8, 30.2200, 0.0],
	["large-8x8-twin-central-10", "registered", 8, 8, 45.2700, 0.0],
	["medium-2x2-cafe-building-02", "growth", 2, 2, 16.4400, 0.0],
	["medium-2x2-neighborhood-01", "growth", 2, 2, 13.3900, 0.0],
	["medium-4x4-brick-services-06", "registered", 4, 4, 13.8700, 0.0],
	["medium-4x4-office-retail-05", "registered", 4, 4, 13.4000, 0.0],
	["large-4x4-chemical-06", "registered", 4, 4, 10.2600, 0.0],
	["large-4x4-pharma-05", "registered", 4, 4, 15.4950, 0.0],
	["large-8x8-chemical-complex-08", "registered", 8, 8, 17.7100, 0.0],
	["medium-2x2-bakery-01", "growth", 2, 2, 8.4200, 0.0],
	["medium-2x2-electronics-02", "growth", 2, 2, 10.6300, 0.0],
	["medium-4x4-circuitworks-04", "registered", 4, 4, 11.9300, 0.0],
	["large-2x2-pencil-tower-02", "growth", 2, 2, 39.3400, 0.0],
	["large-2x2-slim-tower-01", "growth", 2, 2, 33.2400, 0.0],
	["medium-2x2-corner-villa-02", "growth", 2, 2, 21.0400, 0.0],
	["medium-2x2-multiplex-01", "growth", 2, 2, 17.9900, 0.0],
	["medical-clinic", "medical", 4, 4, 5.7807, -0.1200],
	["small-fire-station", "emergency", 4, 4, 5.9850, 0.0],
	["small-police-station", "emergency", 4, 4, 4.9950, 0.0],
	["small-4x4-cafe-diner-04", "registered", 4, 4, 7.3200, 0.0],
	["small-2x2-metalworks-01", "registered", 2, 2, 5.1800, 0.0],
	["small-4x4-logistics-01", "growth", 4, 4, 5.5300, 0.0],
	["small-4x4-metalshop-02", "growth", 4, 4, 5.6450, 0.0],
	["central-station", "landmark", 8, 16, 11.7797, 0.0],
	["world-expo", "landmark", 8, 8, 13.1778, 0.0],
	["large-4x4-hotel-02", "lodging", 4, 4, 41.6300, -0.1200],
	["large-8x8-hotel-03", "lodging", 8, 8, 49.7900, -0.1200],
	["medium-2x2-motel-02", "lodging", 2, 2, 19.9300, -0.1200],
	["medium-4x4-hotel-01", "lodging", 4, 4, 19.2900, -0.1200],
	["small-2x2-motel-01", "lodging", 2, 2, 6.6700, -0.1200],
	["small-4x4-motel-03", "lodging", 4, 4, 6.4900, -0.1200],
	["power-coal", "power", 8, 8, 29.4700, -1.8300],
	["power-hydro", "power", 15, 8, 9.7700, 0.0],
	["power-oil", "power", 8, 8, 25.4700, 0.0],
	["waste-incinerator", "waste", 8, 8, 22.8075, 0.0],
	["waste-recycling-center", "waste", 8, 8, 7.5600, 0.0],
]

var checks := 0
var failures := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok

func read_doc(path: String) -> Dictionary:
	if not check(FileAccess.file_exists(path), path + " exists"): return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if check(data is Dictionary, path + " valid JSON") else {}

func unique(rows: Array, id: String, label: String) -> Dictionary:
	var found := rows.filter(func(item): return item.id == id)
	return found[0] if check(found.size() == 1, id + " unique in " + label) else {}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var buildings := Buildings.new()
	var facilities := Facilities.new(self)
	var services: Array = read_doc("res://assets/services/catalog.json").get("facilities", [])
	var landmarks: Array = read_doc("res://assets/landmarks/catalog.json").get("facilities", [])
	var registered: Array = read_doc("res://assets/registered_30.json").get("assets", [])
	var growth: Array = read_doc("res://assets/growth_14.json").get("assets", [])
	var slots: Array = read_doc("res://assets/services/pending_slots.json").get("slots", [])
	var seen := {}
	for row: Array in ROWS:
		var id: String = row[0]
		var family: String = row[1]
		var private_lot := family in ["registered", "growth", "lodging"]
		var folder := "buildings" if private_lot else ("landmarks" if family == "landmark" else "services")
		var base := "res://assets/" + folder + "/"
		var stem := base + ("models/" if private_lot else "") + id
		var path := stem + ("-v3.glb" if id in SIDEWALL_V3 else "-v2.glb")
		seen[id] = true
		var entry: Dictionary
		if private_lot:
			entry = unique(buildings.all_appearances(), id, "building appearances")
			check(buildings.get_asset(id) == entry and not facilities.entries.has(id), id + " private lookup")
			check(buildings.lodging_by_id.has(id) == (family == "lodging"), id + " lodging registry")
			check(entry.get("growth_enabled") == (family != "lodging") and entry.get("lodging", false) == (family == "lodging"), id + " growth eligibility")
			check(entry.get("footprint") == [row[2], row[3]], id + " footprint")
		else:
			entry = unique(landmarks if family == "landmark" else services, id, folder)
			check(buildings.get_asset(id).is_empty(), id + " outside private catalog")
			check(entry.get("width") == row[2] and entry.get("depth") == row[3], id + " presentation dimensions")
			if family != "landmark":
				check(entry.get("group") == family and entry.get("simulation_enabled") == false and entry.get("status") == "asset_preview_only", id + " service role")
			if id == "power-hydro":
				check(not facilities.entries.has(id) and entry.get("fixed_footprint") == false and entry.has("footprint_cells") and entry.footprint_cells == null, "hydro remains parametric and inspection only")
			else:
				var live: Dictionary = facilities.entries.get(id, {})
				var engine := family if family in ["power", "landmark"] else "none"
				check(live.get("model") == path and live.get("engine") == engine, id + " public loader and role")
		if not check(entry.get("model") == path, id + " primary model path"): continue
		var image := base + id + ".png"
		check(entry.get("texture" if private_lot else "preview") == image and FileAccess.file_exists(image), id + " original PNG path")
		if family in ["growth", "registered", "power", "waste", "emergency"]:
			var spec_path := base + "specs/" + id + ".json"
			var spec := read_doc(spec_path)
			check(spec.get("id") == id and spec.get("model") == path, id + " standalone spec")
			if family == "emergency":
				check(slots.filter(func(slot): return slot.status == "ready" and slot.asset == spec_path).size() == 1, id + " ready slot")
				if id == "regional-police-station":
					check(entry.get("ground_offset_m") == 1.475 and spec.get("ground_offset_m") == 1.475, "headquarters offset already baked once")
			else:
				var mirror := unique(growth if family == "growth" else registered, id, "aggregate registry")
				check(entry.get("spec") == spec_path and mirror.get("spec") == spec_path and mirror == spec, id + " aggregate and standalone agree")
				check(spec.get("simulation_enabled") == false and spec.get("growth_enabled") == (family == "growth"), id + " standalone flags independent of live growth")
		var marker := str(entry.get("front_marker", ""))
		if family == "growth": marker = "GrowthFrontage"
		if family == "lodging": marker = "RoadFront_BlenderMinusY"
		var previous_nodes := {}
		var updated_nodes := {}
		var original := bounds_for(stem + ".glb", marker, row[3], previous_nodes)
		var current := bounds_for(path, marker, row[3], updated_nodes)
		if id in SIDEWALL_V3:
			var v2 := bounds_for(stem + "-v2.glb", marker, row[3], {})
			check(current == v2, id + " unchanged v2 bounds and datum")
		if family == "lodging":
			check(not entry.has("render_height_offset_m") and current.position.y == 0.0 and current == original, id + " exact lodging datum and envelope without render correction")
			check(not previous_nodes.is_empty(), id + " imported original lodging nodes")
			for key: NodePath in previous_nodes:
				check(updated_nodes.has(key) and updated_nodes[key] == previous_nodes[key], id + " unchanged transform: " + str(key))
		check(current.position.distance_to(original.position) < 0.005 and current.size.distance_to(original.size) < 0.005, id + " original transformed bounds")
		var shift := 0.12 if family == "lodging" else 0.0
		check(absf(current.position.y - (row[5] + shift)) < 0.005 and absf(current.end.y - (row[4] + shift)) < 0.005, id + " measured bottom and top: " + str(current))
	check(seen.size() == 50 and ROWS.size() == 50, "all approved IDs exactly once")
	print("RESULT %d/%d rotation backface catalog checks passed" % [checks - failures, checks])
	quit(1 if failures else 0)

func bounds_for(path: String, marker: String, depth: int, lodging_nodes: Dictionary) -> AABB:
	if not check(ResourceLoader.exists(path), path + " is imported"): return AABB()
	var packed := ResourceLoader.load(path) as PackedScene
	if not check(packed != null and packed.resource_path == path, path + " PackedScene path"): return AABB()
	var model := packed.instantiate()
	root.add_child(model)
	if marker == "RoadFront_BlenderMinusY":
		for node: Node3D in model.find_children("*", "Node3D", true, false):
			lodging_nodes[model.get_path_to(node)] = node.global_transform
	if not marker.is_empty():
		var front := model.find_child(marker, true, false) as Node3D
		check(front != null and absf(front.global_position.z - depth * 2.0) < 0.01, path + " retained +Z frontage marker (not proof of a door)")
	var extent := AABB()
	var first := true
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		extent = box if first else extent.merge(box)
		first = false
	check(not first and extent.position.is_finite() and extent.size.is_finite() and extent.has_volume(), path + " finite 3D geometry")
	model.free()
	return extent
