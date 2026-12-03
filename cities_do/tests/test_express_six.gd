extends SceneTree
const Ops=preload("res://core/transit_operations.gd")
const Fixture=preload("res://tests/transit_operations_fixture.gd")
const CAB="train-express-cab-01"
const COACH="train-express-car-01"
var checks:=0
var failures:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL "+label)
func _initialize():run.call_deferred()
func joints(cars:Array)->bool:
 if cars.size()!=6:return false
 for i in range(5):
  var a:Dictionary=cars[i];var b:Dictionary=cars[i+1]
  var p:Vector2=a.position-a.heading*a.length_m*.5
  var q:Vector2=b.position+b.heading*b.length_m*(.5 if i<4 else -.5)
  if p.distance_to(q)>.002:return false
 return true
func run():
 var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/vehicles/catalog.json"))
 var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/vehicles/render_manifest.json"))
 for id in [CAB,COACH]:
  var entries:Array=catalog.vehicles.filter(func(x):return x.id==id)
  check(entries.size()==1,"exactly one runtime registration for "+id)
  if entries.size()!=1:continue
  var entry:Dictionary=entries[0];var scene:PackedScene=load(entry.model)
  check(scene!=null,"imported original GLB "+id)
  if scene:
   var model:=scene.instantiate();root.add_child(model)
   var bounds:=AABB();var first:=true
   for mesh:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
    var world:AABB=mesh.global_transform*mesh.get_aabb();bounds=world if first else bounds.merge(world);first=false
   var pitch:=5.5 if id==CAB else 4.75
   check(not first and bounds.position.distance_to(Vector3(-1.5,0,-pitch/2))<.002 and bounds.end.distance_to(Vector3(1.5,3.4,pitch/2))<.002,"car-centred native geometry at rail datum "+id)
   model.free()
  var ppm:Array=manifest.vehicles.filter(func(x):return x.id==id)
  check(ppm.size()==1 and ppm[0].pixels_per_metre>0,"registered sprite calibration "+id)
  for angle in range(0,360,45):
   var image:=Image.load_from_file(ProjectSettings.globalize_path(entry.preview.get_base_dir()+"/%03d.png"%angle))
   check(image!=null and image.get_size()==Vector2i(430,245) and image.get_used_rect().has_area(),"directional sprite %s/%03d"%[id,angle])
 var city=Fixture.rail_city();var ids:Array=city.public_facilities.lots.map(func(l):return l.id)
 var made:Dictionary=city.create_transit_line("rail",ids,{"headway_seconds":1.0,"dwell_seconds":1.0});check(made.ok,"operating loop created")
 var op=Ops.new();op.advance(city,.1)
 var cars:Array=city.transit_state.visible
 check(cars.map(func(p):return p.asset_id)==[CAB,COACH,COACH,COACH,COACH,CAB],"two end cabs and four intermediate cars")
 if cars.size()==6:
  var platform:PackedVector2Array=city.public_facilities.lots[0].internal_points
  var a:Vector2=platform[0]*4;var axis:Vector2=a.direction_to(platform[-1]*4)
  var noses:=[(cars[0].position+2.75*cars[0].heading-a).dot(axis),(cars[-1].position+2.75*cars[-1].heading-a).dot(axis)];noses.sort()
  check(absf(noses[0]-1)<.002 and absf(noses[1]-31)<.002 and joints(cars),"centred at v2 platform, 1 m clear at either nose; five contacts meet")
  var train:Dictionary=city.transit_state.trains[made.line.id];var bent:=false;var coupled:=true
  for metre in range(0,ceili(train.plan.length),2):
   var traced:=Ops.poses(1,{"kind":"rail","plan":train.plan,"distance":float(metre)})
   coupled=coupled and joints(traced)
   bent=bent or traced[0].heading.dot(-traced[-1].heading)<.96
  check(bent and coupled,"rigid cars stay coupled on the return curves and across loop wrap")
  city.remove_transit_line(made.line.id);city.remove_transit_route(city.transit_routes[-1].id)
  var line:Dictionary=city.create_transit_line("rail",ids,{"headway_seconds":1.0,"dwell_seconds":1.0})
  check(line.ok and line.line.get("turnback",false),"open track uses terminal reversal")
  if line.ok:
   op.advance(city,.1);var plan:Dictionary=city.transit_state.trains[line.line.id].plan
   var span:float=plan.legs[0].length;var before:=Ops.poses(line.line.id,{"kind":"rail","plan":plan,"distance":span-.01});var after:=Ops.poses(line.line.id,{"kind":"rail","plan":plan,"distance":span+.01})
   var later:=Ops.poses(line.line.id,{"kind":"rail","plan":plan,"distance":span+1.0});var fixed:=true
   for i in range(6):fixed=fixed and before[i].id==after[i].id and before[i].heading.dot(after[i].heading)>.99 and before[i].position.distance_to(after[i].position)<.03
   var travel:Vector2=after[-1].position.direction_to(later[-1].position)
   check(fixed and joints(after) and travel.dot(after[-1].heading)>.999 and travel.dot(after[0].heading)<-.999,"same physical cars, opposite cab now leading, no flip or jump")
 print("EXPRESS_SIX checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
