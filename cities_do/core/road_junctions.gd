extends RefCounted
## Shared centreline topology in city cells. Curves retain their authored geometry.
const EPS := .0001
const Height=preload("res://core/road_height.gd")
const Profile=preload("res://core/road_profile.gd")
const CenterPortals=preload("res://core/center_flyover_portals.gd")
const CROSSWALK_HALF_LENGTH := .22
const CROSSWALK_EDGE_GAP := .03
const STOP_LINE_HALF_LENGTH := .04
const LANE_MARK_GAP := .03
static func key(point: Vector2) -> Vector2i:
 return Vector2i(roundi(point.x/EPS),roundi(point.y/EPS))
static func merged_key(point: Vector2, nodes: Dictionary, height_m:float=0.0) -> String:
 var base := key(point)
 for x in range(-1,2):
  for y in range(-1,2):
   var candidate:="%d:%d:%d" % [base.x+x,base.y+y,roundi(height_m/EPS)]
   if nodes.has(candidate) and nodes[candidate].position.distance_to(point)<=EPS*2:return candidate
 return "%d:%d:%d" % [base.x,base.y,roundi(height_m/EPS)]
static func snap_point(point: Vector2,roads: Array,distance: float=1.0) -> Vector2:
 if not point.is_finite():return point
 var best:=point;var nearest:=distance+.000001;var found:=false
 # Prefer an authored endpoint over a nearby interior projection.
 for road in roads:
  for candidate in [road.points[0],road.points[-1]]:
   var gap: float=point.distance_to(candidate)
   if gap<nearest:nearest=gap;best=candidate;found=true
 if found:return best
 for road in roads:
  for index in range(road.points.size()-1):
   var candidate:=Geometry2D.get_closest_point_to_segment(point,road.points[index],road.points[index+1])
   var gap:=point.distance_to(candidate)
   if gap<nearest:nearest=gap;best=candidate
 return best
static func snap_path(points: PackedVector2Array,roads: Array) -> PackedVector2Array:
 var result:=points.duplicate()
 if result.size()>=2:
  result[0]=snap_point(result[0],roads);result[-1]=snap_point(result[-1],roads)
 return result
static func intersection(a: Vector2,b: Vector2,c: Vector2,d: Vector2):
 var hit=Geometry2D.segment_intersects_segment(a,b,c,d)
 if hit!=null:return hit
 # Float32 endpoint tangencies can produce a tiny negative segment parameter.
 for point in [a,b]:
  if point.distance_to(Geometry2D.get_closest_point_to_segment(point,c,d))<=EPS:return point
 for point in [c,d]:
  if point.distance_to(Geometry2D.get_closest_point_to_segment(point,a,b))<=EPS:return point
 return null
static func length_of(points: PackedVector2Array) -> float:
 var result := 0.0
 for i in range(1,points.size()): result+=points[i-1].distance_to(points[i])
 return result
static func sample(points: PackedVector2Array, distance: float) -> Vector2:
 for i in range(1,points.size()):
  var length := points[i-1].distance_to(points[i])
  if length>EPS and distance<=length: return points[i-1].lerp(points[i],clampf(distance/length,0,1))
  distance-=length
 return points[-1]
static func slice(points: PackedVector2Array, first: float, last: float) -> PackedVector2Array:
 var result := PackedVector2Array([sample(points,first)])
 var travelled := 0.0
 for i in range(1,points.size()):
  travelled+=points[i-1].distance_to(points[i])
  if travelled>first+EPS and travelled<last-EPS:result.append(points[i])
 var end := sample(points,last)
 if result[-1].distance_to(end)>EPS: result.append(end)
 return result
static func analyze(roads: Array) -> Dictionary:
 var cuts := []
 var offsets := []
 var errors: Array[String] = []
 for road in roads:
  var cumulative := [0.0]
  for i in range(1,road.points.size()): cumulative.append(cumulative[-1]+road.points[i-1].distance_to(road.points[i]))
  offsets.append(cumulative)
  cuts.append([0.0,cumulative[-1]])
 for a in range(roads.size()):
  for b in range(a,roads.size()):
   var pa: PackedVector2Array=roads[a].points
   var pb: PackedVector2Array=roads[b].points
   for i in range(pa.size()-1):
    for j in range(pb.size()-1):
     if a==b and j<=i+1:continue
     if a==b and i==0 and j==pb.size()-2 and pa[0].is_equal_approx(pa[-1]):continue
     var ea := pa[i+1]-pa[i]
     var eb := pb[j+1]-pb[j]
     if ea.length()<EPS or eb.length()<EPS:continue
     if absf(ea.cross(pb[j]-pa[i]))/ea.length()<EPS and absf(ea.cross(pb[j+1]-pa[i]))/ea.length()<EPS:
      var t0 := (pb[j]-pa[i]).dot(ea)/ea.length_squared()
      var t1 := (pb[j+1]-pa[i]).dot(ea)/ea.length_squared()
      if minf(1,maxf(t0,t1))-maxf(0,minf(t0,t1))>EPS:
       var mid:Vector2=pa[i].lerp(pa[i+1],clampf((maxf(0,minf(t0,t1))+minf(1,maxf(t0,t1)))/2,0,1))
       if absf(Height.height_at(roads[a],mid)-Height.height_at(roads[b],mid))>EPS:continue
       if not "겹치는 도로는 주행할 수 없습니다" in errors: errors.append("겹치는 도로는 주행할 수 없습니다")
       continue
     var hit=intersection(pa[i],pa[i+1],pb[j],pb[j+1])
     if hit==null:continue
     if absf(Height.height_at(roads[a],hit)-Height.height_at(roads[b],hit))>EPS:continue
     cuts[a].append(float(offsets[a][i])+pa[i].distance_to(hit))
     cuts[b].append(float(offsets[b][j])+pb[j].distance_to(hit))
 var nodes := {}
 var sections := []
 for road_id in range(roads.size()):
  cuts[road_id].sort()
  var unique := []
  for distance in cuts[road_id]:
   if unique.is_empty() or distance-unique[-1]>EPS:unique.append(distance)
  for i in range(1,unique.size()):
   var points := slice(roads[road_id].points,unique[i-1],unique[i])
   if points.size()<2:continue
   var start:Variant = merged_key(points[0],nodes,Height.height_at(roads[road_id],points[0]))
   var end:Variant = merged_key(points[-1],nodes,Height.height_at(roads[road_id],points[-1]))
   var section := {"id":sections.size(),"road":road_id,"points":points,"start_node":start,"end_node":end,"first":unique[i-1],"last":unique[i]}
   sections.append(section)
   for pair in [[start,points[0],(points[1]-points[0]).normalized(),false],[end,points[-1],(points[-2]-points[-1]).normalized(),true]]:
    if not nodes.has(pair[0]):nodes[pair[0]]={"key":pair[0],"position":pair[1],"height_m":Height.height_at(roads[road_id],pair[1]),"arms":[],"road_ids":[],"junction":-1}
    var node: Dictionary=nodes[pair[0]]
    if not road_id in node.road_ids:node.road_ids.append(road_id)
    var outgoing:=points.duplicate()
    if pair[3]:outgoing.reverse()
    var available:=length_of(outgoing)
    var duplicate := false
    for arm in node.arms:
     if arm.direction.dot(pair[2])>0 and absf(arm.direction.cross(pair[2]))<.000001:
      duplicate=true
      if available>arm.length:arm.length=available;arm.points=outgoing
    if not duplicate:
     var arm:={"direction":pair[2],"width":float(roads[road_id].width),"kind":str(roads[road_id].get("kind","local")),"lanes":int(roads[road_id].lanes),"length":available,"points":outgoing}
     var travel:=Profile.travel_direction(roads[road_id])
     if travel!=0:arm.travel_dir=-travel if pair[3] else travel
     else:arm.major_side=int(roads[road_id].get("major_side",1))*(-1 if pair[3] else 1)
     if roads[road_id].has("road_variant"):arm["road_variant"]=roads[road_id]["road_variant"]
     node.arms.append(arm)
 var split_data:=_center_splits(roads,nodes,sections)
 if roads.any(Profile.is_one_way_highway):
  _side_splits(roads,nodes,sections,split_data)
 var junctions := []
 var joins := []
 for node in nodes.values():
  node.join=-1
  if node.arms.size()<2:continue
  if _highway_weave(node):
   node.highway_weave=true
   continue
  var transition: bool=node.arms.size()==2
  if transition and node.get("center_split",false):continue
  # A two-way highway takes the inner pair while the side ramps continue
  # in the outer lanes. A generic width-change box would sever those lanes.
  if transition and node.get("side_ramp",false) and _street_fan(node.arms):
   node.street_fan=true
   continue
  # A single closed stroke already has continuous offset lanes at its seam.
  if transition and node.road_ids.size()==1:continue
  # Arm point orders face away from the join; opposite signs agree along the route.
  var flow_change:=transition and Profile.travel_direction(node.arms[0])!=-Profile.travel_direction(node.arms[1])
  if transition and not flow_change and node.arms[0].direction.dot(node.arms[1].direction)<-.99999 and node.arms[0].lanes==node.arms[1].lanes and is_equal_approx(node.arms[0].width,node.arms[1].width):continue
  if transition:node.join=joins.size()
  else:node.junction=junctions.size()
  var radius := 0.0
  for arm in node.arms:radius=maxf(radius,arm.width/2+1.0)
  var junction := {"id":node.junction,"key":node.key,"position":node.position,"arms":node.arms,"radius":radius}
  junction.height_m=node.height_m
  junction.transition=transition
  if (not transition or flow_change or not is_equal_approx(node.arms[0].width,node.arms[1].width)) and not preload("res://core/road_transitions.gd").setup(junction):
   var widest: Dictionary=node.arms[0]
   for arm in node.arms:
    if arm.width>widest.width:widest=arm
   junction.box_axis=widest.direction;junction.box_width=widest.width
   junction.box_border=(widest.width-Profile.asphalt_width(widest))/2
   junction.box=rounded_box(junction,junction.box_width/2,minf(.45,junction.box_border*.9))
   junction.radius=junction.box_width/2
  junction.footprint=patch(junction)
  junction.asphalt=patch(junction,true)
  if transition:joins.append(junction)
  else:junctions.append(junction)
 return {"nodes":nodes,"sections":sections,"junctions":junctions,"joins":joins,"errors":errors,"splits":split_data.values()}

## A branch meeting the middle of a one-way collector almost tangentially
## shares the lane, not a junction box. Arm headings point away from the node.
static func _highway_weave(node:Dictionary)->bool:
 if node.arms.size()!=3 or node.road_ids.size()!=2:return false
 var previous:Dictionary=node.arms[-1]
 for arm in node.arms:
  if not Profile.is_one_way_highway(arm):return false
  if arm.direction.dot(previous.direction)*Profile.travel_direction(arm)*Profile.travel_direction(previous)<.99:return false
  previous=arm
 return true

static func _street_fan(arms:Array)->bool:
 var street:Dictionary=arms[0] if arms[0].kind=="local" else arms[1]
 var link:Dictionary=arms[1] if arms[0].kind=="local" else arms[0]
 return street.kind=="local" and street.lanes==4 and link.kind=="highway" and link.lanes==2 and Profile.travel_direction(street)==0 and Profile.travel_direction(link)==0 and street.direction.dot(link.direction)<-.99999

## As at a flyover portal, split only the matching physical lane. Look up
## surviving section ends by position after every edit, never by saved index.
static func _side_splits(roads:Array,nodes:Dictionary,sections:Array,splits:Dictionary)->void:
 var terminals:Dictionary={}
 for section in sections:
  var road:Dictionary=roads[section.road]
  if not Profile.is_one_way_highway(road):continue
  for start:bool in [true,false]:
   var node:Dictionary=nodes[section.start_node if start else section.end_node]
   if node.arms.size()!=1:continue # Diamond street ends use normal junctions.
   terminals[node.key]={"section":section.id,"start":start,"node":node}
 for trunk in sections:
  var road:Dictionary=roads[trunk.road]
  if road.kind not in ["local","highway"] or Profile.travel_direction(road)!=0:continue
  for first:bool in [true,false]:
   var anchor:Dictionary=nodes[trunk.start_node if first else trunk.end_node]
   if absf(anchor.height_m)>EPS or anchor.arms.size()>2:continue
   var inward:Vector2=(trunk.points[1 if first else -2]-anchor.position).normalized()
   for arrives:bool in [true,false]:
    var direction:=1 if arrives==first else -1
    var outer:=Profile.direction_count(road,direction)-1
    var heading:=inward if arrives else -inward
    var point:Vector2=anchor.position+Vector2(-heading.y,heading.x)*Profile.lane_center_metres(road,direction,outer)/4.0
    var terminal:Dictionary=terminals.get(merged_key(point,nodes),{})
    if terminal.is_empty() or terminal.start==arrives or terminal.node.arms[0].direction.dot(inward)>-.999:continue
    anchor.center_anchor=true
    anchor.side_ramp=true
    terminal.node.center_anchor=true
    splits[terminal.node.key]={"key":terminal.node.key,"position":anchor.position,"links":[{
     "member_section":terminal.section,"member_direction":1,"member_index":0,"from_member":arrives,
     "trunk_section":trunk.id,"trunk_direction":direction,"trunk_index":outer}]}

static func _center_splits(roads:Array,nodes:Dictionary,sections:Array)->Dictionary:
 var splits:Dictionary={}
 var endpoints:Dictionary={}
 var members:Dictionary={}
 for index in range(roads.size()):
  var portals:=CenterPortals.active(roads[index])
  if not portals.is_empty():members[index]=portals
 if members.is_empty():return splits
 for section in sections:
  if not endpoints.has(section.road):endpoints[section.road]=[section,section]
  else:endpoints[section.road][1]=section
 for index:int in members:
  if not endpoints.has(index):continue
  var road:Dictionary=roads[index]
  for portal in members[index]:
   var member:Dictionary=endpoints[index][portal.end]
   var member_node:String=member.start_node if portal.end==0 else member.end_node
   nodes[member_node].center_anchor=true
   var split_key:="%d/%s"%[road.center_family,merged_key(portal.anchor,nodes)]
   if not splits.has(split_key):splits[split_key]={"key":split_key,"position":portal.anchor,"links":[]}
   var matches:Array[Vector2i]=[]
   var trunk_key:=merged_key(portal.anchor,nodes)
   if nodes.has(trunk_key):
    for other_id:int in nodes[trunk_key].road_ids:
     if not endpoints.has(other_id):continue
     var end:=CenterPortals.trunk_end(roads[other_id],portal)
     if end>=0:matches.append(Vector2i(other_id,end))
   if matches.size()!=1:continue
   var match_end:Vector2i=matches[0]
   var trunk:Dictionary=endpoints[match_end.x][match_end.y]
   nodes[trunk_key].center_anchor=true
   if member_node==trunk_key:nodes[trunk_key].center_split=true
   if nodes[member_node].arms.size()>(2 if member_node==trunk_key else 1) or nodes[trunk_key].arms.size()>2:continue
   for link in portal.links:
    var arrives:bool=link.direction==(1 if portal.end==1 else -1)
    splits[split_key].links.append({"member_section":member.id,"member_direction":link.direction,"member_index":link.index,"trunk_section":trunk.id,"trunk_direction":(1 if match_end.y==0 else -1)*(1 if arrives else -1),"trunk_index":link.trunk_index,"from_member":arrives})
 return splits

static func connection(node: Dictionary, topology: Dictionary) -> Dictionary:
 if node.junction>=0:return topology.junctions[node.junction]
 if node.join>=0:return topology.joins[node.join]
 return {}

static func rounded_box(junction: Dictionary,half: float,radius: float) -> PackedVector2Array:
 var result:=PackedVector2Array()
 var axis: Vector2=junction.box_axis;var normal:=Vector2(-axis.y,axis.x)
 for corner in range(4):
  var angle:=corner*PI/2
  var centre:=Vector2(half-radius,half-radius).rotated(angle)
  for step in range(9):
   var local:=centre+Vector2.from_angle(angle+step*PI/16)*radius
   result.append(junction.position+axis*local.x+normal*local.y)
 return result

static func boundary_distance(junction: Dictionary,points: PackedVector2Array) -> float:
 if not junction.has("box"):return junction.get("radius",0.0)
 var progress:=0.0
 for i in range(1,points.size()):
  var length:=points[i-1].distance_to(points[i]);var nearest:=INF
  for edge in range(junction.box.size()):
   var point=Geometry2D.segment_intersects_segment(points[i-1],points[i],junction.box[edge],junction.box[(edge+1)%junction.box.size()])
   if point!=null:nearest=minf(nearest,points[i-1].distance_to(point))
  if nearest<INF:return progress+nearest
  progress+=length
 return progress

static func crosswalk_distance(junction: Dictionary, arm: Dictionary) -> float:
 # Paint follows the actual crossed road, independently of the render exclusion box.
 var direction: Vector2=arm.direction
 var edges:=Profile.asphalt_edges(arm)
 var edge := 0.0
 for other in junction.arms:
  var crossing: float=absf(direction.cross(other.direction))
  if crossing<.001:continue
  # Project the whole zebra width beyond the intersecting strip at oblique angles.
  var skew: float=signf(direction.cross(other.direction))*direction.dot(other.direction)
  edge=maxf(edge,(other.width/2+maxf(edges.x*skew,edges.y*skew))/crossing)
 return edge+CROSSWALK_HALF_LENGTH+CROSSWALK_EDGE_GAP

static func arm_asphalt(arm: Dictionary) -> Array[PackedVector2Array]:
 var edges:=Profile.asphalt_edges(arm)
 return Geometry2D.offset_polyline(Profile.offset_path(arm.points,(edges.x+edges.y)/2),(edges.y-edges.x)/2,Geometry2D.JOIN_ROUND,Geometry2D.END_BUTT)

static func marker_slot_clear(junction: Dictionary,arm: Dictionary,polygon: PackedVector2Array) -> bool:
 # A supported stripe can still be on the wrong arm at a shallow-angle approach.
 # Omit the ambiguous boundary slot rather than leaving clipped fragments mid-road.
 for other in junction.arms:
  if other==arm:continue
  for strip in arm_asphalt(other):
   if not Geometry2D.intersect_polygons(polygon,strip).is_empty():return false
 return true

static func crosswalk_shapes(arm: Dictionary,distance: float) -> Array[PackedVector2Array]:
 var result: Array[PackedVector2Array]=[]
 if not arm.has("points") or distance+CROSSWALK_HALF_LENGTH>arm.length+EPS:return result
 var centre:=sample(arm.points,distance)
 var direction:=paint_tangent(arm,distance)
 var normal:=Vector2(-direction.y,direction.x)
 var edges:=Profile.asphalt_edges(arm);var offset:=edges.x+.12
 while offset<edges.y-.12:
  var p:=centre+normal*offset
  result.append(PackedVector2Array([p-direction*CROSSWALK_HALF_LENGTH,p+direction*CROSSWALK_HALF_LENGTH,p+direction*CROSSWALK_HALF_LENGTH+normal*.14,p-direction*CROSSWALK_HALF_LENGTH+normal*.14]))
  offset+=.28
 return result

static func paint_tangent(arm: Dictionary,distance:float) -> Vector2:
 return (sample(arm.points,minf(arm.length,distance+.01))-sample(arm.points,maxf(0,distance-.01))).normalized()

static func crosswalk_band(shapes: Array[PackedVector2Array]) -> PackedVector2Array:
 return PackedVector2Array([shapes[0][0],shapes[-1][3],shapes[-1][2],shapes[0][1]]) if not shapes.is_empty() else PackedVector2Array()

static func crosswalk_polygons(junction: Dictionary,surfaces: Array[PackedVector2Array],omitted: Array=[]) -> Array[PackedVector2Array]:
 var result: Array[PackedVector2Array]=[]
 if junction.get("transition",false):return result
 for arm in junction.arms:
  if arm in omitted:continue
  var shapes:=crosswalk_shapes(arm,crosswalk_distance(junction,arm))
  if shapes.is_empty() or not marker_slot_clear(junction,arm,crosswalk_band(shapes)):continue
  for shape in shapes:result.append_array(clip_paint(shape,surfaces))
 return result

static func clip_paint(shape:PackedVector2Array,surfaces:Array[PackedVector2Array]) -> Array[PackedVector2Array]:
 var result:Array[PackedVector2Array]=[]
 for surface in surfaces:
  for clipped in Geometry2D.intersect_polygons(shape,surface):
   if clipped.size()>=3:result.append(clipped)
 return result

static func stop_line_distance(junction: Dictionary,arm: Dictionary) -> float:
 return crosswalk_distance(junction,arm)+CROSSWALK_HALF_LENGTH+.18

static func lane_mark_regions(junction: Dictionary) -> Array[PackedVector2Array]:
 var result: Array[PackedVector2Array]=[]
 if junction.get("transition",false):
  if junction.has("box"):result.append(junction.box)
  return result
 for arm in junction.arms:
  var finish:=minf(arm.length,stop_line_distance(junction,arm)+STOP_LINE_HALF_LENGTH+LANE_MARK_GAP)
  var points:=slice(arm.points,0,finish)
  if points.size()>=2:result.append_array(Geometry2D.offset_polyline(points,arm.width/2,Geometry2D.JOIN_ROUND,Geometry2D.END_BUTT))
 return result

static func stop_line_shape(arm: Dictionary,distance:float) -> PackedVector2Array:
 if Profile.direction_count(arm,-1)==0 or distance+STOP_LINE_HALF_LENGTH>arm.length+EPS:return PackedVector2Array()
 var centre:=sample(arm.points,distance)
 var direction:=paint_tangent(arm,distance)
 var normal:=Vector2(-direction.y,direction.x)
 var edges:=Profile.asphalt_edges(arm)
 var a:=centre+normal*(edges.x+.08)
 var b:=centre+normal*(edges.y-.08 if not Profile.has_median(arm) else Profile.median_offset(arm)-.04)
 return PackedVector2Array([a-direction*STOP_LINE_HALF_LENGTH,b-direction*STOP_LINE_HALF_LENGTH,b+direction*STOP_LINE_HALF_LENGTH,a+direction*STOP_LINE_HALF_LENGTH])

static func stop_line_polygons(junction: Dictionary,surfaces: Array[PackedVector2Array],omitted:Array=[]) -> Array[PackedVector2Array]:
 var result: Array[PackedVector2Array]=[]
 if junction.get("transition",false) or not junction.has("box"):return result
 for arm in junction.arms:
  if arm in omitted:continue
  var shape:=stop_line_shape(arm,stop_line_distance(junction,arm))
  if not shape.is_empty() and marker_slot_clear(junction,arm,shape):result.append_array(clip_paint(shape,surfaces))
 return result

static func patch(junction: Dictionary, asphalt: bool = false) -> PackedVector2Array:
 if junction.get("taper",false):return junction.taper_asphalt if asphalt else junction.taper_pavement
 var cache_key := "asphalt" if asphalt else "footprint"
 if junction.has(cache_key):return junction[cache_key]
 if junction.has("box"):
  if not asphalt:return junction.box
  var result:=rounded_box(junction,junction.box_width/2-junction.box_border,.10)
  for arm in junction.arms:
   for strip in arm_asphalt(arm):
    for gate in Geometry2D.intersect_polygons(strip,junction.box):
     var merged:=Geometry2D.merge_polygons(result,gate)
     if not merged.is_empty():result=merged[0]
  # Close concave entry corners into real curb fillets; resolve arcs above cell scale.
  var detailed:=PackedVector2Array()
  for point in result:detailed.append((point-junction.position)*64)
  var fillet:=minf(.3,junction.box_border*.75)*64
  var expanded:=Geometry2D.offset_polygon(detailed,fillet,Geometry2D.JOIN_ROUND)
  if not expanded.is_empty():
   var closed:=Geometry2D.offset_polygon(expanded[0],-fillet,Geometry2D.JOIN_ROUND)
   if not closed.is_empty():
    var rounded:=PackedVector2Array()
    for point in closed[0]:rounded.append(point/64+junction.position)
    var bounded:=Geometry2D.intersect_polygons(rounded,junction.box)
    if not bounded.is_empty():result=bounded[0]
  return result
 # Union of road-width strips, preserving square block corners. A convex hull
 # would fill the diagonal wedges outside the roads and consume valid parcels.
 var result := PackedVector2Array()
 for arm in junction.arms:
  var direction: Vector2=arm.direction
  var normal := Vector2(-direction.y,direction.x)
  var half:=float(arm.width)/2
  var edges:=Profile.asphalt_edges(arm) if asphalt else Vector2(-half,half)
  var distance: float=minf(junction.radius+(.02 if asphalt else 0),arm.get("length",INF))
  var start: Vector2=junction.position-direction*EPS*2
  var finish: Vector2=junction.position+direction*distance
  var strip := PackedVector2Array([start+normal*edges.x,finish+normal*edges.x,finish+normal*edges.y,start+normal*edges.y])
  if result.is_empty():result=strip
  else:
   var merged := Geometry2D.merge_polygons(result,strip)
   if not merged.is_empty():result=merged[0]
 return result
