extends ScrollContainer
## Only the selected slot is edited. The model owns eligibility, swap locks and publication.
signal selection_changed
signal card_requested(index:int,id:String)

const Economy = preload("res://core/economy_config.gd")
const Money = preload("res://core/currency_label.gd")
const Progress = preload("res://core/city_progress.gd")
const GROUPS = {
	"경제":["enterprise","local","trade"], "환경":["recycling","green","power"],
	"사회":["education","health","patrol"], "도시":["highrise","transit","immigration"]
}
const EFFECTS = {
	"business_growth":"상업·공업 성장", "business_tax":"상업·공업 세수",
	"import_price":"전기·수도 수입가", "happiness":"행복도", "health":"보건",
	"pollution":"오염·소음", "power":"전기 사용", "school_capacity":"학교 정원",
	"growth_threshold":"성장 행복도 기준", "immigration":"저학력 유입",
	"local_first":"지역 생산 우선", "material_price":"물자 가격 상승", "dependency_threshold":"종속 기준 변경",
	"waste":"쓰레기 감소", "recycled_material":"재활용 자재 증가", "industrial_production":"공업 생산 감소",
	"commercial_sales":"상업 매출 감소", "illness":"질병 감소", "crime":"범죄", "traffic":"교통량 감소"
}
const BLUE = Color("36b7ff")
const BORDER = Color("38515e")
const INK = Color("edf4f5")
const BASE = Color("142b37")
var slot_bar := HBoxContainer.new()
var cards := {}
var _contents:Array[VBoxContainer] = []
var _resize_pending := false
var selected := 0
var active_id := ""
var _state := {}
var _icons := {}

func _ready():
	name = "PolicyPanel"
	follow_focus = true
	size_flags_vertical = SIZE_EXPAND_FILL
	slot_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	slot_bar.add_theme_constant_override("separation",16)
	# Reuse the live HUD's vector icons. Standalone budget fixtures have no HUD.
	var hud := get_parent()
	while hud != null and not hud.has_method("icon"): hud = hud.get_parent()
	if hud != null:
		for kind in ["lock","people","banknote","transport"]: _icons[kind] = hud.icon(kind)
	for stage in Progress.Milestones.data.size():
		var row:Dictionary = Progress.Milestones.data[stage]
		while slot_bar.get_child_count() < row.slots: _add_slot(stage,int(row.residents))

func reset():
	selected = 0
	_state.clear()

func _label(parent:Node,caption:String,pixels:int=18,color:Color=INK) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size",pixels)
	label.add_theme_color_override("font_color",color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

func _icon(parent:Node,kind:String) -> Control:
	if not _icons.has(kind):
		return _label(parent,{"lock":"잠김", "people":"인구", "banknote":"월", "transport":""}[kind])
	var image := TextureRect.new()
	image.texture = _icons[kind]
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(20,20)
	image.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image

func _skin(active:bool,strip:bool,fill:Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = BLUE if active else BORDER
	style.set_border_width_all(3 if active else 2)
	if strip: style.border_width_left = 12
	style.set_corner_radius_all(7)
	return style

func _style(button:Button,active:bool,strip:bool):
	var normal := _skin(active,strip,BASE)
	button.add_theme_stylebox_override("disabled",normal)
	button.add_theme_stylebox_override("normal",normal)
	button.add_theme_stylebox_override("hover",_skin(active,strip,BORDER))
	button.add_theme_stylebox_override("pressed",_skin(true,strip,BASE))

func _add_slot(stage:int,residents:int):
	var index := slot_bar.get_child_count()
	var button := Button.new()
	button.name = "Slot_%d" % index
	button.custom_minimum_size.y = 56
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(_select.bind(index))
	slot_bar.add_child(button)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(row)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var locked := HBoxContainer.new()
	locked.name = "Locked"
	locked.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(locked)
	_icon(locked,"lock")
	_label(locked,"%d단계" % stage)
	_icon(locked,"people")
	_label(locked,Economy.format_number(residents))
	_label(row,"",19).name = "Title"
	_icon(row,"lock").name = "Lock"
	_label(row,"").name = "Remaining"

func _select(index:int):
	if slot_bar.get_child(index).disabled: return
	selected = index
	selection_changed.emit()

func _press(id:String):
	if not cards[id].disabled: card_requested.emit(selected,"" if id==active_id else id)

func _build(catalog:Dictionary):
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",16)
	add_child(columns)
	for group:String in GROUPS:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation",12)
		columns.add_child(column)
		var title := _label(column,group,20)
		title.custom_minimum_size.y = 40
		var style := _skin(false,false,BORDER)
		style.content_margin_left = 12
		title.add_theme_stylebox_override("normal",style)
		for id:String in GROUPS[group]: _add_card(column,id,catalog[id])

func _queue_card_fit():
	if _resize_pending: return
	_resize_pending = true
	_fit_cards.call_deferred()

func _fit_cards():
	_resize_pending = false
	# Measure after wrapping at the new column width, not from old button heights.
	var height := 102.0
	for content in _contents:
		height = maxf(height,content.get_combined_minimum_size().y+14)
	for button:Button in cards.values(): button.custom_minimum_size.y = height

func _add_card(column:VBoxContainer,id:String,card:Dictionary):
	var button := Button.new()
	button.name = "Policy_"+id
	button.custom_minimum_size = Vector2(232,102)
	button.pressed.connect(_press.bind(id))
	column.add_child(button)
	cards[id] = button
	var content := VBoxContainer.new()
	content.mouse_filter = MOUSE_FILTER_IGNORE
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation",2)
	button.add_child(content)
	content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	content.offset_left = 21
	content.offset_right = -10
	_contents.append(content)
	content.minimum_size_changed.connect(_queue_card_fit)
	_queue_card_fit()
	var header := HBoxContainer.new()
	header.mouse_filter = MOUSE_FILTER_IGNORE
	content.add_child(header)
	if card.get("passenger_service",false): _icon(header,"transport")
	var title := _label(header,card.name,19)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD
	_icon(header,"banknote")
	var upkeep := Money.new()
	upkeep.name = "Upkeep"
	upkeep.text = Economy.format_amount(int(card.upkeep))
	upkeep.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(upkeep)
	for key:String in card.effects:
		var value:float = card.effects[key]
		var points := key in ["health","happiness","growth_threshold"]
		var delta := roundi(value if points else (value-1.0)*100)
		var good := Progress.is_benefit(key,value)
		var amount := ("+" if delta>0 else "−")+str(absi(delta))+("" if points else "%")
		_detail(content,good,"%s %s" % [EFFECTS[key],amount])
	for key:String in card.pending:
		var good:bool = key in ["local_first","waste","recycled_material","illness","traffic"] or (key=="crime" and card.pending[key]<1.0)
		var caption:String = EFFECTS[key]
		if key=="crime": caption += " 감소" if good else " 증가"
		_detail(content,good,caption+" · 대기",true)
	if id in ["education","transit"]: _detail(content,false,"월 유지비")
	if card.get("passenger_service",false):
		_label(content,"여객 노선 필요",18,Color("ff7a7a")).name = "NoService"

func _detail(content:VBoxContainer,good:bool,caption:String,pending:bool=false):
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	content.add_child(row)
	_label(row,"▲" if good else "▼",18,BLUE if good else Color("ff7a7a")).size_flags_vertical = SIZE_SHRINK_BEGIN
	var label := _label(row,caption,18,Color("9fb3bb") if pending else INK)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.size_flags_horizontal = SIZE_EXPAND_FILL

func refresh(city,bankrupt:bool) -> bool:
	var slots:Array = city.progress.slots
	var state := {"slots":slots,"selected":selected,"bankrupt":bankrupt,"passengers":Progress.has_passengers(city.transit_lines)}
	if state==_state: return false
	_state = state.duplicate(true)
	var catalog:Dictionary = city.policy_catalog()
	if cards.is_empty(): _build(catalog)
	var active := {}
	for button:Button in slot_bar.get_children():
		var index := button.get_index()
		var locked := index>=slots.size()
		button.disabled = locked or bankrupt
		_style(button,not locked and index==selected,false)
		var row := button.get_node("Row")
		row.get_node("Locked").visible = locked
		row.get_node("Title").visible = not locked
		var remaining:int = 0 if locked else slots[index].remaining
		row.get_node("Lock").visible = remaining>0
		row.get_node("Remaining").visible = remaining>0
		row.get_node("Remaining").text = "%d달" % remaining
		if locked: continue
		var slot:Dictionary = slots[index]
		if slot.active: active[slot.id] = index
		var title := "빈 슬롯 %d" % (index+1)
		if not slot.id.is_empty(): title = catalog[slot.id].name+("" if slot.active else " · 꺼짐")
		row.get_node("Title").text = title
	var target:Dictionary = slots[selected] if selected<slots.size() else {}
	active_id = target.id if target.get("active",false) else ""
	for id:String in cards:
		var button:Button = cards[id]
		var swapping:bool = not target.is_empty() and target.id!=id and target.remaining>0
		var blocked:String = catalog[id].blocked
		button.disabled = bankrupt or target.is_empty() or swapping or not blocked.is_empty() or active.get(id,selected)!=selected
		if catalog[id].get("passenger_service",false):
			button.find_child("NoService",true,false).visible = blocked=="requires_transit"
		_style(button,active.has(id),true)
	return true
