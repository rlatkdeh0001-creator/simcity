extends Control
## F7b settings card (s2-B, DECISION_KO.md B): 1000x680 centred card, tabs 화면 · 소리 · 게임
## over the chosen tab, then 기본값 · 취소 · 적용 at the bottom. Every change only edits
## `pending`; nothing reaches the game until [적용] (user 2026-12-09: "모든 설정은
## 적용버튼을눌러야 적용하자"). [취소] and Esc throw the pending values away. Errors only;
## no success toast ([적용] simply turns inactive once everything is applied).
const Style = preload("res://core/menu_style.gd")
const Text = preload("res://core/menu_text.gd")
const Settings = preload("res://core/game_settings.gd")
const CARD := Vector2(1000, 680)
const LABEL_WIDTH := 220.0
const SEGMENT_WIDTH := 120.0
const ROW_HEIGHT := 44
signal closed
signal applied

var card: PanelContainer
var tabs: Array[Button] = []
var pages: Array[Control] = []
var tab_group := ButtonGroup.new()
var resolution_option: OptionButton
var sliders := {} # key -> HSlider
var slider_values := {} # key -> Label
var segments := {} # key -> Array of [value, Button]
var defaults_button: Button
var cancel_button: Button
var apply_button: Button
var status_label: Label
var pending: Dictionary = {}
static var _grabber: ImageTexture

func _ready():
	name = "SettingsCard"
	mouse_filter = Control.MOUSE_FILTER_STOP # Invisible: keeps clicks off the map, draws nothing.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = Style.card(self)
	card.name = "SettingsPanel"
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.custom_minimum_size = CARD
	card.offset_left = -CARD.x / 2; card.offset_right = CARD.x / 2
	card.offset_top = -CARD.y / 2; card.offset_bottom = CARD.y / 2
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 16); card.add_child(column)
	Style.label(column, Text.text("settings"), 28, true)
	var tab_box := VBoxContainer.new(); tab_box.add_theme_constant_override("separation", 0); column.add_child(tab_box)
	var tab_row := HBoxContainer.new(); tab_row.name = "Tabs"; tab_row.add_theme_constant_override("separation", 8); tab_box.add_child(tab_row)
	var rule := ColorRect.new(); rule.color = Style.ACCENT; rule.custom_minimum_size.y = 2; rule.mouse_filter = Control.MOUSE_FILTER_IGNORE; tab_box.add_child(rule)
	var page_holder := VBoxContainer.new(); page_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL; column.add_child(page_holder)
	for key in ["tab_display", "tab_sound", "tab_game"]:
		var tab := toggle(tab_row, Text.text(key), 48, tab_group)
		tab.name = key.capitalize().replace(" ", ""); tab.custom_minimum_size.x = 140
		tab.pressed.connect(show_tab.bind(tabs.size()))
		tabs.append(tab)
		var page := GridContainer.new(); page.name = "Page" + str(pages.size()); page.columns = 2
		page.add_theme_constant_override("h_separation", 16); page.add_theme_constant_override("v_separation", 20)
		page_holder.add_child(page); pages.append(page)
	# 화면
	row_label(pages[0], "resolution")
	resolution_option = OptionButton.new(); resolution_option.name = "Resolution"
	resolution_option.custom_minimum_size = Vector2(280, ROW_HEIGHT)
	style_button(resolution_option)
	var popup := resolution_option.get_popup()
	popup.add_theme_font_size_override("font_size", 20)
	popup.add_theme_color_override("font_color", Style.INK)
	popup.add_theme_color_override("font_hover_color", Style.BG)
	popup.add_theme_stylebox_override("panel", Style.face(Style.BG, Style.LINE, 2, 6, 8))
	popup.add_theme_stylebox_override("hover", Style.face(Style.ACCENT, Style.ACCENT, 0, 4, 8))
	popup.add_theme_constant_override("v_separation", 16)
	for size in Settings.RESOLUTIONS: resolution_option.add_item("%d × %d" % [size.x, size.y])
	resolution_option.item_selected.connect(func(i): set_pending("resolution", Settings.resolution_text(Settings.RESOLUTIONS[i])))
	pages[0].add_child(resolution_option)
	segment(pages[0], "fullscreen", "window_mode", [[false, Text.text("windowed")], [true, Text.text("fullscreen")]])
	segment(pages[0], "vsync", "vsync", [[false, Text.text("off")], [true, Text.text("on")]])
	var fps := []
	for limit in Settings.FPS_LIMITS: fps.append([limit, str(limit) if limit > 0 else Text.text("no_limit")])
	segment(pages[0], "fps_limit", "fps_limit", fps)
	# 소리
	for key in ["volume_master", "volume_music", "volume_sfx"]: slider(pages[1], key)
	# 게임
	var minutes := []
	for m in Settings.AUTOSAVE_MINUTES: minutes.append([m, Text.text("minutes") % m if m > 0 else Text.text("off")])
	segment(pages[2], "autosave_minutes", "autosave", minutes)
	segment(pages[2], "language", "language", Text.LANGUAGES)
	segment(pages[2], "tutorial_goals", "tutorial_goals", [[false, Text.text("off")], [true, Text.text("on")]])
	for pair in segments.language:
		pair[1].disabled = not (pair[0] in Text.ENABLED)
	# 기본값 · 취소 · 적용
	status_label = Style.label(column, "", 20, false, Style.RED); status_label.name = "Status"; status_label.hide()
	var bottom := HBoxContainer.new(); bottom.add_theme_constant_override("separation", 12); column.add_child(bottom)
	var fill := Control.new(); fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL; fill.mouse_filter = Control.MOUSE_FILTER_IGNORE; bottom.add_child(fill)
	defaults_button = Style.button(bottom, Text.text("defaults"), 48); defaults_button.name = "Defaults"
	cancel_button = Style.button(bottom, Text.text("cancel"), 48); cancel_button.name = "Cancel"
	apply_button = Style.button(bottom, Text.text("apply"), 48, "primary"); apply_button.name = "Apply"
	for b in [defaults_button, cancel_button, apply_button]: b.custom_minimum_size.x = 140
	defaults_button.pressed.connect(func():
		pending = Settings.DEFAULTS.duplicate()
		sync_controls())
	cancel_button.pressed.connect(close)
	apply_button.pressed.connect(apply)
	hide()

## Toggle button whose pressed face is the accent fill (selected tab / segment).
func toggle(parent: Node, caption: String, height: int, group: ButtonGroup) -> Button:
	var b := Style.button(parent, caption, height)
	b.toggle_mode = true
	b.button_group = group
	b.add_theme_stylebox_override("pressed", Style.face(Style.ACCENT, Style.ACCENT))
	b.add_theme_stylebox_override("hover_pressed", Style.face(Style.ACCENT, Style.INK))
	b.add_theme_color_override("font_pressed_color", Style.BG)
	b.add_theme_color_override("font_hover_pressed_color", Style.BG)
	return b

func style_button(b: Button):
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_stylebox_override("normal", Style.face(Style.BG, Style.LINE))
	b.add_theme_stylebox_override("hover", Style.face(Style.BG, Style.ACCENT))
	b.add_theme_stylebox_override("pressed", Style.face(Style.LINE, Style.ACCENT, 3))
	var focus_face := Style.face(Style.BG, Style.ACCENT, 3); focus_face.draw_center = false
	b.add_theme_stylebox_override("focus", focus_face)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, Style.INK)

func row_label(page: Node, key: String) -> Label:
	var l := Style.label(page, Text.text(key), 20)
	l.custom_minimum_size = Vector2(LABEL_WIDTH, ROW_HEIGHT)
	return l

func segment(page: Node, key: String, caption: String, options: Array):
	row_label(page, caption)
	var row := HBoxContainer.new(); row.name = "Segment_" + key; row.add_theme_constant_override("separation", 4); page.add_child(row)
	var group := ButtonGroup.new()
	var pairs := []
	for option in options:
		var b := toggle(row, str(option[1]), ROW_HEIGHT, group)
		b.name = "%s_%s" % [key, str(option[0])]
		b.custom_minimum_size.x = SEGMENT_WIDTH
		var value: Variant = option[0]
		b.pressed.connect(func(): set_pending(key, value))
		pairs.append([value, b])
	segments[key] = pairs

static func grabber_texture() -> ImageTexture:
	if _grabber == null:
		# 40px solid accent disc with an ink ring; hard edge (no half-transparent pixels).
		var image := Image.create(40, 40, false, Image.FORMAT_RGBA8)
		image.fill(Color(0, 0, 0, 0))
		for y in 40:
			for x in 40:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(20, 20))
				if d <= 19.5: image.set_pixel(x, y, Style.INK if d > 16.5 else Style.ACCENT)
		_grabber = ImageTexture.create_from_image(image)
	return _grabber

func slider(page: Node, key: String):
	row_label(page, key)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 16); page.add_child(row)
	var s := HSlider.new(); s.name = "Slider_" + key
	s.min_value = 0; s.max_value = 100; s.step = 1
	s.custom_minimum_size = Vector2(440, ROW_HEIGHT)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := Style.face(Style.LINE, Style.LINE, 0, 4, 0)
	track.content_margin_top = 4; track.content_margin_bottom = 4
	var filled := Style.face(Style.ACCENT, Style.ACCENT, 0, 4, 0)
	filled.content_margin_top = 4; filled.content_margin_bottom = 4
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", filled)
	s.add_theme_stylebox_override("grabber_area_highlight", filled)
	for icon in ["grabber", "grabber_highlight", "grabber_disabled"]: s.add_theme_icon_override(icon, grabber_texture())
	row.add_child(s)
	var value := Style.label(row, "", 20); value.custom_minimum_size = Vector2(56, ROW_HEIGHT)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	s.value_changed.connect(func(v):
		value.text = str(int(v))
		set_pending(key, int(v)))
	sliders[key] = s
	slider_values[key] = value

func open():
	pending = Settings.values().duplicate()
	status_label.hide()
	sync_controls()
	show()
	show_tab(0)
	tabs[0].grab_focus()

func show_tab(index: int):
	for i in pages.size(): pages[i].visible = i == index
	tabs[index].set_pressed_no_signal(true)

func set_pending(key: String, value: Variant):
	pending[key] = value
	refresh_apply()

func sync_controls():
	var res := Settings.RESOLUTIONS.map(func(s): return Settings.resolution_text(s)).find(pending.resolution)
	resolution_option.select(maxi(res, 0))
	for key in sliders:
		sliders[key].set_value_no_signal(pending[key])
		slider_values[key].text = str(int(pending[key]))
	for key in segments:
		for pair in segments[key]: pair[1].set_pressed_no_signal(pair[0] == pending[key])
	refresh_apply()

func is_dirty() -> bool:
	var now := Settings.values()
	for key in Settings.DEFAULTS:
		if pending.get(key) != now.get(key): return true
	return false

func refresh_apply():
	apply_button.disabled = not is_dirty()

func apply():
	var ok := Settings.apply(pending, get_tree())
	pending = Settings.values().duplicate()
	status_label.visible = not ok
	status_label.text = "" if ok else Text.text("settings_save_failed")
	sync_controls()
	applied.emit()

## [취소] / Esc: pending changes are thrown away.
func close():
	pending = Settings.values().duplicate()
	hide()
	closed.emit()

func back():
	if resolution_option.get_popup().visible: resolution_option.get_popup().hide()
	else: close()
