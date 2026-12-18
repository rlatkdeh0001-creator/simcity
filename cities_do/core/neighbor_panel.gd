extends PanelContainer
## F5d neighbour town panel (user choice s2-A revised): right column with place icon, name,
## population, state, health and relation bars, specialties, our contracts with the town (read
## from the F5c contract list), dependency (>60%) warnings, a warning-stage event and [교역 탭].
const Towns=preload("res://core/neighbor_towns.gd")
const TradePanel=preload("res://core/trade_panel.gd")
const Money=preload("res://core/currency_label.gd")
const INK:=Color("edf4f5")
const BASE:=Color("142b37")
const LINE:=Color("38515e")
const BLUE:=Color("36b7ff")
const RED:=Color("d63a2f")
signal closed
signal trade_requested(id:String)
var city
var town:=""
var dock:Control
var icon:Control
var title:Label
var close_button:Button
var population_value:Label
var state_value:Label
var health_label:Label
var relation_label:Label
var health_bar:ProgressBar
var relation_bar:ProgressBar
var specialty_box:HBoxContainer
var deal_list:VBoxContainer
var deal_rows:Array=[] # [text label, amount label]
var warning_list:VBoxContainer
var trade_button:Button
var box_root:VBoxContainer

class Mark extends Control:
	## Warning triangle drawn as a shape (no glyph dependency).
	var color:=Color("d63a2f")
	func _init():custom_minimum_size=Vector2(22,22);mouse_filter=Control.MOUSE_FILTER_IGNORE;size_flags_vertical=Control.SIZE_SHRINK_CENTER
	func _draw():
		draw_colored_polygon(PackedVector2Array([Vector2(11,1),Vector2(21,20),Vector2(1,20)]),color)
		draw_rect(Rect2(10,7,2,7),Color("142b37"));draw_rect(Rect2(10,16,2,2),Color("142b37"))

func skin(fill:Color,border:Color,width:int=1,radius:int=8,margin:int=10)->StyleBoxFlat:
	var s:=StyleBoxFlat.new();s.bg_color=fill;s.border_color=border;s.set_border_width_all(width);s.set_corner_radius_all(radius)
	s.content_margin_left=margin;s.content_margin_right=margin;s.content_margin_top=margin;s.content_margin_bottom=margin
	return s
func label(parent:Node,caption:String,pixels:int=18,color:Color=INK)->Label:
	var l:=Label.new();l.text=caption;l.add_theme_font_size_override("font_size",pixels);l.add_theme_color_override("font_color",color)
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;parent.add_child(l);return l
func bar(parent:Node)->ProgressBar:
	var b:=ProgressBar.new();b.show_percentage=false;b.custom_minimum_size=Vector2(0,10);b.max_value=100
	var back:=StyleBoxFlat.new();back.bg_color=LINE;var fill:=StyleBoxFlat.new();fill.bg_color=BLUE
	b.add_theme_stylebox_override("background",back);b.add_theme_stylebox_override("fill",fill);parent.add_child(b);return b
func style_button(b:Button,fill:Color,border:Color,font:Color):
	for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		var s:=skin(fill,border,1,8,12);s.content_margin_top=4;s.content_margin_bottom=4
		if state=="focus":s.border_color=INK if fill==BLUE else BLUE;s.set_border_width_all(2);s.draw_center=false
		elif state in ["hover","hover_pressed"]:s.border_color=INK if fill==BLUE else BLUE
		b.add_theme_stylebox_override(state,s)
	for state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color","font_disabled_color"]:
		b.add_theme_color_override(state,font)
func separator(parent:Node):
	var line:=ColorRect.new();line.color=LINE;line.custom_minimum_size=Vector2(0,2);line.mouse_filter=Control.MOUSE_FILTER_IGNORE;parent.add_child(line)

func _ready():
	name="NeighborPanel";hide();mouse_filter=Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel",skin(BASE,LINE,2,8,16))
	box_root=VBoxContainer.new();box_root.add_theme_constant_override("separation",10);add_child(box_root)
	var head:=HBoxContainer.new();head.add_theme_constant_override("separation",12);box_root.add_child(head)
	icon=TradePanel.PlaceIcon.new(0);icon.name="Place";icon.custom_minimum_size=Vector2(44,44);head.add_child(icon)
	title=label(head,"",26);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	close_button=Button.new();close_button.name="Close";close_button.text="×";close_button.custom_minimum_size=Vector2(44,44)
	close_button.add_theme_font_size_override("font_size",22);style_button(close_button,BASE,LINE,INK);head.add_child(close_button)
	close_button.pressed.connect(close)
	var grid:=GridContainer.new();grid.columns=2;grid.add_theme_constant_override("h_separation",20);grid.add_theme_constant_override("v_separation",4);box_root.add_child(grid)
	for caption in ["인구","상태"]:label(grid,caption).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	population_value=label(grid,"",22);state_value=label(grid,"",22)
	health_label=label(grid,"");relation_label=label(grid,"")
	health_bar=bar(grid);relation_bar=bar(grid)
	for b in [health_bar,relation_bar]:b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	specialty_box=HBoxContainer.new();specialty_box.add_theme_constant_override("separation",10);box_root.add_child(specialty_box)
	separator(box_root)
	label(box_root,"우리와의 거래",18,BLUE)
	deal_list=VBoxContainer.new();deal_list.add_theme_constant_override("separation",4);box_root.add_child(deal_list)
	separator(box_root)
	warning_list=VBoxContainer.new();warning_list.add_theme_constant_override("separation",8);box_root.add_child(warning_list)
	var spacer:=Control.new();spacer.size_flags_vertical=Control.SIZE_EXPAND_FILL;spacer.mouse_filter=Control.MOUSE_FILTER_IGNORE;box_root.add_child(spacer)
	trade_button=Button.new();trade_button.name="TradeTab";trade_button.text="교역 탭";trade_button.custom_minimum_size=Vector2(0,48)
	trade_button.add_theme_font_size_override("font_size",20);style_button(trade_button,BLUE,BLUE,BASE);box_root.add_child(trade_button)
	trade_button.pressed.connect(func():trade_requested.emit(town))
	get_viewport().size_changed.connect(sync_layout)

## Right column from the top to just above the bottom dock (s2-A: 1920 x 1404-1900, 1280 x 826-1262).
func sync_layout():
	var view:=get_viewport_rect().size
	var width:=496.0 if view.x>=1600 else 436.0
	var top:=20.0 if view.x>=1600 else 18.0
	var bottom:=view.y-20.0
	if dock!=null and dock.is_visible_in_tree():bottom=dock.get_global_rect().position.y-14.0
	position=Vector2(view.x-width-18.0,top);size=Vector2(width,maxf(bottom-top,get_combined_minimum_size().y))

func open(model,id:String):
	if city!=null and city!=model:
		for s in [city.economic_changed,city.clock.day_changed]:
			if s.is_connected(_changed):s.disconnect(_changed)
	city=model;town=id
	for s in [city.economic_changed,city.clock.day_changed]:
		if not s.is_connected(_changed):s.connect(_changed)
	show();refresh();sync_layout();close_button.grab_focus()

func _changed(_a=null,_b=null):
	if visible:refresh()

func close():
	if not visible:return
	hide();town="";closed.emit()

func refresh():
	if city==null or town=="":return
	var d:=Towns.def(town)
	var t:Dictionary=city.neighbor_towns.towns[town]
	icon.corner=TradePanel.corner_of(d.edge);icon.queue_redraw()
	title.text=str(d.development_name)
	population_value.text=city.Economy.format_number(int(t.population))
	state_value.text=Towns.state_name(int(t.health))
	health_label.text="건전도 %d"%int(t.health);relation_label.text="관계 %d"%int(t.relation)
	health_bar.value=int(t.health);relation_bar.value=int(t.relation)
	for child in specialty_box.get_children():specialty_box.remove_child(child);child.queue_free()
	label(specialty_box,"특산")
	for caption in Towns.specialties(town):
		var chip:=PanelContainer.new();var s:=skin(BASE,LINE,2,8,12);s.content_margin_top=6;s.content_margin_bottom=6
		chip.add_theme_stylebox_override("panel",s);specialty_box.add_child(chip);label(chip,caption)
	for child in deal_list.get_children():deal_list.remove_child(child);child.queue_free()
	deal_rows.clear()
	var deals:=Towns.deals(city,town)
	if deals.is_empty():label(deal_list,"거래 없음")
	for row:Dictionary in deals:
		var line:=HBoxContainer.new();line.custom_minimum_size=Vector2(0,36);deal_list.add_child(line)
		var text:=label(line,row.text);text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var amount:=Money.new();amount.text=row.amount;amount.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		amount.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;amount.add_theme_font_size_override("font_size",18);line.add_child(amount)
		deal_rows.append([text,amount])
	for child in warning_list.get_children():warning_list.remove_child(child);child.queue_free()
	for row:Dictionary in Towns.dependencies(city,town):notice(row.text,"",RED)
	for event:Array in Towns.event_rows(city.neighbor_towns,town):notice(event[0],event[1],BLUE)

func notice(caption:String,detail:String,color:Color):
	var panel:=PanelContainer.new();panel.name="Dependency" if color==RED else "Event"
	var s:=skin(BASE,color,2,8,12);s.content_margin_top=6;s.content_margin_bottom=6
	panel.add_theme_stylebox_override("panel",s);warning_list.add_child(panel)
	var row:=HBoxContainer.new();row.add_theme_constant_override("separation",10);panel.add_child(row)
	var mark:=Mark.new();mark.color=color;row.add_child(mark)
	var texts:=HBoxContainer.new();texts.add_theme_constant_override("separation",10);row.add_child(texts)
	label(texts,caption,18)
	if detail!="":label(texts,detail,18)

func texts()->Array:
	var result:=[]
	for l in find_children("*","Label",true,false):result.append(l.text)
	return result
