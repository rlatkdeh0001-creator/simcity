extends Control
## F7a save/load card (s3-B, DECISION_KO.md B): 1200x720 centred card. Left: name field +
## [저장] (in game only) over a compact newest-first list (rows 80, thumbnails 112x63, '자동'
## tag). Right: big thumbnail 528x297, population / game date / save time and
## 불러오기 · 덮어쓰기 · 이름 바꾸기 · 삭제. Delete asks in a small 520x220 box with an accent
## border (no dimming). Errors only; no success toast.
const Style = preload("res://core/menu_style.gd")
const Text = preload("res://core/menu_text.gd")
const Slots = preload("res://core/save_slots.gd")
const CARD := Vector2(1200, 720)
signal closed

var game: Node = null # main/bottom_ui scene when opened in game; null on the main menu
var image: Image = null # clean game frame captured when the Esc menu opened
var card: PanelContainer
var name_edit: LineEdit
var save_button: Button
var close_button: Button
var list_box: VBoxContainer
var list_scroll: ScrollContainer
var empty_label: Label
var status_label: Label
var big_thumb: TextureRect
var detail_name: Label
var detail_population: Label
var detail_date: Label
var detail_time: Label
var load_button: Button
var overwrite_button: Button
var rename_button: Button
var delete_button: Button
var dialog_blocker: Control
var dialog: PanelContainer
var dialog_text: Label
var dialog_edit: LineEdit
var dialog_ok: Button
var dialog_cancel: Button
var dialog_kind := ""
var entries: Array = []
var rows: Array[Button] = []
var selected := -1

func _ready():
	name = "SaveLoadCard"
	mouse_filter = Control.MOUSE_FILTER_STOP # Invisible: keeps clicks off the map, draws nothing.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = Style.card(self)
	card.name = "SaveLoadPanel"
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.custom_minimum_size = CARD
	card.offset_left = -CARD.x / 2; card.offset_right = CARD.x / 2
	card.offset_top = -CARD.y / 2; card.offset_bottom = CARD.y / 2
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 16); card.add_child(column)
	var header := HBoxContainer.new(); column.add_child(header)
	Style.label(header, Text.text("save_load_title"), 28, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button = Style.button(header, Text.text("close"), 44); close_button.name = "Close"; close_button.custom_minimum_size.x = 112
	close_button.pressed.connect(close)
	var body := HBoxContainer.new(); body.add_theme_constant_override("separation", 24); body.size_flags_vertical = Control.SIZE_EXPAND_FILL; column.add_child(body)
	var left := VBoxContainer.new(); left.add_theme_constant_override("separation", 12); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; body.add_child(left)
	var save_row := HBoxContainer.new(); save_row.name = "SaveRow"; save_row.add_theme_constant_override("separation", 12); left.add_child(save_row)
	name_edit = Style.line_edit(save_row); name_edit.name = "SaveName"; name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_submitted.connect(func(_t): save_new())
	save_button = Style.button(save_row, Text.text("save"), 48, "primary"); save_button.name = "SaveNew"; save_button.custom_minimum_size.x = 120
	save_button.pressed.connect(save_new)
	list_scroll = ScrollContainer.new(); list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; list_scroll.follow_focus = true; left.add_child(list_scroll)
	list_box = VBoxContainer.new(); list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; list_box.add_theme_constant_override("separation", 8); list_scroll.add_child(list_box)
	empty_label = Style.label(left, Text.text("no_saves"), 20); empty_label.hide()
	status_label = Style.label(left, "", 20, false, Style.RED); status_label.name = "Status"; status_label.hide()
	var right := Style.card(body, Style.LINE, 16)
	right.name = "SaveDetail"; right.custom_minimum_size.x = 528 + 32
	var detail := VBoxContainer.new(); detail.add_theme_constant_override("separation", 6); right.add_child(detail)
	big_thumb = Style.thumbnail(detail, Vector2(528, 297)); big_thumb.name = "DetailThumbnail"
	detail_name = Style.label(detail, "", 22, true); detail_name.custom_minimum_size.x = 528
	detail_population = Style.label(detail, "", 20)
	detail_date = Style.label(detail, "", 20)
	detail_time = Style.label(detail, "", 20)
	var fill := Control.new(); fill.size_flags_vertical = Control.SIZE_EXPAND_FILL; fill.mouse_filter = Control.MOUSE_FILTER_IGNORE; detail.add_child(fill)
	var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 12); grid.add_theme_constant_override("v_separation", 10); detail.add_child(grid)
	load_button = Style.button(grid, Text.text("load"), 48, "primary"); load_button.name = "Load"
	overwrite_button = Style.button(grid, Text.text("overwrite"), 48); overwrite_button.name = "Overwrite"
	rename_button = Style.button(grid, Text.text("rename"), 48); rename_button.name = "Rename"
	delete_button = Style.button(grid, Text.text("delete"), 48); delete_button.name = "Delete"
	for b in [load_button, overwrite_button, rename_button, delete_button]: b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_button.pressed.connect(load_selected)
	overwrite_button.pressed.connect(overwrite_selected)
	rename_button.pressed.connect(ask.bind("rename"))
	delete_button.pressed.connect(ask.bind("delete"))
	# Confirm / rename box over the card. The blocker is invisible (no dimming).
	dialog_blocker = Control.new(); dialog_blocker.name = "DialogBlocker"; dialog_blocker.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(dialog_blocker)
	dialog_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dialog = Style.card(dialog_blocker, Style.ACCENT, 24, 3); dialog.name = "ConfirmDialog"
	dialog.set_anchors_preset(Control.PRESET_CENTER)
	dialog.custom_minimum_size = Vector2(520, 220)
	dialog.offset_left = -260; dialog.offset_right = 260; dialog.offset_top = -110; dialog.offset_bottom = 110
	var dbox := VBoxContainer.new(); dbox.add_theme_constant_override("separation", 14); dialog.add_child(dbox)
	dialog_text = Style.label(dbox, "", 20); dialog_text.custom_minimum_size.x = 472
	dialog_edit = Style.line_edit(dbox); dialog_edit.name = "RenameField"
	dialog_edit.text_submitted.connect(func(_t): confirm())
	var dfill := Control.new(); dfill.size_flags_vertical = Control.SIZE_EXPAND_FILL; dfill.mouse_filter = Control.MOUSE_FILTER_IGNORE; dbox.add_child(dfill)
	var drow := HBoxContainer.new(); drow.alignment = BoxContainer.ALIGNMENT_END; drow.add_theme_constant_override("separation", 12); dbox.add_child(drow)
	dialog_ok = Style.button(drow, Text.text("delete"), 48, "danger"); dialog_ok.name = "DialogOk"; dialog_ok.custom_minimum_size.x = 160
	dialog_cancel = Style.button(drow, Text.text("cancel"), 48); dialog_cancel.name = "DialogCancel"; dialog_cancel.custom_minimum_size.x = 160
	dialog_ok.pressed.connect(confirm)
	dialog_cancel.pressed.connect(close_dialog)
	dialog_blocker.hide()
	hide()

## owner_game: the main/bottom_ui scene (Esc menu) enables the name field, [저장] and
## [덮어쓰기]; null on the main menu, which only loads.
func open(owner_game: Node, frame: Image = null, focus_list := false):
	game = owner_game
	image = frame
	status_label.hide()
	close_dialog()
	name_edit.get_parent().visible = game != null
	overwrite_button.visible = game != null
	if game != null: name_edit.text = str(game.city.city_name)
	refresh()
	show()
	if focus_list and not rows.is_empty(): rows[0].grab_focus()
	elif game != null: name_edit.grab_focus()
	elif not rows.is_empty(): rows[0].grab_focus()
	else: close_button.grab_focus()

func close():
	close_dialog()
	hide()
	closed.emit()

## Esc inside the card: dialog first, then the card.
func back():
	if dialog_blocker.visible: close_dialog()
	else: close()

func refresh(keep_path := ""):
	for child in list_box.get_children():
		list_box.remove_child(child)
		child.queue_free()
	rows.clear()
	entries = Slots.list()
	for entry in entries:
		var b := Style.button(list_box, "", 80)
		b.name = "Slot%d" % rows.size()
		b.custom_minimum_size.x = 0
		var line := HBoxContainer.new(); line.mouse_filter = Control.MOUSE_FILTER_IGNORE; line.add_theme_constant_override("separation", 14)
		b.add_child(line); line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); line.offset_left = 8; line.offset_right = -8
		var thumb := Style.thumbnail(line, Vector2(112, 63))
		Style.load_thumbnail(thumb, entry.thumb)
		var text := VBoxContainer.new(); text.mouse_filter = Control.MOUSE_FILTER_IGNORE; text.alignment = BoxContainer.ALIGNMENT_CENTER
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL; line.add_child(text)
		var top := HBoxContainer.new(); top.mouse_filter = Control.MOUSE_FILTER_IGNORE; top.add_theme_constant_override("separation", 10); text.add_child(top)
		var title := Style.label(top, entry.label, 20, true); title.name = "Title"; title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		title.custom_minimum_size.x = minf(Style.bold().get_string_size(entry.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 4, 330)
		if entry.kind != "manual":
			var tag := Style.label(top, Text.text("auto"), 18); tag.name = "AutoTag"
			var tag_face := Style.face(Style.LINE, Style.LINE, 0, 4, 8); tag.add_theme_stylebox_override("normal", tag_face)
		Style.label(text, Slots.clock_text(entry.saved_unix), 18)
		var index := rows.size()
		b.pressed.connect(select.bind(index))
		b.focus_entered.connect(select.bind(index))
		rows.append(b)
	empty_label.visible = rows.is_empty()
	var full := Slots.manual_count() >= Slots.MANUAL_LIMIT
	save_button.disabled = full
	save_button.tooltip_text = Text.text("manual_full") % Slots.MANUAL_LIMIT if full else ""
	var target := 0
	for i in entries.size():
		if entries[i].path == keep_path: target = i
	select(target if not entries.is_empty() else -1)

func select(index: int):
	selected = index
	for i in rows.size():
		var face := Style.face(Style.BG, Style.ACCENT if i == index else Style.LINE, 3 if i == index else 2)
		rows[i].add_theme_stylebox_override("normal", face)
	var has := index >= 0 and index < entries.size()
	for b in [load_button, rename_button, delete_button]: b.disabled = not has
	overwrite_button.disabled = not has or entries[index].kind != "manual"
	if not has:
		big_thumb.texture = null
		for l in [detail_name, detail_population, detail_date, detail_time]: l.text = ""
		return
	var e: Dictionary = entries[index]
	Style.load_thumbnail(big_thumb, e.thumb)
	detail_name.text = e.label if e.kind == "manual" else "%s · %s" % [e.label, Text.text("auto")]
	detail_population.text = Text.text("population") % format_number(e.population)
	detail_date.text = Text.text("game_date") % Slots.game_date(e.game_day)
	detail_time.text = Text.text("saved_at") % Slots.clock_text(e.saved_unix)

func selected_entry() -> Dictionary:
	return entries[selected] if selected >= 0 and selected < entries.size() else {}

static func format_number(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out

func view() -> Dictionary:
	return {"map_zoom":game.map_zoom, "origin":game.origin, "simulation_speed":game.simulation_speed}

func show_error(text: String):
	status_label.text = text
	status_label.show()

func save_new() -> bool:
	if game == null or save_button.disabled: return false
	var slot := Slots.new_manual_slot()
	if slot.is_empty():
		show_error(Text.text("manual_full") % Slots.MANUAL_LIMIT); return false
	var result: Dictionary = Slots.save(game.city, view(), slot, name_edit.text, image)
	if not result.ok:
		show_error(str(result.get("error", ""))); return false
	status_label.hide()
	refresh(result.path)
	return true

func overwrite_selected() -> bool:
	var e := selected_entry()
	if game == null or e.is_empty() or e.kind != "manual": return false
	var result: Dictionary = Slots.save(game.city, view(), e.slot, e.label, image)
	if not result.ok:
		show_error(str(result.get("error", ""))); return false
	status_label.hide()
	refresh(e.path)
	return true

func load_selected() -> bool:
	var e := selected_entry()
	if e.is_empty(): return false
	var result: Dictionary = Slots.open(get_tree(), e.path)
	if not result.ok: show_error(result.error)
	return result.ok

func ask(kind: String):
	var e := selected_entry()
	if e.is_empty(): return
	dialog_kind = kind
	dialog_edit.visible = kind == "rename"
	dialog_text.text = Text.text("delete_question") % e.label if kind == "delete" else Text.text("rename_question")
	dialog_ok.text = Text.text("delete") if kind == "delete" else Text.text("confirm")
	var ok_face := Style.face(Style.RED if kind == "delete" else Style.ACCENT, Style.RED if kind == "delete" else Style.ACCENT)
	dialog_ok.add_theme_stylebox_override("normal", ok_face)
	dialog_ok.add_theme_color_override("font_color", Style.INK if kind == "delete" else Style.BG)
	dialog_blocker.show()
	if kind == "rename":
		dialog_edit.text = e.label
		dialog_edit.grab_focus()
		dialog_edit.select_all()
	else: dialog_cancel.grab_focus()

func dialog_open() -> bool: return dialog_blocker.visible

func close_dialog():
	if dialog_blocker == null: return
	var was := dialog_blocker.visible
	dialog_blocker.hide()
	dialog_kind = ""
	if was and selected >= 0 and selected < rows.size(): rows[selected].grab_focus()

func confirm():
	var e := selected_entry()
	if e.is_empty(): close_dialog(); return
	if dialog_kind == "delete":
		Slots.remove(e.path)
		close_dialog()
		refresh()
	elif dialog_kind == "rename":
		var text := dialog_edit.text.strip_edges()
		if text.is_empty(): return
		Slots.rename(e.path, text)
		close_dialog()
		refresh(e.path)
