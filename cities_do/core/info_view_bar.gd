extends PanelContainer
## F6a B2 view bar: a fixed right-hand column of 40 px view buttons (DECISION_KO.md 156행 B2 수정안)
## and the colour legend beside the selected button. Never folds when a drawer opens; it is centred in
## the map area above the drawer line (H-330-12), so the 1280 road drawer cannot reach it.
const InfoView=preload("res://core/info_view.gd")
const NAVY:=Color("142b37")
const SLATE:=Color("38515e")
const INK:=Color("edf4f5")
const BLUE:=Color("36b7ff")
const MARGIN:=16
const WIDTH:=152
const BUTTON:=Vector2(136,40)
const GAP:=2
const PAD:=8
const LEGEND_WIDTH:=236
const LEGEND_GAP:=14
## Existing bottom_ui icons; 쓰레기·오염 have no picture yet, so they stay text buttons.
const ICONS:={"happiness":"smile","police":"police","fire":"fire","health":"health","education":"education","traffic":"transport","power":"power","water":"water"}
var owner_view
var buttons:Dictionary={}
var icons:Dictionary={}
var legend:PanelContainer
var legend_title:Label
var legend_rows:VBoxContainer

func box(background:Color,border:Color,left:int=8)->StyleBoxFlat:
	var result:=StyleBoxFlat.new()
	result.bg_color=background;result.border_color=border
	result.set_border_width_all(1);result.set_corner_radius_all(6)
	result.content_margin_left=left;result.content_margin_right=8;result.content_margin_top=0;result.content_margin_bottom=0
	return result

func setup(view)->void:
	owner_view=view;name="InfoViewBar"
	var frame:=box(NAVY,SLATE)
	frame.set_content_margin_all(PAD)
	add_theme_stylebox_override("panel",frame)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",GAP)
	add_child(column)
	for id:String in InfoView.VIEWS:
		var button:=Button.new()
		button.name="View_"+id
		button.text=InfoView.NAMES[id]
		button.toggle_mode=true
		button.focus_mode=Control.FOCUS_NONE
		button.custom_minimum_size=BUTTON
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size",20)
		button.add_theme_constant_override("h_separation",8)
		button.add_theme_constant_override("icon_max_width",28)
		var left:=8 if ICONS.has(id) else 44
		for state in ["normal","focus"]:button.add_theme_stylebox_override(state,box(NAVY,SLATE,left))
		button.add_theme_stylebox_override("hover",box(SLATE,SLATE,left))
		for state in ["pressed","hover_pressed"]:button.add_theme_stylebox_override(state,box(BLUE,BLUE,left))
		button.add_theme_stylebox_override("disabled",box(NAVY,SLATE,left))
		for state in ["font_color","font_hover_color","font_focus_color"]:button.add_theme_color_override(state,INK)
		for state in ["font_pressed_color","font_hover_pressed_color"]:button.add_theme_color_override(state,NAVY)
		button.add_theme_color_override("font_disabled_color",SLATE)
		if ICONS.has(id):
			icons[id]=[view.icon(ICONS[id],INK),view.icon(ICONS[id],NAVY),view.icon(ICONS[id],SLATE)]
			button.expand_icon=true
		# F6b fills the four service ranges; until then their places are held, disabled.
		button.disabled=id in InfoView.SERVICES
		button.pressed.connect(view.toggle_info_view.bind(id))
		column.add_child(button)
		buttons[id]=button
	legend=PanelContainer.new()
	legend.name="InfoLegend"
	var plate:=box(NAVY,SLATE)
	plate.content_margin_left=16;plate.content_margin_right=16;plate.content_margin_top=14;plate.content_margin_bottom=16
	legend.add_theme_stylebox_override("panel",plate)
	legend.custom_minimum_size.x=LEGEND_WIDTH
	var rows:=VBoxContainer.new()
	rows.add_theme_constant_override("separation",14)
	legend.add_child(rows)
	legend_title=Label.new()
	legend_title.add_theme_font_size_override("font_size",22)
	legend_title.add_theme_color_override("font_color",INK)
	rows.add_child(legend_title)
	legend_rows=VBoxContainer.new()
	legend_rows.add_theme_constant_override("separation",14)
	rows.add_child(legend_rows)
	legend.hide()
	sync("")

## The legend is a sibling, added by the HUD after the bar.
func attach_legend(parent:Control)->void:parent.add_child(legend)

func sync(current:String)->void:
	for id:String in buttons:
		var button:Button=buttons[id]
		button.set_pressed_no_signal(id==current)
		if icons.has(id):button.icon=icons[id][2 if button.disabled else (1 if id==current else 0)]
	for row in legend_rows.get_children():legend_rows.remove_child(row);row.queue_free()
	legend.visible=InfoView.LEGENDS.has(current)
	if legend.visible:
		var entry:Array=InfoView.LEGENDS[current]
		legend_title.text=entry[0]
		for i in range(entry[1].size()):
			var row:=HBoxContainer.new()
			row.add_theme_constant_override("separation",16)
			var swatch:=Panel.new()
			swatch.name="Swatch"
			swatch.custom_minimum_size=Vector2(56,20)
			swatch.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			var fill:=StyleBoxFlat.new();fill.bg_color=InfoView.LEVEL_COLORS[int(entry[2])+i];fill.border_color=INK;fill.set_border_width_all(1)
			swatch.add_theme_stylebox_override("panel",fill)
			row.add_child(swatch)
			var caption:=Label.new();caption.text=entry[1][i]
			caption.add_theme_font_size_override("font_size",20);caption.add_theme_color_override("font_color",INK)
			row.add_child(caption)
			legend_rows.add_child(row)
	legend.reset_size()
	layout()
	layout.call_deferred()

## Bottom of the free map area: the bottom drawer starts at H-330 (bottom_ui.gd), keep 12 px clear.
static func available_bottom(viewport:Vector2)->float:return viewport.y-330-12

func layout()->void:
	var screen:=get_viewport_rect().size
	var height:=get_combined_minimum_size().y
	size=Vector2(WIDTH,height)
	var bottom:=available_bottom(screen)
	position=Vector2(screen.x-MARGIN-WIDTH,maxf(8,roundf((bottom-height)/2)))
	if legend==null or not legend.visible:return
	var legend_height:=legend.get_combined_minimum_size().y
	legend.size=Vector2(LEGEND_WIDTH,legend_height)
	var selected:Button=null
	for id in buttons:
		if buttons[id].button_pressed:selected=buttons[id]
	var center:=position.y+height/2
	if selected!=null:center=position.y+PAD+selected.get_index()*(BUTTON.y+GAP)+BUTTON.y/2
	legend.position=Vector2(position.x-LEGEND_GAP-LEGEND_WIDTH,clampf(roundf(center-legend_height/2),position.y,maxf(position.y,bottom-legend_height)))
