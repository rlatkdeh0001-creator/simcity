extends SceneTree
## Same uninstrumented product and fixture bytes for baseline and candidate.
## The only probe is a virtual footprint call counter on the main model. The native
## mailbox, detached worker, renderer, painter, visibility index and transit view are real.
class CountedCity extends "res://core/city_model.gd":
 func _init(w:int,h:int,seed_value:int):super(w,h,seed_value)
 # Metadata is not a script variable, so the worker sees an ordinary checkpoint.
 func reset_visits():set_meta("probe_private_visits",0)
 func visits()->int:return int(get_meta("probe_private_visits",0))
 func footprint(row:Dictionary)->PackedVector2Array:
  if not row.has("public_asset_id"):set_meta("probe_private_visits",visits()+1)
  return super.footprint(row)

class View extends "res://tests/rail_catenary_fixture.gd":
 var painter=preload("res://core/isometric_order.gd").new()
 func building_draw_order()->Array:
  var rows:Array=city.buildings+city.public_facilities.lots
  return painter.sorted(rows,rows.map(func(row):return city.footprint(row)))
 func building_visual(_row:Dictionary)->Dictionary:return {}
 func visual_lift(row:Dictionary)->float:return 5+row.level*7

var view:View
var renderer
var c:CountedCity
var failures:=0
var checks:=0
var signals_seen:=0
var steady_visits:=-1

func _initialize():run.call_deferred()
func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures+=1;printerr("FAIL "+label)
 return ok
func lot(id:int,x:int,y:int)->Dictionary:
 return {"id":id,"x":x,"y":y,"size":2,"level":1,"zone":"residential","asset_id":"","score":0.0}
func dispose():
 if c!=null and c.simulation!=null:c.simulation.shutdown()
 if is_instance_valid(view):view.free()
func centre(point:Vector2):
 view.origin=view.get_viewport_rect().size*.5-renderer.iso(point)*view.map_zoom
 renderer._process(0.0)
func publish(label:String,while_unpublished:Callable=Callable())->bool:
 var sim=c.simulation
 var tick:int=sim.get_published_tick()
 var old_signals:=signals_seen
 sim.resume()
 c.advance_society(float(c.config.development_interval_seconds))
 if not check(sim.has_pending() and sim.get_published_tick()==tick,label+": one submitted, not published"):return false
 if while_unpublished.is_valid():while_unpublished.call()
 # Public validation barrier uses the same _publish() as production, without a timer or extra tick.
 return check(sim.validation_publish() and sim.get_published_tick()==tick+1 and signals_seen==old_signals+1,label+": accepted native publication emits exactly once")
func exact_retained(label:String):
 renderer._process(0.0)
 var expected:Array=view.building_draw_order()
 var actual_ids:Array=[];var expected_ids:Array=[]
 for row:Dictionary in renderer.ordered:actual_ids.append(row.id)
 for row:Dictionary in expected:expected_ids.append(row.id)
 check(actual_ids==expected_ids,label+": exact exhaustive painter order")
 var screen_rect:=Rect2(Vector2.ZERO,view.get_viewport_rect().size)
 var last:=-1
 var correct:=true
 for row:Dictionary in expected:
  if row.get("public_asset_id")=="train-station-01":continue
  var n=renderer.buildings.get(row.id)
  if n==null:correct=false;continue
  var box:Rect2=n.world_bounds
  correct=correct and n.get_index()>last and is_same(n.record,row) and n.get_parent()==renderer.actors
  correct=correct and n.visible==screen_rect.intersects(Rect2(view.origin+box.position*view.map_zoom,box.size*view.map_zoom))
  last=n.get_index()
 check(correct,label+": sibling order, authoritative rows and exhaustive culling")

func run():
 root.size=Vector2i(640,400)
 c=CountedCity.new(160,160,42);c.population_enabled=false;c.happiness_enabled=false;c.funds=10000000
 view=View.new();view.city=c;view.map_zoom=1.0
 if exercise():print("E5G_RENDER_COMPLETED steady_private_visits=%d"%steady_visits)
 else:printerr("E5G_RENDER_SETUP_OR_PATH_FAILURE")
 dispose();await process_frame
 print("E5G_RENDER_RESULT checks=%d failures=%d"%[checks,failures]);quit(0 if failures==0 else 1)

func exercise()->bool:
 var road:Dictionary=c.add_road(PackedVector2Array([Vector2(2,40),Vector2(94,40)]),"local",true,4)
 var train:Dictionary=c.public_facilities.place("train-station-01",Vector2(30,33),0,true)
 var metro:Dictionary=c.public_facilities.place("subway-entrance-01",Vector2(85,36.5),0,true)
 if not check(road.ok and train.ok and metro.ok,"real road, rail station and subway entrance admitted"):return false
 # Same 1m curb-gap fixture as test_entrance_accessways.gd, translated +50y.
 var access_road:Dictionary=c.add_road(PackedVector2Array([Vector2(20.5,70),Vector2(20.5,130)]))
 var access_cross:Dictionary=c.add_road(PackedVector2Array([Vector2(20.5,110.75),Vector2(90,110.75)]),"local",true,4)
 var parking_depth:float=c.public_facilities.entries["parking-small-2x4"].depth
 var parking:Dictionary=c.public_facilities.place("parking-small-2x4",Vector2(60,108-parking_depth/2),0,false)
 if not check(access_road.ok and access_cross.ok and parking.ok,"real entrance-paving fixture admitted"):return false
 for y:int in range(8):
  for x:int in range(8):c.buildings.append(lot(1000+y*8+x,8+x*6,68+y*6))
 c.buildings.append(lot(1100,26,80));c.buildings.append(lot(1101,28,78)) # Same far-corner depth.
 c.next_id=1200
 var row:Dictionary=c.buildings[-2]
 c.transit_state.visible=[{"id":"boot-train","kind":"rail","asset_id":"train-loco-01","position":Vector2(30,33)*4,"heading":Vector2.RIGHT,"height_m":0.0}]
 c.enable_simulation_worker()
 var sim=c.simulation
 sim.worker.Suspend() # Boot barrier; does not publish.
 if not check(sim.is_ready() and sim.get_published_tick()==0,"real detached native worker ready at T0"):return false
 root.add_child(view);renderer=view.world_renderer
 c.society_changed.connect(func():signals_seen+=1)
 centre(Vector2(27,81))
 var node=renderer.buildings.get(row.id)
 if not check(node!=null and node.visible and renderer.station_parts.size()==2 and renderer.metro_stations.size()==1 and renderer.transit_cars.has("boot-train"),"T0 retained private/station/metro/train witnesses"):return false
 var boot_train=renderer.transit_cars["boot-train"]
 if not check(not renderer.accessways.is_empty(),"T0 access paving exists"):return false
 var access_before:PackedByteArray=var_to_bytes(renderer.accessways)
 var before:=[renderer.building_sorts,renderer.access_generation,node.position,node.world_bounds,node.get_index(),node.visibility_chunk]
 var source:PackedByteArray=var_to_bytes(c.buildings)
 c.reset_visits()
 if not publish("steady"):return false
 steady_visits=c.visits()
 if not check(var_to_bytes(c.buildings)==source and c.transit_state.visible.is_empty(),"steady publication really has unchanged private rows and changed transit output"):return false
 check(steady_visits==0,"STEADY_PUBLICATION_VISITED_PRIVATE_FOOTPRINTS count=%d"%steady_visits)
 check([renderer.building_sorts,renderer.access_generation,node.position,node.world_bounds,node.get_index(),node.visibility_chunk]==before and is_same(node.record,row),"steady leaves exact retained identity, painter, bounds and access state")
 check(var_to_bytes(renderer.accessways)==access_before,"steady preserves exact nonempty entrance polygons")
 check(not renderer.transit_cars.has("boot-train") and boot_train.is_queued_for_deletion() and renderer.station_parts.size()==2 and renderer.metro_stations.size()==1,"steady still consumes transit and preserves station/metro parts")
 exact_retained("steady")

 # The immutable input for this native publication predates the main-thread edit.
 # It cannot contain the changed body. An empty output list alone is not enough.
 var change_body:=func():
  row.y=101;row.level=2;row.front_direction=Vector2.RIGHT
  sim.note_building(row)
 if not publish("same-ID edit while unchanged result is unpublished",change_body):return false
 check(renderer.buildings[row.id]==node and is_same(node.record,row) and not node.visible and node.world_bounds!=before[3] and node.visibility_chunk!=before[5],"journaled relocation rebinds same sprite and invalidates old chunk")
 centre(Vector2(27,102));check(node.visible,"relocated sprite becomes visible at new camera location")
 exact_retained("same-ID edit")
 if not publish("editor journal catch-up"):return false

 # Worker-only growth: first refresh the main-side zoning edit so the next publication
 # cannot fall back solely because of an unconsumed edit epoch. New lot is not in main memory yet.
 var cells:=PackedVector2Array()
 for parcel:Dictionary in c.zoning_grid.parcels.values():
  if c.parcel_placement_error(parcel.frame,parcel.u,parcel.v,4).is_empty():
   cells=c.Parcels.polygon(parcel.frame,parcel.u,parcel.v,4);break
 if not check(not cells.is_empty(),"valid automatic growth fixture"):return false
 sim.resume()
 var painted:Dictionary=c.paint_zones(cells,"residential")
 if not check(painted.ok and painted.changed==16,"paint one real 4×4 zoned lot"):return false
 var newid:int=c.next_id
 renderer.synchronize()
 if not check(not renderer.buildings.has(newid),"worker growth is absent before publication"):return false
 if not publish("worker growth"):return false
 var grown=c.find_building(newid)
 if not check(not grown.is_empty() and grown.get("automatically_developed",false) and renderer.buildings.has(newid),"true worker-created record acquires a retained node in its publication"):return false
 exact_retained("worker growth")

 sim.resume()
 var demo:Dictionary=c.demolish("building",row.id)
 if not check(demo.ok,"real public demolition removes original row"):return false
 if not publish("removal"):return false
 check(not renderer.buildings.has(row.id) and not node.visible and node.visibility_chunk==null and node.is_queued_for_deletion(),"removal hides immediately and clears retained/chunk membership")
 exact_retained("removal")

 # No publication token exists on a direct edit notification, even with a native facade installed.
 var grow_node=renderer.buildings[newid]
 var old_bounds:Rect2=grow_node.world_bounds
 grown.level+=1
 c.society_changed.emit()
 check(grow_node.world_bounds!=old_bounds,"plain society signal still reconciles an unjournaled fixture edit")
 exact_retained("plain society signal")
 sim.resume()
 var generation:int=renderer.access_generation
 var parking_id:int=parking.record.id
 check(c.public_facilities.remove(parking_id) and renderer.accessways.is_empty() and not renderer.buildings.has(parking_id) and renderer.access_generation==generation+1,"public-lot notification invalidates nonempty access geometry and removes its sprite")

 # Swap to a synchronous model with a reused private ID; old city signals must not be bound.
 sim.shutdown()
 var old=c
 var replacement:=CountedCity.new(160,160,42);replacement.population_enabled=false;replacement.happiness_enabled=false
 replacement.buildings.append(lot(newid,138,138));view.city=replacement
 centre(Vector2(139,139))
 check(renderer.buildings.size()==1 and renderer.station_parts.is_empty() and renderer.metro_stations.is_empty() and is_same(renderer.buildings[newid].record,replacement.buildings[0]),"model swap clears old families and binds reused ID to new authoritative row")
 replacement.reset_visits();old.society_changed.emit()
 check(replacement.visits()==0,"old city is disconnected")
 var legacy_before:Rect2=renderer.buildings[newid].world_bounds
 replacement.buildings[0].level+=1
 replacement.advance_society(float(replacement.config.development_interval_seconds))
 check(renderer.buildings[newid].world_bounds!=legacy_before,"legacy synchronous simulation still performs exhaustive refresh")
 exact_retained("replacement / synchronous")
 return true
