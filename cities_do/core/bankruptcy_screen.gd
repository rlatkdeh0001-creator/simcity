extends CanvasLayer
## F5b (user choice s3-B, docs/concepts/f5-economy-20261217): 3-month deficit warning band at the
## top centre and the 6-month bankruptcy face on the right with the saved-city list and new game.
## Reads the existing loan verdict only (loan_account.gd negative_days/bankrupt); never decides it.
const Money=preload("res://core/currency_label.gd")
const Economy=preload("res://core/economy_config.gd")
const ContainerFile=preload("res://core/save_file.gd")
const Clock=preload("res://core/city_clock.gd")
const BG:=Color("142b37")
const LINE:=Color("38515e")
const INK:=Color("edf4f5")
const ACCENT:=Color("36b7ff")
const RED:=Color("d63a2f")
const SAVE_EXTENSION:=".cdsave"
signal budget_requested
signal loan_requested
signal load_requested(path:String)
signal new_game_requested

class WarnIcon extends Control:
	## Vector warning triangle (mockup glyph 'warn'), opaque red with a cut-out mark.
	func _init(pixels:int):custom_minimum_size=Vector2(pixels,pixels);mouse_filter=Control.MOUSE_FILTER_IGNORE;size_flags_vertical=Control.SIZE_SHRINK_CENTER
	func _draw():
		var s:=size.x/24.0
		draw_colored_polygon(PackedVector2Array([Vector2(12,1)*s,Vector2(23,21)*s,Vector2(1,21)*s]),RED)
		draw_rect(Rect2(Vector2(10.7,8)*s,Vector2(2.6,6)*s),BG)
		draw_rect(Rect2(Vector2(10.7,16)*s,Vector2(2.6,2.6)*s),BG)

var city
var save_dir:="user://saves"
var band:PanelContainer
var band_title:Label
var band_detail:Label
var budget_button:Button
var loan_button:Button
var screen:Control
var panel:PanelContainer
var date_label:Label
var pip_caption:Label
var pips:HBoxContainer
var funds_label:Label
var balance_label:Label
var save_list:VBoxContainer
var save_scroll:ScrollContainer
var empty_label:Label
var status_label:Label
var new_game_button:Button
var save_buttons:Array[Button]=[]
var save_paths:Array[String]=[]
var bold:FontVariation
var _screen_key:=""
var monthly_balance:Variant=null

func _init():
	name="BankruptcyLayer";layer=90
	bold=FontVariation.new();bold.variation_embolden=0.7

func face(background:Color,border:Color,width:int=2,radius:int=7)->StyleBoxFlat:
	var s:=StyleBoxFlat.new();s.bg_color=background;s.border_color=border;s.set_border_width_all(width);s.set_corner_radius_all(radius)
	s.content_margin_left=12;s.content_margin_right=12;s.content_margin_top=4;s.content_margin_bottom=4
	return s

func label(parent:Node,caption:String,pixels:int=20,strong:=false,color:=INK)->Label:
	var l:=Label.new();l.text=caption;l.add_theme_font_size_override("font_size",pixels);l.add_theme_color_override("font_color",color)
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if strong:l.add_theme_font_override("font",bold)
	parent.add_child(l);return l

func button(parent:Node,caption:String,height:int,primary:=false)->Button:
	var b:=Button.new();b.text=caption;b.custom_minimum_size=Vector2(56,height);b.add_theme_font_size_override("font_size",20)
	var fill:=ACCENT if primary else BG
	b.add_theme_stylebox_override("normal",face(fill,ACCENT if primary else LINE))
	b.add_theme_stylebox_override("hover",face(fill,ACCENT if primary else ACCENT))
	b.add_theme_stylebox_override("pressed",face(LINE if not primary else ACCENT,ACCENT,3))
	var focus_face:=face(BG,INK if primary else ACCENT,3);focus_face.draw_center=false
	b.add_theme_stylebox_override("focus",focus_face) # s3-B 'sel': 3px accent border marks the chosen card
	var ink:=BG if primary else INK
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:b.add_theme_color_override(state,ink)
	if primary:b.add_theme_font_override("font",bold)
	parent.add_child(b);return b

func _ready():
	var root:=Control.new();root.name="BankruptcyRoot";root.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(root);root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Warning band: 600x64, centred, 14px below the top edge, 3px red border (s3-B overlay).
	band=PanelContainer.new();band.name="DeficitWarningBand";root.add_child(band)
	var band_face:=face(BG,RED,3,6);band_face.content_margin_left=14;band_face.content_margin_right=10;band_face.content_margin_top=0;band_face.content_margin_bottom=0
	band.add_theme_stylebox_override("panel",band_face)
	band.anchor_left=0.5;band.anchor_right=0.5;band.offset_left=-300;band.offset_right=300;band.offset_top=14;band.offset_bottom=78
	var row:=HBoxContainer.new();row.add_theme_constant_override("separation",12);band.add_child(row)
	row.add_child(WarnIcon.new(28))
	band_title=label(row,"적자 3달째",22,true)
	band_detail=label(row,"파산까지 3달",20)
	var spacer:=Control.new();spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL;spacer.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(spacer)
	budget_button=button(row,"예산",44);budget_button.name="WarningBudget";budget_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	loan_button=button(row,"대출",44);loan_button.name="WarningLoan";loan_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	budget_button.pressed.connect(func():budget_requested.emit())
	loan_button.pressed.connect(func():loan_requested.emit())
	band.hide()
	# Bankruptcy: opaque shade (same screen mix as the budget window) + right face.
	screen=Control.new();screen.name="BankruptcyScreen";screen.mouse_filter=Control.MOUSE_FILTER_STOP;root.add_child(screen);screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade:=ColorRect.new();shade.name="BankruptcyShade";shade.mouse_filter=Control.MOUSE_FILTER_IGNORE;screen.add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader:=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D background : hint_screen_texture, repeat_disable, filter_nearest;
void fragment() {
	vec3 scene = texture(background, SCREEN_UV).rgb;
	COLOR = vec4(mix(scene, vec3(20.0, 43.0, 55.0) / 255.0, 0.62), 1.0);
}"""
	var material_shade:=ShaderMaterial.new();material_shade.shader=shader;shade.material=material_shade
	panel=PanelContainer.new();panel.name="BankruptcyPanel";screen.add_child(panel)
	var panel_face:=StyleBoxFlat.new();panel_face.bg_color=BG;panel_face.border_color=RED;panel_face.border_width_left=3
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:panel_face.set_content_margin(side,28)
	panel.add_theme_stylebox_override("panel",panel_face)
	panel.anchor_left=1;panel.anchor_right=1;panel.anchor_top=0;panel.anchor_bottom=1;panel.offset_left=-600;panel.offset_right=0;panel.offset_top=0;panel.offset_bottom=0
	var column:=VBoxContainer.new();column.add_theme_constant_override("separation",12);panel.add_child(column)
	var title:=HBoxContainer.new();title.add_theme_constant_override("separation",14);column.add_child(title)
	title.add_child(WarnIcon.new(36))
	label(title,"파산",36,true,RED).name="BankruptcyTitle"
	var title_fill:=Control.new();title_fill.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title_fill.mouse_filter=Control.MOUSE_FILTER_IGNORE;title.add_child(title_fill)
	date_label=label(title,"",20)
	pips=HBoxContainer.new();pips.add_theme_constant_override("separation",6);column.add_child(pips)
	pip_caption=label(pips,"6달 연속 적자",20);pip_caption.custom_minimum_size.x=pip_caption.get_minimum_size().x+8
	funds_label=stat_row(column,"자금")
	balance_label=stat_row(column,"월 수지")
	var rule:=ColorRect.new();rule.color=LINE;rule.custom_minimum_size.y=2;rule.mouse_filter=Control.MOUSE_FILTER_IGNORE;column.add_child(rule)
	label(column,"불러오기",22,true)
	save_scroll=ScrollContainer.new();save_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;save_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;save_scroll.follow_focus=true;column.add_child(save_scroll)
	save_list=VBoxContainer.new();save_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL;save_list.add_theme_constant_override("separation",12);save_scroll.add_child(save_list)
	empty_label=label(column,"저장된 도시가 없습니다",20);empty_label.hide()
	status_label=label(column,"",20,false,RED);status_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;status_label.hide()
	new_game_button=button(column,"새 게임",60,true);new_game_button.name="BankruptcyNewGame"
	new_game_button.pressed.connect(func():new_game_requested.emit())
	screen.hide()
	get_viewport().size_changed.connect(layout)
	layout()

func stat_row(parent:Node,caption:String)->Label:
	var row:=HBoxContainer.new();row.custom_minimum_size.y=36;parent.add_child(row)
	label(row,caption,20).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var value:=Money.new();value.text="—";value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;value.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	value.add_theme_font_size_override("font_size",20);value.add_theme_font_override("font",bold);row.add_child(value)
	return value

func layout():
	if panel==null:return
	var small:=get_viewport().get_visible_rect().size.x<1600
	panel.offset_left=-540 if small else -600

func warning_visible()->bool:return band!=null and band.visible
func screen_visible()->bool:return screen!=null and screen.visible
func showing()->bool:return warning_visible() or screen_visible()

## Called from the HUD status refresh. `blocked` hides the band while a modal (budget) owns the top.
func sync(model,balance:Variant=null,blocked:=false):
	city=model;monthly_balance=balance
	if city==null or band==null:return
	var loans=city.loans
	var warning_days:=int(loans.config.warning_days);var bankruptcy_days:=int(loans.config.bankruptcy_days)
	band.visible=not loans.bankrupt and loans.negative_days>=warning_days and not blocked
	if band.visible:
		band_title.text="적자 %d달째"%loans.negative_days
		band_detail.text="파산까지 %d달"%maxi(0,bankruptcy_days-loans.negative_days)
	if not loans.bankrupt:
		if screen.visible:screen.hide();_screen_key=""
		return
	var key:="%s|%d"%[str(city.get_instance_id()),loans.negative_days]
	date_label.text="%d년 %d일"%[city.clock.year(),city.clock.day()%Clock.DAYS_PER_YEAR+1]
	funds_label.text=Economy.format_amount(int(city.funds))
	balance_label.text="—" if balance==null else Economy.format_amount(int(balance))
	if key==_screen_key and screen.visible:return
	_screen_key=key
	for pip in pips.get_children():
		if pip is ColorRect:pip.queue_free()
	for i in range(maxi(loans.negative_days,bankruptcy_days)):
		var pip:=ColorRect.new();pip.color=RED;pip.custom_minimum_size=Vector2(18,28);pip.mouse_filter=Control.MOUSE_FILTER_IGNORE;pip.size_flags_vertical=Control.SIZE_SHRINK_CENTER;pips.add_child(pip)
	pip_caption.text="%d달 연속 적자"%loans.negative_days
	status_label.hide()
	refresh_saves()
	screen.show()
	if not save_buttons.is_empty():save_buttons[0].grab_focus()
	else:new_game_button.grab_focus()

## Existing S1 container saves only (header metadata; no thumbnails exist in S1 headers).
static func list_saves(directory:String)->Array:
	var found:Array=[]
	var dir:=DirAccess.open(directory)
	if dir==null:return found
	for file in dir.get_files():
		if not file.ends_with(SAVE_EXTENSION):continue
		var path:=directory.path_join(file)
		var read:=ContainerFile.read(path)
		if not read.ok:continue
		var header:Dictionary=read.header
		var day:=int(header.get("game_day",0))
		found.append({"path":path,"name":str(header.get("city_name","")),"slot":file.trim_suffix(SAVE_EXTENSION),
			"date":"%d년 %d일"%[day/Clock.DAYS_PER_YEAR+1,day%Clock.DAYS_PER_YEAR+1],"modified":FileAccess.get_modified_time(path)})
	found.sort_custom(func(a,b):return a.modified>b.modified or (a.modified==b.modified and a.path<b.path))
	return found

func refresh_saves():
	for child in save_list.get_children():child.queue_free()
	save_buttons.clear();save_paths.clear()
	for entry in list_saves(save_dir):
		var b:=button(save_list,"",76)
		b.name="Save%d"%save_buttons.size();b.alignment=HORIZONTAL_ALIGNMENT_LEFT;b.tooltip_text="이 저장을 불러옵니다"
		var text_box:=VBoxContainer.new();text_box.add_theme_constant_override("separation",4);text_box.mouse_filter=Control.MOUSE_FILTER_IGNORE
		b.add_child(text_box);text_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);text_box.offset_left=16;text_box.alignment=BoxContainer.ALIGNMENT_CENTER
		label(text_box,entry.name if entry.name!="" else entry.slot,20,true)
		label(text_box,"%s · %s"%[entry.date,"개발 저장 (F5)" if entry.slot=="dev" else entry.slot],18)
		b.pressed.connect(func():choose_save(entry.path))
		save_buttons.append(b);save_paths.append(entry.path)
	empty_label.visible=save_buttons.is_empty()

func choose_save(path:String):
	status_label.hide()
	load_requested.emit(path)

func show_error(text:String):
	status_label.text=text;status_label.show()
