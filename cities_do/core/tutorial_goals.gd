extends PanelContainer
## F9 first goals card (docs/concepts/f9-tutorial-20261219/DECISION_KO.md, B chosen by
## recommendation): a 360x118 card (1280: 316 wide) under the F6b notice column, fixed at
## (16,280) / 1280 (16,272). Six progress dots (done = blue disc + check, current = blue ring),
## 'n / 6', × (40 px), then the menu icon and the current goal in one line.
## Steps are re-judged from the city once a second (no latch, no save field): the current step
## is the first unfinished one, so a step done early is skipped. A 4 px #36b7ff ring marks the
## bottom menu button of the current step, or its tool card while that drawer is open.
## Shown only in a main-menu session, while '튜토리얼 안내' is on (× turns it off in
## user://settings.cfg) and the city is below milestone 1 (500 residents). After the 500
## milestone notice is confirmed it closes for good; a save already past 500 never shows it.
const Text = preload("res://core/menu_text.gd")
const Settings = preload("res://core/game_settings.gd")
const Style = preload("res://core/menu_style.gd")
const Junctions = preload("res://core/road_junctions.gd")
const Milestones = preload("res://data/milestones.json")
const NAVY := Color("142b37")
const SLATE := Color("38515e")
const INK := Color("edf4f5")
const BLUE := Color("36b7ff")
const STEPS := 6
## Bottom menu key per step (bottom_ui.gd NAMES); the last step has no menu.
const MENUS := ["road", "build", "build", "power", "water", ""]
const ICONS := ["road", "build", "build", "power", "water", "people"]
const CHECK_MS := 1000
const MARGIN := 16
const TOP_WIDE := 280 # notice column bottom 264 + 16
const TOP_SMALL := 272 # 1280: + 8
const HEIGHT := 118
const DOT := 24

var view
var auto := true # tests drive sync(now) themselves
var done: Array = [false, false, false, false, false, false]
var current := 0 # index of the first unfinished step; STEPS when all are done
var dots: Control
var count_label: Label
var close_button: Button
var icon_box: Panel
var icon_rect: TextureRect
var goal_label: Label
var people_label: Label
var highlight: Panel
var highlight_target: Control
var road_cache := {}
var _next_check := 0
var _icons := {}

func _init(hud):
	view = hud
	name = "TutorialGoals"
	mouse_filter = Control.MOUSE_FILTER_STOP # keeps clicks on the card off the map
	hide()

func _ready():
	var face := StyleBoxFlat.new()
	face.bg_color = NAVY; face.border_color = BLUE
	face.set_border_width_all(2); face.set_corner_radius_all(8)
	face.content_margin_left = 14; face.content_margin_right = 12
	face.content_margin_top = 12; face.content_margin_bottom = 12
	add_theme_stylebox_override("panel", face)
	var column := VBoxContainer.new(); column.name = "Column"
	column.add_theme_constant_override("separation", 10); column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var head := HBoxContainer.new(); head.name = "Head"; head.custom_minimum_size.y = 40
	head.add_theme_constant_override("separation", 8); head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(head)
	dots = Control.new(); dots.name = "Dots"; dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dots.draw.connect(_draw_dots)
	head.add_child(dots)
	count_label = _label("Count", 20)
	head.add_child(count_label)
	var fill := Control.new(); fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL; fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(fill)
	close_button = Button.new(); close_button.name = "Close"; close_button.text = "×"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(40, 40)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.add_theme_font_size_override("font_size", 24)
	for state in ["normal", "focus", "disabled"]: close_button.add_theme_stylebox_override(state, _box(NAVY, SLATE, 2, 7))
	for state in ["hover", "pressed", "hover_pressed"]: close_button.add_theme_stylebox_override(state, _box(NAVY, BLUE, 2, 7))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		close_button.add_theme_color_override(state, INK)
	close_button.pressed.connect(turn_off)
	head.add_child(close_button)
	var goal := HBoxContainer.new(); goal.name = "Goal"; goal.custom_minimum_size.y = 44
	goal.add_theme_constant_override("separation", 10); goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(goal)
	icon_box = Panel.new(); icon_box.name = "IconBox"; icon_box.custom_minimum_size = Vector2(44, 44)
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_theme_stylebox_override("panel", _box(NAVY, SLATE, 2, 7))
	goal.add_child(icon_box)
	icon_rect = TextureRect.new(); icon_rect.name = "Icon"
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.position = Vector2(9, 9); icon_rect.size = Vector2(26, 26)
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(icon_rect)
	goal_label = _label("GoalText", 22)
	goal_label.add_theme_font_override("font", Style.bold())
	goal_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal_label.clip_text = true
	goal.add_child(goal_label)
	people_label = _label("Population", 20)
	people_label.hide()
	goal.add_child(people_label)

## The ring sits in the HUD root above the dock and drawer, under the budget window.
func attach_highlight(parent: Control, index: int) -> void:
	highlight = Panel.new(); highlight.name = "TutorialHighlight"
	highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring := _box(NAVY, BLUE, 4, 9); ring.draw_center = false
	highlight.add_theme_stylebox_override("panel", ring)
	highlight.hide()
	parent.add_child(highlight); parent.move_child(highlight, index)

func _label(node_name: String, pixels: int) -> Label:
	var l := Label.new(); l.name = node_name
	l.add_theme_font_size_override("font_size", pixels)
	l.add_theme_color_override("font_color", INK)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg; box.border_color = border
	box.set_border_width_all(width); box.set_corner_radius_all(radius)
	return box

func reset() -> void:
	road_cache.clear()
	_next_check = 0

# ---------------------------------------------------------------- judging (read-only)

## Steps 1..6 from the city state (DECISION_KO.md table). `cache` keeps the road groups per
## road topology revision so the once-a-second check does not rebuild them.
static func evaluate(city, cache: Dictionary = {}) -> Array:
	var zones := {}
	for zone in city.zone_designations.values():
		zones[zone] = true
		if zones.size() >= 3: break
	var powered := false
	var watered := false
	for b: Dictionary in city.buildings:
		if b.get("has_power", false): powered = true
		if b.get("has_water", false): watered = true
		if powered and watered: break
	var water_source := false
	for facility: Dictionary in city.water.facilities:
		if facility.kind == "water": water_source = true; break
	return [
		road_linked(city, cache),
		zones.has("residential"),
		zones.has("commercial") and zones.has("industrial"),
		not city.power.plants.is_empty() and powered,
		water_source and watered,
		int(city.progress.stage) >= 1,
	]

## Step 1: a road that is not a highway shares a road connection group with a highway.
## Groups are joined through the shared nodes of RoadJunctions.analyze (road ends, junctions
## and T joins), the same topology the traffic network is built from. The official map's own
## interchange streets (map_highway.gd plan) come with the highway, so they do not count: the
## player has to join a road of their own.
static func road_linked(city, cache: Dictionary = {}) -> bool:
	var key := [int(city.road_topology_revision), city.roads.size(), int(city.map_id)]
	if cache.get("key") == key: return bool(cache.linked)
	var linked := roads_linked(city.roads, authored_streets(city))
	cache.key = key; cache.linked = linked
	return linked

static var _authored := {}
## Fingerprints of the non-highway roads the map itself lays out (empty on legacy maps).
static func authored_streets(city) -> Dictionary:
	if int(city.map_id) == 0: return {}
	var key := "%d:%d:%d" % [int(city.map_id), int(city.width), int(city.height)]
	if not _authored.has(key):
		var found := {}
		for road: Dictionary in preload("res://core/map_highway.gd").plan(int(city.width), int(city.height), preload("res://core/city_map.gd").data):
			if str(road.get("kind", "local")) != "highway": found[fingerprint(road)] = true
		_authored[key] = found
	return _authored[key]

static func fingerprint(road: Dictionary) -> String:
	var points: PackedVector2Array = PackedVector2Array(road.get("points", PackedVector2Array()))
	if points.is_empty(): return ""
	return "%.2f,%.2f|%.2f,%.2f|%d" % [points[0].x, points[0].y, points[-1].x, points[-1].y, points.size()]

static func roads_linked(roads: Array, authored: Dictionary = {}) -> bool:
	var highway := false
	var other := false
	for road: Dictionary in roads:
		if str(road.get("kind", "local")) == "highway": highway = true
		elif not authored.has(fingerprint(road)): other = true
	if not highway or not other: return false
	var parent := []
	for i in roads.size(): parent.append(i)
	var topology: Dictionary = Junctions.analyze(roads)
	for node: Dictionary in topology.nodes.values():
		var ids: Array = node.get("road_ids", [])
		for i in range(1, ids.size()): _union(parent, int(ids[0]), int(ids[i]))
	var highway_groups := {}
	for i in roads.size():
		if str(roads[i].get("kind", "local")) == "highway": highway_groups[_find(parent, i)] = true
	for i in roads.size():
		if str(roads[i].get("kind", "local")) == "highway" or authored.has(fingerprint(roads[i])): continue
		if highway_groups.has(_find(parent, i)): return true
	return false

static func _find(parent: Array, i: int) -> int:
	while int(parent[i]) != i:
		parent[i] = parent[int(parent[i])]
		i = int(parent[i])
	return i

static func _union(parent: Array, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb: parent[rb] = ra

static func first_open(steps: Array) -> int:
	var index := steps.find(false)
	return STEPS if index < 0 else index

# ---------------------------------------------------------------- showing

func enabled() -> bool:
	return bool(Settings.get_value("tutorial_goals"))

## Whether the card may show at all right now (the step judging runs regardless).
func wanted() -> bool:
	if view == null or view.city == null: return false
	if not view.menu_session_active() or not enabled(): return false
	if view.bankruptcy_blocking(): return false
	if int(view.city.progress.stage) >= 1:
		# Milestone 1 reached: stay (all six checked) only under its notice; closes once it is confirmed.
		return visible and view.milestone_notice != null and view.milestone_notice.visible
	return true

func _process(_delta: float) -> void:
	if auto and view != null and view.city != null: sync(Time.get_ticks_msec())
	if visible: place_highlight()

func sync(now: int, force := false) -> void:
	if not force and now < _next_check: return
	_next_check = now + CHECK_MS
	if not wanted():
		hide(); _hide_highlight()
		return
	done = evaluate(view.city, road_cache)
	current = first_open(done)
	_present()
	show()
	layout()
	place_highlight()

func _present() -> void:
	var step := mini(current, STEPS - 1)
	count_label.text = Text.text("tutorial_progress") % [mini(current + 1, STEPS), STEPS]
	goal_label.text = Text.text("tutorial_step_%d" % (step + 1))
	var kind: String = ICONS[step]
	if not _icons.has(kind): _icons[kind] = view.icon(kind, BLUE)
	icon_rect.texture = _icons[kind]
	people_label.visible = step == STEPS - 1
	if people_label.visible:
		var target := int(Milestones.data[1].residents)
		var residents := int(view.city.population.stats().population)
		# Milestone 1 reached means the 500 was met; the stats may still hold the older count.
		if int(view.city.progress.stage) >= 1: residents = maxi(residents, target)
		people_label.text = Text.text("tutorial_population") % [view.city.Economy.format_number(mini(residents, target)), view.city.Economy.format_number(target)]
	dots.queue_redraw()

func card_width() -> float:
	if view != null and view.problem_alerts != null: return view.problem_alerts.row_width()
	return minf(360, get_viewport_rect().size.x / 2 - 300 - MARGIN - 8)

func layout() -> void:
	var width := card_width()
	var wide := width >= 360
	var gap := 8 if wide else 6
	dots.get_parent().add_theme_constant_override("separation", gap)
	dots.custom_minimum_size = Vector2(STEPS * DOT + (STEPS - 1) * gap, DOT)
	dots.set_meta("gap", gap)
	count_label.custom_minimum_size.x = 0
	goal_label.add_theme_font_size_override("font_size", 22 if wide else 20)
	position = Vector2(MARGIN, TOP_WIDE if wide else TOP_SMALL)
	custom_minimum_size = Vector2(width, HEIGHT)
	size = Vector2(width, HEIGHT)

func _draw_dots() -> void:
	var gap := int(dots.get_meta("gap", 8))
	for i in STEPS:
		var c := Vector2(i * (DOT + gap) + DOT / 2.0, DOT / 2.0)
		if done[i] and i != current:
			dots.draw_circle(c, DOT / 2.0, BLUE)
			dots.draw_polyline(PackedVector2Array([c + Vector2(-6, 0), c + Vector2(-2, 4), c + Vector2(6, -4)]), NAVY, 3.0)
		elif i == current:
			dots.draw_circle(c, DOT / 2.0, BLUE)
			dots.draw_circle(c, DOT / 2.0 - 3, NAVY)
		else:
			dots.draw_circle(c, DOT / 2.0, SLATE)

## × : off for good (also for later cities) until 설정 > 게임 > 튜토리얼 안내 turns it on.
func turn_off() -> void:
	Settings.set_value("tutorial_goals", false)
	hide(); _hide_highlight()

# ---------------------------------------------------------------- blue ring

## The control the ring marks: the step's tool card while its drawer is open, else the
## bottom menu button. Nothing for the population step.
func target() -> Control:
	if current >= STEPS: return null
	var menu: String = MENUS[current]
	if menu.is_empty(): return null
	if view.drawer != null and view.drawer.visible and view.chosen == menu:
		var card := _tool_card(menu)
		if card != null: return card
	for button in view.categories:
		if button.name == "Bottom_" + menu: return button
	return null

func _tool_card(menu: String) -> Control:
	var box: Node = view.drawer_box
	match current:
		0:
			return view.road_lane_cards[0] if not view.road_lane_cards.is_empty() and is_instance_valid(view.road_lane_cards[0]) else null
		1: return box.get_node_or_null("Tool_build")
		2:
			var commercial: bool = view.city.zone_designations.values().has("commercial")
			return box.get_node_or_null("Tool_build_industrial" if commercial else "Tool_build_commercial")
		3:
			if view.city.power.plants.is_empty(): return _facility_card(box, "power")
			return box.get_node_or_null("Tool_power_wire")
		4:
			var source := false
			for facility: Dictionary in view.city.water.facilities:
				if facility.kind == "water": source = true
			if not source: return box.get_node_or_null("Registered_water-intake")
			return box.get_node_or_null("Tool_water_pipe")
	return null

## First power plant card the city may build now (milestone locks skipped).
func _facility_card(box: Node, prefix: String) -> Control:
	for child in box.get_children():
		if not child is Button or child.is_queued_for_deletion(): continue
		var id := str(child.get_meta("registered_asset_id", ""))
		if not id.begins_with(prefix + "-"): continue
		if view.city.public_facilities.entries.has(id) and not view.city.public_facilities.locked_reason(id).is_empty(): continue
		return child
	return null

func place_highlight() -> void:
	if highlight == null: return
	var t := target() if visible else null
	highlight_target = t
	if t == null or not t.is_visible_in_tree() or t.is_queued_for_deletion():
		_hide_highlight(); return
	var rect := t.get_global_rect()
	# A card scrolled out of the drawer gets no ring (it would float outside the drawer).
	var scroll: Control = view.drawer_scroll if view.drawer_box.is_ancestor_of(t) else null
	if scroll != null and not scroll.get_global_rect().grow(1).encloses(rect):
		_hide_highlight(); return
	rect = rect.grow(4)
	highlight.position = rect.position - highlight.get_parent().get_global_rect().position
	highlight.size = rect.size
	highlight.show()

func _hide_highlight() -> void:
	highlight_target = null
	if highlight != null: highlight.hide()
