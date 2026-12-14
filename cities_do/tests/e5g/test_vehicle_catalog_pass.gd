extends SceneTree
## Exercise real per-frame texture selection. Count directory resolutions via
## the same str(preview) conversion used for ordinary JSON preview paths.
class Preview:
 extends RefCounted
 var path := "res://test/one/preview.png"
 var reads := 0
 func _to_string() -> String:
  reads += 1
  return path

var checks := 0
var failures := 0
func check(ok: bool, label: String):
 checks += 1
 if not ok:
  printerr("FAIL E5G_DIRECTORY_" + label)
  failures += 1

func _initialize(): run.call_deferred()
func run():
 var view = preload("res://tests/rail_catenary_fixture.gd").new()
 root.size = Vector2i(1280,820)
 view.city.population_enabled = false
 view.city.happiness_enabled = false
 var road: Dictionary = view.city.add_road(PackedVector2Array([Vector2(10,40),Vector2(85,40)]),"local",true,4)
 assert(road.ok)
 root.add_child(view)
 var t = view.traffic
 var w = view.world_renderer
 assert(t.rebuild(view.city.roads))
 t.seed_traffic()
 var sim = t.simulation
 assert(sim.vehicles.size() >= 4)
 var id: String = sim.vehicles[0].asset_id
 for v in sim.vehicles: v.asset_id = id
 view.map_zoom = 0.8
 view.origin = Vector2(640,410)-w.iso(Vector2(47,40))*view.map_zoom
 w._process(0)
 var originals := {}
 for v in sim.vehicles: originals[v.id] = w.cars[v.id].texture
 check(originals.size() == sim.vehicles.size() and not originals.values().has(null),"INITIAL")
 var source := Preview.new()
 var other := Preview.new()
 other.path = "res://test/two/preview.png"
 # Original non-preview entry must not shadow the first preview for this ID.
 t.catalog.append({"id": id, "preview": source})
 t.catalog.append({"id": id, "preview": other})
 for dir in ["one", "two"]:
  for angle in range(0,360,45):
   var texture := GradientTexture2D.new()
   t.textures["res://test/%s/%03d.png" % [dir,angle]] = texture
 for dir in ["one","two"]:
  source.path = "res://test/%s/preview.png" % dir
  source.reads = 0
  w._process(0)
  var matches := 0
  for v in sim.vehicles:
   var heading: Vector2 = sim.heading(v)
   var angle := (int(round(rad_to_deg(wrapf(heading.angle()-deg_to_rad(45.0),0,TAU))/45.0))*45)%360
   var path := "res://test/%s/%03d.png" % [dir,angle]
   var car: Sprite2D = w.cars[v.id]
   if car.visible and car.texture == t.textures[path]: matches += 1
  print("DIRECTORY ",dir," visible=",matches," reads=",source.reads)
  check(matches == sim.vehicles.size() and other.reads==0,"DIRECTION_"+dir)
  check(source.reads==1,"REPEATED_"+dir)
 source.path = "res://test/outside/preview.png"
 check(t.sprite_path(id,Vector2.RIGHT)=="res://test/outside/315.png","DIRECT")
 source.reads = 0
 view.origin += Vector2(20000,20000)
 w._process(0)
 check(source.reads==0 and not w.cars[sim.vehicles[0].id].visible,"CULL")
 t.catalog.pop_back()
 t.catalog.pop_back()
 view.origin -= Vector2(20000,20000)
 w._process(0)
 var restored := true
 for v in sim.vehicles:
  if w.cars[v.id].texture != originals[v.id]: restored = false
 check(restored,"RESTORE")
 view.free()
 await process_frame
 print("E5G_DIRECTORY checks=%d failures=%d" % [checks,failures])
 quit(int(failures!=0))
