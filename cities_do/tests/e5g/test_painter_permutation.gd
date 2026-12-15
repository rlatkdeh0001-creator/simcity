extends SceneTree
## Functional test: use engine sibling indices, not renderer.ordered as the oracle.
class View extends "res://tests/rail_catenary_fixture.gd":
 func building_draw_order()->Array:return city.buildings.duplicate()
 func building_visual(_row:Dictionary)->Dictionary:return {}
 func visual_lift(_row:Dictionary)->float:return 12.0

const N:=4096
var view:View
var renderer
var original:Dictionary={}
var suffix:Array=[]
var failures:=0
var checks:=0
var escaped:=0
func _initialize():run.call_deferred()
func check(condition:bool,label:String):
 checks+=1
 if not condition:
  printerr("FAIL painter "+label)
  failures+=1
func verify_order(label:String):
 var nodes:Array=renderer.actors.get_children()
 var rows:Array=view.city.buildings
 check(nodes.size()==rows.size()+suffix.size(),label+" count")
 var correct:=true
 for i in rows.size():
  var row:Dictionary=rows[i]
  var n=renderer.buildings[row.id]
  if not (n==original.get(row.id,n) and n==nodes[i] and n.get_parent()==renderer.actors and n.get_index()==i and is_same(n.record,row) and n.visibility_chunk.members.has(n) and n.is_inside_tree()):correct=false
 check(correct,label+" retained painter ranks and chunk ownership")
 check(nodes.slice(rows.size())==suffix,label+" nonbuilding order")
func row(i:int)->Dictionary:
 return {"id":i+1,"x":(i%64)*3,"y":floori(i/64.0)*3,"size":2,"level":1,"zone":"residential","asset_id":"","score":0.0}
func run():
 view=View.new();view.city=View.Model.new(200,200,42)
 for i in N:view.city.buildings.append(row(i))
 root.add_child(view);renderer=view.world_renderer
 original=renderer.buildings.duplicate()
 for i in 3:
  var extra:=Sprite2D.new()
  renderer.actors.add_child(extra);extra.tree_exiting.connect(func():escaped+=1)
 suffix=renderer.actors.get_children().slice(N)
 verify_order("initial")
 view.city.buildings.reverse();renderer.synchronize();verify_order("reverse")
 var watch=original[1]
 watch.tree_exiting.connect(func():escaped+=1)
 view.city.buildings.reverse();renderer.synchronize();verify_order("observed")
 view.city.buildings.insert(1,row(N));renderer.synchronize();verify_order("insert")
 var saved:Dictionary=view.city.buildings[10]
 view.city.buildings[10]=view.city.buildings[11];view.city.buildings[11]=saved
 renderer.synchronize();verify_order("swap")
 check(escaped==0,"observed nodes remain attached")
 view.free()
 print("PAINTER_PERMUTATION checks=%d failures=%d"%[checks,failures]);quit(int(failures!=0))
