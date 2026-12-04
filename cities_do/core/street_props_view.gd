extends RefCounted
## Retained, y-sorted original directional sprites. Only the striped arm is procedural.
const Controls=preload("res://core/street_controls.gd")
const ROOT:="res://assets/street_furniture/"
var layout=Controls.new()
var generation:=-1
var entries:Dictionary={}
var textures:Dictionary={}
var poles:Array=[]
var ground_marks:Array[PackedVector2Array]=[]
var last_stamp:=-1.0
var display_age:=0.0
class Pole extends Node2D:
 var data:Dictionary
 var sprite:Sprite2D
 var raised:=1.0
 var image_state:=""
 var tile:Vector2
 func setup(row:Dictionary,tile_size:Vector2):
  data=row;tile=tile_size;sprite=Sprite2D.new();sprite.centered=false;sprite.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
  add_child(sprite)
 func project(m:Vector2,z:float)->Vector2:return Vector2((m.x-m.y)*tile.x,(m.x+m.y)*tile.y)/4.0-Vector2(0,z*tile.x/4*sqrt(1.5))
 func _draw():
  if not data.has("arm"):return
  var axis:Vector2=data.arm;var angle:=raised*PI*.5;var length:float=data.length
  var pivot:Vector2=axis*.30+data.face*.05
  var start:=project(pivot,1.0);var end:=project(pivot+axis*cos(angle)*length,1.0+sin(angle)*length)
  for i in range(ceili(length)):
   draw_line(start.lerp(end,float(i)/length),start.lerp(end,minf(length,i+1)/length),Color("efbd32") if i%2==0 else Color("151b19"),.16*tile.x/4*sqrt(2.0),true)
func rebuild(renderer):
 if generation==renderer.structure_generation:return
 generation=renderer.structure_generation;last_stamp=-1
 for pole in poles:pole.hide();pole.queue_free()
 poles.clear();layout.build(renderer.view.city)
 ground_marks.clear()
 for bar:Dictionary in layout.bars:
  if not bar.has("road"):continue
  var axis:Vector2=bar.direction*.12
  var paint:=PackedVector2Array([(bar.a-axis)/4,(bar.b-axis)/4,(bar.b+axis)/4,(bar.a+axis)/4])
  for polygon:PackedVector2Array in renderer.view.city.road_asphalt:
   for part:PackedVector2Array in Geometry2D.intersect_polygons(paint,polygon):ground_marks.append(renderer.project(part))
 renderer.roads.queue_redraw()
 if entries.is_empty() and not layout.props.is_empty():
  var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"render_manifest.json"))
  for kind:String in manifest.assets:
   for row:Dictionary in manifest.assets[kind].sprites:entries[row.file]=[row.origin_pixel,manifest.assets[kind].pixels_per_metre]
 for row:Dictionary in layout.props:
  var pole:=Pole.new();pole.setup(row,renderer.view.tile);pole.position=renderer.iso(row.point/4)
  renderer.actors.add_child(pole);poles.append(pole)
func picture(pole:Pole,state:String):
 if pole.image_state==state:return
 var d:Dictionary=pole.data;var mirror:bool=d.get("mirror",false)
 var azimuth:=roundi((Vector2(d.face).angle()-PI*.25)/(PI*.25))
 var az:=posmod(-azimuth if mirror else azimuth,8)*45
 var path:="sprites/%s/%s_%03d.png"%[d.kind,state,az]
 if not textures.has(path):textures[path]=load(ROOT+path)
 var info:Array=entries[path];var origin:Array=info[0];var scale_factor:=pole.tile.x/4*sqrt(2.0)/float(info[1])
 pole.sprite.texture=textures[path];pole.sprite.offset=-Vector2(origin[0],origin[1]);pole.sprite.scale=Vector2(-1 if mirror else 1,1)*scale_factor;pole.image_state=state
func update(renderer,delta:float):
 rebuild(renderer)
 if poles.is_empty():return
 var state:Dictionary=renderer.view.city.transit_state;var now:float=state.seconds
 if last_stamp!=now:last_stamp=now;display_age=0
 else:display_age=minf(display_age+delta,float(renderer.view.city.config.development_interval_seconds))
 var controls:Dictionary=state.get("street_controls",{})
 for pole:Pole in poles:
  var d:Dictionary=pole.data;var phase:Dictionary=controls.get(d.id,{})
  pole.visible=not renderer.view.transit_view.underground
  if d.has("arm"):
   var raised:float=phase.get("raised",1.0);var lamp:="off"
   if phase.get("stop",false):
    var elapsed:float=now+display_age-phase.since
    lamp="left" if floori(elapsed/.6)%2==0 else "right"
    # Bounded presentation between accepted publications. Never grant a green
    # or clear a warning on extrapolated time; both require worker release.
    if phase.closing:raised=maxf(0,raised-minf(display_age,maxf(0,elapsed-Controls.WARN_ONLY))/Controls.ARM_TIME)
    else:raised=minf(1,raised+display_age/Controls.ARM_TIME)
   if not is_equal_approx(pole.raised,raised):pole.raised=raised;pole.queue_redraw()
   picture(pole,lamp)
  else:
   var lamp:="off" if phase.is_empty() else "red"
   if phase.get("vehicle_red",false):
    lamp="off" if phase.red_remaining-display_age<=5.0 and floori((now+display_age)*2)%2==1 else "green"
   picture(pole,lamp)
