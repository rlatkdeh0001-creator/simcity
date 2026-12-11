extends SceneTree
## Small headless functional test; no timing or captures. Compare every retained lot
## to the pre-E5f strict screen-space predicate, including locally hidden layers.
class View extends "res://tests/rail_catenary_fixture.gd":
 var painter=preload("res://core/isometric_order.gd").new()
 var bound_art:=false
 func building_draw_order()->Array:
  var rows:Array=city.buildings+city.public_facilities.lots
  return painter.sorted(rows,rows.map(func(b):return city.footprint(b)))
 func visual_lift(b:Dictionary)->float:return b.level*7+5
 func building_visual(b:Dictionary)->Dictionary:
  if not bound_art or b.id!=9001:return {}
  # Controlled late image arrival; bind_building still computes the real sprite bounds.
  var size:=Vector2(112,1200);var base:=screen(Vector2(b.x+1,b.y+1))
  return {"texture":transit_view.textures.strip,"rect":Rect2(base-size*Vector2(.5,1)*map_zoom,size*map_zoom)}

var checks:=0
var failures:=0
var view:View
var renderer
var member_work:Array[int]=[]
func _initialize():run.call_deferred()
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;printerr("FAIL "+label)
func lot(id:int,x:int,y:int,level:int=1)->Dictionary:
 return {"id":id,"x":x,"y":y,"size":2,"level":level,"zone":"residential"}
func step(label:String):
 renderer._process(0)
 var screen:=Rect2(Vector2.ZERO,view.get_viewport_rect().size);var wrong:=[]
 for n in renderer.buildings.values()+renderer.station_parts.values()+renderer.metro_stations.values():
  var b:Rect2=n.world_bounds
  if n.visible!=screen.intersects(Rect2(view.origin+b.position*view.map_zoom,b.size*view.map_zoom)):wrong.append([n.record.id,n.part])
 check(wrong.is_empty(),label+": visibility differs from exhaustive renderer "+str(wrong))
func centre_on(point:Vector2):
 view.origin=view.get_viewport_rect().size*.5-renderer.iso(point)*view.map_zoom
func run():
 root.size=Vector2i(512,320);view=View.new();view.city=View.Model.new(400,400,42)
 var c=view.city;c.funds=10000000;c.population_enabled=false;c.happiness_enabled=false
 var road:Dictionary=c.add_road(PackedVector2Array([Vector2(2,40),Vector2(94,40)]),"local",true,4)
 var train:Dictionary=c.public_facilities.place("train-station-01",Vector2(30,33),0,true)
 var metro:Dictionary=c.public_facilities.place("subway-entrance-01",Vector2(85,36.5),0,true)
 var trench:Dictionary=c.add_elevated_road(PackedVector2Array([Vector2(10,60),Vector2(42,60),Vector2(94,60)]),PackedFloat64Array([0,-10,-10]))
 check(road.ok and train.ok and metro.ok and trench.ok,"real road/station/trench fixture")
 c.transit_state.visible=[{"id":"train-witness","asset_id":"train-loco-01","position":Vector2(30,30.5)*4,"heading":Vector2.RIGHT,"height_m":0.0,"kind":"rail","length_m":10.0,"width_m":3.0}]
 for y in range(16):
  for x in range(16):c.buildings.append(lot(1000+y*16+x,4+x*8,70+y*6))
 c.buildings.append(lot(9001,223,223));c.buildings.append(lot(9002,225,221))
 root.add_child(view);renderer=view.world_renderer
 check(renderer.station_parts.size()==2 and renderer.metro_stations.size()==1 and renderer.buildings.size()==259,"all retained families admitted")
 var a=renderer.buildings[9001];var b=renderer.buildings[9002]
 var anchors:=[a.position,b.position,a.get_index(),b.get_index()]
 check(a.get_parent()==renderer.actors and b.get_parent()==renderer.actors and renderer.actors.y_sort_enabled and absf(a.position.y-b.position.y)<.001 and ((renderer.ordered.find(a.record)<renderer.ordered.find(b.record))==(a.get_index()<b.get_index())),"cross-chunk approximate y tie retains global painter sibling order")
 view.map_zoom=1;centre_on(Vector2(60,100));step("local viewport")
 check(renderer.buildings.values().any(func(n):return n.visible) and renderer.buildings.values().any(func(n):return not n.visible),"positive and negative local witnesses")
 step("stationary")
 check(renderer.building_visibility_member_visits==0,"stationary camera visits zero members")
 var n_lots:int=c.buildings.size();var local_work:=0
 for shift in [Vector2(1,.5),Vector2(32,0),Vector2(-64,31),Vector2(150,-45),Vector2(-17,-20)]:
  view.origin+=shift;step("pan "+str(shift));member_work.append(renderer.building_visibility_member_visits);local_work+=renderer.building_visibility_member_visits
 check(local_work<n_lots*member_work.size(),"moving camera does not scan every member")
 view.origin=Vector2(90000,-90000);step("teleport away");view.origin+=Vector2(1,1);step("remote pan")
 check(renderer.building_visibility_member_visits==0,"remote camera visits zero members")
 for zoom:float in [.15,.39,.4,.9,2.0]:
  view.map_zoom=zoom;centre_on(Vector2(30,33));step("zoom %.2f"%zoom)
 check(renderer.station_parts.values().all(func(n):return n.visible and n.get_parent()==renderer.actors),"both station pieces returned by pan")
 var train_sprite:Sprite2D=renderer.transit_cars["train-witness"];var parts:Array=renderer.station_parts.values()
 check(train_sprite.visible and train_sprite.texture!=null and train_sprite.get_parent()==renderer.actors and minf(parts[0].position.y,parts[1].position.y)<train_sprite.position.y and train_sprite.position.y<maxf(parts[0].position.y,parts[1].position.y),"real train sprite remains between the station depth slots")
 centre_on(Vector2(85,36.5));view.transit_view.underground=true;step("metro layer")
 var platform=renderer.metro_stations.values()[0]
 check(platform.visible and platform.is_visible_in_tree() and platform.get_parent()==view.transit_view.metro_layer and not renderer.actors.is_visible_in_tree() and renderer.trench_actors.is_visible_in_tree(),"metro and trench layer ownership unaffected")
 centre_on(Vector2(30,60));step("trench approach")
 check(renderer.underground.barriers.any(func(n):return n.is_visible_in_tree() and n.get_parent()==renderer.trench_actors) and renderer.underground.trenches.any(func(n):return n.is_visible_in_tree()),"actual trench clip and barrier remain visible underground")
 view.transit_view.underground=false;step("surface layer");check(not platform.is_visible_in_tree(),"surface mode hides metro via its parent")
 view.map_zoom=1;centre_on(Vector2(224,224));view.origin.y+=700;step("base offscreen")
 check(not a.visible and a.texture==null,"offscreen fallback before image arrival")
 view.bound_art=true;view.building_views.changed.emit();step("late tall image")
 check(a.visible and a.texture!=null and view.screen(Vector2(224,224)).y>view.get_viewport_rect().end.y,"offscreen footprint but tall art is visible without camera movement")
 view.building_views.changed.emit();step("repeat unchanged image signal");check(renderer.building_visibility_member_visits==0,"identical image bounds do not re-query the city")
 for edge in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
  var size:Vector2=view.get_viewport_rect().size;var box:Rect2=a.world_bounds
  view.origin=size*.5-box.get_center()
  if edge.x<0:view.origin.x=-box.end.x
  if edge.x>0:view.origin.x=size.x-box.position.x
  if edge.y<0:view.origin.y=-box.end.y
  if edge.y>0:view.origin.y=size.y-box.position.y
  step("strict edge "+str(edge));check(not a.visible,"edge contact excluded "+str(edge))
  view.origin-=edge*.25;step("overhang "+str(edge));check(a.visible,"subpixel overlap included "+str(edge))
 view.bound_art=false;view.building_views.changed.emit();step("image removed")
 check(a.texture==null and [a.position,b.position,a.get_index(),b.get_index()]==anchors,"camera and art changes preserve original painter anchors and sibling order")
 view.map_zoom=1;centre_on(Vector2(224,224));var old_size:=view.get_viewport_rect().size
 view.origin.x+=old_size.x*.5+100;step("before viewport resize");check(not a.visible,"target outside narrow viewport")
 root.size=Vector2i(root.size.x+400,root.size.y);await process_frame;step("resized viewport");check(view.get_viewport_rect().size.x>old_size.x and a.visible,"viewport resize alone admits target")
 centre_on(Vector2(57,93));step("return to fixed camera");var before_count:int=renderer.buildings.size()
 var p:Dictionary=a.record;p.x=56;p.y=92;c.society_changed.emit();step("same-id relocation")
 check(renderer.buildings[9001]==a and a.visible,"edit between chunks reuses sprite at new position")
 c.buildings.append(lot(9999,56,90));c.society_changed.emit();step("append");var added=renderer.buildings[9999]
 check(added.visible and renderer.buildings.size()==before_count+1,"visible addition on unchanged camera")
 c.buildings.pop_back();c.society_changed.emit();await process_frame;step("remove")
 check(not renderer.buildings.has(9999) and not is_instance_valid(added),"removed member freed and absent on next query")
 var replacement=View.Model.new(400,400,17);replacement.buildings.append(lot(9001,300,300))
 view.city=replacement;step("replace city with reused id");check(renderer.buildings.size()==1 and renderer.buildings[9001]==a and not a.visible and renderer.station_parts.is_empty() and renderer.metro_stations.is_empty(),"replacement clears old art and station membership")
 centre_on(Vector2(301,301));step("pan to replacement");check(a.visible,"reused id appears only at replacement location")
 print("E5F_SMALL_MEMBER_VISITS ",member_work)
 view.free();await process_frame
 print("RESULT %d/%d E5f visible chunk checks passed"%[checks-failures,checks]);quit(1 if failures else 0)
