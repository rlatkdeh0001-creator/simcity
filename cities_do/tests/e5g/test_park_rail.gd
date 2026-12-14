extends SceneTree
## Transit structures alone must not change the sort anchor of an existing lot.
const View=preload("res://tests/rail_catenary_fixture.gd")
var failures:=0
var checks:=0
func _initialize():run.call_deferred()
func check(ok:bool,label:String):
 checks+=1
 if not ok:
  printerr("FAIL park ",label)
  failures+=1
func run():
 var view=View.new()
 view.city=View.Model.new(100,100);view.city.funds=1000000
 check(view.city.add_road(PackedVector2Array([Vector2(33.5,10),Vector2(33.5,90)])).ok,"road")
 var park:Dictionary=view.city.public_facilities.place("park-plaza-4x4",Vector2(30,30),0)
 check(park.ok,"park placement")
 if not park.ok:quit(1);return
 root.add_child(view)
 var renderer=view.world_renderer
 var node=renderer.buildings[park.record.id]
 var anchor:Vector2=node.position
 var generation:int=renderer.structure_generation
 var rail:Dictionary=view.city.add_transit_route(PackedVector2Array([Vector2(30,10),Vector2(30,90)]),"rail",true,PackedFloat64Array([10,10]))
 check(rail.ok,"rail placement")
 if not rail.ok:quit(1);return
 renderer.synchronize()
 var overlaps:=0
 for piece in renderer.elevated.decks:
  if not Geometry2D.intersect_polygons(piece.footprint,park.record.polygon).is_empty():overlaps+=1
 print("PARK_ANCHOR ",anchor.y," -> ",node.position.y," overlaps=",overlaps)
 check(renderer.structure_generation>generation and overlaps>0,"actual overlapping deck built")
 check(node==renderer.buildings[park.record.id] and node.position==anchor,"retained depth at construction")
 var sorts:int=renderer.building_sorts
 var original_signature:Array=renderer.building_signature.duplicate(true)
 park.record.effect_enabled=not park.record.effect_enabled
 park.record.capacity["test_metadata"]=17
 view.city._simulation_world_changed()
 renderer.synchronize()
 print("PARK_METADATA ",anchor.y," -> ",node.position.y," extra_sorts=",renderer.building_sorts-sorts)
 check(renderer.building_signature==original_signature,"metadata leaves visual signature intact")
 check(node.position==anchor and renderer.building_sorts==sorts,"retained depth after facility metadata")
 sorts=renderer.building_sorts
 view.city.buildings=view.city.buildings.duplicate()
 renderer.synchronize()
 check(renderer.building_sorts==sorts,"identical private array does not reorder")
 sorts=renderer.building_sorts
 view.city.public_facilities.lots[0]=park.record.duplicate(true)
 renderer.synchronize()
 check(renderer.building_sorts==sorts and node.position==anchor,"retained depth after public replacement")
 check(view.city.remove_transit_route(rail.route.id).ok,"rail removal")
 renderer.synchronize()
 check(renderer.elevated.decks.is_empty() and node==renderer.buildings[park.record.id] and node.position==anchor,"retained depth at removal")
 view.free()
 print("PARK_RAIL checks=%d failures=%d"%[checks,failures]);quit(int(failures!=0))
