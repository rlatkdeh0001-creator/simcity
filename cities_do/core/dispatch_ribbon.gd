extends Control
## Schedule editor. The smooth path is ink only; the model owns all 24 integer targets.
const DispatchPolicy=preload("res://core/dispatch_curve.gd")
const Clock=preload("res://core/city_clock.gd")
const PAPER:=Color("142b37")
const EDGE:=Color("38515e")
const INK:=Color("edf4f5")
const BLUE:=Color("36b7ff")
var line_id:=-1
var city
var caption:=""
var tint:Color
var unit:=""
var maximum:=1
var lap_seconds:=0.0
var bars:Array=[]
var held:=-1
var original:Array=[]
var press_y:=0.0
var step_px:=1.0
var minute:=0
var current_hour:=0
var marker_hour:=0.0
var face:StyleBoxFlat
var knob:StyleBoxFlat
# Queued edits are real intents, not failures. Keep their preview through a
# close/reopen. Replay changes the plan on the main thread, before edit_completed.
var pending:Dictionary={}

func _ready():
 name="DispatchRibbon";hide()
 mouse_filter=Control.MOUSE_FILTER_STOP
 face=StyleBoxFlat.new();face.bg_color=PAPER;face.border_color=EDGE;face.set_border_width_all(1);face.set_corner_radius_all(6)
 knob=face.duplicate();knob.border_color=BLUE;knob.set_border_width_all(2)
 get_window().focus_exited.connect(cancel_drag)

func unbind():
 dismiss()
 if city!=null:
  if city.clock.minute_changed.is_connected(clock_changed):city.clock.minute_changed.disconnect(clock_changed)
  if city.simulation!=null and city.simulation.edit_completed.is_connected(edit_replayed):city.simulation.edit_completed.disconnect(edit_replayed)
 city=null;pending.clear()

func select_line(model,line:Dictionary,title:String,color:Color):
 if city!=model:
  unbind();city=model
  city.clock.minute_changed.connect(clock_changed)
  if city.simulation!=null:city.simulation.edit_completed.connect(edit_replayed)
 cancel_drag();line_id=line.id;caption=title;tint=color;unit="대" if line.kind=="bus" else "편성"
 show();refresh(line);clock_changed()

func dismiss():
 hide();held=-1;original=[];line_id=-1;bars=[]

func refresh(line:Dictionary):
 if line.is_empty() or line.id!=line_id:dismiss();return
 var metrics:Dictionary=city.dispatch_metrics(line_id)
 var cap:int=metrics.maximum if metrics.get("ok",false) else 1
 var lap:float=metrics.lap_seconds if metrics.get("ok",false) else 0.0
 var counts:Array=DispatchPolicy.counts(line,cap)
 if held>=0 and (cap!=maximum or lap!=lap_seconds or original!=pending.get(line_id,counts)):held=-1;original=[]
 maximum=cap;lap_seconds=lap
 if held<0:bars=pending.get(line_id,counts).duplicate()
 queue_redraw()

func edit_replayed(_result):
 if city.simulation.queued_edit_count()!=0:return
 if pending.is_empty():return
 pending.clear()
 if visible:refresh(get_parent().line_at(line_id))

func clock_changed():
 if not visible:return
 current_hour=posmod(DispatchPolicy.absolute_hour(city.clock),24)
 marker_hour=fposmod(city.clock.game_seconds,Clock.GAME_SECONDS_PER_DAY)/3600.0
 minute=posmod(floori(city.clock.game_seconds/60),1440);queue_redraw()

func cancel_drag():
 if held<0:return
 held=-1;bars=original;original=[];queue_redraw()

func plot()->Rect2:
 return Rect2(252,37,maxf(24,size.x-272),maxf(40,size.y-77))

func ceiling_count()->int:
 return maxi(5,int(bars.max())+1) if not bars.is_empty() else 5

func point_at(hour:float,count:float)->Vector2:
 var p:=plot();return Vector2(p.position.x+p.size.x*hour/24,p.end.y-p.size.y*count/ceiling_count())

func _gui_input(event:InputEvent):
 if lap_seconds<=0:return
 if event is InputEventMouseMotion:
  mouse_default_cursor_shape=Control.CURSOR_VSIZE if held>=0 or plot().has_point(event.position) else Control.CURSOR_ARROW
 if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
  cancel_drag();accept_event();return
 if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
  if event.pressed and plot().has_point(event.position):
   held=clampi(floori((event.position.x-plot().position.x)*24/plot().size.x),0,23)
   original=bars.duplicate();press_y=event.position.y;step_px=plot().size.y/ceiling_count();queue_redraw()
  elif not event.pressed and held>=0:
   preview(event.position.y)
   var hour:=held;var target:int=bars[hour];var changed:bool=target!=original[hour]
   held=-1;original=[]
   if changed:
    var result:Dictionary=city.set_dispatch_hour(line_id,hour,target)
    if result.get("queued",false):pending[line_id]=bars.duplicate()
    refresh(get_parent().line_at(line_id))
   else:queue_redraw()
  accept_event()
 elif event is InputEventMouseMotion and held>=0 and (event.button_mask & MOUSE_BUTTON_MASK_LEFT)!=0:
  preview(event.position.y);accept_event()

func preview(y:float):
 var target:=clampi(int(original[held])+roundi((press_y-y)/step_px),1,maximum)
 if bars[held]!=target:bars=DispatchPolicy.edited(original,held,target,maximum);queue_redraw()

# Monotone cubic Hermite interpolation at hour centers. A zero slope at
# extrema/flat segments prevents ringing; the two midnight ends do not join.
func slope(i:int)->float:
 if i==0 or i==23:return 0.0
 var a:float=bars[i]-bars[i-1];var b:float=bars[i+1]-bars[i]
 return 2*a*b/(a+b) if a*b>0 else 0.0

func trace()->PackedVector2Array:
 var points:=PackedVector2Array([point_at(0,bars[0])])
 for i in range(23):
  for j in range(12):
   var t:=j/12.0;var t2:=t*t;var t3:=t2*t
   var value:float=(2*t3-3*t2+1)*bars[i]+(t3-2*t2+t)*slope(i)+(-2*t3+3*t2)*bars[i+1]+(t3-t2)*slope(i+1)
   points.append(point_at(i+.5+t,value))
 points.append(point_at(23.5,bars[23]));points.append(point_at(24,bars[23]));return points

func text_at(at:Vector2,s:String,px:int=18,color:Color=INK,align:=HORIZONTAL_ALIGNMENT_LEFT,width:float=-1):
 draw_string(get_theme_default_font(),at,s,align,width,px,color)

func clock_text(m:int)->String:return "%02d:%02d"%[int(m/60),m%60]

func headway(k:int)->String:
 if lap_seconds<=0:return "—"
 return String.num(lap_seconds*Clock.SCALE/60.0/k,1).trim_suffix(".0")

func readout(y:float,stamp:String,label:String,value:String,suffix:String):
 text_at(Vector2(16,y),stamp,18,BLUE);text_at(Vector2(68,y),label)
 text_at(Vector2(108,y),value,20,INK,HORIZONTAL_ALIGNMENT_RIGHT,58);text_at(Vector2(172,y),suffix)

func _draw():
 if line_id<0 or bars.size()!=24:return
 draw_style_box(face,Rect2(Vector2.ZERO,size));draw_line(Vector2(220,11),Vector2(220,size.y-11),EDGE)
 draw_circle(Vector2(29,28),8,tint,true,-1,true);text_at(Vector2(45,35),caption,20)
 var now:=clock_text(minute);var count:int=bars[current_hour]
 var y:=minf(73,size.y-12-3*26);var stride:=minf(32,(size.y-12-y)/3)
 readout(y,now,"차량",str(count),unit);readout(y+stride,now,"배차",headway(count),"분")
 if held>=0:
  var stamp:=clock_text(held*60);readout(y+2*stride,stamp,"차량",str(bars[held]),unit);readout(y+3*stride,stamp,"배차",headway(bars[held]),"분")
 var p:=plot();var ymax:=ceiling_count()
 var interval:=maxi(1,ceili(ymax*20.0/p.size.y))
 for k in range(1,ymax+1,interval):
  var left:=point_at(0,k);draw_line(left,point_at(24,k),EDGE)
  text_at(Vector2(left.x-44,left.y+6),str(k),18,INK,HORIZONTAL_ALIGNMENT_RIGHT,38)
 # Each opaque column represents one integer for its entire game hour. Inset
 # only the paint: the full slot, including the gutter, is still draggable.
 var cell_w:=p.size.x/24.0
 for h in range(24):
  var top:=point_at(h,bars[h]);draw_rect(Rect2(top+Vector2(3,0),Vector2(cell_w-6,p.end.y-top.y)),tint)
 draw_polyline(trace(),INK,3,true);draw_line(point_at(0,0),point_at(24,0),EDGE,2)
 for h in range(25):
  var tick:=point_at(h,0);draw_line(tick,tick+Vector2(0,8 if h%6==0 else 5),INK if h%6==0 else EDGE,2)
  text_at(Vector2(tick.x-16,tick.y+27),str(h),18,INK,HORIZONTAL_ALIGNMENT_CENTER,32)
 var cursor:=point_at(marker_hour,0);draw_line(Vector2(cursor.x,p.position.y-4),cursor,BLUE,3)
 text_at(Vector2(clampf(cursor.x-28,p.position.x-10,size.x-60),p.position.y-8),now,18,BLUE,HORIZONTAL_ALIGNMENT_CENTER,56)
 if held>=0:
  var center:=point_at(held+.5,bars[held])
  draw_rect(Rect2(center.x-cell_w/2+3,p.position.y+1,cell_w-6,p.size.y-2),BLUE,false,2)
  draw_style_box(knob,Rect2(center-Vector2(20,20),Vector2(40,40)))
  for sign_y in [-1,1]:
   draw_polyline(PackedVector2Array([center+Vector2(-6,4*sign_y),center+Vector2(0,10*sign_y),center+Vector2(6,4*sign_y)]),INK,2,true)
