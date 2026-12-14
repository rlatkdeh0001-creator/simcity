extends SceneTree
## Count actual DFS node expansions, not cache hits or route BFS calls. Same
## fixture runs on the pre-component solvers; no instrumentation in production.
const Power = preload("res://core/power_grid.gd")
const Water = preload("res://core/water_grid.gd")
const Worker = preload("res://core/city_simulation_worker.gd")
const A := Vector2(64,64)
const B := Vector2(224,96)
const C := Vector2(288,96)
const STEP := Vector2(0,32)
const ARM := Vector2(192,128)
var checks := 0
var failures := 0
var mode := ""
var actual
var oracle
var graph
var reference
var loads := []

# A separate full traversal in the original order for every oracle solve.
class FullGrid extends Power:
 func network_components() -> Array:
  rebuild()
  var result := []
  var seen := {}
  for node in nodes:
   if seen.has(node.id): continue
   var pending := [node.id]
   var members := []
   while not pending.is_empty():
    var id: int=pending.pop_back()
    if seen.has(id): continue
    seen[id]=true
    members.append(id)
    pending.append_array(adjacency[id])
   result.append(members)
  return result

func check(ok: bool, label: String):
 checks+=1
 if not ok:
  failures+=1
  print("FAIL ",mode," ",label)

func instrument(script: GDScript, anchor: String, expected: int) -> GDScript:
 var text := script.source_code.replace("\r\n","\n")
 if text.count(anchor)!=expected:
  check(false,"unexpected DFS probe count for "+script.resource_path)
  return null
 if expected==1:
  var indent: String=text.left(text.find(anchor)).rsplit("\n",true,1)[-1]
  text=text.replace(anchor,"_test_dfs.append(id)\n"+indent+anchor)
 var copy := GDScript.new()
 copy.source_code=text+"\nvar _test_dfs := []\n"
 if copy.reload()!=OK:
  check(false,"cannot instrument "+script.resource_path)
  return null
 return copy

func build(points: Array) -> int:
 var path := PackedVector2Array(points)
 var made: Dictionary=actual.add_pipe(path) if mode=="water" else actual.add_wire(path)
 var other: Dictionary=oracle.add_pipe(path) if mode=="water" else oracle.add_wire(path)
 check(made.ok and var_to_bytes(made)==var_to_bytes(other),"build "+str(points))
 return int(made.wire.id) if made.ok else -1

func demolish(id: int):
 for grid in [actual,oracle]:
  check(grid.remove_pipe(id) if mode=="water" else grid.remove_wire(id),"remove "+str(id))

func sample(label: String, expected_visits: Array, budget := .023) -> Dictionary:
 var state: Dictionary=actual.solve(loads,budget,.375,1.25)
 var expected: Dictionary=oracle.solve(loads,budget,.375,1.25)
 check(var_to_bytes(state)==var_to_bytes(expected),label+" full ordered solve incl totals, allocation, ports and routes")
 check(var_to_bytes([graph.nodes,graph.adjacency,graph.revision,graph.graph_revision])==var_to_bytes([reference.nodes,reference.adjacency,reference.revision,reference.graph_revision]),label+" public graph and revisions")
 var components: Array=reference.network_components()
 var got := []
 for group in state.groups: got.append(group.nodes)
 check(got==components,label+" exact first-root and LIFO DFS order")
 var visited := []
 for id in graph._test_dfs: visited.append(graph.nodes[id].position)
 graph._test_dfs.clear()
 if mode=="water":
  for id in actual._test_dfs: visited.append(graph.nodes[id].position)
  actual._test_dfs.clear()
 check(visited==expected_visits,label+" DFS visits got "+str(visited)+" expected "+str(expected_visits))
 if graph.has_method("network_components"):
  var detached: Array=graph.network_components()
  check(detached==components,label+" network_components public order")
  var expected_ids := {}
  for component in components:
   var stable: Vector2i=graph._key(graph.nodes[component[0]].position)
   for id in component: expected_ids[id]=stable
  check(graph._network_cache.ids==expected_ids,label+" stable component ID per node, independent of dense indices")
  detached[0].clear()
  detached.clear()
  check(graph.network_components()==components and graph._test_dfs.is_empty(),label+" detached copies never trigger work")
  graph._test_dfs.clear()
 return state

func restore_cases(probe: GDScript):
 var snapshot: Dictionary=Worker._capture_object(graph,["_test_dfs"])
 var full: Array=reference.network_components()
 for legacy in [false,true]:
  if legacy: snapshot.values.erase("_network_cache")
  var restored=probe.new()
  Worker._restore_object(restored,bytes_to_var(var_to_bytes(snapshot)))
  if not restored.has_method("network_components"): continue
  check(restored.network_components()==full,"worker roundtrip legacy="+str(legacy))
  check(restored._test_dfs.size()==(graph.nodes.size() if legacy else 0),"worker cache restore vs rebuild")
  if not restored.nodes.is_empty(): restored.adjacency[0].clear()
  check(graph.adjacency==reference.adjacency,"worker graph detached")

func exercise(water: bool, power_probe: GDScript, water_probe: GDScript):
 mode="water" if water else "power"
 graph=power_probe.new()
 reference=FullGrid.new()
 actual=water_probe.new() if water else graph
 oracle=Water.new() if water else reference
 if water:
  actual.geometry=graph
  oracle.geometry=reference
 for geometry in [graph,reference]:
  geometry.ports.clear()
  for pos in [B,C]:
   geometry.ports.append({"id":str(pos),"position":pos,"development":"peer"})
 for grid in [actual,oracle]:
  for pos in [A,B,C]:
   var source: int=grid.add_facility(pos,"water",2.5) if water else grid.add_plant(pos,2.5)
   check(source>0,"source "+str(pos))
  if water: check(grid.add_facility(B+2*STEP,"sewage",.25)>0,"sink")
 loads=[]
 for pos in [Vector2(256,128),B+2*STEP,C+2*STEP,A,ARM]:
  loads.append({"id":loads.size()+1,"position":pos,"demand_kw":13.125,"demand_m3_day":13.125,"return_ratio":.75})
 var first := build([A,A+Vector2(64,0)])
 build([B,B+2*STEP])
 build([C,C+2*STEP])
 build([B+STEP,ARM])
 var left := [B,B+STEP,ARM,B+2*STEP]
 var right := [C,C+STEP,C+2*STEP]
 var cold := sample("cold",[A,A+Vector2(32,0),A+Vector2(64,0)]+left+right)
 check(cold.consumers[1].node==graph._find_node(B+STEP),"lower numeric ID wins equidistant tie")
 cold.groups[1].nodes.clear()
 cold.groups[1].consumers.clear()
 cold.consumers.clear()
 var warm := sample("warm after hostile snapshot edit",[])
 check(not warm.groups[1].nodes.is_empty() and not warm.consumers.is_empty(),"fresh solve storage")
 if not water: check(is_same(actual.last_state,warm),"power last_state alias")
 for geometry in [graph,reference]: geometry.nodes[geometry._find_node(B+STEP)].service=false
 var moved := sample("same-revision service edit",[])
 check(moved.consumers[1].node==graph._find_node(C+STEP),"service change switches attachment without topology work")
 for grid in [actual,oracle]:
  check(grid.set_capacity(2,0) if water else grid.set_output(2,0),"revision-only output edit")
 sample("operating revision",[],0.0)
 for grid in [actual,oracle]:
  if water: grid.facilities[1].capacity_m3_day=21.0
  else: grid.plants[1].output_kw=21.0
 loads[0].demand_kw=2.25
 loads[0].demand_m3_day=2.25
 sample("direct operating and consumer edits",[])
 var prior: int=graph._find_node(B)
 demolish(first)
 var cut := sample("prefix demolition and dense renumber",[A])
 check(prior!=graph._find_node(B) and cut.consumers[1].group==0,"disjoint IDs and group index shifted")
 var bridge := build([B+2*STEP,C+2*STEP])
 sample("merge",left+[Vector2(256,160),C+2*STEP,C+STEP,C])
 demolish(bridge)
 sample("split",left+right)
 for geometry in [graph,reference]: geometry.adjacency[geometry._find_node(B+STEP)].reverse()
 sample("public neighbor-order mutation without revision",[B,B+STEP,B+2*STEP,ARM])
 for geometry in [graph,reference]: geometry.revision+=1
 sample("revision restores authored neighbor order",left)
 var loop := build([ARM,Vector2(192,96),B])
 sample("cycle",[B,Vector2(192,96),ARM,B+STEP,B+2*STEP])
 demolish(loop)
 sample("remove cycle",left)
 for geometry in [graph,reference]:
  geometry.wires.reverse()
  geometry.revision+=1
 sample("same edges but changed root and adjacency order",[B+STEP,B+2*STEP,B,ARM])
 restore_cases(power_probe)

func _initialize():
 var original: GDScript=Power
 var legacy := not original.source_code.contains("func network_components(")
 var power_probe := instrument(Power,"for other in adjacency[id]: queue.append(other)",1)
 var water_probe := instrument(Water,"for adjacent in geometry.adjacency[id]: queue.append(adjacent)",1 if legacy else 0)
 if power_probe!=null and water_probe!=null:
  exercise(false,power_probe,water_probe)
  exercise(true,power_probe,water_probe)
 print("RESULT %d/%d E5g component checks passed"%[checks-failures,checks])
 quit(1 if failures else 0)
