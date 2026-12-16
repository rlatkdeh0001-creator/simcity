extends VBoxContainer
## Wall-clock presentation only. The city owns the bounded feed; never consume it.
const Marks = preload("res://core/event_markers.gd")
const LINE := Color("38515e")
const TITLES := {"fire": "화재 발생", "crime": "범죄 발생", "illness": "환자 발생",
	"corpse": "화장 대기", "burnout": "건물 소실", "shortage": "화장터 부족"}
const DISPLAY_MS := 8000
const MERGE_MS := 10000
const MAX_ROWS := 4

var view
var last_id := -1
var recent := {}
var waiting: Array[Dictionary] = []
var icons: Dictionary

func _init(hud):
	view = hud
	icons = hud.event_markers.icons.duplicate()
	icons.burnout = hud.icon("build", Marks.INK)
	icons.shortage = icons.corpse
	name = "EventNotices"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -300
	offset_right = 300
	offset_top = 16
	offset_bottom = 16
	hide()

func reset():
	last_id = -1
	recent.clear()
	waiting.clear()
	for row in get_children():
		row.free()
	hide()

func sync(history: Array, now: int):
	var has_new: bool = not history.is_empty() and history.back().id > last_id
	if not has_new and get_child_count() == 0:
		return
	for row in get_children():
		var group: Dictionary = row.get_meta("group")
		if now >= group.expires:
			group.row = null
			row.free()
		else:
			row.get_node("Locate").visible = not view.event_building(group.building_id).is_empty()
	while get_child_count() < MAX_ROWS and not waiting.is_empty():
		_show_group(waiting.pop_front(), now)
	if has_new:
		for notice in history:
			if notice.id <= last_id:
				continue
			last_id = notice.id
			_accept(notice, now)
	visible = get_child_count() > 0
	if visible:
		var top := get_child(0)
		top.get_node("Time").show()
		top.get_node("Time").size.x = roundf(588.0 * (top.get_meta("group").expires - now) / DISPLAY_MS)

func _accept(notice: Dictionary, now: int):
	var kind: String = notice.kind
	if not TITLES.has(kind):
		return
	# Remember counts for the two seconds after the row leaves the screen.
	var group: Dictionary = recent.get(kind, {})
	if group.is_empty() or now - group.at > MERGE_MS:
		group = {"kind": kind, "count": 0, "row": null, "queued": false}
		recent[kind] = group
	group.count += 1
	group.at = now
	group.building_id = notice.building_id
	if group.queued:
		return
	if group.row == null and get_child_count() == MAX_ROWS:
		group.queued = true
		waiting.append(group)
	else:
		_show_group(group, now)

func _show_group(group: Dictionary, now: int):
	group.queued = false
	group.expires = now + DISPLAY_MS
	if get_child_count() > 0:
		get_child(0).get_node("Time").hide()
	if group.row == null:
		group.row = _make_row(group.kind)
		group.row.set_meta("group", group)
		add_child(group.row)
	move_child(group.row, 0)
	group.row.get_node("Locate").visible = not view.event_building(group.building_id).is_empty()
	group.row.get_node("Content/Count").text = "×%d" % group.count if group.count > 1 else ""

func _box(border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Marks.BG
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(7)
	return box

func _bar(row: Panel, key: String, rect: Rect2, color: Color):
	var bar := ColorRect.new()
	bar.name = key
	bar.color = color
	bar.position = rect.position
	bar.size = rect.size
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)

func _make_row(kind: String) -> Panel:
	var row := Panel.new()
	row.custom_minimum_size = Vector2(600, 56)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_force_pass_scroll_events = false
	row.add_theme_stylebox_override("panel", _box(LINE))
	var alert := kind in ["fire", "burnout", "shortage"]
	_bar(row, "Stripe", Rect2(2, 2, 8, 52), Marks.RED if alert else Marks.BLUE)
	_bar(row, "Time", Rect2(10, 50, 588, 4), Marks.BLUE)
	var content := HBoxContainer.new()
	content.name = "Content"
	content.position = Vector2(22, 0)
	content.size = Vector2(500, 56)
	content.add_theme_constant_override("separation", 12)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(content)
	var glyph := TextureRect.new()
	glyph.texture = icons[kind]
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.custom_minimum_size = Vector2(28, 28)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(glyph)
	for key in ["Title", "Count"]:
		var label: Label = view.label(TITLES[kind] if key == "Title" else "", 22)
		label.name = key
		label.add_theme_color_override("font_color", Marks.INK if key == "Title" else Marks.BLUE)
		content.add_child(label)
	var locate := Button.new()
	locate.name = "Locate"
	locate.position = Vector2(548, 6)
	locate.size = Vector2(44, 44)
	locate.mouse_force_pass_scroll_events = false
	for state in ["normal", "hover", "pressed"]:
		locate.add_theme_stylebox_override(state, _box(LINE if state == "normal" else Marks.BLUE))
	locate.draw.connect(_draw_target.bind(locate))
	locate.pressed.connect(func(): view.focus_event_building(row.get_meta("group").building_id))
	row.add_child(locate)
	return row

func _draw_target(button: Button):
	var center := button.size * 0.5
	button.draw_circle(center, 7.5, Marks.INK, false, 3)
	button.draw_circle(center, 2.5, Marks.INK)
	for axis in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
		button.draw_line(center + axis * 8, center + axis * 12, Marks.INK, 2)
