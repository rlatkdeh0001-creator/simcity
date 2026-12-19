extends RefCounted
## Retained 4m deck pieces, original structure strips and assembled original pier sprites.
const Height=preload("res://core/road_height.gd")
const Profile=preload("res://core/road_profile.gd")
const Geometry=preload("res://core/road_geometry.gd")
class Piece extends Node2D:
 var commands:Array=[]
 var footprint:PackedVector2Array
 var world_bounds:Rect2
 var road:Dictionary
 var height_m:float
 var base_depth:float
 var front_face:=false
 func _draw():
  for command:Dictionary in commands:
   if command.has("rect"):
    var rect:Rect2=command.rect;rect.position-=position
    draw_texture_rect(command.texture,rect,false)
   elif command.has("line"):
    var line:PackedVector2Array=command.line.duplicate()
    for i in range(line.size()):line[i]-=position
    if line.size()>1:draw_polyline(line,command.color,command.get("width",.7),true)
   else:
    var polygon:PackedVector2Array=command.polygon.duplicate()
    for i in range(polygon.size()):polygon[i]-=position
    if command.has("texture"):draw_polygon(polygon,PackedColorArray([command.color]),command.uv,command.texture)
    elif polygon.size()>=3:draw_colored_polygon(polygon,command.color)
var owner_reference:WeakRef
var renderer:
 get:return owner_reference.get_ref()
var nodes:Array=[]
var decks:Array=[]
const BODY_CELL:=4.0 # City cells (16m).
const VIEW_CELL:=128.0 # Unscaled projected pixels.
var front_buckets_by_owner:Dictionary={}
var view_buckets:Dictionary={}
var structure_bounds:Rect2
var visible_nodes:Dictionary={}
var visibility_key:Array=[]
var vehicle_piece_visits:=0
var visibility_piece_checks:=0
var textures:Dictionary={}
var manifest:Dictionary={}
func _init(owner):owner_reference=weakref(owner)
func texture(path:String)->Texture2D:
 if not textures.has(path):
  var image:=imported_image("res://assets/structures/"+path)
  if image==null or image.is_empty():return null
  image.generate_mipmaps();textures[path]=ImageTexture.create_from_image(image)
 return textures[path]
## The approved PNGs are imported lossless without mipmaps: read the imported texture (an
## exported game only ships the import); the raw file only when the import gives no pixels.
static func imported_image(path:String)->Image:
 var image:Image=null
 if ResourceLoader.exists(path):
  var source:=load(path) as Texture2D
  if source!=null:image=source.get_image()
 if (image==null or image.is_empty()) and FileAccess.file_exists(path):image=Image.load_from_file(path)
 if image!=null and image.is_compressed() and image.decompress()!=OK:return null
 return image
func project(point:Vector2,height_m:float)->Vector2:
 return renderer.iso(point)-Vector2(0,height_m*renderer.view.tile.x/4*sqrt(1.5))
func projected(polygon:PackedVector2Array,road:Dictionary,extra:float=0)->PackedVector2Array:
 var result:=PackedVector2Array()
 for point in polygon:result.append(project(point,Height.height_at(road,point)+extra))
 return result
func make_piece(name_value:String,road:Dictionary,footprint:PackedVector2Array,depth:float)->Piece:
 var node:=Piece.new();node.name=name_value;node.road=road;node.footprint=footprint
 node.base_depth=depth;node.position.y=depth
 node.height_m=Height.height_at(road,footprint[0]);node.texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
 node.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
 renderer.actors.add_child(node);nodes.append(node)
 return node
func polygon(node:Piece,shape:PackedVector2Array,color:Color):
 if shape.size()>=3 and not Geometry2D.triangulate_polygon(shape).is_empty():node.commands.append({"polygon":shape,"color":color})

static func barrier_scale(h:float)->float:
 return 0.0 if h<=Height.EPS else minf(h/Height.ABUTMENT_M,1.0)

# A taper ends in one vertex, not a quad with a duplicate corner. Keep UVs aligned.
static func valid_strip(node:Piece,points:PackedVector2Array,uv:=PackedVector2Array())->bool:
 for index in [3,2]:
  if points[index]==points[3-index]:
   points.remove_at(index)
   if not uv.is_empty():uv.remove_at(index)
 if points.size()<3:return false
 # Narrow caps lose precision at map coordinates. Test in the same space as Piece._draw.
 var local:=points.duplicate()
 for i in local.size():local[i]-=node.position
 return not Geometry2D.triangulate_polygon(local).is_empty()

func side(node:Piece,a:Vector2,b:Vector2,ha:float,hb:float,ba:float,bb:float,u:float,path:String,strip_height:float,shade:float):
 var image:=texture(path)
 if image==null:return
 var points:=PackedVector2Array([project(a,ha),project(b,hb),project(b,bb),project(a,ba)])
 var length:=a.distance_to(b)
 var uv:=PackedVector2Array([Vector2(u,0),Vector2(u+length,0),Vector2(u+length,(hb-bb)/strip_height),Vector2(u,(ha-ba)/strip_height)])
 if not valid_strip(node,points,uv):return
 node.commands.append({"polygon":points,"color":Color(shade,shade,shade),"uv":uv,"texture":image})
func rebuild():
 for node in nodes:node.hide();node.queue_free()
 nodes.clear();decks.clear()
 front_buckets_by_owner.clear();view_buckets.clear();visible_nodes.clear();visibility_key.clear()
 for road:Dictionary in renderer.view.city.road_visuals:
  if not Height.raised(road):continue
  build_road(road)
 # E3a: rail viaducts reuse the same deck pieces, side strips, retaining walls and piers.
 var routes=preload("res://core/transit_routes.gd")
 for route:Dictionary in renderer.view.city.transit_routes:
  if not routes.raised(route):continue
  var deck:Dictionary=routes.structure(route)
  # Only the raised pieces get a structure (like road_visuals); ground track stays a plain strip.
  var first:=true
  for piece:Dictionary in Height.pieces_between(deck,routes.LEVEL_SPLIT_M,INF):
   var part:Dictionary=deck.duplicate();part.points=piece.points;part.heights_m=piece.heights_m
   part.piers=route.get("piers",[]) if first else []
   first=false
   build_road(part)
 for junction:Dictionary in renderer.view.city.junctions+renderer.view.city.road_joins:
  if float(junction.get("height_m",0))>0 and junction.has("box"):build_junction(junction)
 # Raise the entire upper sort slot, not both faces to the same anchor.
 decks.sort_custom(func(a,b):return a.height_m<b.height_m)
 for high:Piece in decks:
  for low:Piece in decks:
   if low.height_m>=high.height_m-.001:continue
   if not Geometry2D.intersect_polygons(low.footprint,high.footprint).is_empty():high.position.y=maxf(high.position.y,low.position.y+(.12 if high.front_face else .1))
  if high.front_face:
   var bounds:=Rect2(high.footprint[0],Vector2.ZERO)
   for point:Vector2 in high.footprint:bounds=bounds.expand(point)
   # Merged ribbons and junctions can belong to several authored records.
   # Road parcel IDs are integers; rail structures use the existing rail:<id> key.
   for id:Variant in high.road.get("source_ids",[high.road.get("parcel_id")]):
    if id!=null:index_piece(front_buckets_by_owner.get_or_add(id,{}),bounds,BODY_CELL,high)
 structure_bounds=Rect2()
 for node:Piece in nodes:
  var first:=true
  for command:Dictionary in node.commands:
   if command.has("rect"):
    node.world_bounds=command.rect if first else node.world_bounds.merge(command.rect);first=false
   else:
    for point:Vector2 in command.get("polygon",command.get("line",PackedVector2Array())):
     if first:node.world_bounds=Rect2(point,Vector2.ZERO);first=false
     else:node.world_bounds=node.world_bounds.expand(point)
  node.world_bounds=node.world_bounds.grow(2)
  structure_bounds=node.world_bounds if view_buckets.is_empty() else structure_bounds.merge(node.world_bounds)
  index_piece(view_buckets,node.world_bounds,VIEW_CELL,node)
  node.hide();node.queue_redraw()
static func cell_span(bounds:Rect2,size:float)->Rect2i:
 var first:=Vector2i((bounds.position/size).floor())
 var last:=Vector2i((bounds.end/size).floor())
 return Rect2i(first,last-first+Vector2i.ONE)
static func index_piece(buckets:Dictionary,bounds:Rect2,size:float,piece:Piece):
 var cells:=cell_span(bounds,size)
 for x in range(cells.position.x,cells.end.x):
  for y in range(cells.position.y,cells.end.y):
   var bucket:Array=buckets.get_or_add(Vector2i(x,y),[])
   bucket.append(piece)
static func near_path(points:PackedVector2Array,point:Vector2,limit:float)->bool:
 for i in range(1,points.size()):
  if Geometry2D.get_closest_point_to_segment(point,points[i-1],points[i]).distance_to(point)<=limit:return true
 return false
static func distance_along(points:PackedVector2Array,point:Vector2)->float:
 var best:=INF;var result:=0.0;var travelled:=0.0
 for i in range(1,points.size()):
  var closest:=Geometry2D.get_closest_point_to_segment(point,points[i-1],points[i])
  if closest.distance_to(point)<best:best=closest.distance_to(point);result=travelled+points[i-1].distance_to(closest)
  travelled+=points[i-1].distance_to(points[i])
 return result
## E3a deck track: transit_view deck shapes (ballast, then running strips) per 4m piece.
func rail_commands(road:Dictionary,distances:Array[float],count:int)->Dictionary:
 var result:Dictionary={}
 for item:Dictionary in renderer.view.transit_view.geometry.get("deck",[]):
  if int(item.route_id)!=int(road.rail_route_id):continue
  var centre:=Vector2.ZERO
  for point:Vector2 in item.points:centre+=point
  centre/=item.points.size()
  if not near_path(road.points,centre,float(road.width)):continue # Another raised piece of the same route.
  var index:=clampi(distances.bsearch(distance_along(road.points,centre)),1,count-1)
  var shape:=PackedVector2Array()
  for k in range(item.points.size()):shape.append(project(item.points[k],item.depths[k]))
  if Geometry2D.triangulate_polygon(shape).is_empty():continue
  var command:Dictionary={"polygon":shape,"color":item.color}
  if not item.texture.is_empty():
   var image=renderer.view.transit_view.textures.get(item.texture)
   if image==null:continue
   command.color=Color.WHITE;command.uv=item.uv;command.texture=image
  if not result.has(index):result[index]=[]
  result[index].append(command)
 return result
func build_road(road:Dictionary):
 var rail:=road.has("rail_route_id")
 var regions:Array[PackedVector2Array]=[];var mark_regions:Array[PackedVector2Array]=[]
 var bounds:=Vector2(renderer.view.city.width,renderer.view.city.height)
 for junction:Dictionary in ([] if rail else renderer.view.city.junctions+renderer.view.city.road_joins):
  if not junction.has("box") or absf(float(junction.get("height_m",0))-Height.height_at(road,junction.position))>.0001:continue
  regions.append(junction.box);mark_regions.append_array(renderer.view.city.RoadJunctions.lane_mark_regions(junction))
 var sections:=Height.elevated_sections(road)
 var distances:Array[float]=sections.distances;var points:PackedVector2Array=sections.points
 var heights:PackedFloat64Array=sections.heights
 var left:PackedVector2Array=sections.left;var right:PackedVector2Array=sections.right
 var asphalt_left:=Profile.offset_path(points,(.0 if rail else Profile.asphalt_width(road))/2);var asphalt_right:=Profile.offset_path(points,-(.0 if rail else Profile.asphalt_width(road))/2)

 var markings:Array=[] if rail else Geometry.lane_marks(road)
 if not rail:markings.append_array(Geometry.shoulder_marks(road))
 var median:=PackedVector2Array() if rail else Profile.offset_path(road.points,Profile.median_offset(road))
 var tracks:Dictionary=rail_commands(road,distances,points.size()) if rail else {}
 for i in range(1,points.size()):
  var footprint:=Height.elevated_section_footprint(sections,i)
  var depth:float=-INF
  for point in footprint:depth=maxf(depth,renderer.iso(point).y)
  var rear:=make_piece("ElevatedDeckRear",road,footprint,depth-.02)
  var front:=make_piece("ElevatedDeckFront",road,footprint,depth)
  front.front_face=true
  decks.append(rear);decks.append(front)
  for shape in Geometry.outside_regions([footprint],regions):polygon(rear,projected(shape,road),Color("c8cbc3"))
  if rail:rear.commands.append_array(tracks.get(i,[]))
  else:
   for shape in Geometry.outside_regions([PackedVector2Array([asphalt_left[i-1],asphalt_left[i],asphalt_right[i],asphalt_right[i-1]])],regions):polygon(rear,projected(shape,road),Color("4c5659"))
  for line in markings:
   for clipped in Geometry2D.intersect_polyline_with_polygon(line,footprint):
    for visible in Geometry.visible_lines(clipped,bounds,mark_regions):rear.commands.append({"line":projected(visible,road),"color":Color("e8e7dc"),"width":.65})
  for clipped in ([] if rail else Geometry2D.intersect_polyline_with_polygon(median,footprint)):
   for visible in Geometry.visible_lines(clipped,bounds,mark_regions):rear.commands.append({"line":projected(visible,road),"color":Color("e8be57"),"width":.8})
  var ha:=heights[i-1];var hb:=heights[i];var retaining:=Height.retaining_section(ha,hb)
  for edge:PackedVector2Array in [left,right]:
   var a:Vector2=edge[i-1];var b:Vector2=edge[i]
   var normal:Vector2=(a-points[i-1]).normalized()
   var near:=normal.x+normal.y>=0
   var node:Piece=front if near else rear
   # Measured source face_shade (+X and Blender -Y == game +y).
   var shade:=lerpf(.775084854390681,1.053687485609,absf(normal.y)/(absf(normal.x)+absf(normal.y)))
   for visible in Geometry.visible_lines(PackedVector2Array([a,b]),bounds,regions):
    var va:Vector2=visible[0];var vb:Vector2=visible[-1]
    var ah:=Height.height_at(road,va);var bh:=Height.height_at(road,vb)
    # A junction may clip the strip partway through a section. Use the visible ends.
    var sa:=1.0 if rail else barrier_scale(ah)
    var sb:=1.0 if rail else barrier_scale(bh)
    if sa==0 and sb==0:continue
    if sa==0:ah=0.0
    if sb==0:bh=0.0
    var top_a:=ah+1.1*sa;var top_b:=bh+1.1*sb
    var inner_a:=va-normal*(.1*sa);var inner_b:=vb-normal*(.1*sb)
    if near:side(node,va,vb,top_a,top_b,0 if retaining else ah-2,0 if retaining else bh-2,distances[i-1],"retaining-wall-01/wall.png" if retaining else "viaduct-side-01/deck_side.png",9 if retaining else 3.1,shade)
    else:side(node,inner_a,inner_b,top_a,top_b,ah,bh,distances[i-1],"viaduct-side-01/barrier_inner.png",1.1,shade)
    var cap:=PackedVector2Array([project(va,top_a),project(vb,top_b),project(inner_b,top_b),project(inner_a,top_a)])
    if valid_strip(node,cap):node.commands.append({"polygon":cap,"color":Color("ced0c7")})
  if retaining and absf(maxf(ha,hb)-Height.ABUTMENT_M)<Height.EPS:
   # The fill ends towards the higher station. Its back face would paint over
   # the asphalt in the front sort slot. Use the actual (possibly mitered) cut.
   var end_index:=i if hb>ha else i-1
   var across:=left[end_index]-right[end_index]
   var outward:=Vector2(across.y,-across.x)*signf(hb-ha)
   if outward.x+outward.y>0:
    var h:=heights[end_index]
    side(front,left[end_index],right[end_index],h,h,0,0,0,"retaining-wall-01/wall.png",9,.85)
 var support_plan:Dictionary=Height.supports(renderer.view.city,road) if not road.has("piers") else {"piers":road.piers}
 for station:Dictionary in support_plan.piers:
  for point:Vector2 in station.positions:build_pier(road,point,station.height_m)
func build_junction(junction:Dictionary):
 var height:float=junction.height_m;var shape:PackedVector2Array=junction.footprint
 var road:Dictionary={"points":PackedVector2Array([junction.position,junction.position+Vector2(.001,0)]),"heights_m":PackedFloat64Array([height,height]),"source_ids":[]}
 var masks:Array[PackedVector2Array]=[]
 for source:Dictionary in renderer.view.city.roads:
  if absf(Height.height_at(source,junction.position)-height)>.0001:continue
  if preload("res://core/road_length_units.gd").projection(source.points,junction.position).distance>.0001:continue
  road.source_ids.append(source.parcel_id)
 for arm:Dictionary in junction.arms:masks.append_array(Geometry.ribbons(arm.points,arm.width-.001,true,true))
 var depth:float=-INF
 for point in shape:depth=maxf(depth,renderer.iso(point).y)
 var node:=make_piece("ElevatedJunction",road,shape,depth-.02);decks.append(node)
 # The arms may cover every edge. Retain the vehicle sort slot even without
 # any exposed front-wall artwork, so the junction surface stays behind its cars.
 var front:=make_piece("ElevatedJunctionSide",road,shape,depth)
 front.front_face=true;decks.append(front)
 polygon(node,projected(shape,road),Color("c8cbc3"));polygon(node,projected(junction.asphalt,road),Color("4c5659"))
 var bounds:=Vector2(renderer.view.city.width,renderer.view.city.height)
 for i in range(shape.size()):
  var a:=shape[i];var b:=shape[(i+1)%shape.size()]
  var normal:=Vector2(-(b-a).y,(b-a).x).normalized()
  if Geometry2D.is_point_in_polygon((a+b)/2+normal*.01,shape):normal=-normal
  var near:=normal.x+normal.y>=0
  for edge in Geometry.visible_lines(PackedVector2Array([a,b]),bounds,masks):
   if near:side(front,edge[0],edge[-1],height+1.1,height+1.1,height-2,height-2,0,"viaduct-side-01/deck_side.png",3.1,.85)
   else:side(node,edge[0]-normal*.1,edge[-1]-normal*.1,height+1.1,height+1.1,height,height,0,"viaduct-side-01/barrier_inner.png",1.1,.85)
   polygon(front if near else node,projected(PackedVector2Array([edge[0],edge[-1],edge[-1]-normal*.1,edge[0]-normal*.1]),road,1.1),Color("ced0c7"))
func build_pier(road:Dictionary,point:Vector2,height_m:float):
 if manifest.is_empty():manifest=JSON.parse_string(FileAccess.get_file_as_string("res://assets/structures/viaduct-pier-01/render_manifest.json"))
 var scale:float=renderer.view.tile.x/4*sqrt(2.0)/float(manifest.pixels_per_metre)
 var node:=make_piece("ElevatedPier",road,PackedVector2Array([point]),renderer.iso(point).y)
 for part:String in ["shaft","base","cap"]:
  var image:=texture("viaduct-pier-01/pier_"+part+".png")
  if image==null:continue
  var origin:Array=manifest.parts[part].origin_pixel
  var position:Vector2=project(point,height_m-4 if part=="cap" else 0)
  var rect:=Rect2(position-Vector2(origin[0],origin[1])*scale,Vector2(image.get_size())*scale)
  if part=="shaft":
   var underlap:float=manifest.assembly.shaft_underlap_pixels_each_end*scale
   rect.position=project(point,height_m-4)-Vector2(float(origin[0])*scale,underlap)
   rect.size.y=(height_m-4.3)*32*scale+2*underlap
  node.commands.append({"texture":image,"rect":rect})
func sync_visibility():
 visibility_piece_checks=0
 var view=renderer.view
 var origin:Vector2=view.origin;var zoom:float=view.map_zoom
 var viewport:=Rect2(Vector2.ZERO,view.get_viewport_rect().size)
 var key:Array=[origin,zoom,viewport.size,view.transit_view.underground]
 if key==visibility_key:return
 visibility_key=key
 var current:Dictionary={}
 if not view.transit_view.underground and not view_buckets.is_empty():
  var query:=Rect2(-origin/zoom,viewport.size/zoom).grow(.01).intersection(structure_bounds)
  if query.has_area():
   var cells:=cell_span(query,VIEW_CELL)
   var seen:Dictionary={}
   for x in range(cells.position.x,cells.end.x):
    for y in range(cells.position.y,cells.end.y):
     for node:Piece in view_buckets.get(Vector2i(x,y),[]):
      if seen.has(node):continue
      seen[node]=true
      visibility_piece_checks+=1
      if viewport.intersects(Rect2(origin+node.world_bounds.position*zoom,node.world_bounds.size*zoom)):current[node]=true
 for node:Piece in visible_nodes:
  if not current.has(node):node.hide()
 for node:Piece in current:
  if not visible_nodes.has(node):node.show()
 visible_nodes=current
func lift_vehicle(sprite:Sprite2D,road:Dictionary,point:Vector2,body:PackedVector2Array,height:float):
 var buckets:Dictionary=front_buckets_by_owner.get(road.get("parcel_id"),{})
 var front_depth:float=-INF
 if not buckets.is_empty():
  var bounds:=Rect2(body[0],Vector2.ZERO)
  for corner:Vector2 in body:bounds=bounds.expand(corner)
  var cells:=cell_span(bounds,BODY_CELL)
  var seen:Dictionary={}
  for x in range(cells.position.x,cells.end.x):
   for y in range(cells.position.y,cells.end.y):
    for node:Piece in buckets.get(Vector2i(x,y),[]):
     vehicle_piece_visits+=1
     if seen.has(node):continue
     seen[node]=true
     if not Geometry2D.intersect_polygons(node.footprint,body).is_empty():front_depth=maxf(front_depth,node.position.y)
 var depth:float=front_depth-.01 if is_finite(front_depth) else renderer.iso(point).y
 sprite.offset.y-=(height*renderer.view.tile.x/4*sqrt(1.5)+depth-sprite.position.y)/sprite.scale.y
 sprite.position.y=depth
