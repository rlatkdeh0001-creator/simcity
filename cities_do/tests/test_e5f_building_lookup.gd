extends SceneTree
## Drive main's actual CanvasItem redraw; count legacy model scans and observe the
## same input that chooses the outline. No renderer, worker or framebuffer needed.
const Main = preload("res://main.gd")
const Model = preload("res://core/city_model.gd")

class CountedCity extends Model:
	var scans := 0
	func find_building(id: int) -> Dictionary:
		scans += 1
		return super.find_building(id)

class Underground extends RefCounted:
	var underground := true
	func draw_preview(): pass

class View extends Main:
	var draws := 0
	var seen: Array[Dictionary] = []
	func _ready():
		set_process(false)
	func _draw():
		draws += 1
		super._draw()
	func building_visual(b: Dictionary) -> Dictionary:
		seen.append(b)
		return {} # Exercise the real lifted footprint and polyline.

var checks := 0
var failures := 0

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)

func row(id: int, x: int) -> Dictionary:
	return {"id":id, "x":x, "y":3, "size":2, "level":1, "zone":"residential", "asset_id":""}

func probe(view: View, id: int, expected: Dictionary, label: String):
	view.selected = id
	view.seen.clear()
	var draws := view.draws
	var scans: int = view.city.scans
	view.queue_redraw()
	await process_frame
	await process_frame
	check(view.draws > draws, label + ": actual redraw")
	check(view.city.scans == scans, label + ": no linear finder")
	var correct := view.seen.is_empty() if expected.is_empty() else not view.seen.is_empty()
	for b in view.seen:
		correct = correct and is_same(b, expected)
	check(correct, label + ": authoritative outline input")

func _initialize():
	run.call_deferred()

func run():
	var view := View.new()
	var city := CountedCity.new()
	view.city = city
	var first := row(77, 8)
	var duplicate_id := row(77, 2) # Painter order differs from array order.
	city.buildings.assign([first, duplicate_id])
	var lot := {"id":800, "public_asset_id":"test", "polygon":city.footprint(first)}
	city.public_facilities.lots.append(lot)
	view.building_draw_order() # Real geometry synchronization entry used by the renderer.
	root.add_child(view)
	await probe(view, -1, {}, "no selection")
	await probe(view, 77, first, "first matching private row")
	view.transit_view = Underground.new()
	await probe(view, 77, {}, "underground has no private selection outline")
	view.transit_view = null
	await probe(view, 800, {}, "public lot is not a private building")
	await probe(view, 999, {}, "absent ID")
	var replacement := first.duplicate(true)
	city.buildings[0] = replacement # Same signature: renderer need not request a new order.
	await probe(view, 77, replacement, "same-slot replacement without rebind")
	replacement.x = 21
	await probe(view, 77, replacement, "in-place geometry edit")
	var added := row(81, 11)
	city.buildings.append(added)
	view.building_draw_order()
	await probe(view, 81, added, "append")
	city.buildings.remove_at(0)
	view.building_draw_order()
	await probe(view, 77, duplicate_id, "first duplicate removed; survivor shifts")
	var incoming := row(82, 12)
	city.buildings.assign([incoming, duplicate_id]) # Removal + insertion, count unchanged.
	view.building_draw_order()
	await probe(view, 81, {}, "published removal")
	await probe(view, 82, incoming, "published upsert")
	var next_city := CountedCity.new()
	var moved := row(77, 30)
	next_city.buildings.assign([moved, row(83, 7)])
	view.city = next_city
	view.building_draw_order()
	await probe(view, 77, moved, "same-size city swap, shared ID at a different slot")
	await probe(view, 82, {}, "old city's ID")
	view.free()
	print("RESULT %d/%d E5f building lookup checks passed" % [checks-failures, checks])
	quit(1 if failures else 0)
