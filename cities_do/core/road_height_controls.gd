extends VBoxContainer
## Approved C: three mode buttons, then - / height / +.
const Height=preload("res://core/road_height.gd")
var owner_view
var value_label:Label
var minus:Button
var plus:Button
var mode_buttons:Dictionary={}
## E3a/E3b: the same control drives the rail tool (transit_view), including the -10m underground button.
var rail:=false
func target():return owner_view.transit_view if rail else owner_view.road_drawer
func setup(view):
 owner_view=view;name="RailHeightControls" if rail else "RoadHeightControls";custom_minimum_size=Vector2(276,84)
 add_theme_constant_override("separation",4)
 var row:=HBoxContainer.new();add_child(row)
 for spec in [["Underground","지하",-10],["Ground","지상",0],["Elevated","고가",10]]:
  var button:=Button.new();button.name=spec[0];button.text=spec[1];button.custom_minimum_size=Vector2(88,38)
  row.add_child(button)
  if not rail:
   button.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
   # The HUD hover skin has 10 px vertical insets; do not let hover resize this row.
   for state in ["hover","hover_pressed","disabled"]:
    var skin:StyleBox=button.get_theme_stylebox(state,"Button").duplicate()
    skin.content_margin_top=0;skin.content_margin_bottom=0
    button.add_theme_stylebox_override(state,skin)
  button.toggle_mode=true;button.add_theme_font_size_override("font_size",20)
  button.pressed.connect(select.bind(spec[2]));mode_buttons[spec[2]]=button
 var adjust:=HBoxContainer.new();add_child(adjust)
 minus=Button.new();minus.name="HeightMinus";minus.text="−";minus.custom_minimum_size=Vector2(52,36);add_adjust_button(adjust,minus)
 value_label=Label.new();value_label.name="HeightValue";value_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;value_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;value_label.add_theme_font_size_override("font_size",22);adjust.add_child(value_label)
 plus=Button.new();plus.name="HeightPlus";plus.text="+";plus.custom_minimum_size=Vector2(52,36);add_adjust_button(adjust,plus)
 minus.pressed.connect(change.bind(-5));plus.pressed.connect(change.bind(5));synchronize()
func add_adjust_button(row:HBoxContainer,button:Button):
 if rail:
  row.add_child(button)
  return
 # Reserve the same layout space even when the button is not drawn or interactive.
 var slot:=Control.new()
 slot.custom_minimum_size=button.custom_minimum_size
 slot.mouse_filter=Control.MOUSE_FILTER_IGNORE
 row.add_child(slot)
 slot.add_child(button)
 button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
func select(value:int):
 if mode_buttons[value].disabled:return
 target().set_height(value);synchronize()
func shallowest_underground_height()->float:
 return -5.0 if rail else Height.SHALLOWEST_ROAD_TUNNEL_M
func change(delta:int):
 if not rail and (target().center_tool or target().travel_dir!=0):return
 var height:float=target().target_height_m+delta
 # -/+ stay inside the selected layer, unlike Page Up/Down.
 target().set_height(minf(shallowest_underground_height(),height) if target().target_height_m<0 else maxf(5,height));synchronize()
func synchronize():
 var height:float=target().target_height_m
 var ground_only:bool=not rail and target().travel_dir!=0
 var center:bool=not rail and target().center_tool
 value_label.text="0 m" if height==0 else ("+%d m"%height if height>0 else "−%d m"%absf(height))
 var adjustable:=not ground_only and not center
 minus.visible=adjustable;plus.visible=adjustable
 minus.disabled=not adjustable or height==0;plus.disabled=not adjustable or height==0 or (not rail and height==Height.SHALLOWEST_ROAD_TUNNEL_M)
 for key in mode_buttons:
  var active:bool=(key==0 and height==0) or (key==10 and height>0) or (key<0 and height<0)
  var button:Button=mode_buttons[key];button.disabled=ground_only and key!=0;button.set_pressed_no_signal(active)
  var box:=StyleBoxFlat.new();box.bg_color=Color("36b7ff") if active else Color("142b37");box.set_corner_radius_all(4)
  box.border_width_bottom=3 if active else 0;box.border_color=Color("edf4f5")
  button.add_theme_stylebox_override("normal",box);button.add_theme_stylebox_override("pressed",box)
  button.add_theme_color_override("font_color",Color("142b37") if active else Color("edf4f5"))
