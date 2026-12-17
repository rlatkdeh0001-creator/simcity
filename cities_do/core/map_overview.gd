extends Node2D
## The overview has its own isometric transform. It never moves the gameplay camera.
const Terrain = preload("res://core/map_terrain.gd")
var view
var mask: Polygon2D
var marker := Node2D.new()
var area := Vector2.ZERO
var radius := -1.0
var revision := -1

func _init(game):
	view = game
	name = "MapOverview"
	hide()
	mask = Terrain.make_mask(self)
	marker.z_index = 10
	add_child(marker)
	marker.draw.connect(draw_camera)

func _process(_delta):
	if not visible: return
	if area != visible_area() or radius != view.city.unlock_radius_m or revision != view.city.road_topology_revision:
		layout()

func visible_area() -> Vector2:
	return Vector2(get_viewport_rect().size.x,view.dock.global_position.y)

func layout():
	area = visible_area()
	var city = view.city
	var cells := Vector2(city.width,city.height)
	var extent: Vector2 = view.tile*(cells.x+cells.y)
	var factor := maxf(.001,minf((area.x-64)/extent.x,(area.y-64)/extent.y))
	scale = Vector2.ONE*factor
	position = area/2 - view.world_renderer.iso(cells/2)*factor
	radius = city.unlock_radius_m
	revision = city.road_topology_revision
	Terrain.set_mask(mask,self)
	marker.position = -position/factor
	marker.scale = Vector2.ONE/factor
	marker.queue_redraw()
	queue_redraw()

func project(points: PackedVector2Array) -> PackedVector2Array:
	return view.world_renderer.project(points)

func screen(cell: Vector2) -> Vector2:
	return transform * view.world_renderer.iso(cell)

func camera_rect() -> Rect2:
	return Rect2(screen(view.world(Vector2.ZERO)),area*scale.x/view.map_zoom)

func draw_camera():
	var rect := camera_rect()
	marker.draw_rect(rect,Color("142b37"),false,5)
	marker.draw_rect(rect,Color("36b7ff"),false,2)

func _draw():
	var city = view.city
	var size := Vector2(city.width,city.height)
	draw_rect(Rect2(-position/scale,area/scale),Color("172432"))
	draw_colored_polygon(project([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]),view.world_renderer.TERRAIN)
	Terrain.draw_ground(self,self)
	Terrain.draw_overview(self,size)
	# Use the actual roads, including demolitions and player connections.
	for road in city.roads:
		var highway: bool = road.kind == "highway" and road.lanes > 1
		var path := project(road.points)
		var width := 3.0 if highway else 1.4
		draw_polyline(path,Color("24343c"),(width+1.5)/scale.x,true)
		draw_polyline(path,Color("f7deb0") if highway else Color("dae0da"),width/scale.x,true)
