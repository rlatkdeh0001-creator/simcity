extends RefCounted
## Normalized shore polygons are the common source for rendering and admission.
## The resource is read-only, including on the detached simulation thread.
const Geometry = preload("res://core/road_geometry.gd")
const Height = preload("res://core/road_height.gd")
const LOCKED := "아직 해금되지 않은 지역입니다"
const WATER := "물 위에는 다리만 놓을 수 있습니다"
static var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://maps/estuary.json"))
static var shores := [_polygon(data.river), _polygon(data.sea)]

static func _polygon(rows: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for row in rows: points.append(Vector2(row[0],row[1]))
	return points

static func radius(residents: int) -> float:
	var config: Dictionary = data.unlock
	return config.initial_m + config.growth_m * clampf(float(residents)/config.population,0,1)

static func start(size: Vector2) -> Vector2:
	return size/2 - Vector2(0,(data.highway.offset_m-data.camera.toward_center_m)/data.cell_meters)

static func water_polygons(size: Vector2) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for shore: PackedVector2Array in shores:
		result.append(Transform2D.IDENTITY.scaled(size) * shore)
	return result

static func access(city, points: PackedVector2Array, allow_water: bool = false) -> String:
	if city.map_id == 0: return ""
	var size := Vector2(city.width,city.height)
	for p in points:
		if not p.is_finite() or p.distance_to(size/2)*data.cell_meters > city.unlock_radius_m+0.001: return LOCKED
	if allow_water or points.is_empty(): return ""
	for shore in water_polygons(size):
		if Geometry2D.is_point_in_polygon(points[0],shore): return WATER
		if points.size() == 2 and not Geometry2D.intersect_polyline_with_polygon(points,shore).is_empty(): return WATER
		if points.size() > 2 and not Geometry2D.intersect_polygons(points,shore).is_empty(): return WATER
	return ""

static func road_error(city,road: Dictionary) -> String:
	if city.map_id == 0: return ""
	# Check each span with its own height profile. A raised tail does not
	# authorize a ground crossing elsewhere in the stroke, or vice versa.
	var waters := water_polygons(Vector2(city.width,city.height))
	for i in range(1,road.points.size()):
		var part := Height.segment(road,i)
		for ribbon in Geometry.ribbons(part.points,road.width):
			var error := span_error(city,part,ribbon,waters)
			if not error.is_empty(): return error
	return ""

static func span_error(city, part: Dictionary, ribbon: PackedVector2Array, waters: Array) -> String:
	var error := access(city,ribbon,true)
	if not error.is_empty(): return error
	for water in waters:
		for overlap in Geometry2D.intersect_polygons(ribbon,water):
			for point in overlap:
				var clearance := Height.height_at(part,point)
				if Height.retaining_section(clearance,clearance): return WATER
	return ""
