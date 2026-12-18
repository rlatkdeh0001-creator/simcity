extends VBoxContainer
## F5c trade tab (user choice s1-C revised): goods x neighbours price table, contract list
## with cancel, and a blue two-row edit box. Reads/writes only the city contract API.
const Trade=preload("res://core/trade_contracts.gd")
const Money=preload("res://core/currency_label.gd")
const Economy=preload("res://core/economy_config.gd")
const INK:=Color("edf4f5")
const BASE:=Color("142b37")
const LINE:=Color("38515e")
const BLUE:=Color("36b7ff")
const RED:=Color("d63a2f")
const ROW:=46
signal changed
var city
var side:="buy"
var selected:={} # {"neighbor":id,"good":id}
var pending_cancel:=-1
var body:HBoxContainer
var grid:GridContainer
var side_buttons:Dictionary={}
var headers:Array[BoxContainer]=[]
var icons:Array[Control]=[]
var cells:Dictionary={} # "neighbor/good" -> Button
var goods_labels:Array[Label]=[]
var list_column:VBoxContainer
var count_label:Label
var list:VBoxContainer
var cards:Dictionary={} # contract id -> {"panel","button","detail"}
var totals:Dictionary={}
var edit:PanelContainer
var edit_row:HBoxContainer
var edit_left:VBoxContainer
var edit_right:VBoxContainer
var title:Label
var price_label:Label
var monthly_label:Label
var total_label:Label
var sign_button:Button
var quantity:HSlider
var months:HSlider
var quantity_value:Label
var months_value:Label
var last_result:Dictionary={}

class PlaceIcon extends Control:
	## Square = region, centre diamond = our city, blue corner triangle = this neighbour's side.
	var corner:=0
	func _init(value:int):
		corner=value;custom_minimum_size=Vector2(40,40);mouse_filter=Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal=Control.SIZE_SHRINK_CENTER;size_flags_vertical=Control.SIZE_SHRINK_CENTER
	func _draw():
		var s:=minf(size.x,size.y)-2.0
		var o:=Vector2((size.x-s)/2.0,(size.y-s)/2.0)
		var top:=o+Vector2(s/2,0);var right:=o+Vector2(s,s/2);var bottom:=o+Vector2(s/2,s);var left:=o+Vector2(0,s/2)
		var corners:=[o+Vector2(s,0),o+Vector2(s,s),o+Vector2(0,s),o]
		var sides:=[[top,right],[right,bottom],[bottom,left],[left,top]]
		draw_colored_polygon(PackedVector2Array([sides[corner][0],corners[corner],sides[corner][1]]),Color("36b7ff"))
		draw_colored_polygon(PackedVector2Array([top,right,bottom,left]),Color("38515e"))
		draw_polyline(PackedVector2Array([top,right,bottom,left,top]),Color("edf4f5"),2.0)
		draw_rect(Rect2(o,Vector2(s,s)),Color("edf4f5"),false,2.0)

static func corner_of(edge:String)->int:
	return {"y_min":0,"x_max":1,"y_max":2,"x_min":3}.get(edge,0)

func box(color:Color,border:Color,width:int=1,radius:int=8,margin:int=8)->StyleBoxFlat:
	var s:=StyleBoxFlat.new();s.bg_color=color;s.border_color=border;s.set_border_width_all(width);s.set_corner_radius_all(radius)
	s.content_margin_left=margin;s.content_margin_right=margin;s.content_margin_top=2;s.content_margin_bottom=2
	return s
func label(parent:Node,caption:String,pixels:int=18,color:Color=INK)->Label:
	var l:=Label.new();l.text=caption;l.add_theme_font_size_override("font_size",pixels);l.add_theme_color_override("font_color",color)
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;parent.add_child(l);return l
func money(parent:Node,pixels:int=18)->Label:
	var l:=Money.new();l.text="—";l.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size",pixels);parent.add_child(l);return l
func style_button(b:Button,fill:Color,border:Color,font:Color,width:int=1):
	for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		var s:=box(fill,border,width)
		if state=="focus":s=box(fill,BLUE,2);s.draw_center=false
		elif state in ["hover","hover_pressed"] and fill==BASE:s.border_color=BLUE
		b.add_theme_stylebox_override(state,s)
	for state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color","font_disabled_color"]:
		b.add_theme_color_override(state,font)
func button(parent:Node,caption:String)->Button:
	var b:=Button.new();b.text=caption;b.custom_minimum_size=Vector2(56,40);b.add_theme_font_size_override("font_size",18)
	style_button(b,BASE,LINE,INK);parent.add_child(b);return b
func circle(radius:int,fill:Color,ring:Color)->ImageTexture:
	var image:=Image.create(radius*2,radius*2,false,Image.FORMAT_RGBA8)
	for y in radius*2:
		for x in radius*2:
			var d:=Vector2(x+.5-radius,y+.5-radius).length()
			if d<=radius-.5:image.set_pixel(x,y,ring if d>radius-4.5 else fill)
	return ImageTexture.create_from_image(image)
func slider(parent:Node,name_:String)->HSlider:
	var s:=HSlider.new();s.name=name_;s.size_flags_horizontal=Control.SIZE_EXPAND_FILL;s.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size=Vector2(120,40);s.scrollable=false
	var knob:=circle(20,INK,BLUE)
	for icon in ["grabber","grabber_highlight","grabber_disabled"]:s.add_theme_icon_override(icon,knob)
	var track:=StyleBoxFlat.new();track.bg_color=LINE;track.set_corner_radius_all(4);track.content_margin_top=4;track.content_margin_bottom=4
	var filled:=track.duplicate();filled.bg_color=BLUE
	s.add_theme_stylebox_override("slider",track)
	for area in ["grabber_area","grabber_area_highlight"]:s.add_theme_stylebox_override(area,filled)
	s.value_changed.connect(func(_v):update_draft())
	parent.add_child(s);return s

func _ready():
	name="TradePanel";size_flags_vertical=Control.SIZE_EXPAND_FILL;size_flags_horizontal=Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",10)
	body=HBoxContainer.new();body.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_theme_constant_override("separation",16);add_child(body)
	grid=GridContainer.new();grid.name="TradeTable";grid.columns=5;grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL;grid.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	grid.add_theme_constant_override("h_separation",8);grid.add_theme_constant_override("v_separation",4);body.add_child(grid)
	var toggles:=HBoxContainer.new();toggles.add_theme_constant_override("separation",6);toggles.custom_minimum_size.x=124;toggles.alignment=BoxContainer.ALIGNMENT_BEGIN
	grid.add_child(toggles)
	for pair in [["buy","사기"],["sell","팔기"]]:
		var b:=button(toggles,pair[1]);b.name="TradeSide_"+pair[0];b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.pressed.connect(set_side.bind(pair[0]));side_buttons[pair[0]]=b
	for n:Dictionary in Trade.neighbors():
		var head:=BoxContainer.new();head.name="TradeHead_"+n.id;head.vertical=true;head.alignment=BoxContainer.ALIGNMENT_CENTER;head.add_theme_constant_override("separation",2)
		head.size_flags_horizontal=Control.SIZE_EXPAND_FILL;head.custom_minimum_size.x=96;grid.add_child(head);headers.append(head)
		var icon:=PlaceIcon.new(corner_of(n.edge));icon.name="Place";head.add_child(icon);icons.append(icon)
		var caption:=label(head,n.name,18);caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for g:Dictionary in Trade.goods():
		var row_label:=label(grid,g.label+(" "+g.unit if g.unit!="" else ""),18);row_label.custom_minimum_size=Vector2(124,ROW);goods_labels.append(row_label)
		for n:Dictionary in Trade.neighbors():
			var cell:=Button.new();cell.name="Cell_%s_%s"%[n.id,g.id];cell.clip_text=true;cell.custom_minimum_size=Vector2(96,ROW)
			cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL;cell.add_theme_font_size_override("font_size",18)
			cell.pressed.connect(select.bind(n.id,g.id));grid.add_child(cell);cells[n.id+"/"+g.id]=cell
	body.add_child(VSeparator.new())
	list_column=VBoxContainer.new();list_column.name="TradeContracts";list_column.custom_minimum_size.x=320;list_column.add_theme_constant_override("separation",6);body.add_child(list_column)
	count_label=label(list_column,"계약 0",20)
	var scroll:=ScrollContainer.new();scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.follow_focus=true;list_column.add_child(scroll)
	list=VBoxContainer.new();list.size_flags_horizontal=Control.SIZE_EXPAND_FILL;list.add_theme_constant_override("separation",6);scroll.add_child(list)
	var sums:=VBoxContainer.new();sums.add_theme_constant_override("separation",0);list_column.add_child(sums)
	for pair in [["purchase","계약 수입품 구입"],["sales","수입품 판매"],["export_income","수출 대금"],["penalty","계약 위약금"],["stock","창고 재고"],["net","교역 수지"]]:
		var row:=HBoxContainer.new();sums.add_child(row);row.name="Total_"+pair[0]
		label(row,pair[1],18).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		totals[pair[0]]=money(row)
	edit=PanelContainer.new();edit.name="TradeEdit";var frame:=box(BASE,BLUE,2,10,12);frame.content_margin_top=3;frame.content_margin_bottom=3
	edit.add_theme_stylebox_override("panel",frame);add_child(edit)
	edit_row=HBoxContainer.new();edit.add_child(edit_row)
	edit_left=VBoxContainer.new();edit_left.size_flags_horizontal=Control.SIZE_EXPAND_FILL;edit_left.add_theme_constant_override("separation",0);edit_row.add_child(edit_left)
	edit_right=VBoxContainer.new();edit_right.add_theme_constant_override("separation",0);edit_row.add_child(edit_right)
	var a:=line(edit_left);title=label(a,"—",20);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title.clip_text=true
	price_label=money(a);monthly_label=money(a,20)
	var b:=line(edit_left);label(b,"매달 공급량")
	quantity=slider(b,"TradeQuantity");quantity_value=label(b,"",18);quantity_value.custom_minimum_size.x=118;quantity_value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var c:=line(edit_right);total_label=money(c);total_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT;total_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sign_button=Button.new();sign_button.name="TradeSign";sign_button.text="계약 맺기";sign_button.custom_minimum_size=Vector2(112,40);sign_button.add_theme_font_size_override("font_size",18)
	style_button(sign_button,BLUE,BLUE,BASE);sign_button.add_theme_stylebox_override("disabled",box(LINE,LINE));sign_button.add_theme_color_override("font_disabled_color",INK)
	sign_button.pressed.connect(sign);c.add_child(sign_button)
	var d:=line(edit_right);label(d,"기간")
	months=slider(d,"TradeMonths");months_value=label(d,"",18);months_value.custom_minimum_size.x=64;months_value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	months.min_value=1;months.max_value=Trade.Rules.data.max_months;months.step=1;months.set_value_no_signal(Trade.Rules.data.default_months)
	body.resized.connect(sync_layout);list_column.resized.connect(sync_layout)
	select(Trade.neighbors()[0].id,Trade.goods()[0].id)
func line(parent:Node)->HBoxContainer:
	var h:=HBoxContainer.new();h.custom_minimum_size.y=44;h.add_theme_constant_override("separation",12);parent.add_child(h);return h

func sync_layout():
	# Column headers: icon beside the name when wide (1920), icon above the name when narrow (1280).
	list_column.custom_minimum_size.x=390.0 if size.x>1400 else 320.0
	var column:float=(body.size.x-list_column.custom_minimum_size.x-40-124-32)/4.0
	var narrow:bool=column<160
	for head in headers:
		if head.vertical!=narrow:head.vertical=narrow;head.add_theme_constant_override("separation",2 if narrow else 8)
	# Rows stay 46px in the 1280x820 window and grow to the mock's taller rows when there is room.
	var gap:int=4 if narrow else 12
	if grid.get_theme_constant("v_separation")!=gap:grid.add_theme_constant_override("v_separation",gap)
	var head_height:float=68.0 if narrow else 48.0
	var row_height:float=clampf(floorf((body.size.y-head_height-gap*8)/8.0),ROW,56)
	for row_label in goods_labels:
		if row_label.custom_minimum_size.y!=row_height:row_label.custom_minimum_size.y=row_height
	for cell:Button in cells.values():
		if cell.custom_minimum_size.y!=row_height:cell.custom_minimum_size.y=row_height
	# Edit box halves line up under the table and under the contract list.
	var frame:StyleBox=edit.get_theme_stylebox("panel")
	var right_width:float=maxf(0,list_column.size.x-frame.get_margin(SIDE_RIGHT))
	if edit_right.custom_minimum_size.x!=right_width:edit_right.custom_minimum_size.x=right_width
	var split:int=roundi(list_column.position.x-grid.position.x-grid.size.x)
	if edit_row.get_theme_constant("separation")!=split:edit_row.add_theme_constant_override("separation",split)

func bind(model):
	city=model;pending_cancel=-1
	if city!=null:refresh()
func set_side(value:String):
	side=value;refresh()
func select(nid:String,gid:String):
	var g:=Trade.good(gid)
	var same:bool=selected.get("good","")==gid
	selected={"neighbor":nid,"good":gid}
	if not same:
		quantity.min_value=g.step;quantity.max_value=g.max_quantity;quantity.step=g.step;quantity.set_value_no_signal(g.default_quantity)
	refresh()
func contract_at(nid:String,gid:String,s:String)->Dictionary:
	if city==null:return {}
	for c:Dictionary in city.trade.contracts:
		if c.neighbor==nid and c.good==gid and c.side==s:return c
	return {}
func price_text(p10:int)->String:return "%d.%d"%[p10/10,p10%10]
func format(tenths:float)->String:return Economy.format_amount(roundi(tenths))
func update_draft():
	if selected.is_empty() or quantity==null:return
	var g:=Trade.good(selected.good);var n:=Trade.neighbor(selected.neighbor)
	var p10:=Trade.price10(selected.neighbor,selected.good,side)
	var q:=int(quantity.value);var m:=int(months.value)
	title.text="%s · %s · %s"%[n.name,g.label,"사기" if side=="buy" else "팔기"]
	price_label.text="× "+(price_text(p10)+" "+Economy.CURRENCY_SYMBOL if p10>0 else "—")
	monthly_label.text="= "+(format(q*p10/10.0)+"/월" if p10>0 else "—")
	total_label.text="%d달 합계 "%m+(format(q*p10*m/10.0) if p10>0 else "—")
	quantity_value.text="%d %s"%[q,g.unit if g.unit!="" else "단위"]
	months_value.text="%d달"%m
	var error:Dictionary={"reason":""} if city==null else city.trade_contract_error(selected.neighbor,selected.good,side,q,m)
	sign_button.disabled=city==null or not error.is_empty()
	sign_button.tooltip_text=str(error.get("reason",""))

func sign():
	if city==null or selected.is_empty():return
	last_result=city.sign_trade_contract(selected.neighbor,selected.good,side,int(quantity.value),int(months.value))
	refresh();changed.emit()
func cancel_pressed(id:int):
	if city==null:return
	if pending_cancel!=id:
		pending_cancel=id;refresh();return
	last_result=city.cancel_trade_contract(id);pending_cancel=-1
	refresh();changed.emit()

func refresh():
	if city==null or not is_node_ready():return
	for s in side_buttons:
		var on:bool=s==side
		style_button(side_buttons[s],BASE,BLUE if on else LINE,INK,2 if on else 1)
	for n:Dictionary in Trade.neighbors():
		for g:Dictionary in Trade.goods():
			var cell:Button=cells[n.id+"/"+g.id]
			var p10:=Trade.price10(n.id,g.id,side)
			var deal:=contract_at(n.id,g.id,side)
			var chosen:bool=selected.get("neighbor","")==n.id and selected.get("good","")==g.id
			cell.disabled=p10<=0
			if p10<=0:
				cell.text="—";style_button(cell,BASE,BASE,LINE);continue
			cell.text=price_text(p10)+(" · %d"%deal.quantity if not deal.is_empty() else "")
			if chosen:style_button(cell,BLUE,BLUE,BASE)
			elif not deal.is_empty():style_button(cell,BASE,BLUE,INK,2)
			else:style_button(cell,BASE,LINE,INK)
	refresh_list()
	var t:Dictionary=city.trade;var month:=Trade.month(t)
	for key in ["purchase","sales","export_income","penalty"]:totals[key].text=format(float(month.get(key,0.0))) if not month.is_empty() else "—"
	# Penalties are rare; the row shows only in a month that has one (net always includes it).
	totals.penalty.get_parent().visible=float(month.get("penalty",0.0))>0
	totals.stock.text=format(Trade.stock_value10(t)/10.0)
	totals.net.text=format(Trade.net(month)) if not month.is_empty() else "—"
	update_draft()
func refresh_list():
	var t:Dictionary=city.trade
	count_label.text="계약 %d"%t.contracts.size()
	var alive:={}
	for c:Dictionary in t.contracts:
		alive[int(c.id)]=true
		if not cards.has(int(c.id)):make_card(c)
		var card:Dictionary=cards[int(c.id)]
		var n:=Trade.neighbor(c.neighbor);var g:=Trade.good(c.good)
		var confirm:bool=pending_cancel==int(c.id)
		card.name_label.text="%s · %s"%[n.name,g.label]
		card.detail.text=("위약금 "+format(Trade.monthly10(c)/10.0)) if confirm else "%s %d%s · %s · %d달"%["사기" if c.side=="buy" else "팔기",c.quantity," "+g.unit if g.unit!="" else "",format(Trade.monthly10(c)/10.0),c.remaining]
		card.detail.add_theme_color_override("font_color",RED if confirm else INK)
		card.panel.add_theme_stylebox_override("panel",box(BASE,RED if confirm else LINE,2 if confirm else 1,8,10))
		card.button.text="확인" if confirm else "해지"
		style_button(card.button,RED if confirm else BASE,RED if confirm else LINE,INK)
	for id in cards.keys():
		if not alive.has(id):
			cards[id].panel.queue_free();cards.erase(id)
			if pending_cancel==id:pending_cancel=-1
func make_card(c:Dictionary):
	var panel:=PanelContainer.new();panel.name="Contract_%d"%c.id;list.add_child(panel)
	var row:=HBoxContainer.new();row.add_theme_constant_override("separation",8);panel.add_child(row)
	var text:=VBoxContainer.new();text.size_flags_horizontal=Control.SIZE_EXPAND_FILL;text.add_theme_constant_override("separation",0);row.add_child(text)
	var name_label:=label(text,"",18);name_label.clip_text=true
	var detail:=Money.new();detail.add_theme_font_size_override("font_size",18);text.add_child(detail)
	var b:=button(row,"해지");b.name="Cancel_%d"%c.id;b.custom_minimum_size=Vector2(72,40);b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cancel_pressed.bind(int(c.id)))
	cards[int(c.id)]={"panel":panel,"name_label":name_label,"detail":detail,"button":b}
func focusables()->Array:
	var result:Array=[side_buttons.buy,side_buttons.sell]
	for n:Dictionary in Trade.neighbors():
		for g:Dictionary in Trade.goods():
			var cell:Button=cells[n.id+"/"+g.id]
			if not cell.disabled:result.append(cell)
	for id in cards:result.append(cards[id].button)
	result.append_array([quantity,months,sign_button])
	return result
