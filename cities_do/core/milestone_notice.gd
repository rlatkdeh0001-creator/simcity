extends Control
## Presentation only. The model has already credited every level in this publication.
const Money = preload("res://core/currency_label.gd")
const Milestones = preload("res://data/milestones.json")
var hud
var panel := Panel.new()
var confirm := Button.new()
var gallery := GridContainer.new()
var number: Label
var title: Label
var residents: Label
var grant := Money.new()
var queue: Array[int] = []
var was_paused := false
var previous_focus: WeakRef

func _init(owner_hud):
	hud = owner_hud
	name = "MilestoneNotice"
	mouse_force_pass_scroll_events = false
	hide()

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	panel.add_theme_stylebox_override("panel",hud.style(Color("142b37"),Color("38515e")))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	var header := HBoxContainer.new()
	panel.add_child(header)
	header.position = Vector2(28,24)
	header.size = Vector2(664,78)
	header.add_theme_constant_override("separation",12)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_child(names)
	number = hud.label("",20); names.add_child(number)
	title = hud.label("",32); names.add_child(title)
	residents = hud.label("",22)
	grant.add_theme_font_size_override("font_size",22)
	_badge(header,"people",residents)
	_badge(header,"banknote",grant)
	panel.add_child(gallery)
	gallery.add_theme_constant_override("h_separation",16)
	gallery.add_theme_constant_override("v_separation",12)
	panel.add_child(confirm)
	confirm.text = "확인"
	confirm.size = Vector2(180,52)
	confirm.add_theme_font_size_override("font_size",22)
	for state in ["normal","pressed","hover"]:
		var color := Color("36b7ff") if state=="normal" else Color("75d0ff")
		confirm.add_theme_stylebox_override(state,hud.style(color,color))
		confirm.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color("142b37"))
	confirm.add_theme_color_override("font_focus_color",Color("142b37"))
	confirm.pressed.connect(acknowledge)

func _badge(header:HBoxContainer,kind:String,amount:Label):
	var badge := PanelContainer.new()
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel",hud.style(Color("142b37"),Color("38515e")))
	header.add_child(badge)
	var row := HBoxContainer.new()
	badge.add_child(row)
	var glyph := TextureRect.new()
	glyph.texture = hud.icon(kind)
	glyph.custom_minimum_size = Vector2(26,26)
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(glyph)
	row.add_child(amount)

func enqueue(stage:int):
	queue.append(stage)
	if visible: return
	was_paused = hud.paused
	if not was_paused: hud.toggle_pause()
	previous_focus = weakref(get_viewport().gui_get_focus_owner())
	hud.keyboard_camera.clear()
	hud.panning = false
	hud.hide_asset_info()
	hud.clear_money_toast()
	if hud.utility_popup.visible: hud.utility_popup.hide()
	move_to_front()
	show()
	_present()

func _present():
	var row:Dictionary = Milestones.data[queue.front()]
	number.text = "%d단계" % queue.front()
	title.text = row.title
	residents.text = hud.city.Economy.format_number(int(row.residents))
	grant.text = "+" + hud.city.Economy.format_amount(int(row.grant))
	for old in gallery.get_children(): old.free()
	var count:int = row.facilities.size()
	gallery.columns = mini(4,count)
	for id:String in row.facilities:
		var entry:Dictionary = hud.city.public_facilities.entries[id]
		var card = hud.asset_thumbnail(entry)
		card.focus_mode = Control.FOCUS_NONE
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.tooltip_text = ""
		gallery.add_child(card)
	var height := 480 if count>4 else 372
	panel.size = Vector2(720,height)
	panel.position = Vector2((size.x-720)/2,maxf(0,(size.y-196-height)/2))
	gallery.size = Vector2((128+16)*gallery.columns-16,height-276)
	gallery.position = Vector2((720-gallery.size.x)/2,148)
	confirm.position = Vector2(270,height-78)
	confirm.grab_focus()

func acknowledge():
	if not visible: return
	queue.pop_front()
	if not queue.is_empty():
		_present()
		return
	hide()
	if not was_paused and hud.paused: hud.toggle_pause()
	var focus = previous_focus.get_ref() if previous_focus else null
	if is_instance_valid(focus) and focus.is_visible_in_tree(): focus.grab_focus()

func reset():
	if visible:
		queue.resize(1)
		acknowledge()

func _input(event):
	if not visible: return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if not event.is_action("ui_accept"):
			get_viewport().set_input_as_handled()
		elif not confirm.has_focus(): confirm.grab_focus()
