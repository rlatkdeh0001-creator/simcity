extends RefCounted
## F7a card look (s1-B/s3-B): four opaque palette colours + the delete-confirm red,
## text 18px+, buttons 40px+. Shared by the main menu, Esc menu and save/load card.
const BG := Color("142b37")
const LINE := Color("38515e")
const INK := Color("edf4f5")
const ACCENT := Color("36b7ff")
const RED := Color("d63a2f")
static var _bold: FontVariation

static func bold() -> FontVariation:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.variation_embolden = 0.7
	return _bold

static func face(background: Color, border: Color, width: int = 2, radius: int = 6, margin: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = background
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s

static func card(parent: Node, border: Color = LINE, margin: int = 24, width: int = 2) -> PanelContainer:
	var p := PanelContainer.new()
	var f := face(BG, border, width, 8)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]: f.set_content_margin(side, margin)
	p.add_theme_stylebox_override("panel", f)
	parent.add_child(p)
	return p

static func label(parent: Node, caption: String, pixels: int = 20, strong := false, color := INK) -> Label:
	var l := Label.new()
	l.text = caption
	l.add_theme_font_size_override("font_size", pixels)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if strong: l.add_theme_font_override("font", bold())
	parent.add_child(l)
	return l

## kind: "" normal, "primary" accent fill, "danger" red fill (delete confirm only).
static func button(parent: Node, caption: String, height: int = 48, kind := "") -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(56, height)
	b.add_theme_font_size_override("font_size", 20)
	var fill: Color = {"primary":ACCENT, "danger":RED}.get(kind, BG)
	var edge: Color = {"primary":ACCENT, "danger":RED}.get(kind, LINE)
	b.add_theme_stylebox_override("normal", face(fill, edge))
	b.add_theme_stylebox_override("hover", face(fill, ACCENT if kind != "primary" else INK))
	b.add_theme_stylebox_override("pressed", face(LINE if kind == "" else fill, ACCENT, 3))
	b.add_theme_stylebox_override("disabled", face(BG, LINE))
	var focus_face := face(BG, INK if kind != "" else ACCENT, 3)
	focus_face.draw_center = false
	b.add_theme_stylebox_override("focus", focus_face)
	var ink := BG if kind == "primary" else INK
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, ink)
	b.add_theme_color_override("font_disabled_color", LINE)
	if kind != "": b.add_theme_font_override("font", bold())
	parent.add_child(b)
	return b

static func line_edit(parent: Node, height: int = 48) -> LineEdit:
	var e := LineEdit.new()
	e.custom_minimum_size = Vector2(120, height)
	e.add_theme_font_size_override("font_size", 20)
	e.add_theme_color_override("font_color", INK)
	e.add_theme_color_override("caret_color", INK)
	e.add_theme_stylebox_override("normal", face(BG, LINE))
	e.add_theme_stylebox_override("focus", face(BG, ACCENT))
	e.max_length = 40
	parent.add_child(e)
	return e

## Saved thumbnail, or an empty LINE box when there is none (no fake picture).
static func thumbnail(parent: Node, size: Vector2) -> TextureRect:
	var box := PanelContainer.new()
	var f := face(LINE, LINE, 0, 4, 0)
	f.content_margin_top = 0
	f.content_margin_bottom = 0
	box.add_theme_stylebox_override("panel", f)
	box.custom_minimum_size = size
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(t)
	return t

static func load_thumbnail(target: TextureRect, path: String) -> void:
	target.texture = null
	if path.is_empty() or not FileAccess.file_exists(path): return
	var image := Image.load_from_file(path)
	if image != null and not image.is_empty(): target.texture = ImageTexture.create_from_image(image)
