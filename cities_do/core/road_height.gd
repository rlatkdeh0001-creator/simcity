extends RefCounted
const Profile=preload("res://core/road_profile.gd")
## E1/E2 height geometry. Units: horizontal city cells (4m), vertical metres.
const EPS := .0001
const ABUTMENT_M := 5.0
const TRENCH_M := -5.0
const SHALLOWEST_ROAD_TUNNEL_M := -10.0
## E2 portal: road surface = -(4.5m clearance + 1.0m cover slab + 0.5m portal beam).
const PORTAL_CLEARANCE_M := 4.5
const COVER_SLAB_M := 1.0
const PORTAL_BEAM_M := 0.5
const PORTAL_M := -(PORTAL_CLEARANCE_M+COVER_SLAB_M+PORTAL_BEAM_M)
## E3b rail portal: rail top = -(5.5m clearance + 1.0m cover slab + 0.5m portal beam) = -7.0m.
const RAIL_PORTAL_CLEARANCE_M := 5.5
const RAIL_PORTAL_M := -(RAIL_PORTAL_CLEARANCE_M+COVER_SLAB_M+PORTAL_BEAM_M)
static var config:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://core/elevated_road_config.json"))
static func height_at(road:Dictionary,point:Vector2)->float:
 var points:PackedVector2Array=road.points
 var heights:PackedFloat64Array=road.get("heights_m",PackedFloat64Array())
 if heights.size()!=points.size():return 0.0
 var best:=INF;var result:=0.0
 for i in range(1,points.size()):
  var axis:=points[i]-points[i-1]
  var t:=clampf((point-points[i-1]).dot(axis)/maxf(EPS,axis.length_squared()),0,1)
  var distance:=point.distance_squared_to(points[i-1]+axis*t)
  if distance<best:best=distance;result=lerpf(heights[i-1],heights[i],t)
 return result
static func raised(road:Dictionary)->bool:
 for value in road.get("heights_m",[]):
  if value>EPS:return true
 return false
static func sunken(road:Dictionary)->bool:
 for value in road.get("heights_m",[]):
  if value< -EPS:return true
 return false
static func off_ground(road:Dictionary)->bool:return raised(road) or sunken(road)
## Geometry view for 2D ground rules, never passed to topology or stored as roads.
static func ground_spans(road:Dictionary)->Array[Dictionary]:
 if not off_ground(road):return [road]
 var result:Array[Dictionary]=[]
 for piece:Dictionary in pieces_between(road,0,0):
  var span:=road.duplicate()
  span.points=piece.points
  span.heights_m=piece.heights_m
  result.append(span)
 return result

static func ground_contact_paths(roads:Array)->Array[Dictionary]:
 var result:Array[Dictionary]=[]
 for road:Dictionary in roads:
  result.append_array(ground_spans(road))
  if not off_ground(road):continue
  # A bare 0m ramp endpoint can connect, but it contributes no overpaint length.
  var heights:PackedFloat64Array=road.heights_m
  for i in range(heights.size()):
   if absf(heights[i])>EPS:continue
   if (i>0 and absf(heights[i-1])<=EPS) or (i+1<heights.size() and absf(heights[i+1])<=EPS):continue
   result.append({"points":PackedVector2Array([road.points[i],road.points[i]])})
 return result

static func snap_ground_point(point:Vector2,roads:Array,contacts:Array)->Vector2:
 if not point.is_finite():return point
 var best:=point;var nearest:=1.0+.000001;var found:=false
 # Preserve authored endpoint priority; a clipped span's end is only a projection.
 for road:Dictionary in roads:
  for endpoint:Vector2 in [road.points[0],road.points[-1]]:
   var gap:=point.distance_to(endpoint)
   if gap<nearest and absf(height_at(road,endpoint))<=EPS:nearest=gap;best=endpoint;found=true
 if found:return best
 for span:Dictionary in contacts:
  for i in range(1,span.points.size()):
   var q:=Geometry2D.get_closest_point_to_segment(point,span.points[i-1],span.points[i])
   var gap:=point.distance_to(q)
   if gap<nearest:nearest=gap;best=q
 return best

static func level(road:Dictionary)->int:return 1 if raised(road) else (-1 if sunken(road) else 0)
## The portal line and everything deeper is covered; the open trench is above it.
static func covered_at(height:float,portal:float=PORTAL_M)->bool:return height<=portal+EPS
## Rail structures (E3b) open into a 5.5m portal; roads keep the 4.5m one.
static func portal_for(road:Dictionary)->float:return RAIL_PORTAL_M if road.has("rail_route_id") or road.get("kind","")=="rail" else PORTAL_M
## Sub-paths whose interpolated height lies in [low, high], cut exactly where a
## ramp crosses a bound. A strict clip rejects flat spans outside the exact bounds.
static func pieces_between(road:Dictionary,low:float,high:float,exact_bounds:bool=false)->Array:
 var points:PackedVector2Array=road.points
 var heights:PackedFloat64Array=road.get("heights_m",PackedFloat64Array())
 if heights.size()!=points.size():
  heights=PackedFloat64Array();heights.resize(points.size());heights.fill(0.0)
 var result:Array=[]
 var current:={"points":PackedVector2Array(),"heights_m":PackedFloat64Array()}
 var boundary_slack:=0.0 if exact_bounds else EPS
 for i in range(1,points.size()):
  var a:=heights[i-1];var b:=heights[i]
  var t0:=0.0;var t1:=1.0
  if absf(b-a)<=EPS:
   if a<low-boundary_slack or a>high+boundary_slack:t0=1.0;t1=0.0
  else:
   var tl:=(low-a)/(b-a);var th:=(high-a)/(b-a)
   t0=maxf(0.0,minf(tl,th));t1=minf(1.0,maxf(tl,th))
  var span:=points[i-1].distance_to(points[i])
  if (t1-t0)*span<=EPS:
   _close_piece(result,current);continue
  if t0>boundary_slack or current.points.is_empty():
   _close_piece(result,current)
   current.points.append(points[i-1].lerp(points[i],t0));current.heights_m.append(lerpf(a,b,t0))
  current.points.append(points[i-1].lerp(points[i],t1));current.heights_m.append(lerpf(a,b,t1))
  if t1<1.0-boundary_slack:_close_piece(result,current)
 _close_piece(result,current)
 return result
static func _close_piece(result:Array,current:Dictionary):
 if current.points.size()>=2 and length_cells(current.points)>EPS:result.append({"points":current.points.duplicate(),"heights_m":current.heights_m.duplicate()})
 current.points=PackedVector2Array();current.heights_m=PackedFloat64Array()
static func covered_pieces(road:Dictionary,portal:float=NAN)->Array:return pieces_between(road,-INF,portal_for(road) if is_nan(portal) else portal) if sunken(road) else []
static func open_pieces(road:Dictionary)->Array:
 if not sunken(road):return [{"points":road.points,"heights_m":road.get("heights_m",PackedFloat64Array())}]
 return pieces_between(road,portal_for(road),INF)
## Covered ordinary tunnels stay out of the ground footprint. The central
## structure reserves its median even above the cover (D20).
static func surface_ribbons(road:Dictionary)->Array[PackedVector2Array]:
 var geometry=preload("res://core/road_geometry.gd")
 var half:=float(road.width)/2
 if Profile.is_center_structure(road) or not sunken(road):
  var center:Array[PackedVector2Array]=geometry.center_ribbons(road,Vector2(-half,half))
  if not center.is_empty():return center
 var result:Array[PackedVector2Array]=[]
 for piece:Dictionary in open_pieces(road):
  for ribbon:PackedVector2Array in geometry.ribbons(piece.points,float(road.width),true,true):result.append(ribbon)
 return result
static func _flat_trench_span(a:float,b:float)->bool:
 return absf(a-TRENCH_M)<=EPS and absf(b-TRENCH_M)<=EPS and absf(a-b)<=EPS
## F5a (user-approved 2026-12-18, COST_HEIGHT_DEPTH_KO.md 3.2): raised +0.5 per 5m,
## sunken +1.0 per 5m. Each span uses the mean of its end heights (a span that
## crosses 0m is split there), weighted by length. Construction and upkeep share it.
static func _level_factor(level:float,raise_settings:Dictionary,depth_settings:Dictionary)->float:
 var deep:=level<0.0
 var settings:Dictionary=depth_settings if deep else raise_settings
 if not settings.get("enabled",false):return 1.0
 var reference:float=maxf(EPS,float(settings.get("reference_depth_m" if deep else "reference_height_m",10.0)))
 return 1.0+pow(absf(level)/reference,float(settings.get("exponent",1.0)))
static func weighted_cost_factor(road:Dictionary,raise_key:String,depth_key:String)->float:
 var raise_settings:Dictionary=config.get(raise_key,{});var depth_settings:Dictionary=config.get(depth_key,{})
 var heights:PackedFloat64Array=road.get("heights_m",PackedFloat64Array())
 if heights.size()!=road.points.size():return 1.0
 var total:=0.0;var weighted:=0.0
 for i in range(1,heights.size()):
  var length:float=road.points[i-1].distance_to(road.points[i])
  var a:float=heights[i-1];var b:float=heights[i]
  if a*b<0.0:
   var t:=a/(a-b)
   weighted+=length*t*_level_factor(a/2,raise_settings,depth_settings)+length*(1.0-t)*_level_factor(b/2,raise_settings,depth_settings)
  else:weighted+=length*_level_factor((a+b)/2,raise_settings,depth_settings)
  total+=length
 return weighted/total if total>EPS else 1.0
## Roads: raised and sunken spans (flat -5m trench = 2.00 follows from the same rule).
static func depth_cost_factor(road:Dictionary)->float:return weighted_cost_factor(road,"height_cost","depth_cost")
static func usable_under_deck(road:Dictionary,polygon:PackedVector2Array)->bool:
 # Parks may use open space, never the earth-filled part below the +5m abutment.
 var points:PackedVector2Array=road.points
 var heights:PackedFloat64Array=road.get("heights_m",PackedFloat64Array())
 var parcels=preload("res://core/road_parcels.gd")
 if Profile.is_center_deck(road) or heights.size()!=points.size() or not raised(road):
  # Covered underground parts never block parks; open trench parts do.
  for ribbon in surface_ribbons(road):
   if parcels.overlap(ribbon,polygon):return false
  return true
 var has_fill:=false
 for height:float in heights:
  if retaining_section(height,height):has_fill=true;break
 if not has_fill:return true
 var sections:=elevated_sections(road)
 for i in range(1,sections.points.size()):
  if retaining_section(sections.heights[i-1],sections.heights[i]) and parcels.overlap(elevated_section_footprint(sections,i),polygon):return false
 return true

## Use the same 4m sections for ground occupancy and retained deck artwork.
## Offset after inserting stations: a corner miter must not stretch to the next authored point.
static func elevated_sections(road:Dictionary)->Dictionary:
 var length:=length_cells(road.points);var cuts:Array[float]=[0.0]
 for i in range(1,ceili(length)):cuts.append(float(i))
 var travelled:=0.0
 for i in range(1,road.points.size()):
  var span:float=road.points[i-1].distance_to(road.points[i])
  var first:=height_at(road,road.points[i-1]);var last:=height_at(road,road.points[i])
  if minf(first,last)<ABUTMENT_M and maxf(first,last)>ABUTMENT_M:
   cuts.append(travelled+span*(ABUTMENT_M-first)/(last-first))
  travelled+=span;cuts.append(travelled)
 cuts.sort()
 var distances:Array[float]=[];var points:=PackedVector2Array();var heights:=PackedFloat64Array()
 for distance in cuts:
  if not distances.is_empty() and absf(distances[-1]-distance)<EPS:continue
  var point:=point_at(road.points,distance)
  distances.append(distance);points.append(point);heights.append(height_at(road,point))
 var half:=float(road.width)/2
 return {"distances":distances,"points":points,"heights":heights,"left":Profile.offset_path(points,half),"right":Profile.offset_path(points,-half)}

static func elevated_section_footprint(sections:Dictionary,i:int)->PackedVector2Array:
 var left:PackedVector2Array=sections.left;var right:PackedVector2Array=sections.right
 return PackedVector2Array([left[i-1],left[i],right[i],right[i-1]])

static func retaining_section(first:float,last:float)->bool:
 return minf(first,last)<ABUTMENT_M-EPS

## Roads and rail share the same maximum. Round the complete run, not each segment.
static func grade_for(_kind:String)->float:return 0.15
static func minimum_ramp_m(rise:float,kind:String)->float:
 return ceilf(absf(rise)/grade_for(kind)/4.0-EPS)*4.0
## Rail: viaducts use rail_height_cost, trenches/tunnels rail_depth_cost (F5a, same rule as roads).
static func height_cost_factor(road:Dictionary)->float:return weighted_cost_factor(road,"rail_height_cost","rail_depth_cost")
static func same_level_contact(a:Dictionary,b:Dictionary)->bool:
 var plane:=height_at(a,a.points[0]);var flat:=true
 for road:Dictionary in [a,b]:
  for point:Vector2 in road.points:
   if absf(height_at(road,point)-plane)>EPS:flat=false;break
 if flat:return true # Keep all existing 2D surface/curb/box guards on one plane.
 for i in range(1,a.points.size()):
  for j in range(1,b.points.size()):
   var hits:Array=[]
   var hit:Variant=Geometry2D.segment_intersects_segment(a.points[i-1],a.points[i],b.points[j-1],b.points[j])
   if hit!=null:hits.append(hit)
   for point:Vector2 in [a.points[i-1],a.points[i]]:
    if point.distance_to(Geometry2D.get_closest_point_to_segment(point,b.points[j-1],b.points[j]))<EPS:hits.append(point)
   for point:Vector2 in [b.points[j-1],b.points[j]]:
    if point.distance_to(Geometry2D.get_closest_point_to_segment(point,a.points[i-1],a.points[i]))<EPS:hits.append(point)
   for point:Vector2 in hits:
    if absf(height_at(a,point)-height_at(b,point))<EPS:return true
 return false
## Check both sides of each incident vertex. A ramp may have a flat landing
## elsewhere on its path; touching -5m on the slope is not a landing.
static func flat_trench_at(road:Dictionary,point:Vector2)->bool:
 if Profile.is_center_structure(road):return false
 var points:PackedVector2Array=road.points
 var heights:PackedFloat64Array=road.get("heights_m",PackedFloat64Array())
 if heights.size()!=points.size():return false
 var found:=false
 for i in range(1,points.size()):
  if point.distance_to(Geometry2D.get_closest_point_to_segment(point,points[i-1],points[i]))>2*EPS:continue
  if not _flat_trench_span(heights[i-1],heights[i]):return false
  found=true
 return found
static func validate(road:Dictionary,bounds:Vector2)->String:
 if not Profile.valid_selection(road.kind,road.lanes,int(road.get("major_side",1)),int(road.get("travel_dir",0))):return "도로 경로가 필요합니다"
 if road.has("road_variant") and Profile.branch_profile(road).is_empty() and not Profile.is_center_structure(road):return "지원하지 않는 분기 도로입니다"
 if Profile.travel_direction(road)!=0 and off_ground(road):return "일방통행 도로는 지상에만 건설할 수 있습니다"
 if raised(road) and sunken(road):return "고가와 지하는 지상에서 나눠 그립니다"
 var heights:PackedFloat64Array=road.heights_m
 var error:=profile_error(road.points,heights,road.kind,bounds)
 if not error.is_empty():return error
 # Only ordinary two-way roads have a buildable open-trench level.
 for i in range(1,heights.size()):
  if heights[i]<-EPS and not covered_at(heights[i]) and absf(heights[i]-heights[i-1])<=EPS:
   if _flat_trench_span(heights[i-1],heights[i]) and not Profile.is_center_structure(road):continue
   return "열린 트렌치에는 평탄한 도로를 만들 수 없습니다"
 return ""
## Whole-run grade check shared by roads and rail: a run is every consecutive
## piece rising (or falling) the same way, never only its last piece.
static func profile_error(points:PackedVector2Array,heights:PackedFloat64Array,kind:String,bounds:Vector2=Vector2(INF,INF))->String:
 var grade:=grade_for(kind)
 var run_length:=0.0;var run_rise:=0.0;var previous_sign:=0.0
 for i in range(points.size()):
  if not points[i].is_finite() or points[i].x<0 or points[i].y<0 or points[i].x>bounds.x or points[i].y>bounds.y:return "지도 경계 밖입니다"
  if i==0:continue
  var length:=points[i].distance_to(points[i-1])*4
  if length<EPS:return "도로가 너무 짧습니다"
  var rise:=absf(heights[i]-heights[i-1])
  var sign_value:=signf(heights[i]-heights[i-1])
  if sign_value!=previous_sign:
   if run_length+EPS<minimum_ramp_m(run_rise,kind):return "경사로 길이가 부족합니다"
   run_length=0;run_rise=0
  if sign_value!=0:run_length+=length;run_rise+=rise
  previous_sign=sign_value
  if rise<=EPS and absf(heights[i]/5-roundf(heights[i]/5))>EPS:return "높이는 5m 단위입니다"
  if rise/length>grade+EPS:return "경사가 너무 급합니다"
 if run_length+EPS<minimum_ramp_m(run_rise,kind):return "경사로 길이가 부족합니다"
 return ""
static func segment(road:Dictionary,index:int)->Dictionary:
 return {"points":PackedVector2Array([road.points[index-1],road.points[index]]),"heights_m":PackedFloat64Array([height_at(road,road.points[index-1]),height_at(road,road.points[index])]),"width":road.width}
static func overlap_error(a:Dictionary,b:Dictionary,same_level_ok:bool=true)->String:
 # Linear height fields reach their extrema at vertices of each full-width overlap.
 # Segment rectangles preserve the complete ribbon width, not centreline-only clearance.
 for i in range(1,a.points.size()):
  var first:=segment(a,i)
  for j in range(1,b.points.size()):
   var second:=segment(b,j)
   for pa in Geometry2D.offset_polyline(first.points,float(a.width)/2,Geometry2D.JOIN_MITER,Geometry2D.END_BUTT):
    for pb in Geometry2D.offset_polyline(second.points,float(b.width)/2,Geometry2D.JOIN_MITER,Geometry2D.END_BUTT):
     for overlap in Geometry2D.intersect_polygons(pa,pb):
      var low:=INF;var high:=-INF
      for point:Vector2 in overlap:
       var delta:=height_at(first,point)-height_at(second,point)
       low=minf(low,delta);high=maxf(high,delta)
      if same_level_ok and absf(low)<=EPS and absf(high)<=EPS:continue # Same-level topology handles ordinary junctions.
      if low<10-EPS and high>-10+EPS:return "수직 간격 부족"
 return ""
static func length_cells(points:PackedVector2Array)->float:
 var result:=0.0
 for i in range(1,points.size()):result+=points[i-1].distance_to(points[i])
 return result
static func point_at(points:PackedVector2Array,distance:float)->Vector2:
 for i in range(1,points.size()):
  var length:=points[i-1].distance_to(points[i])
  if length>EPS and distance<=length:return points[i-1].lerp(points[i],clampf(distance/length,0,1))
  distance-=length
 return points[-1]
static func support_positions(road:Dictionary,distance:float)->Array[Vector2]:
 var point:=point_at(road.points,distance)
 if float(road.width)*4<14:return [point]
 var direction:Vector2=(point_at(road.points,minf(length_cells(road.points),distance+.01))-point_at(road.points,maxf(0,distance-.01))).normalized()
 var half_offset:float=float(road.width)/4
 return [point+direction.orthogonal()*half_offset,point-direction.orthogonal()*half_offset]
## A shaft stops at the ground and at its own deck. Its half-width clearance
## is the same 2m used when placing a new shaft beside pavement.
static func intersects_support(path:Dictionary,deck:Dictionary)->bool:
 var points:PackedVector2Array=path.points
 var levels:PackedFloat64Array=path.get("heights_m",PackedFloat64Array())
 var clearance:float=float(path.width)/2+.5
 var portal:=portal_for(path)
 for pier:Dictionary in deck.get("piers",[]):
  for position:Vector2 in pier.positions:
   for i in range(1,points.size()):
    var near:=Geometry2D.get_closest_point_to_segment(position,points[i-1],points[i])
    if position.distance_to(near)>=clearance:continue
    var h:=0.0
    if levels.size()==points.size():
     var t:=points[i-1].distance_to(near)/maxf(EPS,points[i-1].distance_to(points[i]))
     h=lerpf(levels[i-1],levels[i],t)
    if not covered_at(h,portal) and h<float(pier.height_m)-EPS:return true
 return false
static func path_bounds(points:PackedVector2Array)->Rect2:
 var bounds:=Rect2(points[0],Vector2.ZERO)
 for point in points:bounds=bounds.expand(point)
 return bounds

## A per-plan broad phase only. The full exact predicates, nearest-height
## interpolation and candidate search order stay unchanged. Never retain
## this across previews/edits or assume that unchanged counts mean unchanged paths.
static func support_candidates(city,road:Dictionary)->Dictionary:
 var half_offset:=float(road.width)/4 if float(road.width)*4>=14 else 0.0
 var search:=path_bounds(road.points).grow(half_offset+EPS)
 var roads:Array=[];var rails:Array=[]
 for other:Dictionary in city.roads:
  if other.points.size()<2:continue
  var bounds:=path_bounds(other.points).grow(float(other.width)/2+.5+EPS)
  if bounds.intersects(search):roads.append([other,bounds])
 for route:Dictionary in city.transit_routes:
  if route.kind!="rail" or int(route.id)==int(road.get("rail_route_id",-2)) or route.points.size()<2:continue
  var bounds:=path_bounds(route.points).grow(1.75+EPS)
  if bounds.intersects(search):rails.append([route,bounds])
 return {"roads":roads,"rails":rails}

static func support_clear(city,road:Dictionary,distance:float,candidates:Dictionary={})->bool:
 var height:=height_at(road,point_at(road.points,distance))
 var prepared:=not candidates.is_empty()
 for point in support_positions(road,distance):
  for entry in candidates.roads if prepared else city.roads:
   if prepared and not entry[1].has_point(point):continue
   var other:Dictionary=entry[0] if prepared else entry
   if height_at(other,point)>=height-EPS:continue
   for i in range(1,other.points.size()):
    if point.distance_to(Geometry2D.get_closest_point_to_segment(point,other.points[i-1],other.points[i]))<float(other.width)/2+.5:return false
  for entry in candidates.rails if prepared else city.transit_routes:
   if prepared and not entry[1].has_point(point):continue
   var route:Dictionary=entry[0] if prepared else entry
   if route.kind!="rail" or int(route.id)==int(road.get("rail_route_id",-2)):continue
   for i in range(1,route.points.size()):
    if point.distance_to(Geometry2D.get_closest_point_to_segment(point,route.points[i-1],route.points[i]))<1.75:return false
 return true
static func supports(city,road:Dictionary,neighbors:Vector2=Vector2(INF,INF))->Dictionary:
 var travelled:=0.0
 var heights:PackedFloat64Array=road.get("heights_m",PackedFloat64Array())
 if heights.size()!=road.points.size():return {"ok":true,"piers":[],"reason":""}
 var first_boundary:=INF
 var piers:Array=[]
 var candidates:Dictionary={}
 for i in range(1,heights.size()):
  var span:float=road.points[i-1].distance_to(road.points[i])
  var a:=heights[i-1];var b:=heights[i]
  if maxf(a,b)>=5:
   if first_boundary==INF:first_boundary=travelled if a>=5 else travelled+span*(5-a)/(b-a)
   if b<5 or i==heights.size()-1:
    var last_boundary:=travelled+span if b>=5 else travelled+span*(5-a)/(b-a)
    if candidates.is_empty():candidates=support_candidates(city,road)
    var previous:=neighbors.x if first_boundary<=EPS else INF
    var next:=neighbors.y if i==heights.size()-1 and b>=5 else INF
    var stations:=support_run(city,road,first_boundary,last_boundary,candidates,previous,next)
    if stations.is_empty():return {"ok":false,"piers":[],"reason":"교각을 세울 자리가 없습니다"}
    for d in stations:piers.append({"distance":d,"height_m":height_at(road,point_at(road.points,d)),"positions":support_positions(road,d)})
    first_boundary=INF
  travelled+=span
 return {"ok":true,"piers":piers,"reason":""}
static func support_run(city,road:Dictionary,first_boundary:float,last_boundary:float,obstacles:Dictionary={},previous:float=INF,next:float=INF)->Array[float]:
 var stations:Array[float]=[];var candidates:Array[float]=[]
 # Quarter-cell search resolution is a reversible geometric placement default.
 var step:float=maxf(.01,float(config.support_search_step_m)/4)
 if support_clear(city,road,first_boundary,obstacles):candidates.append(first_boundary)
 for i in range(floori(first_boundary/step)+1,ceili(last_boundary/step)):
  var d:=float(i)*step
  if support_clear(city,road,d,obstacles):candidates.append(d)
 if last_boundary>first_boundary and support_clear(city,road,last_boundary,obstacles):candidates.append(last_boundary)
 if candidates.is_empty():return []
 if candidates[0]-first_boundary>12+EPS or last_boundary-candidates[-1]>12+EPS:
  return []
 # A station across an authored seam is a fixed path endpoint for spacing,
 # not another pier to save or render. Each stroke still needs its own support.
 var has_previous:=is_finite(previous)
 var has_next:=is_finite(next)
 if has_previous and previous<=EPS and candidates[0]<=first_boundary+EPS:candidates.pop_front()
 if not candidates.is_empty() and has_next and next<=EPS and candidates[-1]>=last_boundary-EPS:candidates.pop_back()
 if candidates.is_empty():return stations
 if has_previous:candidates.push_front(first_boundary-previous)
 if has_next:candidates.append(last_boundary+next)
 var can_reach:Dictionary={candidates[-1]:true};var next_station:Dictionary={}
 for i in range(candidates.size()-2,-1,-1):
  var best:=-1.0;var score:=INF
  for j in range(i+1,candidates.size()):
   if i==0 and j==candidates.size()-1 and has_previous and has_next:continue
   var gap:=candidates[j]-candidates[i]
   if gap>12+EPS:break
   if gap<4-EPS or not can_reach.has(candidates[j]):continue
   if absf(gap-8)<score:best=candidates[j];score=absf(gap-8)
  if best>=0:can_reach[candidates[i]]=true;next_station[candidates[i]]=best
 var start:=candidates[0]
 if not can_reach.has(start):
  if has_previous or has_next:return []
  if candidates[-1]-start>=4:return []
  # A short cluster can emit only one station. Its actual position must
  # satisfy both end spans, not borrow clearance from an unplaced candidate.
  for candidate in candidates:
   if candidate-first_boundary<=12+EPS and last_boundary-candidate<=12+EPS:
    stations.append(candidate)
    break
 else:
  stations.append(start)
  while next_station.has(stations[-1]):stations.append(next_station[stations[-1]])
  if has_previous:stations.pop_front()
  if has_next:stations.pop_back()
 return stations
