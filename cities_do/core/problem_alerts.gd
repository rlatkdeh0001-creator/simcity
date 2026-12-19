extends VBoxContainer
## F6b problem notices (docs/concepts/info-views-20261209/DECISION_KO.md 장면 3, B2 layout: a column
## at the top-left (16,16), rows 360x56 with an 8 px gap, newest on top). Problems only, never success.
## One row per kind with a place count ("3곳"). Pressing a row moves the camera to the next place,
## rings that building (#36b7ff diamond, #142b37 outline) and opens the matching view; × closes the
## row until that problem clears. Read-only over the city: it never changes the simulation.
const NAVY:=Color("142b37")
const SLATE:=Color("38515e")
const INK:=Color("edf4f5")
const BLUE:=Color("36b7ff")
const KINDS:=["power","water","waste","deficit"]
const TITLES:={"power":"전기 부족","water":"물 부족","waste":"쓰레기 가득","deficit":"적자"}
const GLYPHS:={"power":"power","water":"water","waste":"environment","deficit":"banknote"}
const VIEWS:={"power":"power","water":"water","waste":"waste"}
const WIDTH:=360
const ROW_HEIGHT:=56
const GAP:=8
const MARGIN:=16
const CHECK_MS:=1000 # problems are re-read once a second, not every frame
const APPEAR_MS:=3000 # a problem must last this long before its row shows (no one-frame blips)
const REAPPEAR_MS:=30000 # a cleared kind stays away this long, so a flickering problem cannot spam
## The F5b deficit band is 600 px wide and centred at the top (bankruptcy_screen.gd).
const CENTER_BAND_HALF:=300

var view
var auto:=true # tests drive sync(now) themselves
var alerts:={} # kind -> {kind, ids, row, cursor}
var pending:={} # kind -> first ms the problem was seen
var dismissed:={} # kind -> true until the problem clears
var cleared_at:={} # kind -> ms the problem last cleared
var selected:=""
var focus_id:=-1
var ring:Node2D
var _next_check:=0

func _init(hud):
	view=hud
	name="ProblemAlerts"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation",GAP)
	hide()

## The focus ring lives in the world renderer so it follows pan and zoom.
func attach_ring(world_renderer:Node2D)->void:
	ring=Node2D.new();ring.name="ProblemRing";ring.z_index=40
	ring.draw.connect(_draw_ring)
	world_renderer.add_child(ring)

func reset()->void:
	alerts.clear();pending.clear();dismissed.clear();cleared_at.clear()
	selected="";focus_id=-1;_next_check=0
	for row in get_children():row.free()
	hide()
	if ring!=null:ring.queue_redraw()

## Current problems: kind -> building/lot ids (empty for the city-wide deficit).
static func problems(city,balance:Variant,band_visible:bool)->Dictionary:
	var power:=[];var water:=[]
	for b:Dictionary in city.buildings:
		if not b.get("has_power",false):power.append(b.id)
		if not b.get("has_water",false):water.append(b.id)
	var full:Array=city.service_events.state.get("waste",{}).get("full",{}).keys()
	full.sort()
	var result:={}
	if not power.is_empty():result.power=power
	if not water.is_empty():result.water=water
	if not full.is_empty():result.waste=full
	# The F5b band takes over once the deficit is long enough to warn about bankruptcy.
	if balance!=null and float(balance)<0 and not band_visible and not city.loans.bankrupt:result.deficit=[]
	return result

func _process(_delta:float)->void:
	if auto and view!=null and view.city!=null:sync(Time.get_ticks_msec())

func sync(now:int,force:=false)->void:
	if not force and now<_next_check:return
	_next_check=now+CHECK_MS
	var band:bool=view.bankruptcy!=null and view.bankruptcy.warning_visible()
	var found:=problems(view.city,view.monthly_balance,band)
	for kind in KINDS:
		if not found.has(kind):
			if alerts.has(kind) or dismissed.has(kind):cleared_at[kind]=now
			if alerts.has(kind):_remove(kind)
			pending.erase(kind);dismissed.erase(kind)
			continue
		if alerts.has(kind):
			_update(kind,found[kind]);continue
		if dismissed.has(kind) or now-int(cleared_at.get(kind,-REAPPEAR_MS))<REAPPEAR_MS:continue
		if not pending.has(kind):pending[kind]=now
		if now-int(pending[kind])>=APPEAR_MS:
			pending.erase(kind);_add(kind,found[kind])
	visible=get_child_count()>0 and not (view.bankruptcy!=null and view.bankruptcy.screen_visible())
	layout()

func row_width()->float:
	var screen:=get_viewport_rect().size
	# Keep clear of the centred F5b band / event notices (1280: 640-300 = 340 → 316 wide).
	return minf(WIDTH,screen.x/2-CENTER_BAND_HALF-MARGIN-8)

func layout()->void:
	var width:=row_width()
	for row:Control in get_children():
		row.custom_minimum_size=Vector2(width,ROW_HEIGHT)
		row.get_node("Close").position=Vector2(width-50,8)
		row.get_node("Count").position=Vector2(width-58-row.get_node("Count").size.x,12)
	position=Vector2(MARGIN,MARGIN)
	size=Vector2(width,0)
	reset_size()

func _box(border:Color,width:int)->StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=NAVY;box.border_color=border
	box.set_border_width_all(width);box.set_corner_radius_all(7)
	return box

func _add(kind:String,ids:Array)->void:
	var row:=Button.new()
	row.name="Alert_"+kind
	row.focus_mode=Control.FOCUS_NONE
	row.custom_minimum_size=Vector2(row_width(),ROW_HEIGHT)
	row.mouse_force_pass_scroll_events=false
	row.set_meta("kind",kind)
	var content:=HBoxContainer.new()
	content.name="Content";content.position=Vector2(12,0);content.size=Vector2(220,ROW_HEIGHT)
	content.add_theme_constant_override("separation",8);content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	row.add_child(content)
	var glyph:=TextureRect.new()
	glyph.name="Icon";glyph.texture=view.icon(GLYPHS[kind],INK)
	glyph.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;glyph.custom_minimum_size=Vector2(32,32)
	glyph.size_flags_vertical=Control.SIZE_SHRINK_CENTER;glyph.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.add_child(glyph)
	var title:Label=view.label(TITLES[kind],22)
	title.name="Title";title.add_theme_color_override("font_color",INK);title.mouse_filter=Control.MOUSE_FILTER_IGNORE
	content.add_child(title)
	var count:Label=view.label("",18)
	count.name="Count";count.mouse_filter=Control.MOUSE_FILTER_IGNORE
	count.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;count.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var tag:=StyleBoxFlat.new();tag.bg_color=SLATE;tag.set_corner_radius_all(4);tag.content_margin_left=8;tag.content_margin_right=8
	count.add_theme_stylebox_override("normal",tag)
	count.custom_minimum_size=Vector2(52,32)
	row.add_child(count)
	var close:=Button.new()
	close.name="Close";close.focus_mode=Control.FOCUS_NONE;close.text="×"
	close.size=Vector2(40,40);close.custom_minimum_size=Vector2(40,40)
	close.add_theme_font_size_override("font_size",24)
	for state in ["normal","focus","disabled"]:close.add_theme_stylebox_override(state,_box(SLATE,2))
	for state in ["hover","pressed","hover_pressed"]:close.add_theme_stylebox_override(state,_box(BLUE,2))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:close.add_theme_color_override(state,INK)
	close.pressed.connect(dismiss.bind(kind))
	row.add_child(close)
	row.pressed.connect(activate.bind(kind))
	add_child(row);move_child(row,0)
	alerts[kind]={"kind":kind,"ids":ids,"row":row,"cursor":-1}
	_style(row)
	_update(kind,ids)

func _style(row:Button)->void:
	var chosen:bool=row.get_meta("kind")==selected
	for state in ["normal","hover","pressed","focus","hover_pressed"]:
		row.add_theme_stylebox_override(state,_box(BLUE if chosen or state in ["hover","pressed","hover_pressed"] else SLATE,3 if chosen else 2))

func _update(kind:String,ids:Array)->void:
	var alert:Dictionary=alerts[kind]
	alert.ids=ids
	var count:Label=alert.row.get_node("Count")
	count.text="%d곳"%ids.size() if ids.size()>1 else ""
	count.visible=ids.size()>1
	count.reset_size()
	if kind==selected and focus_id>=0 and not ids.has(focus_id):_clear_focus()

func _remove(kind:String)->void:
	var alert:Dictionary=alerts[kind]
	alerts.erase(kind)
	remove_child(alert.row);alert.row.queue_free()
	if selected==kind:selected="";_clear_focus()

func _clear_focus()->void:
	focus_id=-1
	if ring!=null:ring.queue_redraw()

func dismiss(kind:String)->void:
	if not alerts.has(kind):return
	dismissed[kind]=true
	_remove(kind)
	visible=get_child_count()>0
	layout()

## Press: deficit opens the budget; a placed problem moves the camera to the next place (cycling on
## repeated presses), rings it and opens the matching view if it is not on already.
func activate(kind:String)->void:
	if not alerts.has(kind):return
	selected=kind
	for row in get_children():_style(row)
	var alert:Dictionary=alerts[kind]
	if kind=="deficit":
		_clear_focus();view.open_budget();return
	if alert.ids.is_empty():return
	alert.cursor=(int(alert.cursor)+1)%alert.ids.size()
	focus_id=alert.ids[alert.cursor]
	view.focus_event_building(focus_id)
	if view.info_view!=null and view.info_view.current!=VIEWS[kind]:view.toggle_info_view(VIEWS[kind])
	if ring!=null:ring.queue_redraw()

func focus_polygon()->PackedVector2Array:
	if focus_id<0:return PackedVector2Array()
	var target:Dictionary=view.event_building(focus_id)
	if target.is_empty():return PackedVector2Array()
	var lot:PackedVector2Array=target.polygon if target.has("public_asset_id") else view.city.footprint(target)
	var grown:=Geometry2D.offset_polygon(lot,0.6,Geometry2D.JOIN_MITER)
	return grown[0] if not grown.is_empty() else lot

func _draw_ring()->void:
	var lot:=focus_polygon()
	if lot.is_empty():return
	var shape:PackedVector2Array=view.world_renderer.project(lot)
	shape.append(shape[0])
	var zoom:float=maxf(.05,float(view.map_zoom))
	ring.draw_polyline(shape,NAVY,9.0/zoom,true)
	ring.draw_polyline(shape,BLUE,5.0/zoom,true)
