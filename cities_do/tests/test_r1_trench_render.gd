extends SceneTree
## Retained geometry and real demolition dispatch; no captures or timing.
var game
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",label)
 else:print("PASS ",label)

# Seed the retained-road path independently of construction admission.
func road(points:Array,heights:Array,lanes:int=2)->Dictionary:
 var record:={"kind":"local","parcel_id":game.city.roads.size()+1,"lanes":lanes,"width":3.0,"major_side":1,"points":PackedVector2Array(points),"heights_m":PackedFloat64Array(heights)}
 game.city.roads.append(record)
 return record
func rebuild():
 game.city._update_zoning_for_road({})
 game.refresh()
 for i in range(3):await process_frame
func below(value:bool):
 game.transit_view.underground=value
 game.transit_view.sync_visibility()
func run():
 root.size=Vector2i(1600,900)
 game=load("res://main.tscn").instantiate()
 game.city=load("res://core/city_model.gd").new(160,160)
 game.paused=true;root.add_child(game);current_scene=game
 game.map_zoom=1;game.origin=Vector2(800,450)-game.world_renderer.iso(Vector2(60,60))
 await layer_visibility()
 await entrance_seam()
 await mixed_profile()
 await ground_tail()
 await intersections()
 print("R1_TRENCH_RENDER checks=%d failed=%d"%[checks,failures]);quit(1 if failures else 0)
func layer_visibility():
 var flat:=road([Vector2(40,60),Vector2(60,60)],[-5,-5])
 var ramp:=road([Vector2(60,60),Vector2(76,60)],[-5,0])
 # A legacy entrance touching the same 0m endpoint can share the render chain.
 var tunnel:=road([Vector2(76,60),Vector2(108,60),Vector2(130,60)],[0,-10,-10])
 await rebuild()
 var render=game.world_renderer.underground
 var a:=Vector2(52,60);var b:=Vector2(68,60);var c:=Vector2(84,60)
 var group=render.trench_at(flat,a);var legacy=render.trench_at(tunnel,c)
 check(group!=null and legacy!=null and group!=legacy and render.trench_at(ramp,b)==group,"flat and ramp share one clip without absorbing the adjacent tunnel mouth")
 if group==null or legacy==null:return
 check(render.portals.size()==1 and is_equal_approx(render.portals[0].height_m,-6),"only the old entrance has a portal")
 var rim:Array=render.barriers.filter(func(node):return absf(node.footprint[0].x-a.x)<1)
 check(group.is_visible_in_tree() and not rim.is_empty() and rim.all(func(node):return node.is_visible_in_tree()),"flat clip and retaining barriers visible above ground")
 check(game.demolition_target(game.screen(a)).get("id")==flat.parcel_id and game.demolition_target(game.screen(b)).get("id")==ramp.parcel_id,"surface demolition hits both flat and ramp openings")
 below(true)
 check(not group.is_visible_in_tree() and rim.all(func(node):return not node.is_visible_in_tree()),"mode change immediately hides shallow clip and barriers")
 check(game.demolition_target(game.screen(a)).is_empty() and game.demolition_target(game.screen(b)).is_empty(),"underground demolition ignores shallow roads")
 check(legacy.is_visible_in_tree() and game.demolition_target(game.screen(c)).get("id")==tunnel.parcel_id,"old tunnel entrance stays visible and selectable underground")
 await process_frame
 check(not group.is_visible_in_tree() and rim.all(func(node):return not node.is_visible_in_tree()),"viewport culling cannot restore hidden cuts")
 below(false)
 check(group.is_visible_in_tree() and rim.all(func(node):return node.is_visible_in_tree()),"return to ground restores the cut")

func entrance_seam():
 game.city.roads.clear()
 var flat:=road([Vector2(40,60),Vector2(60,60)],[-5,-5])
 var tunnel:=road([Vector2(60,60),Vector2(76,60),Vector2(100,60)],[-5,-10,-10])
 var central:=road([Vector2(40,75),Vector2(72,75),Vector2(90,75)],[0,-10,-10],4)
 central.road_variant="center-underpass"
 var track:=preload("res://core/transit_routes.gd").profile("rail")
 track.id=42;track.points=PackedVector2Array([Vector2(40,45),Vector2(80,45)]);track.heights_m=PackedFloat64Array([-5,-5])
 game.city.transit_routes.append(track)
 await rebuild()
 below(true)
 var render=game.world_renderer.underground
 var cut=render.trench_at(flat,Vector2(50,60));var mouth=render.trench_at(tunnel,Vector2(62,60))
 check(cut!=null and not cut.is_visible_in_tree() and mouth!=null and mouth.is_visible_in_tree(),"a -5m seam with a deeper entrance does not expose the flat road underground")
 var arm:=PackedVector2Array([Vector2(59,60),Vector2(61,60)])
 check(not render.barriers.any(func(node):return not Geometry2D.intersect_polyline_with_polygon(arm,node.footprint).is_empty()),"no terminal barrier at a shallow/deep visual split")
 var rail=render.trench_at({"rail_route_id":42},Vector2(54,45));var underpass=render.trench_at(central,Vector2(54,75))
 check(rail!=null and rail.is_visible_in_tree() and game.demolition_target(game.screen(Vector2(54,45))).get("kind")=="transit_route","-5m rail trench stays visible and selectable underground")
 check(underpass!=null and underpass.is_visible_in_tree() and underpass.get_child_count()>1 and game.demolition_target(game.screen(Vector2(54,75))).get("id")==central.parcel_id,"central underpass keeps its median and entrance")
 below(false);game.city.transit_routes.clear()

func mixed_profile():
 game.city.roads.clear()
 var main:=road([Vector2(20,60),Vector2(36,60),Vector2(60,60),Vector2(76,60)],[0,-5,-5,-10])
 var branch:=road([Vector2(48,60),Vector2(48,80)],[-5,-5])
 await rebuild()
 var render=game.world_renderer.underground
 var group=render.trench_at(main,Vector2(42,60));var mouth=render.trench_at(main,Vector2(62,60))
 check(group!=null and group==render.trench_at(branch,Vector2(48,65)),"mixed profile landing and its side arm share the junction")
 below(true)
 check(group!=null and not group.is_visible_in_tree() and mouth!=null and mouth.is_visible_in_tree() and render.portals.size()==1,"only the tunnel entrance remains visible on the mixed profile")
 check(game.demolition_target(game.screen(Vector2(42,60))).is_empty() and game.demolition_target(game.screen(Vector2(62,60))).get("id")==main.parcel_id,"mixed profile hides only the shallow demolition hit")
 var seam:=PackedVector2Array([Vector2(59,60),Vector2(61,60)])
 check(not render.barriers.any(func(node):return not Geometry2D.intersect_polyline_with_polygon(seam,node.footprint).is_empty()),"no cap across a mixed profile seam")
 below(false)

func ground_tail():
 game.city.roads.clear()
 var tunnel:=road([Vector2(32,60),Vector2(64,60),Vector2(88,60)],[-10,0,0])
 var mouth:=Vector2(56,60);var tail:=Vector2(76,60)
 await rebuild()
 var render=game.world_renderer.underground
 check(game.demolition_target(game.screen(tail)).get("id")==tunnel.parcel_id,"flat exit remainder stays selectable on the surface")
 below(true)
 var clip=render.trench_at(tunnel,mouth)
 check(clip!=null and clip.is_visible_in_tree() and game.demolition_target(game.screen(mouth)).get("id")==tunnel.parcel_id,"tunnel exit mouth stays visible and selectable underground")
 check(render.trench_at(tunnel,tail)==null,"flat exit remainder has no trench clip")
 var across:=PackedVector2Array([tail-Vector2(0,3),tail+Vector2(0,3)])
 check(not render.barriers.any(func(node):return not Geometry2D.intersect_polyline_with_polygon(across,node.footprint).is_empty()),"flat exit remainder has no retaining barriers")
 check(game.demolition_target(game.screen(tail)).is_empty(),"underground demolition ignores the flat exit remainder")
 below(false)

func intersections():
 game.city.roads.clear()
 var t:=Vector2(50,60);var cross:=Vector2(70,60)
 var main:=road([Vector2(30,60),Vector2(90,60)],[-5,-5])
 var side:=road([t,Vector2(50,80)],[-5,-5])
 var through:=road([Vector2(70,40),Vector2(70,80)],[-5,-5],4)
 var wide:=road([Vector2(90,60),Vector2(110,60)],[-5,-5],4)
 var other:=road([Vector2(30,30),Vector2(60,30)],[-5,-5])
 await rebuild()
 var render=game.world_renderer.underground
 var group=render.trench_at(main,t)
 check(game.city.junctions.size()==2 and game.city.road_joins.size()==1,"T, mixed-width cross and taper fixture")
 check(group!=null and group==render.trench_at(side,t) and group==render.trench_at(through,cross) and group==render.trench_at(wide,Vector2(95,60)) and group!=render.trench_at(other,Vector2(45,30)),"only connected cuts share the clip across successive junctions")
 if group==null:return
 var polygons:Array=[];var lines:Array=[];var walls:Array=[]
 for child in group.get_children():
  if child is Sprite2D:continue
  for command in child.commands:
   if command.has("line"):lines.append(command.line)
   if command.has("polygon"):polygons.append(command.polygon)
   if command.has("texture"):walls.append(command.polygon)
 var holes:=0;var leaks:=0;var crossings:=0;var paint:=0
 for junction in game.city.junctions+game.city.road_joins:
  var centre:Vector2=junction.position
  for arm in junction.arms:
   var probe:=PackedVector2Array([centre,centre+arm.direction*4])
   for rim in render.barriers:
    if not Geometry2D.intersect_polyline_with_polygon(probe,rim.footprint).is_empty():crossings+=1
   for wall in walls:
    if Geometry2D.segment_intersects_segment(wall[0],wall[1],game.world_renderer.iso(probe[0]),game.world_renderer.iso(probe[1]))!=null:crossings+=1
   for step in range(16):
    var p:Vector2=game.world_renderer.iso(centre+arm.direction*(step+.5)/4)
    if not group.outlines.any(func(s):return Geometry2D.is_point_in_polygon(p,s)):leaks+=1
    if not polygons.any(func(s):return Geometry2D.is_point_in_polygon(p,s)):holes+=1
  if junction.transition:continue
  var at:Vector2=render.project(centre,-5)
  for line in lines:
   if Geometry2D.get_closest_point_to_segment(at,line[0],line[-1]).distance_to(at)<1:paint+=1
 check(crossings==0 and not walls.is_empty() and not render.barriers.is_empty(),"no wall or barrier across an approach: %d"%crossings)
 check(leaks==0 and holes==0,"clip and floor/wall cover every approach sample: missing %d/%d"%[leaks,holes])
 check(paint==0 and not lines.is_empty(),"lane marks stop outside junction cores")
 var blocked:=0
 for junction in game.city.junctions:
  for arm in junction.arms:
   var half:float=arm.width/2-.125-.01
   var across:Vector2=arm.direction.orthogonal()*half
   var far:Vector2=junction.position+arm.direction*4
   var aperture:=PackedVector2Array([junction.position+across,far+across,far-across,junction.position-across])
   for node in render.barriers:
    if not Geometry2D.intersect_polygons(aperture,node.footprint).is_empty():blocked+=1
 check(blocked==0,"full-width arm openings have no corner barrier stubs: %d"%blocked)
 var seam:Vector2=render.project(Vector2(90,60),-5)
 check(lines.any(func(line):return Geometry2D.get_closest_point_to_segment(seam,line[0],line[-1]).distance_to(seam)<.01),"uncontrolled width taper keeps a continuous centre line")
 var gaps:=0
 for junction in game.city.junctions+game.city.road_joins:
  for i in range(-23,24):
   for j in range(-23,24):
    var sample:Vector2=junction.position+Vector2(i+.27,j+.43)/5
    if not group.footprints.any(func(s):return Geometry2D.is_point_in_polygon(sample,s)):continue
    var pixel:Vector2=game.world_renderer.iso(sample)
    if not polygons.any(func(s):return Geometry2D.is_point_in_polygon(pixel,s)):gaps+=1
 check(gaps==0,"no exposed terrain along clipped side walls and seams: %d"%gaps)
 var turn:Dictionary={}
 check(game.traffic.rebuild(game.city.roads),"traffic network builds")
 var simulation=game.traffic.simulation
 for lane in simulation.network.lanes:
  if lane.junction>=0 and simulation.network.lanes[lane.from].road==0 and simulation.network.lanes[lane.to].road==2:turn=lane;break
 check(not turn.is_empty(),"actual mixed-width connector exists")
 if turn.is_empty():return
 var asset:Dictionary=game.traffic.catalog.filter(func(a):return a.id=="car-sedan-03")[0]
 var vehicle:Dictionary=simulation.spawn(asset,[turn.from,turn.id,turn.to],10)
 check(not vehicle.is_empty(),"sedan accepted on connected lanes")
 if vehicle.is_empty():return
 simulation.paused=true
 vehicle.lane=turn.id;vehicle.route_index=1;vehicle.progress=turn.length*.9
 await process_frame;await process_frame
 var sprite:Sprite2D=game.world_renderer.cars.get(vehicle.id)
 check(sprite!=null and sprite.get_parent()==group and sprite.is_visible_in_tree() and is_equal_approx(sprite.get_meta("road_height_m"),-5),"connector car retains incoming clip through outgoing arm at -5m")
 below(true)
 check(sprite!=null and not sprite.is_visible_in_tree(),"connector car disappears with the group underground")
 below(false)
