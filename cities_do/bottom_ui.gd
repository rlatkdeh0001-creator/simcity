extends "res://main.gd"
## Shared main/preview bottom HUD. No city fixture or service placement logic.
var budget_window
var bankruptcy
var pause_menu
var autosave_elapsed := 0.0
const SaveSlots = preload("res://core/save_slots.gd")
const GameSettings = preload("res://core/game_settings.gd")
var economy_button: Button
var dock: PanelContainer
var drawer: PanelContainer
var drawer_scroll: ScrollContainer
var drawer_box: HBoxContainer
var transport_tabs: HBoxContainer
var transport_tab := 0
var road_kind_tabs: HBoxContainer
var road_card_strip: ScrollContainer
var route_overlay
const TRANSPORT_ASSETS := [["bus-stop-01","bus-station-01"],["subway-entrance-01"],["train-station-01"]]
var transport_content_minimum:=Vector2.ZERO
var categories: Array[Button] = []
var bulldozer: Button
var money: Label
var chosen := ""
var paused := false
var simulation_speed := 1.0
var capture_path := ""
var elapsed := 0.0
var capture_pending := false
signal game_month_closed(day_index: int)
var date_label: Label
var playback_controls: HBoxContainer
var pause_button: Button
var speed_button: Button
var status_left: HBoxContainer
var happiness_label: Label
var population_label: Label
var balance_label: Label
var city_name_button: Button
var city_name_edit: LineEdit
var demand_bars: Array[ProgressBar]=[]
var editing_city_name:=false
var monthly_balance: Variant=null
var status_cache: Dictionary={}
var observed_city
var milestone_notice
var event_markers
var event_notices
var hud_refresh_count:=0
var utility_popup: PopupPanel
var utility_content: Control
var utility_owner: PanelContainer
var road_modes: PanelContainer
var road_mode_buttons: Array[Button]=[]
var road_lane_cards: Array[Button]=[]
var road_grid_button: Button
const CurrencyLabel=preload("res://core/currency_label.gd")
var money_toast: PanelContainer
var money_toast_timer: Timer
var rejected_card: WeakRef
var asset_info: PanelContainer
var hovered_card: WeakRef
var info_view # F6a: core/info_view.gd (map paint) and core/info_view_bar.gd (B2 bar + legend)
var problem_alerts # F6b: core/problem_alerts.gd
var tutorial_goals # F9: core/tutorial_goals.gd
var info_bar
const NAMES := {"build":"구획","road":"도로","power":"전력","water":"수도","environment":"환경","park":"공원","transport":"교통","health":"보건","education":"교육","fire":"소방","police":"경찰"}
const INK := Color("e4eef1")
const BLUE := Color("39b7ff")
const ThumbnailButton=preload("res://core/asset_thumbnail_button.gd")
const RoadProfile=preload("res://core/road_profile.gd")
var thumbnail_manifest: Dictionary={}
const SERVICE_TOOLS := {"clinic":"medical-clinic","hospital":"medical-hospital","large_hospital":"medical-large-hospital","elementary":"elementary-school","high_school":"high-school","college":"technical-college","university":"university","crematorium":"crematorium-4x4"}

# Main uses the model already created/restored by the base view; only the preview adds a town.
func _build_controls(layer: CanvasLayer):
 controls_panel=PanelContainer.new()
 controls_panel.name="LegacyControlsPlaceholder"
 controls_panel.hide()
 layer.add_child(controls_panel)
 info=Label.new()
 controls_panel.add_child(info)
 hud=Label.new()
 hud.hide()
 layer.add_child(hud)
 treasury_label=Label.new()
 controls_panel.add_child(treasury_label)

func _ready():
 var restoring := not showcase_view and get_tree().has_meta("construction_session")
 super._ready()
 mode="select"
 build_bottom_hud()
 get_viewport().size_changed.connect(layout_bottom_hud)
 layout_bottom_hud()
 if not restoring:
  if city.map_id == 0: fit_preview()
  else:
   var focus := CityMap.start(Vector2(city.width,city.height))
   map_zoom = CityMap.data.camera.zoom
   origin = Vector2(get_viewport_rect().size.x,dock.global_position.y)/2 - world_renderer.iso(focus)*map_zoom
 drawer.hide()
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--capture-bottom-ui="): capture_path=argument.trim_prefix("--capture-bottom-ui=")
  if argument.begins_with("--bottom-tab="): select_category(argument.trim_prefix("--bottom-tab="))
 focus_initial_category.call_deferred()
 refresh()

func focus_initial_category():
 if is_inside_tree(): categories[maxi(0,NAMES.keys().find(chosen))].grab_focus()

func keyboard_focus_style() -> StyleBoxTexture:
 var image:=Image.create(128,96,false,Image.FORMAT_RGBA8)
 image.fill(Color.TRANSPARENT)
 for x in range(4,124):
  if x%8<4:
   for y in [3,4,91,92]:image.set_pixel(x,y,Color("edf4f5"))
 for y in range(4,92):
  if y%8<4:
   for x in [3,4,123,124]:image.set_pixel(x,y,Color("edf4f5"))
 var outline:=StyleBoxTexture.new()
 outline.resource_name="KeyboardFocusDashed"
 outline.texture=ImageTexture.create_from_image(image)
 return outline

func style(background: Color, border: Color = Color.TRANSPARENT) -> StyleBoxFlat:
 var result := StyleBoxFlat.new()
 result.bg_color=background
 result.border_color=border
 result.set_border_width_all(1)
 result.set_corner_radius_all(7)
 result.content_margin_left=16
 result.content_margin_right=16
 result.content_margin_top=10
 result.content_margin_bottom=10
 return result

func label(text: String, size_value: int = 18) -> Label:
 var item := Label.new()
 item.text=text
 item.add_theme_font_size_override("font_size",size_value)
 item.add_theme_color_override("font_color",INK)
 return item

func icon(kind: String, ink: Color = INK) -> Texture2D:
 var body := ""
 match kind:
  "lock": body='<path d="M5 10V7a7 7 0 0 1 14 0v3h2v13H3V10zm4 0h6V7a3 3 0 0 0-6 0z" fill-rule="evenodd"/>'
  "banknote": body='<g fill="none" stroke-width="2"><rect x="2" y="7" width="20" height="10" rx="1" stroke="#edf4f5"/><circle cx="12" cy="12" r="3" stroke="#36b7ff"/></g>'
  "build": body='<path d="M2 11 12 2 22 11h-3v11h-5v-7h-4v7H5V11z"/>'
  "road": body='<path d="m7 2-5 20h8v-4h4v4h8L17 2h-4v4h-2V2zm4 7h2v5h-2z" fill-rule="evenodd"/>'
  "power": body='<path d="M14 1 3 14h8l-2 9L22 9h-9z"/>'
  "water": body='<path d="M12 1C10 6 4 11 4 16a8 8 0 0 0 16 0c0-5-6-10-8-15z"/>'
  "environment": body='<path d="m8 3 4-2 5 7-4 2-2-4-2 4-5-2zm13 9 2 5-8 5-2-4 5-2-4-1 1-5zM9 22H3L1 13l5-1 1 5 2-4 4 3z"/>'
  "park": body='<path d="M10 23v-5H5a4 4 0 0 1-2-7 5 5 0 0 1 3-7 6 6 0 0 1 12 0 5 5 0 0 1 3 7 4 4 0 0 1-2 7h-5v5z"/>'
  "transport": body='<rect x="4" y="1" width="16" height="20" rx="4"/><path d="M7 20v3m10-3v3" stroke="white" stroke-width="2"/><path d="M7 5h10v8H7z" fill="#152d3b"/><circle cx="8" cy="17" r="1.3" fill="#152d3b"/><circle cx="16" cy="17" r="1.3" fill="#152d3b"/>'
  "rail": body='<path d="M7.1 2 22 16.9M2 7.1 16.9 22M10.8 2.6 2.6 10.8M14.3 6.1 6.1 14.3M17.9 9.7 9.7 17.9M21.4 13.2 13.2 21.4" fill="none" stroke="#e4eef1" stroke-width="2.2"/>'
  "metro": body='<path d="M2 2h20v21h-3.5v-9.5a6.5 6.5 0 0 0-13 0V23H2z"/><path d="M7 23 8.9 12h1.4L9.2 23zM14.8 23 13.7 12h1.4L17 23zM7.1 19.8h9.8v1.8H7.1zM7.7 16.2h8.6v1.4H7.7zM8.3 13.3h7.4v1.1H8.3z"/>'
  "transit_line": body='<circle cx="12" cy="4.3" r="2.8"/><path d="M5.5 14v-1.4a6.5 4.2 0 0 1 13 0V14zM3 18.1h18v2H3z"/><circle cx="4" cy="19.1" r="2.7"/><circle cx="12" cy="19.1" r="2.7"/><circle cx="20" cy="19.1" r="2.7"/>'
  "freight_line": body='<path d="M12 1.5l4.77 2.75L12 7.01 7.23 4.25zM6.63 5.29l4.77 2.76v5.5L6.63 10.8zM17.37 5.29v5.51l-4.77 2.75v-5.5zM3 18.1h18v2H3z"/><circle cx="4" cy="19.1" r="2.7"/><circle cx="12" cy="19.1" r="2.7"/><circle cx="20" cy="19.1" r="2.7"/>'
  "remove_line": body='<path d="M6.4 2.1h2L12 5.7l3.6-3.6h2v2L14 7.7l3.6 3.6v2h-2L12 9.7l-3.6 3.6h-2v-2L10 7.7 6.4 4.1zM3 18.1h18v2H3z"/><circle cx="4" cy="19.1" r="2.7"/><circle cx="12" cy="19.1" r="2.7"/><circle cx="20" cy="19.1" r="2.7"/>'
  "health": body='<path d="M8 2h8v6h6v8h-6v6H8v-6H2V8h6z"/>'
  "coffin": body='<path d="M8 1h8l4 6-3 16H7L4 7zm3 5v3H8v2h3v6h2v-6h3V9h-3V6z" fill-rule="evenodd"/>'
  "education": body='<path d="m1 7 11-5 11 5-11 5zM5 11v7q7 7 14 0v-7l-7 4z"/>'
  "fire": body='<path d="M13 1q3 7-2 10 1-5-3-7 1 5-3 9-5 11 7 11 12-1 7-12-1 5-4 5 3-7-2-16z"/>'
  "police": body='<path d="m12 1 9 4v8q-1 7-9 10-8-3-9-10V5zm0 5-2 4-4 1 3 3-1 4 4-2 4 2-1-4 3-3-4-1z" fill-rule="evenodd"/>'
  "corrections": body='<path d="M3 2h18v21H3zm3 3v13h2V5zm5 0v13h2V5zm5 0v13h2V5z" fill-rule="evenodd"/>'
  "settings":
   var path := ""
   for i in range(32):
    var a := TAU*i/32.0
    var radius := 11.0 if i%4 in [0,1] else 8.0
    var p := Vector2(12,12)+Vector2(cos(a),sin(a))*radius
    path+=("M" if i==0 else "L")+str(p.x)+" "+str(p.y)+" "
   body='<path d="'+path+'z M16 12a4 4 0 1 0-8 0a4 4 0 1 0 8 0z" fill-rule="evenodd"/>'
  "bulldozer": body='<path d="M5 4h8l3 10H4zm3 3v5h5l-2-5z" fill-rule="evenodd"/><rect x="1" y="15" width="16" height="7" rx="3"/><path d="m18 10 5-3v16l-5-2zm-4 5 5-2 1 3-6 2z"/><circle cx="5" cy="18.5" r="1.5" fill="#152d3b"/><circle cx="12" cy="18.5" r="1.5" fill="#152d3b"/>'
  "wire": body='<path d="m5 17 14-10" fill="none" stroke="#e4eef1" stroke-width="2"/><circle cx="5" cy="17" r="4"/><circle cx="19" cy="7" r="4"/>'
  "pipes": body='<path d="M2 6h20v4H2zm0 9h20v4H2z"/><path d="M6 4h3v8H6zm9 9h3v8h-3z"/>'
  "factory": body='<path d="M2 22V11l6-4v5l6-4v5h3V2h4v20z"/><path d="M5 17h3v3H5zm6 0h3v3h-3z" fill="#152d3b"/>'
  "erase": body='<path d="m4 10 9-8 9 9-8 10H8l-6-6zm5 9h5l-5-5-3 3zM2 22h20v2H2z"/>'
  "select": body='<path d="M5 1v20l5-5 4 7 4-2-4-7h8z"/>'
  "map": body='<path d="m2 4 6-3 8 3 6-3v19l-6 3-8-3-6 3zm6 0v13l8 3V7z" fill-rule="evenodd"/>'
  "menu": body='<path d="M2 4h20v3H2zm0 7h20v3H2zm0 7h20v3H2z"/>'
  "pause": body='<path d="M5 3h5v18H5zm9 0h5v18h-5z"/>'
  "people": body='<circle cx="9" cy="6" r="4"/><circle cx="18" cy="8" r="3"/><path d="M1 22v-7a8 8 0 0 1 16 0v7zm17 0v-7a9 9 0 0 0-1-3 6 6 0 0 1 6 6v4z"/>'
  "smile": body='<circle cx="12" cy="12" r="11"/><path d="M7 15q5 7 10 0M8 8h1m6 0h1" fill="none" stroke="#152d3b" stroke-width="2"/>'
 var image := Image.new()
 image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 24 24"><g fill="#'+ink.to_html(false)+'">'+body+'</g></svg>')
 return ImageTexture.create_from_image(image)

func small_button(kind: String, tooltip: String, action: Callable) -> Button:
 var button := Button.new()
 button.icon=icon(kind)
 button.expand_icon=true
 button.custom_minimum_size=Vector2(42,38)
 button.add_theme_constant_override("icon_max_width",24)
 for state in ["normal","hover","pressed"]:
  var compact := style(Color("152d3b") if state=="normal" else Color("244958"))
  compact.content_margin_left=6
  compact.content_margin_right=6
  compact.content_margin_top=6
  compact.content_margin_bottom=6
  button.add_theme_stylebox_override(state,compact)
 button.tooltip_text=tooltip
 button.pressed.connect(action)
 return button

var overview
var map_button: Button

func toggle_overview():
 if city.map_id == 0:
  fit_preview()
  return
 keyboard_camera.clear()
 panning=false
 cancel_zoning_drag()
 overview.visible=not overview.visible
 map_button.set_pressed_no_signal(overview.visible)
 if overview.visible:overview.layout()

func build_bottom_hud():
 event_markers=preload("res://core/event_markers.gd").new(self)
 add_child(event_markers)
 var layer := CanvasLayer.new()
 add_child(layer)
 var root := Control.new()
 root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 root.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var theme_value := Theme.new()
 theme_value.default_font_size=18
 theme_value.set_stylebox("normal","Button",style(Color("152d3b")))
 theme_value.set_stylebox("hover","Button",style(Color("244958")))
 theme_value.set_stylebox("pressed","Button",style(Color("163f58"),BLUE))
 theme_value.set_stylebox("focus","Button",keyboard_focus_style())
 theme_value.set_color("font_color","Button",INK)
 root.theme=theme_value
 layer.add_child(root)
 route_overlay=preload("res://core/route_overlay.gd").new()
 root.add_child(route_overlay);route_overlay.setup(self)
 route_overlay.delete_requested.connect(confirm_route_deletion)
 utility_popup=PopupPanel.new()
 utility_popup.name="UtilitySettings"
 utility_popup.theme=theme_value
 utility_popup.popup_hide.connect(restore_utility_controls)
 root.add_child(utility_popup)
 hud.reparent(root)
 hud.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
 hud.offset_left=16
 hud.offset_right=-16
 hud.offset_top=-350
 hud.offset_bottom=-320
 hud.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
 hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
 info.reparent(root)
 info.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
 info.grow_vertical=Control.GROW_DIRECTION_BEGIN
 info.mouse_filter=Control.MOUSE_FILTER_IGNORE
 info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 info.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
 info.add_theme_font_size_override("font_size",18)
 info.add_theme_color_override("font_color",Color("edf4f5"))
 var info_plate:=style(Color("142b37"))
 info_plate.set_content_margin_all(10)
 info.add_theme_stylebox_override("normal",info_plate)
 info.hide()
 dock=PanelContainer.new()
 dock.name="BottomDock"
 root.add_child(dock)
 dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
 dock.offset_top=-196
 var dock_style:=style(Color("102633"),Color("38515e"))
 dock_style.content_margin_top=0
 dock_style.content_margin_bottom=0
 dock.add_theme_stylebox_override("panel",dock_style)
 var box := VBoxContainer.new()
 box.add_theme_constant_override("separation",0)
 dock.add_child(box)
 var status_line:=build_status_row(box)
 var divider:=HSeparator.new()
 divider.add_theme_constant_override("separation",1)
 var line:=StyleBoxLine.new()
 line.color=Color("38515e")
 line.thickness=1
 divider.add_theme_stylebox_override("separator",line)
 box.add_child(divider)
 var scroll := ScrollContainer.new()
 scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
 scroll.follow_focus=true
 scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
 var navigation := HBoxContainer.new()
 navigation.custom_minimum_size.y=96
 scroll.custom_minimum_size.y=72
 scroll.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 box.add_child(navigation)
 scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 navigation.add_child(scroll)
 bulldozer=small_button("bulldozer","철거",toggle_demolition)
 bulldozer.name="BulldozerButton"
 bulldozer.custom_minimum_size=Vector2(72,72)
 bulldozer.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 bulldozer.add_theme_constant_override("icon_max_width",42)
 bulldozer.toggle_mode=true
 bulldozer.add_theme_stylebox_override("pressed",style(Color("614328"),Color("f3b34f")))
 navigation.add_child(bulldozer)
 var row := HBoxContainer.new()
 row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 row.add_theme_constant_override("separation",4)
 row.alignment=BoxContainer.ALIGNMENT_CENTER
 scroll.add_child(row)
 for key in NAMES:
  var button := Button.new()
  button.name="Bottom_"+key
  button.custom_minimum_size=Vector2(64,72)
  button.pressed.connect(select_category.bind(key))
  row.add_child(button)
  var content := VBoxContainer.new()
  content.mouse_filter=Control.MOUSE_FILTER_IGNORE
  button.add_child(content)
  content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  content.offset_top=6
  content.add_theme_constant_override("separation",5)
  var picture := TextureRect.new()
  picture.texture=icon(key)
  picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
  picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
  picture.custom_minimum_size=Vector2(32,32)
  picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
  content.add_child(picture)
  var caption := label(NAMES[key],18)
  caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
  caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
  content.add_child(caption)
  categories.append(button)
 box.move_child(navigation,0)
 box.move_child(status_line,2)
 for i in range(categories.size()):
  categories[i].focus_neighbor_left=categories[(i+categories.size()-1)%categories.size()].get_path()
  categories[i].focus_neighbor_right=categories[(i+1)%categories.size()].get_path()
 drawer=PanelContainer.new()
 drawer.name="BottomDrawer"
 root.add_child(drawer)
 drawer.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
 drawer.offset_bottom=-210
 drawer.offset_top=-330
 drawer.add_theme_stylebox_override("panel",style(Color("142e3c"),Color("38515e")))
 drawer_scroll=ScrollContainer.new()
 drawer_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
 drawer_scroll.follow_focus=true
 drawer.add_child(drawer_scroll)
 drawer_box=HBoxContainer.new()
 drawer_box.add_theme_constant_override("separation",16)
 drawer_scroll.add_child(drawer_box)
 transport_tabs=HBoxContainer.new()
 transport_tabs.name="TransportTabs"
 transport_tabs.mouse_filter=Control.MOUSE_FILTER_IGNORE
 root.add_child(transport_tabs)
 transport_tabs.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
 for title in ["버스","지하철","기차"]:
  var tab:=Button.new()
  tab.text=title
  tab.custom_minimum_size=Vector2(65,30)
  tab.add_theme_font_size_override("font_size",18)
  tab.pressed.connect(select_transport_tab.bind(transport_tabs.get_child_count()))
  transport_tabs.add_child(tab)
 transport_tabs.hide()
 road_kind_tabs=HBoxContainer.new()
 road_kind_tabs.name="RoadKindTabs"
 road_kind_tabs.mouse_filter=Control.MOUSE_FILTER_IGNORE
 road_kind_tabs.add_theme_constant_override("separation",4)
 root.add_child(road_kind_tabs)
 road_kind_tabs.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
 for title in ["양방향","편도","중앙분리"]:
  var tab:=Button.new()
  tab.text=title;tab.custom_minimum_size=Vector2(112,44);tab.toggle_mode=true
  tab.add_theme_font_size_override("font_size",18)
  tab.pressed.connect(show_road_kind.bind(road_kind_tabs.get_child_count()))
  road_kind_tabs.add_child(tab)
 road_kind_tabs.hide()
 build_road_modes(root)
 event_notices=preload("res://core/event_notices.gd").new(self)
 root.add_child(event_notices)
 if city.map_id != 0:
  overview=preload("res://core/map_overview.gd").new(self)
  root.add_child(overview)
 drawer.visibility_changed.connect(sync_utility_visibility)
 budget_window=preload("res://core/budget_window.gd").new()
 root.add_child(budget_window)
 budget_window.closed.connect(func():
  if economy_button.is_inside_tree():economy_button.grab_focus())
 milestone_notice=preload("res://core/milestone_notice.gd").new(self)
 root.add_child(milestone_notice)
 # F5b: deficit warning band + bankruptcy face (own layer above the dock so its shade covers it).
 bankruptcy=preload("res://core/bankruptcy_screen.gd").new()
 add_child(bankruptcy)
 bankruptcy.budget_requested.connect(open_budget)
 bankruptcy.loan_requested.connect(open_loan)
 bankruptcy.load_requested.connect(load_saved_city)
 bankruptcy.new_game_requested.connect(start_new_game)
 bankruptcy.save_dir=SaveSlots.directory
 # F7a: Esc menu (own layer above the bankruptcy face).
 pause_menu=preload("res://core/pause_menu.gd").new()
 add_child(pause_menu)
 budget_window.closed.connect(refresh_status)
 # F5d: neighbour town panel (s2-A revised), opened by pressing outside the map.
 neighbor_panel=preload("res://core/neighbor_panel.gd").new()
 root.add_child(neighbor_panel);neighbor_panel.dock=dock
 neighbor_panel.closed.connect(func():if neighbor_view!=null:neighbor_view.selected="")
 neighbor_panel.trade_requested.connect(open_neighbor_trade)
 # F6a: B2 view bar on the right and the map paint under it (DECISION_KO.md).
 info_view=preload("res://core/info_view.gd").new()
 info_view.setup(self,world_renderer)
 info_bar=preload("res://core/info_view_bar.gd").new()
 root.add_child(info_bar);info_bar.setup(self);info_bar.attach_legend(root)
 info_view.changed.connect(_info_view_changed)
 # F6b: problem notices, top-left column (DECISION_KO.md 장면 3, B2).
 problem_alerts=preload("res://core/problem_alerts.gd").new(self)
 root.add_child(problem_alerts);problem_alerts.attach_ring(world_renderer)
 # F9: first goals card under the notice column + its blue ring; both under the budget window and
 # the milestone notice (and the bankruptcy / Esc menu layers), which may cover them.
 tutorial_goals=preload("res://core/tutorial_goals.gd").new(self)
 root.add_child(tutorial_goals);root.move_child(tutorial_goals,budget_window.get_index())
 tutorial_goals.attach_highlight(root,budget_window.get_index())

## One view at a time. The info views and the underground view never show together: opening a view
## leaves the underground view, and entering the underground view closes the info view (_process).
func toggle_info_view(id:String):
 if info_view==null or bankruptcy_blocking():return
 var next:="" if info_view.current==id else id
 if next!="":
  if transit_view!=null and transit_view.underground:
   if mode=="demolish":set_demolition_view(false)
   else:activate_tool("select")
   transit_view.underground=false;transit_view.cancel();transit_view.sync_visibility()
  # The power/water drawer shows its own range view; switching to another view closes that drawer.
  if drawer.visible and chosen in ["power","water"] and next!=chosen:drawer.hide()
 info_view.set_view(next)

func _info_view_changed(id:String):
 info_bar.sync(id)
 sync_utility_visibility()
 if id=="" and world_renderer!=null:world_renderer.restore_vehicles()
 queue_redraw()

func open_neighbor_trade(_id:String):
 close_neighbor()
 open_budget()
 budget_window.show_tab("교역")
func open_loan():
 open_budget()
 budget_window.show_policy(false)
 if budget_window.loan.is_visible_in_tree():budget_window.loan.grab_focus()

func load_saved_city(path:String):
 if not DevSave.open_slot(self,path):bankruptcy.show_error(message)

func start_new_game():
 if get_tree().change_scene_to_file("res://new_game.tscn")!=OK:bankruptcy.show_error("새 게임을 시작하지 못했습니다.")

func bankruptcy_blocking()->bool:
 return bankruptcy!=null and bankruptcy.screen_visible()

## F7a: the Esc menu and autosave only run in a session started from the main menu.
func pause_menu_open()->bool:
 return pause_menu!=null and pause_menu.is_open()

func menu_session_active()->bool:
 return SaveSlots.menu_session and not showcase_view and pause_menu!=null

## Esc cancels first (tools, drawer, placement, drags, open panels), then closes an F6 info
## view; the menu opens only when none of these has anything to cancel.
func esc_has_work()->bool:
 return esc_has_cancel() or info_view_on()

func info_view_on()->bool:
 return info_view!=null and info_view.current!=""

func esc_has_cancel()->bool:
 if mode!="select" or drawing or zoning_drag or not demolition_press.is_empty():return true
 if drawer!=null and drawer.visible:return true
 if public_controller!=null and public_controller.asset_id!="":return true
 if asset_info!=null and asset_info.visible:return true
 if neighbor_panel!=null and neighbor_panel.visible:return true
 if route_overlay!=null and route_overlay.visible:return true
 if road_drawer!=null and not road_drawer.anchors.is_empty():return true
 return false

func open_pause_menu():
 if not menu_session_active() or pause_menu_open():return
 drawing=false;panning=false;keyboard_camera.clear();hide_asset_info();clear_money_toast()
 pause_menu.open(self)

func game_view()->Dictionary:
 return {"map_zoom":map_zoom,"origin":origin,"simulation_speed":simulation_speed}

func thumbnail_bottom()->float:
 return dock.global_position.y if dock!=null and dock.is_visible_in_tree() else 0.0

## Rotating autosave (3 slots). Deferred while a road is being drawn or a window edits values.
func autosave_ready()->bool:
 if drawing or zoning_drag or editing_city_name or not demolition_press.is_empty():return false
 if road_drawer!=null and not road_drawer.anchors.is_empty():return false
 return not (budget_window!=null and budget_window.visible) and not route_warning_open()

func autosave_now()->Dictionary:
 var result:Dictionary=SaveSlots.save(city,game_view(),SaveSlots.next_auto_slot(),city.city_name,SaveSlots.capture_image(get_viewport(),thumbnail_bottom()))
 autosave_elapsed=0.0 if result.ok else maxf(GameSettings.autosave_seconds()-30.0,0.0)
 return result

## Leaving the game (Esc menu or window close) writes the 이어하기 slot first.
func write_exit_save()->Dictionary:
 if not menu_session_active() or city==null:return {"ok":false}
 var frame:Image=pause_menu.image if pause_menu_open() and pause_menu.image!=null else SaveSlots.capture_image(get_viewport(),thumbnail_bottom())
 return SaveSlots.save(city,game_view(),SaveSlots.EXIT_SLOT,city.city_name,frame)

func leave_game(quit:bool):
 write_exit_save()
 if quit:get_tree().quit()
 elif get_tree().change_scene_to_file("res://main_menu.tscn")!=OK:pause_menu.close()

func _notification(what):
 if what==NOTIFICATION_WM_CLOSE_REQUEST and get_tree()!=null and get_tree().current_scene==self:write_exit_save()

func sync_bankruptcy():
 if bankruptcy==null or city==null:return
 bankruptcy.sync(city,monthly_balance,budget_window!=null and budget_window.visible)
 if bankruptcy.screen_visible():
  # Game over owns the screen: close every tool, drawer and modal that could still act.
  if budget_window.visible:budget_window.close()
  close_neighbor()
  if drawer.visible:drawer.hide()
  if mode!="select":activate_tool("select")
  drawing=false;stroke.clear();panning=false;keyboard_camera.clear()
 if hud!=null and bankruptcy.showing():hud.visible=false

func open_budget():
 close_neighbor()
 activate_tool("select");cancel_demolition_drag();drawing=false;stroke.clear();panning=false
 keyboard_camera.clear();drawer.hide();road_modes.hide();hide_asset_info();clear_money_toast()
 if utility_popup.visible:utility_popup.hide()
 budget_window.open(city)
 sync_bankruptcy()

func _input(event):
 if pause_menu_open():
  # The Esc menu owns input: no dev save keys, shortcuts, camera or tools.
  keyboard_camera.clear()
  if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
   pause_menu.back();get_viewport().set_input_as_handled()
  return
 if bankruptcy_blocking():
  # Only the bankruptcy face takes input: no dev save keys, shortcuts, camera or tools.
  # F7a: Esc opens the Esc menu over it (메인 메뉴로 / 불러오기 / 종료); the face is unchanged.
  keyboard_camera.clear()
  if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE and menu_session_active():
   open_pause_menu();get_viewport().set_input_as_handled()
  return
 if milestone_notice!=null and milestone_notice.visible:return
 if overview!=null and overview.visible:
  if event is InputEventMouse and map_button.get_global_rect().has_point(event.position):return
  if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
   toggle_overview()
  get_viewport().set_input_as_handled()
  return
 # The route edit warning (main.gd guard_route_edit) is modal: its own _input takes Enter/Esc first.
 if route_warning_open():
  keyboard_camera.clear();return
 if budget_window!=null and budget_window.visible:
  keyboard_camera.clear()
  if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
   budget_window.close();get_viewport().set_input_as_handled()
  return
 if route_overlay!=null and route_overlay.visible and not route_overlay.dragged.is_empty():
  if event is InputEventMouseMotion:
   route_overlay.move_drag(event.position)
  elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
   route_overlay.drop(event.position,get_viewport().gui_get_hovered_control()!=null)
   get_viewport().set_input_as_handled();return
 super._input(event)

func sync_utility_visibility():
 # Keep above-ground facility models; only their tab-gated network drawing changes.
 var tray_open:=drawer.is_visible_in_tree()
 transport_tabs.visible=tray_open and chosen=="transport"
 road_kind_tabs.visible=tray_open and chosen=="road"
 if not transport_tabs.visible:close_route_overlay()
 if transit_view!=null and not tray_open and mode!="demolish":
  transit_view.underground=false;transit_view.cancel()
  if mode in ["rail","metro","route_overlay"]:
   mode="select";update_road_modes()
   if transit_line_tool!=null:transit_line_tool.cancel()
 if transit_view!=null:transit_view.sync_visibility()
 for pair in [["power",power_overlay],["water",water_overlay]]:
  var overlay=pair[1]
  var active: bool=(tray_open and chosen==pair[0]) or (info_view!=null and info_view.current==pair[0])
  overlay.tab_open=active
  overlay.show_ranges=active
  if not active:
   overlay.drawing=false
   overlay.stroke.clear()
  overlay.queue_redraw()
 if not tray_open and mode in ["power_wire","power_select","water_pipe","water_select"]:mode="select"

func road_mode_icon(key: String,selected: bool) -> Texture2D:
 var paths:={"straight":'<path d="M5 27 L27 5"/>',"curve":'<path d="M5 27 Q5 5 27 5"/>',"free":'<path d="M4 24 C10 4 16 30 28 8"/>'}
 var color:="#142b37" if selected else "#edf4f5"
 var image:=Image.new()
 image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32"><g stroke="'+color+'" stroke-width="3" stroke-linecap="round" fill="none">'+paths[key]+'</g></svg>')
 return ImageTexture.create_from_image(image)
func build_road_modes(root: Control):
 # Approved mockups.html 1-B; only these three controls are new.
 road_modes=PanelContainer.new();road_modes.name="RoadModePalette"
 root.add_child(road_modes);road_modes.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
 var background:=style(Color("142b37"))
 background.content_margin_left=6;background.content_margin_right=6;background.content_margin_top=6;background.content_margin_bottom=6
 road_modes.add_theme_stylebox_override("panel",background)
 var row:=HBoxContainer.new();row.add_theme_constant_override("separation",6);road_modes.add_child(row)
 var group:=ButtonGroup.new()
 for key: String in ["straight","curve","free"]:
  var button:=Button.new();button.name="RoadMode_"+key;button.set_meta("road_kind",key)
  button.custom_minimum_size=Vector2(44,44);button.toggle_mode=true;button.button_group=group
  button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER;button.expand_icon=true
  button.add_theme_constant_override("icon_max_width",28);button.add_theme_font_size_override("font_size",18)
  button.tooltip_text={"straight":"직선","curve":"곡선","free":"자유 곡선"}[key]
  for state in ["normal","hover","pressed"]:
   var skin:=style(Color("36b7ff") if state=="pressed" else Color("38515e"))
   skin.content_margin_left=6;skin.content_margin_right=6;skin.content_margin_top=6;skin.content_margin_bottom=6
   button.add_theme_stylebox_override(state,skin)
  button.pressed.connect(set_route_drawing_kind.bind(key));row.add_child(button);road_mode_buttons.append(button)
 for i in range(road_mode_buttons.size()):
  road_mode_buttons[i].focus_neighbor_left=road_mode_buttons[posmod(i-1,3)].get_path()
  road_mode_buttons[i].focus_neighbor_right=road_mode_buttons[(i+1)%3].get_path()
 update_road_modes()
func set_route_drawing_kind(key:String):
 if mode in ["rail","metro"]:
  transit_view.cancel();road_drawer.kind=key;update_road_modes();queue_redraw()
 else:road_drawer.set_kind(key)
func update_road_modes():
 if road_modes==null:return
 road_modes.visible=chosen=="road" or mode in ["rail","metro"]
 for button in road_mode_buttons:
  var active: bool=button.get_meta("road_kind")==road_drawer.kind
  button.set_pressed_no_signal(active);button.icon=road_mode_icon(button.get_meta("road_kind"),active)

func build_status_row(box: VBoxContainer) -> Control:
 var status_line:=Control.new()
 status_line.name="CityStatusRow"
 status_line.custom_minimum_size.y=99
 box.add_child(status_line)
 var left_margin:=MarginContainer.new()
 left_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 left_margin.add_theme_constant_override("margin_left",4)
 left_margin.mouse_filter=Control.MOUSE_FILTER_IGNORE
 status_line.add_child(left_margin)
 status_left=HBoxContainer.new()
 status_left.name="LeftInstruments"
 status_left.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
 status_left.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 status_left.add_theme_constant_override("separation",12)
 left_margin.add_child(status_left)
 var date_box:=VBoxContainer.new()
 date_box.add_theme_constant_override("separation",6)
 status_left.add_child(date_box)
 date_label=label(city.clock.caption(),24)
 date_label.name="GameDate"
 date_box.add_child(date_label)
 playback_controls=HBoxContainer.new()
 playback_controls.add_theme_constant_override("separation",6)
 date_box.add_child(playback_controls)
 pause_button=small_button("pause","일시정지 / 재개",toggle_pause)
 pause_button.name="PauseButton"
 pause_button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
 pause_button.toggle_mode=true
 speed_button=Button.new()
 speed_button.name="SpeedButton"
 speed_button.text="1×"
 speed_button.tooltip_text="시간 배속"
 speed_button.pressed.connect(toggle_speed)
 for button in [pause_button,speed_button]:
  button.custom_minimum_size=Vector2(0,32)
  button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  button.add_theme_constant_override("icon_max_width",18)
  for state in ["normal","hover","pressed"]:
   var background:=style(Color("152d3b") if state=="normal" else Color("244958"),Color("38515e"))
   if button==pause_button and state=="pressed":
    background.bg_color=Color("36b7ff")
    button.add_theme_color_override("icon_pressed_color",Color("142b37"))
   background.content_margin_left=4;background.content_margin_right=4
   background.content_margin_top=3;background.content_margin_bottom=3
   button.add_theme_stylebox_override(state,background)
  playback_controls.add_child(button)
 status_left.add_child(VSeparator.new())
 var happy:=HBoxContainer.new()
 happy.add_theme_constant_override("separation",10)
 happy.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 status_left.add_child(happy)
 var face:=TextureRect.new()
 face.texture=icon("smile")
 face.modulate=Color("5fd38a")
 face.custom_minimum_size=Vector2(36,36)
 face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 face.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 happy.add_child(face)
 happiness_label=label("—",28)
 happiness_label.name="HappinessValue"
 happy.add_child(happiness_label)
 status_left.add_child(VSeparator.new())
 var demands:=HBoxContainer.new()
 demands.name="RCIDemand"
 demands.add_theme_constant_override("separation",10)
 demands.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 status_left.add_child(demands)
 for key in ["residential","commercial","industrial"]:
  var bar:=ProgressBar.new()
  bar.name="Demand_"+key
  bar.set_meta("demand_key",key)
  bar.custom_minimum_size=Vector2(22,64)
  bar.fill_mode=ProgressBar.FILL_BOTTOM_TO_TOP
  bar.show_percentage=false
  bar.add_theme_stylebox_override("background",style(Color("0b1c26"),Color("38515e")))
  var fill:=StyleBoxFlat.new()
  fill.bg_color={"residential":Color("5fd38a"),"commercial":Color("4aa8ff"),"industrial":Color("f2c14e")}[key]
  bar.add_theme_stylebox_override("fill",fill)
  demand_bars.append(bar)
  demands.add_child(bar)
 var center:=CenterContainer.new()
 center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 center.mouse_filter=Control.MOUSE_FILTER_IGNORE
 status_line.add_child(center)
 var city_box:=VBoxContainer.new()
 city_box.mouse_filter=Control.MOUSE_FILTER_IGNORE
 city_box.add_theme_constant_override("separation",2)
 center.add_child(city_box)
 city_name_button=Button.new()
 city_name_button.name="CityNameButton"
 city_name_button.text=city.city_name
 city_name_button.clip_text=true
 city_name_button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
 city_name_button.tooltip_text="도시 이름 변경"
 var transparent:=StyleBoxEmpty.new()
 city_name_button.add_theme_stylebox_override("normal",transparent)
 city_name_button.add_theme_stylebox_override("hover",transparent)
 city_name_button.add_theme_stylebox_override("pressed",transparent)
 city_name_button.add_theme_color_override("font_color",Color("9fb3bb"))
 city_name_button.pressed.connect(begin_city_name_edit)
 city_box.add_child(city_name_button)
 city_name_edit=LineEdit.new()
 city_name_edit.name="CityNameEdit"
 city_name_edit.alignment=HORIZONTAL_ALIGNMENT_CENTER
 city_name_edit.custom_minimum_size.x=180
 city_name_edit.expand_to_text_length=false
 city_name_edit.text_submitted.connect(func(_text):finish_city_name_edit(true))
 city_name_edit.gui_input.connect(on_city_name_input)
 city_name_edit.focus_exited.connect(func():finish_city_name_edit(false))
 city_box.add_child(city_name_edit)
 city_name_edit.hide()
 var finance:=HBoxContainer.new()
 finance.mouse_filter=Control.MOUSE_FILTER_IGNORE
 finance.alignment=BoxContainer.ALIGNMENT_CENTER
 finance.add_theme_constant_override("separation",18)
 city_box.add_child(finance)
 var population_box:=HBoxContainer.new()
 population_box.add_theme_constant_override("separation",8)
 population_box.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 finance.add_child(population_box)
 var person:=TextureRect.new()
 person.texture=icon("people")
 person.custom_minimum_size=Vector2(26,26)
 person.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 person.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 population_box.add_child(person)
 population_label=label("0",22)
 population_label.name="PopulationValue"
 population_box.add_child(population_label)
 money=CurrencyLabel.new();money.text=city.Economy.format_amount(city.funds);money.add_theme_font_size_override("font_size",34)
 money.name="MoneyValue"
 money.add_theme_color_override("font_color",Color("edf4f5"))
 finance.add_child(money)
 balance_label=CurrencyLabel.new();balance_label.text="—";balance_label.add_theme_font_size_override("font_size",24)
 balance_label.name="MonthlyBalanceValue"
 finance.add_child(balance_label)
 var right_margin:=MarginContainer.new()
 right_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 right_margin.mouse_filter=Control.MOUSE_FILTER_IGNORE
 right_margin.add_theme_constant_override("margin_right",0)
 status_line.add_child(right_margin)
 var actions:=HBoxContainer.new()
 actions.size_flags_horizontal=Control.SIZE_SHRINK_END
 actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 actions.add_theme_constant_override("separation",6)
 right_margin.add_child(actions)
 economy_button=small_button("banknote","예산",open_budget);economy_button.name="EconomyButton";economy_button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
 actions.add_child(economy_button)
 map_button=small_button("map","도시 전체 보기",toggle_overview)
 map_button.name="MapButton"
 if city.map_id != 0:
  map_button.custom_minimum_size=Vector2(42,40)
  map_button.toggle_mode=true
  var pressed:=style(Color("36b7ff"))
  pressed.set_content_margin_all(6)
  for state in ["pressed","hover_pressed"]:map_button.add_theme_stylebox_override(state,pressed)
 actions.add_child(map_button)
 actions.add_child(small_button("menu","도구 모음 접기 / 펼치기",func():drawer.visible=not drawer.visible))
 return status_line

func toggle_pause():
 paused=not paused
 pause_button.set_pressed_no_signal(paused)

func toggle_speed():
 simulation_speed=3.0 if simulation_speed==1 else 1.0
 speed_button.text="%d×" % int(simulation_speed)

func bind_status_events():
 if observed_city==city:return
 if observed_city!=null:
  observed_city.milestone_reached.disconnect(on_milestone_reached)
  milestone_notice.reset()
  event_markers.sync([])
  event_notices.reset()
  if problem_alerts!=null:problem_alerts.reset()
  if tutorial_goals!=null:tutorial_goals.reset()
  for event in ["funds_changed","society_changed","city_name_changed","economic_changed"]:
   if observed_city.is_connected(event,refresh_status):observed_city.disconnect(event,refresh_status)
  if observed_city.clock.minute_changed.is_connected(refresh_status):observed_city.clock.minute_changed.disconnect(refresh_status)
  if observed_city.clock.day_changed.is_connected(on_game_day_changed):observed_city.clock.day_changed.disconnect(on_game_day_changed)
 observed_city=city
 city.milestone_reached.connect(on_milestone_reached)
 if budget_window!=null:budget_window.bind_model(city)
 for event in ["funds_changed","society_changed","city_name_changed","economic_changed"]:city.connect(event,refresh_status)
 city.clock.minute_changed.connect(refresh_status)
 city.clock.day_changed.connect(on_game_day_changed)
 status_cache.clear()
 monthly_balance=null

func on_milestone_reached(stage:int,_title:String,_grant:int):
 milestone_notice.enqueue(stage)
 # F9 card: judge at once so it reads 6/6 and 500/500 under the notice, not the residents of
 # the last once-a-second check (play smoke 2026-12-19 showed '490 / 500' beside the notice).
 if tutorial_goals!=null:tutorial_goals.sync(Time.get_ticks_msec(),true)
 refresh_status()

func refresh_status():
 if money==null:return

 if hud!=null:
  if city.loans.bankrupt:message="파산 · 게임 오버"
  elif city.loans.negative_days>=int(city.loans.config.warning_days):message="재정 경고 · 연속 적자 %d개월"%city.loans.negative_days
  elif message.begins_with("재정 경고") or message=="파산 · 게임 오버":message=""
  hud.text=message;hud.visible=not message.is_empty()
 if city._tax_production:
  var economic:Dictionary=city.economic_status()
  monthly_balance=roundi(economic.daily_net) if economic.available else null
 var stats: Dictionary=city.population.stats()
 sync_bankruptcy()
 var demand: Dictionary=city.population.demand(city.buildings)
 var snapshot: Dictionary={"name":city.city_name,"funds":city.funds,"available":city.utility_balance(),"date":city.clock.caption(),"stats":stats,"demand":demand,"balance":monthly_balance,"happiness":city.happiness.average_value()}
 snapshot.stage=city.progress.stage
 if snapshot==status_cache:
  # Landmark conditions (e.g. a park demolition) can change without a cash event.
  if chosen=="park" and drawer.visible:update_asset_cards()
  return
 hud_refresh_count+=1
 if snapshot.name!=status_cache.get("name"):city_name_button.text=snapshot.name
 if snapshot.funds!=status_cache.get("funds"):money.text=city.Economy.format_amount(city.funds)
 if snapshot.date!=status_cache.get("date"):date_label.text=snapshot.date
 if snapshot.happiness!=status_cache.get("happiness") or status_cache.is_empty():happiness_label.text="—" if snapshot.happiness==null else str(int(snapshot.happiness))
 if snapshot.stats!=status_cache.get("stats") or snapshot.demand!=status_cache.get("demand"):
  population_label.text=city.Economy.format_number(stats.population)
  population_label.tooltip_text="취업 %d · 미취업 %d · 주 %d 상 %d 공 %d" % [stats.employed,stats.unemployed,demand.residential,demand.commercial,demand.industrial]
  for bar in demand_bars:
   var key: String=bar.get_meta("demand_key")
   bar.max_value=maxf(8,float(demand[key]))
   bar.value=maxf(0,float(demand[key]))
   bar.tooltip_text={"residential":"주거","commercial":"상업","industrial":"공업"}[key]+" "+str(demand[key])
 if snapshot.balance!=status_cache.get("balance") or status_cache.is_empty():
  balance_label.text="—" if monthly_balance==null else ("−" if monthly_balance<0 else "+")+city.Economy.format_amount(absi(monthly_balance))+"/월"
  balance_label.add_theme_color_override("font_color",INK if monthly_balance==null else (Color("ff6b6b") if monthly_balance<0 else Color("5fd38a")))
 status_cache=snapshot.duplicate(true)
 update_asset_cards()

func set_monthly_balance(value: Variant):
 # Legacy presentation fixtures only; production refresh reads the actual closed ledger.
 if value!=null and not value is int:return
 monthly_balance=value
 refresh_status()

func on_game_day_changed(previous: int,current: int):
 for index in range(previous,current):game_month_closed.emit(index)

func begin_city_name_edit():
 editing_city_name=true
 city_name_edit.text=city.city_name
 city_name_button.hide()
 city_name_edit.show()
 city_name_edit.grab_focus()
 city_name_edit.select_all()

func finish_city_name_edit(commit: bool):
 if not editing_city_name:return
 editing_city_name=false
 var candidate:=city_name_edit.text.strip_edges()
 if commit and not candidate.is_empty():city.city_name=candidate
 city_name_edit.hide()
 city_name_button.show()
 city_name_button.grab_focus()

func on_city_name_input(event: InputEvent):
 if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
  city_name_edit.accept_event()
  finish_city_name_edit(false)

static func developer_tools_allowed(debug_build: bool,arguments: PackedStringArray) -> bool:
 return debug_build and arguments.has("--developer-tools")

func developer_tools_enabled() -> bool:
 return developer_tools_allowed(OS.is_debug_build(),OS.get_cmdline_user_args())

func select_transport_tab(index:int):
 var tab:Button=transport_tabs.get_child(index)
 var show_focus:=tab.has_focus(true)
 transport_tab=index
 select_category("transport")
 tab.grab_focus(not show_focus)

func select_category(key: String):
 if not NAMES.has(key): return
 close_route_overlay()
 if transit_line_tool!=null:transit_line_tool.cancel()
 if transit_view!=null:transit_view.cancel();transit_view.underground=false
 road_lane_cards.clear();road_grid_button=null;road_card_strip=null
 drawer_box.add_theme_constant_override("separation",8 if key=="road" else 16)
 drawer_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL if key=="road" else Control.SIZE_FILL
 hide_asset_info()
 clear_money_toast()
 if road_drawer!=null:road_drawer.cancel()
 if public_controller!=null:public_controller.cancel()
 if utility_popup.visible: utility_popup.hide()
 cancel_zoning_drag()
 drawing=false
 stroke.clear()
 chosen=key
 for button in categories:
  button.add_theme_stylebox_override("normal",style(Color("163f58") if button.name=="Bottom_"+key else Color("152d3b"),BLUE if button.name=="Bottom_"+key else Color.TRANSPARENT))
  if button.name=="Bottom_"+key:button.grab_focus()
 for child in drawer_box.get_children():
  drawer_box.remove_child(child)
  child.queue_free()
 power_overlay.panel.hide()
 water_overlay.panel.hide()
 power_overlay.drawing=false
 water_overlay.drawing=false
 power_overlay.stroke.clear()
 water_overlay.stroke.clear()
 var heading := VBoxContainer.new()
 heading.custom_minimum_size.x=60 if key=="road" else 140
 heading.add_child(label(NAMES[key],22))
 drawer_box.add_child(heading)
 var choices := []
 match key:
  "power": choices=[["지중 전력선","power_wire"]]
  "water": choices=[["상하수관 함께","water_pipe"]]
  "build": choices=[["주거","build"],["상업","build_commercial"],["공업","build_industrial"],["구획 해제","build_erase"]]
  "health": choices=[["병원","hospital"],["진료소","clinic"],["대형병원","large_hospital"],["화장터","crematorium"]]
  "education": choices=[["초등학교","elementary"],["고등학교","high_school"],["전문대학","college"],["대학교","university"]]
  "road": choices=[] # The lane cards are the drawing actions.


  _:
   pass
 if key=="build" and developer_tools_enabled():choices.append(["건물 성장","upgrade"])
 for choice in choices:
  if SERVICE_TOOLS.has(choice[1]):
   var service_entries: Array=JSON.parse_string(FileAccess.get_file_as_string("res://assets/services/catalog.json")).facilities
   var matches: Array=service_entries.filter(func(entry):return entry.id==SERVICE_TOOLS[choice[1]])
   if not matches.is_empty():
    var service_button:=make_asset_button(matches[0],activate_tool.bind(str(choice[1])))
    service_button.name="Tool_"+str(choice[1])
    drawer_box.add_child(service_button)
    continue
  add_drawer_tool(drawer_box,key,choice)
 if key=="road":add_road_drawer_controls()
 finish_drawer(key,heading)

func add_drawer_tool(box:HBoxContainer,key:String,choice:Array):
  var button := Button.new()
  button.name="Tool_"+str(choice[1])
  button.tooltip_text=choice[0]
  button.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN if key=="road" else Control.SIZE_EXPAND_FILL
  button.custom_minimum_size=Vector2(112,84)
  var content := VBoxContainer.new()
  button.add_child(content)
  content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  content.offset_top=8
  content.mouse_filter=Control.MOUSE_FILTER_IGNORE
  var image := TextureRect.new()
  var tool_icons := {"power_wire":"wire","power_plant":"factory","power_erase_wire":"erase","water_pipe":"pipes","water_supply":"water","water_treatment":"factory","water_erase_pipe":"erase","build":"build","build_commercial":"build","build_industrial":"factory","road":"road","select":"select",
   "rail":"rail","metro":"metro","transit_line":"transit_line","freight_line":"freight_line","remove_line":"remove_line"}
  image.texture=icon(tool_icons.get(choice[1],key))
  image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
  image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
  image.custom_minimum_size=Vector2(38,38)
  image.mouse_filter=Control.MOUSE_FILTER_IGNORE
  content.add_child(image)
  var caption := label(choice[0],18)
  button.custom_minimum_size.x=maxf(112,caption.get_minimum_size().x+16)
  caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
  caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
  content.add_child(caption)
  var tool: String=choice[1]
  if key in ["health","education"]:
   button.tooltip_text=choice[0]+" · 애셋 보기"
  if tool=="transit_line":button.pressed.connect(toggle_route_overlay)
  else:button.pressed.connect(activate_tool.bind(tool))
  box.add_child(button)

func add_road_drawer_controls():
 var group:=ButtonGroup.new()
 var palette:=preload("res://core/horizontal_card_strip.gd").new();palette.name="RoadCardStrip";drawer_box.add_child(palette)
 road_card_strip=palette
 for count in RoadProfile.LOCAL_LANES:add_road_card(palette.content,group,count,0)
 for count in range(1,RoadProfile.ONE_WAY_WIDTHS.size()+1):add_road_card(palette.content,group,count,1)
 for count in [4,6,8]:add_road_card(palette.content,group,count,0,true)
 road_grid_button=Button.new();road_grid_button.name="RoadGridToggle";road_grid_button.toggle_mode=true
 var heights:=preload("res://core/road_height_controls.gd").new();drawer_box.add_child(heights);heights.setup(self)
 road_grid_button.custom_minimum_size=Vector2(60,60);road_grid_button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER;road_grid_button.expand_icon=true
 road_grid_button.add_theme_constant_override("icon_max_width",36);road_grid_button.tooltip_text="격자"
 road_grid_button.pressed.connect(toggle_road_grid);drawer_box.add_child(road_grid_button)
 update_road_lane_cards();update_road_grid_button()
 show_road_kind(active_road_kind() if mode=="road" else 0)

func road_kind(travel_dir:int,center:bool)->int:
 return 2 if center else (1 if travel_dir!=0 else 0)

func active_road_kind()->int:
 return road_kind(road_drawer.travel_dir,road_drawer.center_tool)

func show_road_kind(index:int):
 if road_card_strip==null:return
 hide_asset_info()
 var changed:=false
 for card in road_lane_cards:
  var visible_now:=road_kind(card.get_meta("travel_dir"),card.get_meta("center_tool"))==index
  changed=changed or card.visible!=visible_now
  card.visible=visible_now
 if changed:road_card_strip.scroll_horizontal=0
 for tab:Button in road_kind_tabs.get_children():
  var active:=tab.get_index()==index
  tab.set_pressed_no_signal(active)
  style_drawer_tab(tab,active)

func add_road_card(row:HBoxContainer,group:ButtonGroup,count:int,travel_dir:int,center:bool=false):
 var one_way:=travel_dir==1
 var title:=("중앙분리 %d차선" if center else ("편도 %d차로" if one_way else "%d차선"))%count
 var id:=("center-%d" if center else ("one-way-%d" if one_way else "local-%d"))%count
 var path:="res://assets/ui/roads/%s.png"%id
 var card:Button=ThumbnailButton.new()
 row.add_child(card)
 if not one_way or FileAccess.file_exists(path) or ResourceLoader.exists(path):
  card.set_asset({"id":"road-"+id,"name":title,"preview":path},path)
 else:
  # Until the studio PNG is rendered, keep the tool usable without borrowed or generated art.
  card.text=title
  card.set_meta("source_preview",path)
 if one_way or center:
  for state in ["normal","hover","pressed","disabled"]:
   card.add_theme_stylebox_override(state,style(Color("142b37"),Color("38515e")))
  for key in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
   card.add_theme_color_override(key,Color("edf4f5"))
  card.add_theme_font_size_override("font_size",18)
  var band:=card.get_node_or_null("NameBand") as Panel
  if band!=null:
   var shade:StyleBoxFlat=band.get_theme_stylebox("panel").duplicate()
   shade.bg_color=Color("142b37")
   band.add_theme_stylebox_override("panel",shade)
   card.caption.add_theme_color_override("font_color",Color("edf4f5"))
 var caption_width:=96.0
 if one_way or center:
  caption_width=maxf(caption_width,ceilf(card.get_theme_font("font").get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x)+14)
 card.custom_minimum_size=Vector2(caption_width,84)
 card.name=("RoadCenter_%d" if center else ("RoadOneWay_%d" if one_way else "RoadLane_%d"))%count
 card.set_meta("thumbnail_asset_id","road-"+id)
 card.set_meta("lanes",count);card.set_meta("travel_dir",travel_dir);card.tooltip_text=title
 card.set_meta("center_tool",center)
 card.toggle_mode=true;card.button_group=group;card.pressed.connect(select_road_lanes.bind(count,travel_dir,center))
 road_lane_cards.append(card)

func style_drawer_tab(tab:Button,active:bool):
 var accent:=Color("36b7ff")
 for state in ["normal","pressed","hover"]:
  var face:=style(accent if active else Color("142b37"),accent if active or state=="hover" else Color("38515e"))
  face.corner_radius_top_left=12;face.corner_radius_top_right=12
  face.corner_radius_bottom_left=0;face.corner_radius_bottom_right=0;face.border_width_bottom=0
  face.content_margin_top=2;face.content_margin_bottom=2
  tab.add_theme_stylebox_override(state,face)
 var ink:=Color("142b37") if active else Color("edf4f5")
 for color_key in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
  tab.add_theme_color_override(color_key,ink)

func finish_drawer(key:String,heading:VBoxContainer):
 for entry: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://assets/registered_30.json")).assets:
  if key=="transport":break
  if entry.ui_category!=key:continue
  var registered_button:=make_asset_button(entry,select_public_asset.bind(str(entry.id)))
  registered_button.name="Registered_"+str(entry.id)
  registered_button.set_meta("registered_asset_id",str(entry.id))
  drawer_box.add_child(registered_button)
 if key=="park":

  for entry: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://assets/facilities/catalog.json")).facilities:
   if entry.kind=="structure_sample":continue # Inspection-only originals are not map tools.
   var transit:bool=str(entry.kind).begins_with("transit") or str(entry.kind).begins_with("subway")
   if transit:continue
   var facility_button:=make_asset_button(entry,select_public_asset.bind(str(entry.id)))
   facility_button.name="Facility_"+str(entry.id)
   drawer_box.add_child(facility_button)
  for entry:Dictionary in city.public_facilities.entries.values():
   if entry.engine!="landmark":continue
   var card:=make_asset_button(entry,select_public_asset.bind(str(entry.id)))
   card.name="Landmark_"+str(entry.id);drawer_box.add_child(card)
 if key=="transport":
  build_transport_row(drawer_box,transport_tab)
  transport_content_minimum=drawer_box.get_combined_minimum_size()
  # Measure the same controls with the same inherited theme, not estimated card counts.
  for i in range(TRANSPORT_ASSETS.size()):
   if i==transport_tab:continue
   var probe:=HBoxContainer.new();probe.hide();drawer_scroll.add_child(probe)
   probe.add_theme_constant_override("separation",drawer_box.get_theme_constant("separation"))
   probe.add_child(heading.duplicate())
   build_transport_row(probe,i)
   transport_content_minimum=transport_content_minimum.max(probe.get_combined_minimum_size())
   probe.free()
  for tab:Button in transport_tabs.get_children():
   style_drawer_tab(tab,tab.get_index()==transport_tab)
 for slot in service_slots():
  if slot.category!=key:continue
  var entry:=slot_asset(slot)
  var slot_button: Button
  if not entry.is_empty():slot_button=make_asset_button(entry,select_public_asset.bind(str(entry.id)))
  else:
   slot_button=Button.new()
   slot_button.text=slot.name
   slot_button.disabled=true
   slot_button.custom_minimum_size=Vector2(128,96)
  slot_button.name="Slot_"+slot.id.replace(".","_")
  slot_button.set_meta("slot_id",slot.id)
  drawer_box.add_child(slot_button)
 mode="road" if key=="road" else ("power_wire" if key=="power" else ("water_pipe" if key=="water" else "select"))
 update_road_modes()
 bulldozer.set_pressed_no_signal(false)
 demolition_hover.clear()
 if key!="transport":add_drawer_close(drawer_box)
 drawer.show()
 sync_utility_visibility()
 layout_bottom_hud()
 queue_redraw()

func build_transport_row(box:HBoxContainer,index:int):
 if index==1:add_drawer_tool(box,"transport",["지하철 터널","metro"])
 if index==2:
  add_drawer_tool(box,"transport",["철도","rail"])
  var rail_heights:=preload("res://core/road_height_controls.gd").new();rail_heights.rail=true
  box.add_child(rail_heights);rail_heights.setup(self)
 for entry:Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://assets/facilities/catalog.json")).facilities:
  if entry.id not in TRANSPORT_ASSETS[index] or not city.public_facilities.entries.has(entry.id):continue
  var button:=make_asset_button(entry,select_public_asset.bind(str(entry.id)))
  button.name="Facility_"+str(entry.id);box.add_child(button)
 add_drawer_tool(box,"transport",["노선","transit_line"])
 add_drawer_close(box)

func add_drawer_close(box:HBoxContainer):
 var close:=Button.new()
 close.text="⌄"
 close.custom_minimum_size.x=42
 close.pressed.connect(func():drawer.hide();layout_bottom_hud())
 box.add_child(close)

func show_zoning_tiles() -> bool:
 return chosen in ["build","road"] and mode!="demolish"

func toggle_demolition():
 hide_asset_info();clear_money_toast()
 if transit_view!=null:transit_view.cancel()
 if public_controller!=null:public_controller.cancel()
 cancel_zoning_drag()
 mode="select" if mode=="demolish" else "demolish"
 drawing=false
 stroke.clear()
 power_overlay.drawing=false
 power_overlay.stroke.clear()
 water_overlay.drawing=false
 water_overlay.stroke.clear()
 demolition_hover.clear()
 drawer.hide()
 bulldozer.set_pressed_no_signal(mode=="demolish")
 if mode!="demolish" and transit_view!=null:transit_view.underground=false;transit_view.sync_visibility()
 update_road_modes()
 queue_redraw()

func fit_preview():
 if dock==null: return
 if city.map_id!=0:
  if not overview.visible:toggle_overview()
  return
 var viewport_size := get_viewport_rect().size
 var available := Rect2(60,40,maxf(280,viewport_size.x-120),maxf(200,viewport_size.y-384))
 var bounds := Rect2()
 var first := true
 for building in city.buildings:
  var asset: Dictionary=city.catalog.get_asset(building.asset_id)
  var point := Vector2(building.x+building.size,building.y+building.size)
  var anchor := Vector2((point.x-point.y)*tile.x,(point.x+point.y)*tile.y)
  var rect := Rect2()
  if asset.is_empty():
   var corners: PackedVector2Array=city.footprint(building)
   var first_corner: Vector2=corners[0]
   rect=Rect2(Vector2((first_corner.x-first_corner.y)*tile.x,(first_corner.x+first_corner.y)*tile.y),Vector2.ZERO)
   for corner in corners: rect=rect.expand(Vector2((corner.x-corner.y)*tile.x,(corner.x+corner.y)*tile.y))
   rect.position.y-=visual_lift(building)
   rect.size.y+=visual_lift(building)
  else:
   rect=city.catalog.sprite_rect(asset,anchor,tile.x*2)
  bounds=rect if first else bounds.merge(rect)
  first=false
 for record: Dictionary in city.public_facilities.lots:
  var rect:=Rect2()
  var first_point:=true
  for point in record.polygon:
   var projected:=Vector2((point.x-point.y)*tile.x,(point.x+point.y)*tile.y)
   rect=Rect2(projected,Vector2.ZERO) if first_point else rect.expand(projected)
   first_point=false
  var height: float=public_controller.asset(record.public_asset_id).height_m*tile.x/4*sqrt(1.5)
  rect.position.y-=height;rect.size.y+=height
  bounds=rect if first else bounds.merge(rect);first=false
 if first:
  bounds=Rect2(Vector2(-city.height*tile.x,0),Vector2((city.width+city.height)*tile.x,(city.width+city.height)*tile.y))
 map_zoom=minf(available.size.x/bounds.size.x,available.size.y/bounds.size.y)
 origin=available.position+(available.size-bounds.size*map_zoom)/2-bounds.position*map_zoom
 layout_bottom_hud()
 queue_redraw()

func _process(delta: float):
 if dock==null: return
 if observed_city!=city:bind_status_events()
 if milestone_notice.visible:
  event_notices.sync(city.service_events.notices,Time.get_ticks_msec())
  return
 bulldozer.set_pressed_no_signal(mode=="demolish")
 # F7a: the Esc menu stops time like the pause button; autosave counts real play time.
 var simulated_delta := 0.0 if paused or pause_menu_open() else delta*simulation_speed
 if menu_session_active() and not pause_menu_open() and not bankruptcy_blocking() and get_tree().current_scene==self:
  autosave_elapsed+=delta
  # F7b: interval from the applied settings (끔 = 0 never saves).
  var interval:float=GameSettings.autosave_seconds()
  if interval>0.0 and autosave_elapsed>=interval and autosave_ready():autosave_now()
 super._process(simulated_delta)
 event_notices.sync(city.service_events.notices,Time.get_ticks_msec())

 hud.visible=not message.is_empty() and not (bankruptcy!=null and bankruptcy.showing())
 if info_view!=null and labor_panel!=null:labor_panel.position.x=maxf(8,info_bar.position.x-12-labor_panel.size.x)
 info.visible=building_info_fits()
 elapsed+=delta
 if capture_path!="" and elapsed>3 and not capture_pending:
  capture_pending=true
  capture.call_deferred()

func building_info_fits()->bool:
 if selected<0 or not has_selected_building or drawer.visible or route_warning_open() or budget_window.visible or utility_popup.visible:
  return false
 var bounds:=info.get_global_rect()
 if not get_viewport_rect().encloses(bounds):return false
 for panel:Control in [dock,transport_tabs,route_overlay.panel,road_modes,labor_panel,hud,asset_info,money_toast,event_notices,problem_alerts,neighbor_panel,info_bar,info_bar.legend if info_bar!=null else null]:
  if panel!=null and panel.is_visible_in_tree() and panel.get_global_rect().intersects(bounds):return false
 return true

func capture():
 await RenderingServer.frame_post_draw
 var state_file:=FileAccess.open(capture_path.trim_suffix(".png")+".state.json",FileAccess.WRITE)
 state_file.store_string(JSON.stringify({"tab":chosen,"drawer_visible":drawer.visible,"viewport":str(get_viewport_rect()),"dock":str(dock.get_global_rect()),"city_name":city.city_name,"funds":city.funds,"population":city.population.stats().population,"args":OS.get_cmdline_user_args()},"  ")+"\n")
 state_file.close()
 var error := get_viewport().get_texture().get_image().save_png(capture_path)
 get_tree().quit(0 if error==OK else 1)

func _unhandled_input(event):
 if bankruptcy_blocking() or pause_menu_open():
  get_viewport().set_input_as_handled();return
 if milestone_notice!=null and milestone_notice.visible:
  get_viewport().set_input_as_handled();return
 if overview!=null and overview.visible:
  get_viewport().set_input_as_handled();return
 if route_warning_open() or (budget_window!=null and budget_window.visible):
  get_viewport().set_input_as_handled();return
 if route_overlay.visible and event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
  if event.pressed:
   if event.button_index==MOUSE_BUTTON_RIGHT:
    if transit_line_tool.kind!="" or not route_overlay.dragged.is_empty() or not route_overlay.right_click(event.position):cancel_route_overlay_action()
   elif transit_line_tool.kind!="":
    transit_line_tool.choose_stop(route_overlay.station_at(event.position))
    route_overlay.sync_creation()
   else:route_overlay.begin_drag(event.position)
  get_viewport().set_input_as_handled();return
 if mode in ["road","rail","metro"] and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
  activate_tool("select")
  get_viewport().set_input_as_handled()
  return
 super._unhandled_input(event)

func _unhandled_key_input(event):
 if bankruptcy_blocking() or pause_menu_open():
  get_viewport().set_input_as_handled();return
 if milestone_notice!=null and milestone_notice.visible:
  get_viewport().set_input_as_handled();return
 if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
  if not event.echo and menu_session_active() and not esc_has_work():
   open_pause_menu();get_viewport().set_input_as_handled();return
  # F6/F7a: an open info view closes only once no tool, drawer or panel is left to cancel.
  if info_view_on() and not esc_has_cancel():
   if not event.echo:toggle_info_view(info_view.current)
   get_viewport().set_input_as_handled();return
  if neighbor_panel!=null and neighbor_panel.visible:
   close_neighbor();get_viewport().set_input_as_handled();return
  if route_overlay.visible:
   if not event.echo:cancel_route_overlay_action()
   get_viewport().set_input_as_handled();return
  hide_asset_info();clear_money_toast()
  if public_controller!=null:public_controller.cancel()
  cancel_zoning_drag()
  if mode=="demolish": toggle_demolition()
  elif mode in ["road","rail","metro"]:activate_tool("select")
  drawer.hide()

func asset_info_rows(id: String) -> Array[Dictionary]:return preload("res://core/asset_money_info.gd").rows(city,id)
func hide_asset_info():
 if asset_info!=null:asset_info.hide()
 hovered_card=null
func position_asset_info():
 if asset_info==null or hovered_card==null:return
 var card=hovered_card.get_ref()
 if not is_instance_valid(card) or not card.is_inside_tree():hide_asset_info();return
 var rect: Rect2=card.get_global_rect();var viewport_size:=get_viewport_rect().size
 asset_info.global_position=Vector2(clampf(rect.get_center().x-asset_info.size.x/2,8,viewport_size.x-asset_info.size.x-8),clampf(rect.position.y-asset_info.size.y-12,8,maxf(8,viewport_size.y-asset_info.size.y-8)))
func fit_asset_info():
 if asset_info==null or not asset_info.visible:return
 var minimum:=asset_info.get_combined_minimum_size()
 if asset_info.size!=minimum:asset_info.size=minimum
 position_asset_info()
func show_asset_info(card):
 if not is_instance_valid(card) or not card.is_inside_tree() or card.disabled:return
 if money_toast!=null and money_toast.visible:return
 hovered_card=weakref(card)
 if asset_info==null:
  asset_info=PanelContainer.new();asset_info.name="AssetMoneyInfo";asset_info.mouse_filter=Control.MOUSE_FILTER_IGNORE
  asset_info.custom_minimum_size.x=290;drawer.get_parent().add_child(asset_info)
  var skin:=style(Color("142b37"),Color("38515e"))
  skin.content_margin_left=10;skin.content_margin_right=10;skin.content_margin_top=10;skin.content_margin_bottom=10
  asset_info.add_theme_stylebox_override("panel",skin);asset_info.resized.connect(position_asset_info)
  asset_info.minimum_size_changed.connect(func():fit_asset_info.call_deferred())
 for child in asset_info.get_children():asset_info.remove_child(child);child.queue_free()
 var body:=VBoxContainer.new();body.mouse_filter=Control.MOUSE_FILTER_IGNORE;body.add_theme_constant_override("separation",6);asset_info.add_child(body)
 var title:=label(card.get_meta("asset_name",""),20);title.add_theme_color_override("font_color",Color("edf4f5"));title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;title.mouse_filter=Control.MOUSE_FILTER_IGNORE;body.add_child(title)
 var preview_path:String=card.get_meta("source_preview","")
 var picture:=TextureRect.new();picture.texture=load(preview_path) if ResourceLoader.exists(preview_path) else ImageTexture.create_from_image(Image.load_from_file(preview_path));picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
 picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 picture.custom_minimum_size=Vector2(270,90 if get_viewport_rect().size.y<760 else 150);body.add_child(picture)
 var rows:=asset_info_rows(card.get_meta("thumbnail_asset_id",""));asset_info.set_meta("rows",rows)
 var table:=GridContainer.new();table.name="AssetInfoTable";table.columns=3;table.mouse_filter=Control.MOUSE_FILTER_IGNORE
 table.add_theme_constant_override("h_separation",8);table.add_theme_constant_override("v_separation",6);body.add_child(table)

 for data in rows:
  var key:=label(data.label,18);key.add_theme_color_override("font_color",Color("edf4f5"));key.size_flags_horizontal=Control.SIZE_EXPAND_FILL;key.mouse_filter=Control.MOUSE_FILTER_IGNORE;table.add_child(key)
  var value:=label(data.number,18);value.name="InfoNumber_"+data.id;value.add_theme_color_override("font_color",Color("edf4f5"))
  value.custom_minimum_size.x=100;value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;value.size_flags_horizontal=Control.SIZE_EXPAND_FILL;value.mouse_filter=Control.MOUSE_FILTER_IGNORE;table.add_child(value)
  var unit:=CurrencyLabel.new();unit.name="InfoUnit_"+data.id;unit.text=data.unit;unit.add_theme_font_size_override("font_size",18);unit.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT;table.add_child(unit)
  key.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;value.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;unit.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
 asset_info.size=asset_info.get_combined_minimum_size();position_asset_info();asset_info.show();fit_asset_info.call_deferred()

func sync_asset_card(card:ThumbnailButton):
 var id:String=card.get_meta("thumbnail_asset_id")
 if not city.public_facilities.entries.has(id):return
 var reason:String=city.public_facilities.locked_reason(id)
 var stage:int=city.facility_stage(id)
 var population:String=city.Economy.format_number(int(city.Progress.Milestones.data[stage].residents)) if stage>city.progress.stage else ""
 card.set_lock(not reason.is_empty(),population,icon)
 if city.public_facilities.entries[id].engine=="landmark":card.tooltip_text=reason
 card.set_unaffordable(city.public_facilities.price(id)>city.utility_balance())

func update_asset_cards():
 if drawer_box==null:return
 for card in drawer_box.find_children("*","Button",true,false):
  if card is ThumbnailButton:sync_asset_card(card)
func clear_money_toast():
 if money_toast!=null:money_toast.hide()
 if money_toast_timer!=null:money_toast_timer.stop()
 if rejected_card!=null:
  var previous=rejected_card.get_ref()
  if is_instance_valid(previous):previous.set_rejected(false)
 rejected_card=null
func show_money_toast(card):
 hide_asset_info()
 clear_money_toast()
 if money_toast==null:
  money_toast=PanelContainer.new();money_toast.name="InsufficientFundsBubble";money_toast.mouse_filter=Control.MOUSE_FILTER_IGNORE
  drawer.get_parent().add_child(money_toast)
  money_toast.add_theme_stylebox_override("panel",style(Color("142b37"),Color("ff5a5a")))
  var text_value:=label("잔고가 부족합니다.",18);text_value.add_theme_color_override("font_color",Color("edf4f5"));text_value.mouse_filter=Control.MOUSE_FILTER_IGNORE;money_toast.add_child(text_value)
  money_toast.set_meta("message",text_value.text)
  money_toast.draw.connect(func():
   var x: float=money_toast.get_meta("tail_x",money_toast.size.x/2);var y: float=money_toast.size.y
   money_toast.draw_colored_polygon(PackedVector2Array([Vector2(x-7,y-1),Vector2(x+7,y-1),Vector2(x,y+8)]),Color("ff5a5a")))
  money_toast_timer=Timer.new();money_toast_timer.one_shot=true;money_toast_timer.wait_time=2;money_toast_timer.ignore_time_scale=true
  money_toast_timer.process_mode=Node.PROCESS_MODE_ALWAYS
  add_child(money_toast_timer);money_toast_timer.timeout.connect(clear_money_toast)
 rejected_card=weakref(card);card.set_rejected(true)
 money_toast.size=money_toast.get_combined_minimum_size()
 position_money_toast()
 money_toast.show();money_toast_timer.start()

func position_money_toast():
 if money_toast==null or rejected_card==null:return
 var card=rejected_card.get_ref()
 if not is_instance_valid(card) or not card.is_inside_tree():clear_money_toast();return
 var rect: Rect2=card.get_global_rect();var viewport_size:=get_viewport_rect().size
 money_toast.global_position=Vector2(clampf(rect.get_center().x-money_toast.size.x/2,8,viewport_size.x-money_toast.size.x-8),maxf(8,rect.position.y-money_toast.size.y-10))
 money_toast.set_meta("tail_x",clampf(rect.get_center().x-money_toast.global_position.x,10,money_toast.size.x-10));money_toast.queue_redraw()

func asset_thumbnail(entry: Dictionary) -> ThumbnailButton:
 if thumbnail_manifest.is_empty():thumbnail_manifest=JSON.parse_string(FileAccess.get_file_as_string("res://assets/ui/thumbnails/manifest.json"))
 var item=ThumbnailButton.new()
 var preview_path: String=thumbnail_manifest.get(str(entry.id),{}).get("thumbnail",str(entry.preview))
 item.set_asset(entry,preview_path)
 return item

func make_asset_button(entry: Dictionary,action: Callable) -> Button:
 var item:=asset_thumbnail(entry)
 item.tooltip_text="" # Approved image/CSV bubble below replaces the old native text tooltip.
 item.mouse_entered.connect(show_asset_info.bind(item))
 item.mouse_exited.connect(hide_asset_info)
 sync_asset_card(item)
 item.pressed.connect(func():
  if not item.disabled:action.call())
 return item

func select_public_asset(id: String) -> bool:
 close_route_overlay()
 if city.public_facilities.entries.has(id):
  if not city.public_facilities.locked_reason(id).is_empty():return false
  if city.public_facilities.price(id)>city.utility_balance():
   public_controller.cancel();road_drawer.cancel();mode="select"
   for card in drawer_box.find_children("*","Button",true,false):
    if card is Button and card.get_meta("thumbnail_asset_id","")==id:show_money_toast(card);break
   return false
  clear_money_toast()
  return public_controller.begin(id)
 return open_registered_asset(id) # Hydro stays inspection-only.

func open_registered_asset(id: String) -> bool:
 # Inspection only: never dispatch a placement tool or touch the simulation.
 var data=JSON.parse_string(FileAccess.get_file_as_string("res://assets/registered_30.json"))
 if not data is Dictionary:return false
 for registered: Dictionary in data.get("assets",[]):
  if registered.id!=id:continue
  if not FileAccess.file_exists(str(registered.spec)):return false
  var entry=JSON.parse_string(FileAccess.get_file_as_string(str(registered.spec)))
  if not entry is Dictionary or entry.get("status","")!="asset_preview_only" or entry.get("simulation_enabled",true):return false
  if not ResourceLoader.exists(str(entry.get("model",""))):return false
  var preview=preload("res://service_asset_preview.gd").new()
  preview.name="ServiceAssetPreview"
  preview.set_meta("asset_id",id)
  add_child(preview)
  preview.show_asset(entry)
  return true
 return false

func open_facility_asset(id: String):
 for entry: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://assets/facilities/catalog.json")).facilities:
  if entry.id==id:
   var preview=preload("res://service_asset_preview.gd").new()
   preview.name="ServiceAssetPreview"
   add_child(preview)
   preview.show_asset(entry)
   return

func service_slots() -> Array:
 var data=JSON.parse_string(FileAccess.get_file_as_string("res://assets/services/pending_slots.json"))
 return data.get("slots",[]) if data is Dictionary else []

func slot_asset(slot: Dictionary) -> Dictionary:
 # A ready slot points at a real, compatible service spec. Never invent geometry or size.
 if slot.get("status","")!="ready": return {}
 var path: String=slot.get("asset","")
 if path.is_empty() or not FileAccess.file_exists(path): return {}
 var entry=JSON.parse_string(FileAccess.get_file_as_string(path))
 if not entry is Dictionary: return {}
 for field in ["name","model","width","depth","height_m"]:
  if not entry.has(field): return {}
 if not ResourceLoader.exists(str(entry.model)): return {}
 return entry

func open_service_slot(id: String) -> bool:
 for slot in service_slots():
  if slot.id!=id: continue
  var entry := slot_asset(slot)
  if entry.is_empty(): return false
  var preview=preload("res://service_asset_preview.gd").new()
  preview.name="ServiceAssetPreview"
  add_child(preview)
  preview.show_asset(entry)
  return true
 return false

func layout_bottom_hud():
 if dock==null: return
 info.offset_left=-minf(450,get_viewport_rect().size.x-16)
 info.offset_right=-16
 info.offset_bottom=dock.offset_top-12
 info.offset_top=info.offset_bottom-115
 var narrow:=get_viewport_rect().size.x<1280
 money.add_theme_font_size_override("font_size",26 if narrow else 34)
 date_label.add_theme_font_size_override("font_size",18 if narrow else 24)
 happiness_label.add_theme_font_size_override("font_size",22 if narrow else 28)
 balance_label.add_theme_font_size_override("font_size",18 if narrow else 24)
 status_left.add_theme_constant_override("separation",2 if narrow else 12)
 money.get_parent().add_theme_constant_override("separation",12 if narrow else 18)
 for bar in demand_bars:bar.custom_minimum_size=Vector2(16 if narrow else 22,48 if narrow else 64)
 var item_count:=road_lane_cards.size()+5 if chosen=="road" else drawer_box.get_child_count()
 var nominal_width:=maxf(410,240+145*(item_count-2))
 var tray_height:=120.0
 if chosen=="transport":
  var chrome:=drawer.get_theme_stylebox("panel").get_minimum_size()+drawer_scroll.get_theme_stylebox("panel").get_minimum_size()
  nominal_width=ceilf(transport_content_minimum.x+chrome.x)
  tray_height=maxf(tray_height,ceilf(transport_content_minimum.y+chrome.y))
 var width_value:=minf(nominal_width,get_viewport_rect().size.x-32)
 drawer.offset_top=drawer.offset_bottom-tray_height
 drawer.offset_left=-width_value/2
 drawer.offset_right=width_value/2
 for tabs:HBoxContainer in [transport_tabs,road_kind_tabs]:
  var extent:=tabs.get_combined_minimum_size()
  tabs.offset_left=drawer.offset_left;tabs.offset_right=drawer.offset_left+extent.x
  tabs.offset_bottom=drawer.offset_top;tabs.offset_top=drawer.offset_top-extent.y
 if route_overlay.visible:route_overlay.layout_list()
 if road_modes!=null:
  var margin:=344 if drawer.visible and (get_viewport_rect().size.x-width_value)/2<188 else 206
  if road_kind_tabs.visible:margin+=44
  road_modes.offset_left=16;road_modes.offset_right=172
  road_modes.offset_top=-margin-56;road_modes.offset_bottom=-margin
 if asset_info!=null and asset_info.visible and hovered_card!=null:
  var card=hovered_card.get_ref()
  if is_instance_valid(card):show_asset_info.call_deferred(card)
 position_money_toast.call_deferred()
 if info_bar!=null:info_bar.layout()
 queue_redraw()

func select_road_lanes(count: int,travel_dir:int=0,center:bool=false):
 if center and (count not in [4,6,8] or travel_dir!=0):return
 if not RoadProfile.valid_selection("local",count,road_major_side,travel_dir):return
 road_lanes=count;road_drawer.travel_dir=travel_dir;road_drawer.center_tool=center
 activate_tool("road")
 if travel_dir!=0 or center:
  if road_drawer.kind=="legacy":road_drawer.set_kind("straight")
  road_drawer.start_height_m=0.0
  road_drawer.set_height(0.0)
 else:
  var heights:=find_child("RoadHeightControls",true,false)
  if heights!=null:heights.synchronize()
 update_road_lane_cards();queue_redraw()
func update_road_lane_cards():
 for card in road_lane_cards:
  var active: bool=int(card.get_meta("lanes"))==road_lanes and int(card.get_meta("travel_dir"))==road_drawer.travel_dir and card.get_meta("center_tool")==road_drawer.center_tool
  card.set_pressed_no_signal(active)
  for state in ["normal","hover","pressed"]:
   var outline: StyleBoxFlat=card.get_theme_stylebox(state).duplicate()
   outline.border_color=Color("36b7ff") if active else Color("38515e")
   card.add_theme_stylebox_override(state,outline)
func toggle_road_grid():
 road_grid_enabled=not road_grid_enabled;update_road_grid_button();queue_redraw()
func update_road_grid_button():
 if road_grid_button==null:return
 road_grid_button.set_pressed_no_signal(road_grid_enabled)
 var image:=Image.new();var ink:="#142b37" if road_grid_enabled else "#edf4f5"
 image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="36" height="36"><path d="M6 6h24v24H6zM14 6v24M22 6v24M6 14h24M6 22h24" fill="none" stroke="'+ink+'" stroke-width="2.5"/></svg>')
 road_grid_button.icon=ImageTexture.create_from_image(image)
 for state in ["normal","hover","pressed"]:road_grid_button.add_theme_stylebox_override(state,style(Color("36b7ff") if road_grid_enabled else Color("38515e")))
func activate_tool(tool: String):
 close_route_overlay()
 hide_asset_info();clear_money_toast()
 if transit_line_tool!=null:transit_line_tool.cancel()
 if transit_view!=null:transit_view.cancel();transit_view.underground=tool=="metro"
 if road_drawer!=null:road_drawer.cancel()
 if public_controller!=null:public_controller.cancel()
 cancel_zoning_drag()
 if SERVICE_TOOLS.has(tool):
  select_public_asset(SERVICE_TOOLS[tool])
  return
 if tool=="water_settings":
  open_utility_settings("water")
  return
 match tool:
  "reset":
   reset_city()
   return
  "upgrade":
   var result: Dictionary=city.upgrade_chain(selected)
   message="" if result.ok else result.reason

  "traffic": toggle_traffic()
  _:
   zone="" if tool=="build_erase" else ("commercial" if tool=="build_commercial" else ("industrial" if tool=="build_industrial" else "residential"))
   mode="build" if tool.begins_with("build") else tool
 if tool=="road" and road_drawer!=null:
  road_drawer.arm_cursor()
  show_road_kind(active_road_kind())
 update_road_modes()
 refresh()

func refresh():
 super.refresh()
 if route_overlay!=null and route_overlay.visible:route_overlay.synchronize()
 if money==null: return
 bind_status_events()
 refresh_status()
 money.tooltip_text=message

func toggle_route_overlay():
 if route_overlay.visible:
  close_route_overlay();refresh();return
 activate_tool("route_overlay")
 var kind:String=["bus","metro","rail"][transport_tab]
 transit_view.underground=kind=="metro"
 transit_view.sync_visibility()
 route_overlay.open(kind)
 update_route_card()

func close_route_overlay():
 if route_overlay==null or not route_overlay.visible:return
 route_overlay.close()
 transit_line_tool.cancel()
 if mode=="route_overlay":mode="select"
 transit_view.underground=false
 transit_view.sync_visibility()
 update_route_card()

func update_route_card():
 var button:=drawer_box.get_node_or_null("Tool_transit_line") as Button
 if button!=null:
  button.add_theme_stylebox_override("normal",style(Color("152d3b"),Color("36b7ff") if route_overlay.visible else Color.TRANSPARENT))

func cancel_route_overlay_action():
 if transit_line_tool.kind!="":
  transit_line_tool.cancel();mode="route_overlay";route_overlay.sync_creation()
 elif not route_overlay.dragged.is_empty():route_overlay.cancel_drag()
 else:close_route_overlay()

func confirm_route_deletion(id:int):
 if not route_overlay.visible or route_warning_open() or route_overlay.line_at(id).is_empty():return
 show_route_confirmation(apply_route_deletion.bind(weakref(city),id),Callable(),"이 노선이 삭제됩니다!")

func apply_route_deletion(owner:WeakRef,id:int):
 if owner.get_ref()!=city:return
 var result:Dictionary=city.remove_transit_line(id)
 message="" if result.get("ok",false) or result.get("queued",false) else result.get("reason","")
 refresh()

func open_utility_settings(kind: String):
 if utility_popup.visible: utility_popup.hide()
 var overlay=power_overlay if kind=="power" else water_overlay
 utility_owner=overlay.panel
 utility_content=utility_owner.get_child(0)
 var close: Button=utility_content.get_child(0).get_child(utility_content.get_child(0).get_child_count()-1)
 if close.pressed.is_connected(overlay.toggle): close.pressed.disconnect(overlay.toggle)
 if not close.pressed.is_connected(utility_popup.hide): close.pressed.connect(utility_popup.hide)
 utility_content.reparent(utility_popup)
 utility_popup.popup_centered(Vector2i(mini(560,int(get_viewport_rect().size.x)-32),mini(540,int(get_viewport_rect().size.y)-64)))

func restore_utility_controls():
 if is_instance_valid(utility_content) and is_instance_valid(utility_owner):
  utility_content.reparent(utility_owner)
  utility_owner.hide()
 utility_content=null
 utility_owner=null
