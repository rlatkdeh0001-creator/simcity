extends RefCounted
## World metres. Delivery/energy accounting never reads animation state.
const SPACING := 32.0
const RANGE := 64.0
const EPS := 0.001
# A cell is twice the service radius. One neighbor cell on each side is
# conservative even at rounded Vector2 distance boundaries.
const SERVICE_CELL := 128.0
const SERVICE_CELL_LIMIT := 1.0e9
const NO_SERVICE_NODES := []
const RATES := {"highly_developed":[.0024,.0010],"developed":[.0027,.0012],"peer":[.0030,.0015]}
var bounds: Vector2
var plants: Array[Dictionary] = []
var wires: Array[Dictionary] = []
var ports: Array[Dictionary] = []
var next_id := 1
var nodes: Array[Dictionary] = []
var adjacency := {}
signal changed
var revision := 0:
 set(value):
  revision=value
  changed.emit()
var graph_revision := -1
# Private derived state: only primitive values, arrays and dictionaries cross a
# worker checkpoint. An older checkpoint has no cache, even on a rebuilt grid.
var _network_cache := {}
var imported_kwh := 0.0
var exported_kwh := 0.0
var pending_doth := 0.0
var last_state := {}

func _init(size_m: Vector2 = Vector2(400,400)):
 bounds = size_m
 var defs = JSON.parse_string(FileAccess.get_file_as_string("res://maps/region_neighbors.json"))
 for town in defs.neighbors:
  var p := Vector2.ZERO
  match town.edge:
   "x_min": p=Vector2(0,bounds.y/2)
   "x_max": p=Vector2(bounds.x,bounds.y/2)
   "y_min": p=Vector2(bounds.x/2,0)
   "y_max": p=Vector2(bounds.x/2,bounds.y)
  ports.append({"id":town.id,"edge":town.edge,"position":p,"development":town.development,"name":town.development_name})

# The city constructor rebinds both metre grids. Do not checkpoint the owner
# or require a city for a standalone grid.
func bind_city(city) -> void:
 set_meta(&"placement_city",weakref(city))

func _placement_city():
 return get_meta(&"placement_city").get_ref() if has_meta(&"placement_city") else null

func import_price(base:float)->float:
 var city=_placement_city()
 return base if city==null else base*float(city.policy_modifiers().get("import_price",1.0))

func valid(p: Vector2) -> bool:
 return p.is_finite() and p.x>=0 and p.y>=0 and p.x<=bounds.x and p.y<=bounds.y

func add_plant(p: Vector2, output_kw: float = 300.0) -> int:
 if not valid(p) or not is_finite(output_kw) or output_kw<0: return -1
 var city = _placement_city()
 if city != null and city.map_id != 0 and not city.map_error(city.power_plant_footprint({"position":p})).is_empty(): return -1
 for plant in plants:
  if plant.position.distance_to(p)<8: return -1
 var id := next_id
 next_id += 1
 plants.append({"id":id,"position":p,"output_kw":output_kw,"enabled":true})
 revision += 1
 return id

func remove_plant(id: int) -> bool:
 for i in range(plants.size()):
  if plants[i].id==id:
   plants.remove_at(i)
   revision += 1
   return true
 return false

func set_output(id: int, output: float) -> bool:
 if not is_finite(output) or output<0: return false
 for plant in plants:
  if plant.id==id:
   if plant.get("waste_power",false):return false # Driven only by processed waste.
   plant.output_kw=output
   revision += 1
   return true
 return false

func _key(p: Vector2) -> Vector2i:
 return Vector2i(roundi(p.x/EPS),roundi(p.y/EPS))

func snap(p: Vector2, distance: float = 8.0) -> Dictionary:
 rebuild()
 var best := distance
 var result := {}
 for node in nodes:
  var d: float=node.position.distance_to(p)
  if d<=best:
   best=d
   result={"position":node.position,"node":node.id}
 return result

func add_wire(points: PackedVector2Array, commit: bool = true) -> Dictionary:
 if points.size()<2: return {"ok":false,"reason":"선을 드래그해 주세요"}
 for p in points:
  if not valid(p): return {"ok":false,"reason":"지도 경계 밖입니다"}
 var start := snap(points[0])
 if start.is_empty(): return {"ok":false,"reason":"발전소·이웃 접속점·기존 접속점에서 시작하세요"}
 var clean := PackedVector2Array([start.position])
 for i in range(1,points.size()):
  if points[i].distance_to(clean[-1])>.01: clean.append(points[i])
 if clean.size()<2: return {"ok":false,"reason":"전력선이 너무 짧습니다"}
 var end := snap(clean[-1])
 if not end.is_empty(): clean[-1]=end.position
 var city = _placement_city()
 if city != null and city.map_id != 0:
  var cells := PackedVector2Array()
  for point in clean: cells.append(point / 4.0)
  var error: String = city.map_error(cells,true)
  if not error.is_empty(): return {"ok":false,"reason":error}
 var length := path_length(clean)
 if length<1.0: return {"ok":false,"reason":"전력선이 너무 짧습니다"}
 var samples := []
 var d := 0.0
 while d<=length+EPS:
  samples.append({"position":sample(clean,minf(d,length)),"service":true,"distance":d})
  d += SPACING
 # A short final stub is a graph terminal, not an extra 32m supply point.
 if samples[-1].position.distance_to(clean[-1])>EPS:
  samples.append({"position":clean[-1],"service":false,"distance":length})
 var travelled := 0.0
 for i in range(1,clean.size()-1):
  travelled += clean[i-1].distance_to(clean[i])
  if absf(travelled/SPACING-roundf(travelled/SPACING))>.00001:
   samples.append({"position":clean[i],"service":false,"distance":travelled})
 samples.sort_custom(func(a,b):return a.distance<b.distance)
 var wire := {"id":next_id,"points":clean,"samples":samples,"length":length}
 if commit:
  next_id += 1
  wires.append(wire)
  revision += 1
 return {"ok":true,"wire":wire}

func remove_wire(id: int) -> bool:
 for i in range(wires.size()):
  if wires[i].id==id:
   wires.remove_at(i)
   revision += 1
   return true
 return false

static func path_length(points: PackedVector2Array) -> float:
 var length := 0.0
 for i in range(1,points.size()): length += points[i-1].distance_to(points[i])
 return length

static func sample(points: PackedVector2Array, distance: float) -> Vector2:
 for i in range(1,points.size()):
  var length := points[i-1].distance_to(points[i])
  if length>EPS and distance<=length: return points[i-1].lerp(points[i],distance/length)
  distance -= length
 return points[-1]

func rebuild():
 if graph_revision==revision: return
 nodes.clear()
 adjacency.clear()
 var lookup := {}
 for wire in wires:
  var prior := -1
  for point in wire.samples:
   var id := _node(point.position,point.service,lookup)
   if prior!=-1 and prior!=id:
    if not id in adjacency[prior]: adjacency[prior].append(id)
    if not prior in adjacency[id]: adjacency[id].append(prior)
   prior=id
 for plant in plants: _node(plant.position,true,lookup)
 for port in ports: _node(port.position,false,lookup)
 graph_revision=revision

func _node(p: Vector2, service: bool, lookup: Dictionary) -> int:
 var key := _key(p)
 if lookup.has(key):
  var id: int=lookup[key]
  nodes[id].service=nodes[id].service or service
  return id
 var id := nodes.size()
 nodes.append({"id":id,"position":p,"service":service})
 adjacency[id]=[]
 lookup[key]=id
 return id

func network_components() -> Array:
 rebuild()
 # Node order and the order inside each neighbor list are observable. Public
 # edits can change either without a revision; don't rely on the counter alone.
 var keys := []
 var dense := true
 for node in nodes:
  if node.id!=keys.size(): dense=false
  keys.append(_key(node.position))
 if dense and not _network_cache.is_empty() and keys==_network_cache.points and adjacency==_network_cache.edges:
  return _network_cache.components.duplicate(true)

 # A component's ID is the quantized position of its first DFS root, not
 # its ordinal in the solve. Remap even when a disjoint demolition shifts
 # every numeric node ID. Noncanonical public graphs use the legacy walk.
 var by_key := {}
 for i in range(keys.size()): by_key[keys[i]]=i
 var reusable := dense and by_key.size()==keys.size()
 var remap := []
 var roots := {}
 if reusable and not _network_cache.is_empty():
  for point in _network_cache.points: remap.append(by_key.get(point,-1))
  for prior in _network_cache.components:
   var root: int=remap[prior[0]]
   if root!=-1: roots[root]=prior
 var components := []
 var ids := {}
 for node in nodes:
  if ids.has(node.id): continue
  var network_id := _key(node.position)
  var members := []
  if roots.has(node.id): members=_remap_network(roots[node.id],remap,ids)
  if members.is_empty():
   var queue := [node.id]
   while not queue.is_empty():
    var id: int=queue.pop_back()
    if ids.has(id): continue
    ids[id]=network_id
    members.append(id)
    for other in adjacency[id]: queue.append(other)
  else:
   for id in members: ids[id]=network_id
  components.append(members)
 if reusable:
  _network_cache={"points":keys,"edges":adjacency.duplicate(true),"components":components,"ids":ids}
 else:
  _network_cache={}
 return components.duplicate(true)

func _remap_network(previous: Array, remap: Array, assigned: Dictionary) -> Array:
 var members := []
 var root: int=remap[previous[0]]
 var ids: Dictionary=_network_cache.ids
 for old_id in previous:
  var id: int=remap[old_id]
  # Missing vertex (-1), new earlier root, or overlap with an earlier walk.
  if id<root or assigned.has(id): return []
  var prior: Array=_network_cache.edges[old_id]
  var current: Array=adjacency[id]
  if prior.size()!=current.size(): return []
  for i in range(prior.size()):
   var other: int=prior[i]
   # Only reuse closed components, including after asymmetric public edits.
   if ids[other]!=ids[old_id] or remap[other]!=current[i]: return []
  members.append(id)
 return members

func solve(consumers: Array, import_budget: float = INF, hours: float = 0.0, export_multiplier:float=1.0) -> Dictionary:
 var groups := []
 var membership := {}
 for members in network_components():
  var group := {"id":groups.size(),"nodes":members,"plants":[],"ports":[],"consumers":[],"generation_kw":0.0,"demand_kw":0.0,"import_kw":0.0,"export_kw":0.0,"supplied_kw":0.0,"ratio":0.0,"trade_port":{},"active_sources":[]}
  for id in members: membership[id]=group.id
  groups.append(group)
 for plant in plants:
  var id := _find_node(plant.position)
  var group: Dictionary=groups[membership[id]]
  if adjacency[id].is_empty(): continue
  # A later output change must not mutate the previous cadence snapshot.
  group.plants.append(plant.duplicate())
  if plant.enabled:
   group.generation_kw += plant.output_kw
   if plant.output_kw>0: group.active_sources.append(id)
 for port in ports:
  var id := _find_node(port.position)
  if not adjacency[id].is_empty(): groups[membership[id]].ports.append(port)
 var service_index := _service_index(membership,groups,true)
 var can_attach: bool=not service_index.all.is_empty()
 var states := {}
 for consumer in consumers:
  var attachment := _nearest_service_node(consumer.position,service_index) if can_attach else -1
  var selected: int=membership[attachment] if attachment!=-1 else -1
  var demand: float=maxf(0,consumer.demand_kw)
  states[consumer.id]={"connected":selected!=-1,"powered":false,"ratio":0.0,"demand_kw":demand,"supplied_kw":0.0,"group":selected,"node":attachment}
  if selected!=-1:
   groups[selected].consumers.append(consumer.id)
   groups[selected].demand_kw += demand
 var total_import := 0.0
 var total_export := 0.0
 var cost := 0.0
 var revenue := 0.0
 var routes := []
 for group in groups:
  var balance: float=group.generation_kw-group.demand_kw
  if not group.ports.is_empty():
   group.ports.sort_custom(func(a,b):
    var ra: Array=RATES[a.development]
    var rb: Array=RATES[b.development]
    return ra[0]<rb[0] if balance<0 else ra[1]>rb[1])
   var port: Dictionary=group.ports[0]
   var rate: Array=RATES[port.development]
   group.trade_port=port
   if balance<0:
    var price:=import_price(rate[0])
    var required: float=-balance
    if import_budget<=0.000000001: required=0.0
    if hours>0 and import_budget<INF: required=minf(required,maxf(0,import_budget)/(price*hours))
    group.import_kw=required
    var charge: float=required*hours*price
    cost += charge
    import_budget=maxf(0,import_budget-charge)
    if required>0: group.active_sources.append(_find_node(port.position))
   elif balance>0:
    group.export_kw=balance
    revenue += balance*hours*(float(rate[1])*export_multiplier)
  group.supplied_kw=minf(group.demand_kw,group.generation_kw+group.import_kw)
  group.ratio=group.supplied_kw/group.demand_kw if group.demand_kw>0 else 1.0
  for id in group.consumers:
   states[id].ratio=group.ratio
   states[id].supplied_kw=states[id].demand_kw*group.ratio
   states[id].powered=group.ratio>=1.0-.000001
  total_import += group.import_kw
  total_export += group.export_kw
  if group.supplied_kw>0 or group.export_kw>0:
   var targets := []
   for id in group.nodes:
    var external := false
    for port in group.ports:
     if _find_node(port.position)==id: external=true
    if adjacency[id].size()==1 and not id in group.active_sources and not external: targets.append(id)
   if group.export_kw>0:
    var id := _find_node(group.trade_port.position)
    if not id in targets: targets.append(id)
   if targets.is_empty():
    for id in group.consumers:
     if not states[id].node in targets: targets.append(states[id].node)
   for source in group.active_sources:
    for target in targets:
     if source==target or routes.size()>=128: continue
     var path := route(source,target)
     if path.size()>1: routes.append({"points":path,"length":path_length(path)})
 last_state={"consumers":states,"groups":groups,"import_kw":total_import,"export_kw":total_export,"cost_doth":cost,"revenue_doth":revenue,"routes":routes,"billing_active":hours>0}
 return last_state

# These buckets are solve-local, not published or retained across revisions.
# For power, eligibility includes the freshly computed generation and ports;
# water deliberately accepts service nodes even on unserved pipe components.
func _service_index(membership: Dictionary, groups: Array, require_power_source: bool = false) -> Dictionary:
 var eligible := []
 var cells := {}
 var indexable := true
 for node in nodes:
  if not node.service or adjacency[node.id].is_empty(): continue
  if require_power_source:
   var group: Dictionary=groups[membership[node.id]]
   if group.generation_kw<=0 and group.ports.is_empty(): continue
  # Public nodes may be reordered. Only canonical order permits ID-based
  # tie breaking across buckets; otherwise scan in the caller's order.
  if indexable and not eligible.is_empty() and node.id<eligible[-1].id:
   cells.clear()
   indexable=false
  eligible.append(node)
  if not indexable: continue
  var position: Vector2=node.position
  if not _service_indexable(position):
   # Preserve exhaustive selection on unusual coordinates instead of narrowing
   # a Vector2i cell coordinate beyond the supported integer range.
   cells.clear()
   indexable=false
   continue
  var cell := _service_cell(position)
  if not cells.has(cell): cells[cell]=[]
  cells[cell].append(node)
 return {"all":eligible,"cells":cells}

func _service_indexable(position: Vector2) -> bool:
 return position.is_finite() and absf(position.x)<=SERVICE_CELL_LIMIT and absf(position.y)<=SERVICE_CELL_LIMIT

func _service_cell(position: Vector2) -> Vector2i:
 return Vector2i(floori(position.x/SERVICE_CELL),floori(position.y/SERVICE_CELL))

func _nearest_service_node(position: Vector2, service_index: Dictionary) -> int:
 if not position.is_finite(): return -1
 var cells: Dictionary=service_index.cells
 var indexed := not cells.is_empty() and _service_indexable(position)
 var cell := _service_cell(position) if indexed else Vector2i.ZERO
 var offsets := 1 if indexed else 0
 var attachment := -1
 var nearest := INF
 for dy in range(-offsets,offsets+1):
  for dx in range(-offsets,offsets+1):
   var candidates: Array=cells.get(cell+Vector2i(dx,dy),NO_SERVICE_NODES) if indexed else service_index.all
   for node in candidates:
    var distance: float=node.position.distance_squared_to(position)
    var id: int=node.id
    # Rebuild emits ascending IDs; explicit ties preserve the first original
    # node even when a later-ID bucket is traversed first.
    if distance<=RANGE*RANGE and (distance<nearest or (indexed and distance==nearest and id<attachment)):
     nearest=distance
     attachment=id
 return attachment

func _find_node(p: Vector2) -> int:
 for node in nodes:
  if _key(node.position)==_key(p): return node.id
 return -1

func route(start: int, goal: int) -> PackedVector2Array:
 var queue := [start]
 var seen := {start:-1}
 var cursor := 0
 while cursor<queue.size():
  var id: int=queue[cursor]
  cursor += 1
  if id==goal: break
  for other in adjacency[id]:
   if not seen.has(other):
    seen[other]=id
    queue.append(other)
 if not seen.has(goal): return PackedVector2Array()
 var result := PackedVector2Array()
 var id := goal
 while id!=-1:
  result.append(nodes[id].position)
  id=seen[id]
 result.reverse()
 return result
