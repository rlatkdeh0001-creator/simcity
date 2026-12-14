extends SceneTree
## An older caller need not sample the road. Verify the same poses as the renderer.
const Underground = preload("res://core/underground_road_renderer.gd")
const World = preload("res://core/cached_world_renderer.gd")
const Height = preload("res://core/road_height.gd")
const POINT := Vector2(4, 3)
var failures := 0
var cases := 0

func _initialize(): run.call_deferred()

func run():
 var world = World.new()
 var placement = Underground.new(world)
 var required := -1
 var arity := -1
 for method in placement.get_method_list():
  if method.name == &"place_vehicle":
   arity = method.args.size()
   required = arity - method.default_args.size()
 if required != 3 or arity not in [3, 4]:
  print("PLACEMENT_API incompatible required=%d arity=%d" % [required, arity])
  world.free()
  quit(1)
  return
 var metro := Node2D.new()
 var trench = Underground.Trench.new()
 var road := {"parcel_id": 8, "kind": "local", "lanes": 4,
  "points": PackedVector2Array([Vector2(0, 3), Vector2(8, 3)])}
 trench.footprints.append(PackedVector2Array([Vector2.ZERO, Vector2(8, 0), Vector2(8, 6), Vector2(0, 6)]))
 placement.trenches_by_source[placement.trench_key(road)] = [trench]
 world.actors = Node2D.new()
 world.view = {"tile": Vector2(64, 32), "transit_view": {"metro_layer": metro}}
 for node in [world.actors, metro, trench]: world.add_child(node)
 var old := Sprite2D.new()
 var fast := Sprite2D.new()
 for car in [old, fast]: metro.add_child(car)
 for h in [0.0, -2.0, -10.0, -10.0, 0.0]:
  var central := cases == 3
  road.road_variant = "center-underpass" if central else "ordinary"
  road.heights_m = PackedFloat64Array([h - 1, h + 1])
  var expected_parent: Node2D = world.actors if h == 0 else (trench if h == -2 else metro)
  var offset := Vector2(1, 7)
  var anchor := Vector2(13, 17)
  for car in [old, fast]:
   car.show()
   car.scale = Vector2(1, 2)
   car.offset = offset
   car.position = anchor
  placement.call(&"place_vehicle", old, road, POINT)
  if arity == 4: placement.call(&"place_vehicle", fast, road, POINT, Height.height_at(road, POINT))
  offset.y -= h * world.view.tile.x / 4 * sqrt(1.5) / old.scale.y
  for car in ([old, fast] if arity == 4 else [old]):
   if car.get_parent() != expected_parent or car.visible == central or car.position != anchor or not car.offset.is_equal_approx(offset):
    failures += 1
    printerr("FAIL vehicle placement case ", cases)
  cases += 1
 world.free()
 print("PLACEMENT_API required=%d arity=%d cases=%d failures=%d" % [required, arity, cases, failures])
 quit(int(failures != 0))
