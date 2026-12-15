extends RefCounted
## Render components only. Do not join by parcel ID: a merged chain can contain
## several separate openings, including both a shallow cut and a tunnel mouth.
const Height=preload("res://core/road_height.gd")
const Profile=preload("res://core/road_profile.gd")
const Geometry=preload("res://core/road_geometry.gd")
const Junctions=preload("res://core/road_junctions.gd")
const WALL_INSET:=.125 # 0.5m between nominal width and inside face.

static func surface_only(road:Dictionary)->bool:
 if road.has("rail_route_id") or Profile.is_center_structure(road):return false
 var cut:=false
 for h:float in road.get("heights_m",[]):
  if Height.covered_at(h):return false
  if h< -Height.EPS:cut=true
 return cut

## Only a real landing separates a surface cut from a tunnel approach. A
## sampled point at -5m on a continuous slope is still part of the entrance.
static func sections(road:Dictionary)->Array:
 var h:PackedFloat64Array=road.get("heights_m",PackedFloat64Array())
 if h.size()<3 or Profile.is_center_structure(road) or not Height.sunken(road) or surface_only(road):return [road]
 var result:Array=[];var start:=0
 for i in range(1,h.size()-1):
  if absf(h[i]-Height.TRENCH_M)>Height.EPS:continue
  var left:=h[i-1]-Height.TRENCH_M;var right:=h[i+1]-Height.TRENCH_M
  if (absf(left)<=Height.EPS and right< -Height.EPS) or (absf(right)<=Height.EPS and left< -Height.EPS):
   result.append(section(road,start,i));start=i
 if start==0:return [road]
 result.append(section(road,start,h.size()-1))
 return result

static func section(road:Dictionary,first:int,last:int)->Dictionary:
 var part:=road.duplicate()
 part.points=road.points.slice(first,last+1);part.heights_m=road.heights_m.slice(first,last+1)
 part.open_start=first>0;part.open_end=last<road.points.size()-1
 return part

## Keep the ordinary smoothed chain except when its authored records have
## different view policies. Never split an older 0→-10 ramp at its -5 sample.
static func visuals(city)->Array:
 var result:Array=[];var sources:Dictionary={}
 for visual:Dictionary in city.road_visuals:
  if not Height.sunken(visual):continue
  var ids:Array=visual.get("source_ids",[])
  if ids.size()<2 or surface_only(visual):result.append(visual);continue
  if sources.is_empty():
   for road:Dictionary in city.roads:
    if road.has("parcel_id"):sources[road.parcel_id]=road
  if not sources.has_all(ids):result.append(visual);continue
  var shallow:Array=[];var entrances:Array=[]
  for id in ids:
   var source:Dictionary=sources[id]
   if surface_only(source):shallow.append(source)
   else:entrances.append(source)
  if shallow.is_empty() or entrances.is_empty():result.append(visual);continue
  result.append_array(Geometry.continuous_roads(shallow))
  result.append_array(Geometry.continuous_roads(entrances))
 var separated:Array=[]
 for visual:Dictionary in result:separated.append_array(sections(visual))
 return separated

static func components(city,cuts:Array)->Array:
 var owners:Dictionary={}
 for junction:Dictionary in city.junctions+city.road_joins:
  if not junction.has("box") or absf(junction.get("height_m",0.0)-Height.TRENCH_M)>Height.EPS:continue
  var incident:Array=[]
  for index in range(cuts.size()):
   if Height.flat_trench_at(cuts[index].part,junction.position):incident.append(index)
  if incident.is_empty():continue
  var patch:=opening(junction)
  owners[junction.key]=incident
  for index:int in incident:cuts[index].patches.append(patch)
 var visited:Dictionary={};var groups:Array=[]
 for start in range(cuts.size()):
  if visited.has(start):continue
  var group:={"cuts":[],"patches":{}}
  var pending:Array=[start]
  while not pending.is_empty():
   var index:int=pending.pop_back()
   if visited.has(index):continue
   visited[index]=true;group.cuts.append(cuts[index])
   for patch:Dictionary in cuts[index].patches:
    var key:String=patch.junction.key
    if group.patches.has(key):continue
    group.patches[key]=patch;pending.append_array(owners[key])
  groups.append(group)
 return groups

static func opening(junction:Dictionary)->Dictionary:
 var shape:PackedVector2Array=junction.footprint.duplicate()
 var gates:Array[PackedVector2Array]=[]
 var taper:bool=junction.get("taper",false)
 if taper:
  # Keep both cross-sections at the exact chainages of the original taper.
  var inset:Vector2=(shape[3]-shape[0]).normalized()*WALL_INSET
  shape[0]+=inset;shape[1]+=inset;shape[2]-=inset;shape[3]-=inset
 else:
  # A slight overlap gives the patch sole ownership of a coincident outer
  # edge (the uninterrupted side of a T) instead of clipping it twice.
  var inner:=Geometry2D.offset_polygon(shape,-WALL_INSET+.001,Geometry2D.JOIN_MITER)
  if not inner.is_empty():shape=inner[0]
  # Include arm-to-arm overlaps just outside rounded corners. Leave each
  # strip's own wall on the exterior rather than masking it with itself.
  for arm:Dictionary in junction.arms:gates.append_array(Geometry.ribbons(arm.points,arm.width-2*WALL_INSET-.001,true,true))
 return {"junction":junction,"shape":shape,"mask":junction.box if taper else shape,"gates":gates,"marks":Junctions.lane_mark_regions(junction)}
