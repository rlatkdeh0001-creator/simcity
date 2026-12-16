extends RefCounted
## Temporary flat cartographic colours, with no texture or resource simulation.
const Map = preload("res://core/city_map.gd")
const WATER := Color("518fa5")
const RESOURCE_COLORS := {"forest":Color("446c52"),"mine":Color("a89278"),"oil":Color("555758")}

static func draw_ground(canvas: CanvasItem, renderer, faded := false) -> void:
	var city = renderer.view.city
	var size := Vector2(city.width,city.height)
	if faded:
		for shore in Map.water_polygons(size):
			canvas.draw_colored_polygon(renderer.project(shore),Color("7d9298"))
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Map.data.seed)
	for ridge: Array in Map.data.ridges:
		var center := Vector2(ridge[0],ridge[1])*size
		var radius: float = ridge[2]*size.x
		var base := patch(rng,center,radius)
		canvas.draw_colored_polygon(renderer.project(base), Color("88866e"))
		for contour in [0.76,0.52,0.27]:
			var ring := PackedVector2Array()
			for p in base: ring.append(center.lerp(p,contour))
			canvas.draw_colored_polygon(renderer.project(ring),Color("c6bea2").lerp(Color("8c8a77"),contour))
	for kind: String in Map.data.resources:
		for row: Array in Map.data.resources[kind]:
			var center := Vector2(row[0],row[1])*size
			var radius: float = row[2]*size.x
			var color: Color = RESOURCE_COLORS[kind]
			canvas.draw_colored_polygon(renderer.project(patch(rng,center,radius)),color)
			for i in range(28):
				var point := center+Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*radius*.8
				var detail := patch(rng,point,radius*rng.randf_range(.05,.14))
				canvas.draw_colored_polygon(renderer.project(detail),color.lightened(rng.randf_range(.04,.18)))
	var shores := Map.water_polygons(size)
	# Bank under both bodies first so the mouth stays open at the confluence.
	for shore in shores:
		for border in Geometry2D.offset_polygon(shore,2.0):
			var bounds := PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)])
			for piece in Geometry2D.intersect_polygons(border,bounds):
				canvas.draw_colored_polygon(renderer.project(piece),Color("c3b998"))
	for shore in shores: canvas.draw_colored_polygon(renderer.project(shore),WATER)

static func patch(rng: RandomNumberGenerator,center: Vector2,radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(24):
		points.append(center + Vector2.from_angle(i*TAU/24)*radius*rng.randf_range(.76,1.0))
	return points

## Draw the lock over the entire world, not over HUD or construction feedback.
## Invert the isometric projection before the camera transform. An untextured
## Polygon2D has no UV channel on the compatibility renderer.
static func make_mask(renderer) -> Polygon2D:
	var layer := Polygon2D.new()
	layer.name = "LockedLand"
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	copy.z_index = 9
	copy.visible = renderer.view.city.map_id != 0
	renderer.add_child(copy)
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
		render_mode unshaded, blend_disabled;
		uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
		uniform float radius_cells;
		uniform vec2 tile;
		uniform vec2 center;
		varying vec2 offset_cells;
		void vertex() {
			vec2 axis = VERTEX / tile;
			offset_cells = 0.5*vec2(axis.y+axis.x,axis.y-axis.x) - center;
		}
		void fragment() {
			float d = length(offset_cells) - radius_cells;
			float px = d / max(length(vec2(dFdx(d),dFdy(d))),0.00001);
			if (px < -4.0) {discard;}
			vec3 dark = vec3(20.0,43.0,55.0)/255.0;
			vec3 rgb = textureLod(scene,SCREEN_UV,0.0).rgb;
			if (abs(px) < 2.0) {rgb = vec3(54.0,183.0,255.0)/255.0;}
			else if (px <= 4.0) {rgb = dark;}
			else {rgb = mix(rgb,dark,0.60);}
			COLOR = vec4(rgb,1.0);
		}"""
	var material := ShaderMaterial.new()
	material.shader = shader
	layer.material = material
	copy.add_child(layer)
	return layer

static func set_mask(layer: Polygon2D,renderer) -> void:
	var city = renderer.view.city
	layer.get_parent().visible = city.map_id != 0
	if city.map_id == 0: return
	var size := Vector2(city.width,city.height)
	var corners := PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)])
	layer.polygon = renderer.project(corners)
	layer.material.set_shader_parameter("tile",renderer.view.tile)
	layer.material.set_shader_parameter("center",size/2)
	layer.material.set_shader_parameter("radius_cells",city.unlock_radius_m/Map.data.cell_meters)
