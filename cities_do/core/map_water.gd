extends Node2D
## Retained, world-aligned water. Geometry is in 4 m cells; camera changes only
## transform the parent. The city still uses the unmodified admission polygons.
const Map = preload("res://core/city_map.gd")
const Terrain = preload("res://core/map_terrain.gd")
const ROOT := "res://assets/terrain/"
const FILES := {
	"shallow_tile":"water-surface-01/water_shallow.png",
	"deep_tile":"water-surface-01/water_deep.png",
	"river_strip":"shore-river-02/bank_river.png",
	"coast_strip":"shore-coast-01/bank_coast.png"
}
const WATER_SHADER := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D shallow_tile : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D deep_tile : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D river_strip : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D coast_strip : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 shallow_mean : source_color;
uniform vec4 deep_mean : source_color;
uniform bool muted;
uniform bool distant;
void fragment() {
	float weight = COLOR.r;
	vec4 c;
	if (COLOR.g > 0.5) {
		// Same physical V on both strips, with the 32 px shore at 0.5 cells.
		vec4 river = texture(river_strip,vec2(UV.x/8.0, min(UV.y/3.0,0.999)));
		vec4 coast = texture(coast_strip,vec2(UV.x/16.0,UV.y/6.0));
		river.a *= 1.0-step(3.0,UV.y);
		c = mix(river,coast,weight);
		if (distant) { c.a=0.0; }
	} else if (distant || muted) {
		c = mix(shallow_mean,deep_mean,weight);
	} else {
		c = mix(texture(shallow_tile,UV),texture(deep_tile,UV),weight);
	}
	if (muted) { c.rgb=mix(c.rgb,vec3(0.61),0.68); }
	COLOR=c;
}"""
var area := Vector2.ZERO
var quays := []
var strips := Node2D.new()
var boundary := []
var tile := Vector2.ZERO

func _init():
	add_child(strips)

func load_tiles():
	var shader := Shader.new()
	shader.code = WATER_SHADER
	var water := ShaderMaterial.new()
	water.shader = shader
	for key in FILES:
		var image := Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(ROOT+FILES[key])) != OK:
			push_error("Invalid water texture: "+FILES[key]); return
		image.generate_mipmaps()
		water.set_shader_parameter(key,ImageTexture.create_from_image(image))
	water.set_shader_parameter("shallow_mean",Terrain.SHALLOW)
	water.set_shader_parameter("deep_mean",Terrain.DEEP)
	material = water
	strips.use_parent_material = true

func mode(zoom:float, faded:bool):
	if material == null: return
	material.set_shader_parameter("distant",zoom<=.15)
	material.set_shader_parameter("muted",faded)
	strips.visible = zoom>.15

func sync(renderer, lots:Array):
	var city = renderer.view.city
	visible = city.map_id!=0
	if not visible: return
	var size := Vector2(city.width,city.height)
	var docks := []
	for lot in lots:
		if lot.get("engine") in ["water","sewage"]: docks.append(lot.polygon.duplicate())
	var rebuild:bool = size!=area or tile!=renderer.view.tile
	if rebuild:
		if material == null: load_tiles()
		area = size
		tile = renderer.view.tile
		for node in get_children():
			if node!=strips: node.free()
		var shapes := Map.water_polygons(area)
		build_surface(Geometry2D.merge_polygons(shapes[0],shapes[1])[0],shapes[1])
		move_child(strips,-1)
		mode(renderer.view.map_zoom,renderer.terrain_faded)
	if rebuild or quays!=docks:
		quays = docks
		for node in strips.get_children(): node.free()
		for path in boundary: build_bank(path)

# Use world-space triangulation; projected skinny sections lose winding precision.
func mesh_piece(parent:Node2D, points:PackedVector2Array, uv:PackedVector2Array, colors:PackedColorArray, indices:PackedInt32Array):
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	var vertices := PackedVector2Array()
	for p in points: vertices.append(Vector2(p.x-p.y,p.x+p.y)*tile)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_INDEX] = indices
	var part := MeshInstance2D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	part.mesh = mesh
	part.use_parent_material = true
	parent.add_child(part)

func fill(points:PackedVector2Array, depth:float):
	var colors := PackedColorArray()
	colors.resize(points.size()); colors.fill(Color(depth,0,0))
	mesh_piece(self,points,Transform2D.IDENTITY.scaled(Vector2.ONE/16)*points,colors,Geometry2D.triangulate_polygon(points))

func outer(a:Vector2,b:Vector2) -> bool:
	return (a.x==b.x and a.x in [0.0,area.x]) or (a.y==b.y and a.y in [0.0,area.y])

func coast_segment(mid:Vector2, sea:PackedVector2Array) -> bool:
	for i in range(1,sea.size()-2):
		if Geometry2D.get_closest_point_to_segment(mid,sea[i-1],sea[i]).distance_to(mid)<.002: return true
	return false

# Store cross-sections (position, inward normal, coast fraction) along the
# actual outside edge of the union, never along the submerged end of the river.
func build_surface(outline:PackedVector2Array,sea:PackedVector2Array):
	if Geometry2D.is_polygon_clockwise(outline): outline.reverse()
	while not outer(outline[-1],outline[0]): outline.append(outline[0]); outline.remove_at(0)
	boundary.clear()
	var path := []
	var contour := PackedVector2Array()
	var count := outline.size()
	for i in count:
		var a := outline[i-1]
		var p := outline[i]
		var b := outline[(i+1)%count]
		var start := outer(a,p)
		var end := outer(p,b)
		var incoming := float(coast_segment((a+p)/2,sea))
		var outgoing := float(coast_segment((b+p)/2,sea))
		if start or end:
			contour.append(p)
			if start and end: continue
			var direction := p.direction_to(b) if start else a.direction_to(p)
			var normal := Vector2.DOWN/direction.x
			path.append([p,normal,outgoing if start else incoming])
			if end: boundary.append(path); path=[]
			continue
		var t := a.direction_to(p)
		var turn := t.angle_to(p.direction_to(b))
		# Keep the inside edge of each arc at least 16 m / 32 m in radius.
		var radius := 13.5 if incoming+outgoing>0 else 6.5
		var offset := radius*tan(absf(turn)/2)
		var first := p-t*offset
		var center := first+t.rotated(PI/2)*signf(turn)*radius
		var steps := maxi(1,ceili(absf(turn)*radius))
		for j in steps+1:
			var angle := turn*j/steps
			var point := center+(first-center).rotated(angle)
			var coast := incoming
			if incoming!=outgoing:
				coast = lerpf(incoming,outgoing,clampf(.5+(absf(angle)-absf(turn)/2)*radius/8,0,1))
			path.append([point,t.rotated(angle+PI/2),coast])
			contour.append(point)
	fill(contour,0)
	# Only the land-facing coast contributes depth. Never inset the three map edges.
	var deep := PackedVector2Array()
	var previous := Vector2.ZERO
	for i in sea.size()-2:
		var p := sea[i]
		var axis := Vector2.DOWN
		if i==0 or i==sea.size()-3:
			var other := sea[1] if i==0 else sea[i-1]
			axis /= absf(p.direction_to(other).x)
		else:
			var left := sea[i-1].direction_to(p).rotated(PI/2)
			var right := p.direction_to(sea[i+1]).rotated(PI/2)
			axis = (left+right)/(1+left.dot(right))
		var near := p+axis*8
		var far := p+axis*24
		if i>0:
			var quad := PackedVector2Array([previous,near,far,deep[-1]])
			mesh_piece(self,quad,Transform2D.IDENTITY.scaled(Vector2.ONE/16)*quad,[Color.BLACK,Color.BLACK,Color.RED,Color.RED],[0,1,2,0,2,3])
		deep.append(far)
		previous = near
	deep.append(sea[-2]); deep.append(sea[-1])
	fill(deep,1)

func build_bank(path:Array):
	var u := 0.0
	for i in range(1,path.size()):
		var a:Array = path[i-1]
		var b:Array = path[i]
		var length:float = a[0].distance_to(b[0])
		var cuts := [0.0,1.0]
		var gaps := []
		for lot:PackedVector2Array in quays:
			for j in lot.size():
				var l := lot[j-1]; var r := lot[j]
				if l.distance_to(Geometry2D.get_closest_point_to_segment(l,a[0],b[0]))>.002: continue
				if r.distance_to(Geometry2D.get_closest_point_to_segment(r,a[0],b[0]))>.002: continue
				var x := l.distance_to(a[0])/length; var y := r.distance_to(a[0])/length
				cuts.append(x); cuts.append(y); gaps.append(Vector2(minf(x,y),maxf(x,y)))
		cuts.sort()
		for j in range(1,cuts.size()):
			var mid:float = (cuts[j-1]+cuts[j])/2
			if cuts[j]==cuts[j-1] or gaps.any(func(g):return mid>g.x and mid<g.y): continue
			var poly := PackedVector2Array(); var uv := PackedVector2Array(); var colors := PackedColorArray()
			for t:float in [cuts[j-1],cuts[j]]:
				var weight := lerpf(a[2],b[2],t)
				var p:Vector2 = a[0].lerp(b[0],t)
				var normal:Vector2 = a[1].lerp(b[1],t)
				for v:float in [0.0,3.0+3.0*weight]:
					poly.append(p+normal*(v-.5))
					uv.append(Vector2(u+length*t,v)); colors.append(Color(weight,1,0))
			mesh_piece(strips,poly,uv,colors,[0,1,2,2,1,3])
		u += length
