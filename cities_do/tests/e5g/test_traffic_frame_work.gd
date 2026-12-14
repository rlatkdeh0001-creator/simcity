extends SceneTree
## A frame without a fixed step should not resync the same upstream lane poses.
## When no wires or transit exist, a ground car already has its ground anchor.
var checks := 0
var failures := 0
func check(ok: bool, name: String):
 checks += 1
 if not ok:
  printerr("FAIL E5G_TRAFFIC_" + name)
  failures += 1

func _initialize(): run.call_deferred()
func run():
 var view = preload("res://tests/rail_catenary_fixture.gd").new()
 root.size = Vector2i(800,600)
 view.city.population_enabled = false
 view.city.happiness_enabled = false
 var result: Dictionary = view.city.add_road(PackedVector2Array([Vector2(10,40),Vector2(85,40)]),"local",true,4)
 assert(result.ok)
 root.add_child(view)
 var t = view.traffic
 var w = view.world_renderer
 assert(t.rebuild(view.city.roads))
 t.seed_traffic()
 var sim = t.simulation
 assert(sim.vehicles.size() >= 2 and w.catenary_nodes.is_empty() and view.city.transit_state.visible.is_empty())
 var v: Dictionary = sim.vehicles[0]
 view.origin = Vector2(400,300)-w.iso(sim.position(v)/4)*view.map_zoom
 w._process(0)
 var car: Sprite2D = w.cars[v.id]
 var actor: Node3D = t.bridge.actors[v.id]
 var anchor := car.position
 var original := actor.global_transform
 var count: int = t.bridge.agent_moves
 check(car.visible and anchor == w.iso(sim.position(v)/4) and car.get_parent()==w.actors,"INITIAL_POSE")
 sim.paused = true
 t.update(0.5)
 sim.paused = false
 t.update(0.001)
 w._process(0)
 check(sim.elapsed==0 and car.position==anchor and actor.global_transform==original,"NO_STEP_POSE")
 check(t.bridge.agent_moves==count,"DUPLICATE_BRIDGE")
 check(w.catenary_vehicle_depths.is_empty(),"EMPTY_WIRE_SCAN")
 count = t.bridge.agent_moves
 v.progress += 2.0
 t.update(0)
 check(actor.global_transform!=original and t.bridge.last_progress[v.id]==v.progress,"EXTERNAL_EDIT")
 var manual := actor.global_transform
 t.update(0.1)
 w._process(0)
 check(sim.elapsed>0 and actor.global_transform!=manual and car.position==w.iso(sim.position(v)/4),"REAL_STEP")
 check(t.bridge.agent_moves>count and t.bridge.last_progress[v.id]==v.progress,"MOVE")
 view.origin += Vector2(20000,20000)
 w._process(0)
 check(not car.visible,"CULL")
 view.origin -= Vector2(20000,20000)
 w._process(0)
 check(car.visible and car.position==w.iso(sim.position(v)/4),"RETURN")
 view.free()
 await process_frame
 print("E5G_TRAFFIC checks=%d failures=%d" % [checks,failures])
 quit(int(failures!=0))
