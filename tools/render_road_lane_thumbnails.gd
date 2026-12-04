extends SceneTree
## Render the actual City/RoadGeometry generator in the building-view studio.
const City=preload("res://core/city_model.gd")
const Geometry=preload("res://core/road_geometry.gd")
const Profile=preload("res://core/road_profile.gd")
const ONE_WAY_FLAG:="--one-way"
const CENTER_FLAG:="--center"
const CARD_ORIGIN:=Vector2(50,50)
func _initialize():run.call_deferred()
func paint(stage: Node3D,polygon: PackedVector2Array,color: Color,height: float,unshaded: bool=false):
 var indices:=Geometry2D.triangulate_polygon(polygon)
 var vertices:=PackedVector3Array();var normals:=PackedVector3Array()
 for index in indices:
  var p: Vector2=polygon[index]-CARD_ORIGIN
  vertices.append(Vector3(p.x*4,height,p.y*4));normals.append(Vector3.UP)
 var arrays:=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals
 var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=1;material.cull_mode=BaseMaterial3D.CULL_DISABLED
 if unshaded:material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mesh.surface_set_material(0,material)
 var node:=MeshInstance3D.new();node.mesh=mesh;stage.add_child(node)
func paint_line(stage:Node3D,path:PackedVector2Array,width:float,color:Color,height:float):
 for shape in Geometry.ribbons(path,width,true,true):paint(stage,shape,color,height)

## Vertical faces of the straight deck. The game repeats these strips every 4m.
func deck_face(stage:Node3D,a:Vector2,b:Vector2,top:float,bottom:float,texture:Texture2D):
 var axis:=b-a
 var mesh:=QuadMesh.new();mesh.size=Vector2(axis.length()*4,top-bottom)
 var mat:=StandardMaterial3D.new();mat.albedo_texture=texture;mat.texture_repeat=true
 mat.uv1_scale=Vector3(axis.length(),1,1);mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 var face:=MeshInstance3D.new();face.mesh=mesh;face.material_override=mat
 var mid:=(a.lerp(b,.5)-CARD_ORIGIN)*4
 face.position=Vector3(mid.x,(top+bottom)*.5,mid.y);face.rotation.y=-axis.angle();stage.add_child(face)

func paint_center(stage:Node3D,city,deck:Dictionary,marking_width:float)->int:
 # Ground draw lists contain only the two directed outer carriageways.
 for shape in city.road_pavement:paint(stage,shape,Color("c8cbc3"),0)
 for shape in city.road_asphalt:paint(stage,shape,Color("4c5659"),.015)
 for line in city.road_lane_marks:paint_line(stage,line,marking_width,Color("e8e7dc"),.035)
 for shape in city.road_branch_edge_marks:paint(stage,shape,Color("e4bd5f"),.035)
 for shape in city.road_direction_arrows:paint(stage,shape,Color("e8e7dc"),.04)
 var h:float=deck.heights_m[0]
 for shape in Geometry.asphalt_ribbons(deck):paint(stage,shape,Color("4c5659"),h)
 paint_line(stage,Profile.offset_path(deck.points,Profile.median_offset(deck)),marking_width,Color("e4bd5f"),h+.03)
 for line in Geometry.lane_marks(deck)+Geometry.shoulder_marks(deck):paint_line(stage,line,marking_width,Color("e8e7dc"),h+.035)
 var outer_texture:=load("res://assets/structures/viaduct-side-01/deck_side.png") as Texture2D
 var inner_texture:=load("res://assets/structures/viaduct-side-01/barrier_inner.png") as Texture2D
 var pier_scene:=load("res://assets/structures/viaduct-pier-01/viaduct-pier-01.glb") as PackedScene
 if not outer_texture or not inner_texture or not pier_scene:return 0
 for side:int in [-1,1]:
  var outer:=Profile.offset_path(deck.points,side*deck.width*.5)
  var inner:=Profile.offset_path(deck.points,side*(deck.width*.5-.1))
  deck_face(stage,outer[0],outer[-1],h+1.1,h-2,outer_texture)
  deck_face(stage,inner[-1],inner[0],h+1.1,h,inner_texture)
  paint(stage,PackedVector2Array([outer[0],outer[-1],inner[-1],inner[0]]),Color("ced0c7"),h+1.1)
 var columns:=0
 for station:Dictionary in deck.piers:
  for p:Vector2 in station.positions:
   var pos:=(p-CARD_ORIGIN)*4
   var pier:=pier_scene.instantiate() as Node3D
   pier.position=Vector3(pos.x,0,pos.y);stage.add_child(pier);columns+=1
 return columns

func run():
 var args:=OS.get_cmdline_user_args()
 if not args.is_empty() and not (args.size()==1 and args[0] in [ONE_WAY_FLAG,CENTER_FLAG]):
  printerr("Use no arguments, --one-way, or --center (one family per run).");quit(1);return
 if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_driver_name()!="opengl3":
  printerr("Road thumbnails require a real OpenGL Compatibility viewport.");quit(1);return
 var one_way:=args.has(ONE_WAY_FLAG)
 var center:=args.has(CENTER_FLAG)
 var prefix:="center" if center else ("one-way" if one_way else "local")
 var folder:=ProjectSettings.globalize_path("res://assets/ui/roads")
 if DirAccess.make_dir_recursive_absolute(folder)!=OK:quit(1);return
 var counts:Array=range(1,Profile.ONE_WAY_WIDTHS.size()+1) if one_way else Profile.LOCAL_LANES
 if center:counts=Profile.CENTER_SECTIONS.keys();counts.sort()
 var manifest_path:=folder.path_join("render-manifest.json" if prefix=="local" else prefix+"-render-manifest.json")
 var images:Dictionary={}
 if one_way or center:
  var outputs:=[manifest_path]
  for count in counts:outputs.append(folder.path_join("%s-%d.png"%[prefix,count]))
  for path:String in outputs:
   if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
    printerr("Refusing to overwrite road output: "+path);quit(1);return
 var report:=[]
 for count:int in counts:
  var fraction: float=(count-2)/6.0
  # Approved A: the real isometric road crosses opposite card corners; its ends stay outside the frame.
  var segment_metres:=128.0
  var direction:=Vector2.DOWN
  var points:=PackedVector2Array([CARD_ORIGIN-direction*segment_metres/8,CARD_ORIGIN+direction*segment_metres/8])
  var city:=City.new(100,100)
  var added:=city.add_center_flyover(points,PackedFloat64Array([10,10]),true,count) if center else city.add_road(points,"local",true,count,false,false,1,{},1 if one_way else 0)
  if not added.ok:printerr(str(added));quit(1);return
  var road: Dictionary=city.roads[0]
  var viewport:=SubViewport.new();viewport.size=Vector2i(768,672);viewport.transparent_bg=true;viewport.own_world_3d=true;viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(viewport)
  var stage:=Node3D.new();viewport.add_child(stage)
  # The game's terrain is this unlit world-map polygon (main.gd::_draw), not a stock grass picture.
  paint(stage,PackedVector2Array([Vector2.ZERO,Vector2(city.width,0),Vector2(city.width,city.height),Vector2(0,city.height)]),Color("7e9275"),-.01,true)
  var width:float=road.width
  if center:
   if city.roads.size()!=3 or not Profile.is_center_deck(road):printerr("Missing generated flyover members");quit(1);return
   width+=float(city.roads[1].width)+float(city.roads[2].width)
  var edges:=Profile.asphalt_edges(road)
  # Increasing visible width, with one native card pixel per marking; live road geometry is unchanged.
  var card_width_pixels:=lerpf(22,40,(road.width-1.5)/3.5 if one_way else fraction)
  var marking_width:=maxf(.03,width/card_width_pixels)
  var columns:=0
  var hatch_count:=0
  if center:
   var hatching:=Geometry.center_median_hatching(city.roads,Vector2(city.width,city.height),city.road_pavement)
   for shape in hatching:paint(stage,shape,Color("e8e7dc"),0)
   hatch_count=hatching.size()
   columns=paint_center(stage,city,road,marking_width)
   if columns==0:printerr("Missing studio structure resources or supports");quit(1);return
  else:
   paint_line(stage,road.points,road.width,Color("c8cbc3"),0)
   var asphalt:=Profile.offset_path(road.points,(edges.x+edges.y)*.5)
   paint_line(stage,asphalt,edges.y-edges.x,Color("4c5659"),.015)
   if Profile.has_median(road):paint_line(stage,Profile.offset_path(road.points,Profile.median_offset(road)),maxf(.035,marking_width),Color("e4bd5f"),.03)
   if one_way:
    for line in Geometry.shoulder_marks(road):paint_line(stage,line,marking_width,Color("a0aaa9"),.03)
    for shape in Geometry.direction_arrows(road):paint(stage,shape,Color("e8e7dc"),.04)
   for dash in Geometry.lane_marks(road):paint_line(stage,dash,marking_width,Color("e8e7dc"),.035)
  # Same environment, light and 45deg/30deg orthographic camera as building_views.gd.
  var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_CLEAR_COLOR;environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color("d9e4f0");environment.environment.ambient_light_energy=.75;stage.add_child(environment)
  var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-55,-35,0);light.light_energy=1.1;stage.add_child(light)
  # 45deg/30deg projects the two ground axes at the game's 2:1 isometric angle.
  var camera:=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.keep_aspect=Camera3D.KEEP_HEIGHT;camera.size=width*4*sqrt(.4)*80/card_width_pixels;stage.add_child(camera);camera.position=Vector3(60,60*sqrt(2.0)*tan(PI/6),60);camera.look_at(Vector3.ZERO);camera.v_offset=-camera.size*.18;camera.current=true
  if center:camera.position.y+=float(road.heights_m[0])*.5 # Frame both levels; keep studio angle and name-band offset.
  for i in range(3):viewport.render_target_update_mode=SubViewport.UPDATE_ONCE;await RenderingServer.frame_post_draw
  var image:=viewport.get_texture().get_image()
  if image==null or not image.get_used_rect().has_area():printerr("Road thumbnail viewport returned no image");quit(1);return
  image.resize(256,224,Image.INTERPOLATE_LANCZOS)
  var path:=folder.path_join("%s-%d.png"%[prefix,count])
  images[path]=image
  var entry:={"lanes":count,"size":str(image.get_size()),"actual_generator":"City.add_road + RoadGeometry.ribbons/lane_marks + RoadProfile","studio":"building_views.gd camera angle/light/environment","ground":"main.gd::_draw terrain polygon, unshaded #7e9275","composition":"approved A: bottom-left to top-right; grass on both sides; no trees or parcel grid","camera_size":camera.size,"camera_vertical_offset":camera.v_offset,"native_card_road_width_px":card_width_pixels,"segment_metres":segment_metres,"flat_cut_ends_outside_frame":true,"thumbnail_only_marking_width_cells":marking_width,"separators":Profile.separators(road).size()}
  if one_way:
   entry.merge({"file":path.get_file(),"travel_dir":road.travel_dir,"width_m":road.width*4,"asphalt_edges_cells":[edges.x,edges.y],"has_median":false,"arrow_geometry":"RoadGeometry.direction_arrows"})
  elif center:
   entry.median_hatch_polygons=hatch_count
   entry.actual_generator="City.add_center_flyover + city ground draw lists + RoadGeometry / RoadProfile deck, planned piers"
   entry.merge({"file":path.get_file(),"member_lanes":city.roads.map(func(r):return r.lanes),"member_heights_m":city.roads.map(func(r):return r.heights_m[0]),"member_variants":city.roads.map(func(r):return r.road_variant),"width_m":width*4,"pier_columns":columns,"camera_target_height_m":float(road.heights_m[0])*.5})
  else:entry.major_side=road.major_side
  report.append(entry)
  viewport.queue_free();await process_frame
 for path:String in images:
  if ((one_way or center) and FileAccess.file_exists(path)) or images[path].save_png(path)!=OK:printerr("Could not save fresh road image: "+path);quit(1);return
 if (one_way or center) and FileAccess.file_exists(manifest_path):printerr("Refusing to overwrite road manifest");quit(1);return
 var file:=FileAccess.open(manifest_path,FileAccess.WRITE)
 if file==null or not file.store_string(JSON.stringify(report,"  ")):printerr("Could not write road render manifest");quit(1);return
 file.close()
 print("ROAD_THUMBNAILS_PASS %d actual generated road meshes rendered with building studio"%counts.size());quit()
