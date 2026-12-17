extends Node2D
## Screen-space overlay outside the retained world's building visibility cutoff.
const BG := Color("142b37")
const INK := Color("edf4f5")
const BLUE := Color("36b7ff")
const RED := Color("d63a2f")
const GLYPHS := {"fire": "fire", "crime": "police", "illness": "health", "corpse": "coffin", "waste": "environment"}

var view
var icons := {}
var items: Array[Dictionary] = []
var _markers: Array = []
var _lots: Array = []
var _camera: Array = []

func _init(hud):
	view = hud
	z_index = 20
	for kind in GLYPHS:
		icons[kind] = view.icon(GLYPHS[kind], INK)

func _process(_delta: float):
	# Runs after keyboard pan and the retained renderer's camera update.
	sync(view.city.service_events.markers)

func sync(markers: Array):
	if markers.is_empty():
		if not _markers.is_empty():
			_markers.clear()
			_lots = []
			items.clear()
			queue_redraw()
		return
	# The retained renderer replaces its signature when lot geometry changes.
	# The incident array, in contrast, may be edited in place.
	var camera := [view.origin, view.map_zoom, view.tile]
	var lots: Array = view.world_renderer.building_signature
	var changed := markers != _markers
	if not changed and camera == _camera and is_same(lots, _lots):
		return
	_camera = camera
	_lots = lots
	if changed:
		_markers = markers.duplicate(true)
	items.clear()
	var close: bool = view.map_zoom >= 1.0
	var size := Vector2.ONE * (48 if close else 16)
	# Center simultaneous kinds side by side on the same roof.
	var offsets := {}
	for event in markers:
		offsets[event.building_id] = offsets.get(event.building_id, 0.5) - 0.5
	for event in markers:
		var b: Dictionary = view.event_building(event.building_id)
		if b.is_empty() or not icons.has(event.kind):
			continue
		var center: Vector2 = view.city.Parcels.bounds(view.city.footprint(b)).get_center()
		var roof: Vector2 = view.screen(center) + Vector2.UP * view.visual_lift(b) * view.map_zoom
		roof.x += offsets[event.building_id] * (size.x + 2)
		offsets[event.building_id] += 1
		items.append({"rect": Rect2(roof.round() - size * 0.5, size),
			"color": RED if event.kind == "fire" else BLUE,
			"icon": icons[event.kind] if close else null})
	queue_redraw()

func _draw():
	for item in items:
		var center: Vector2 = item.rect.get_center()
		if item.icon == null:
			draw_circle(center, 8, INK)
			draw_circle(center, 7, item.color)
		else:
			draw_circle(center, 24, INK if item.color == RED else BLUE)
			draw_circle(center, 21, RED if item.color == RED else BG)
			draw_texture_rect(item.icon, item.rect.grow(-10), false)