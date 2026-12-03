extends "res://capture.gd"
## From the repository: godot --path docs/concepts/central-station-8-track/review
## --script <absolute path to this review.gd>. Only produces two unit previews + one plate.
const CAB='train-express-cab-01'
const CAR='train-express-car-01'
const SOURCE='assets/vehicle-fleet/'
var singles:Dictionary={}

func end_section(unit:Node3D,plane:float)->Dictionary:
	# Compare world-space collars after engine vertex compression and rotation.
	var ring:Dictionary={}
	for m in unit.find_children('*','MeshInstance3D',true,false):
		for s in m.mesh.get_surface_count():
			for v in m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p:Vector3=m.global_transform*v
				if absf(p.x-plane)<.0001:ring[Vector2(p.z,p.y)]=true
	return ring

func rings_meet(a:Dictionary,b:Dictionary)->bool:
	if a.size()!=26 or b.size()!=26:return false
	var remaining:=b.keys()
	for u:Vector2 in a:
		var found:=-1
		for j in remaining.size():
			# The 2.46 m collar's 16-bit quantization step is ~0.038 mm.
			if u.distance_to(remaining[j])<.00005:found=j;break
		if found<0:return false
		remaining.remove_at(found)
	return remaining.is_empty()

func point(unit:Node3D,key:String)->Vector3:
	var n:=unit.find_child(key,true,false) as Node3D
	if n==null:check(false,'Missing '+key);return Vector3.INF
	return n.global_position

func assemble(units:Dictionary)->Node3D:
	var group:=Node3D.new();root.add_child(group);var cars:Array[Node3D]=[];var next_x:=-15.0
	for id in [CAB,CAR]:
		var n:Node3D=units[id];root.add_child(n);var b:=bounds(n);var length:=5.5 if id==CAB else 4.75
		check(b.size.distance_to(Vector3(3.0,3.4,length))<.0001 and b.position.distance_to(Vector3(-1.5,0,-length/2))<.0001,'Centred local envelope '+id)
		check(n.find_children('*','MeshInstance3D',true,false).size()==1,'One source unit '+id)
		var spec=JSON.parse_string(FileAccess.get_file_as_string(repo.path_join(SOURCE+id+'/spec.json')))
		var names=['Rear'] if id==CAB else ['Front','Rear']
		for i in names.size():
			for field in ['Anchor','Contact']:
				var p=spec['coupler_anchors_blender' if field=='Anchor' else 'coupler_contact_heads_blender'][i]
				check(point(n,'Coupler'+field+names[i]).distance_to(Vector3(p[0],p[2],-p[1]))<.0001,'GLB socket matches spec '+field+str(names[i]))
		if id==CAB:check(not n.find_child('CouplerContactFront',true,false),'Nose is not a coupling end')
		root.remove_child(n)
	for i in 6:
		var id:=CAB if i in [0,5] else CAR;var n:Node3D=units[id].duplicate();group.add_child(n)
		# Godot +Z is the cab nose. First nose faces left, last uses the same unit flipped.
		n.rotation_degrees.y=90 if i==5 else -90
		var length:=5.5 if id==CAB else 4.75;n.position.x=next_x+length/2;next_x+=length;cars.append(n)
		if i>0:
			var a:=cars[i-1];var b:=bounds(n);var prev:=bounds(a)
			var side:='Rear' if i==5 else 'Front'
			check(point(a,'CouplerContactRear').distance_to(point(n,'CouplerContact'+side))<.0001,'Head contact '+str(i))
			check(absf(point(a,'CouplerAnchorRear').distance_to(point(n,'CouplerAnchor'+side))-.19)<.0001,'Body separation taken up by 2 collars '+str(i))
			check(absf(b.position.x-prev.end.x)<.0001,'No open seam or penetration '+str(i))
			var ring:=end_section(a,prev.end.x);var peer:=end_section(n,b.position.x)
			check(rings_meet(ring,peer),'Mating cross sections '+str(i))
	var env:=bounds(group)
	check(absf(env.position.x+15)<.0001 and absf(env.end.x-15)<.0001,'30.00 m assembled')
	check((cars[0].basis*Vector3.BACK).dot(Vector3.LEFT)>.999 and (cars[5].basis*Vector3.BACK).dot(Vector3.RIGHT)>.999,'Outward noses')
	return group

func camera_for(group:Node3D,dims:Vector2i,dir:Vector3,span:float,aim:Vector3)->Camera3D:
	var vp:=SubViewport.new();vp.size=dims;vp.own_world_3d=true;vp.transparent_bg=true;vp.msaa_3d=Viewport.MSAA_4X;vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS;board.add_child(vp);vp.add_child(group)
	var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color('faf7ed');env.ambient_light_energy=.48
	var we:=WorldEnvironment.new();we.environment=env;vp.add_child(we)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-55,-28,0);sun.light_energy=.73;sun.shadow_enabled=true;vp.add_child(sun)
	var cam:=Camera3D.new();vp.add_child(cam);cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.keep_aspect=Camera3D.KEEP_HEIGHT;cam.size=span;cam.position=aim+dir.normalized()*75;cam.look_at(aim,Vector3.UP);cam.current=true;return cam

func panel(cam:Camera3D,at:Vector2):
	var vp:=cam.get_viewport();var t:=TextureRect.new();t.texture=vp.get_texture();t.position=at;t.size=vp.size;t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;sheet.add_child(t)

func run():
	var here:=ProjectSettings.globalize_path('res://');repo=here.path_join('../../../..').simplify_path();var units:Dictionary={}
	for id in [CAB,CAR]:
		units[id]=load_glb(SOURCE+id+'/vehicle.glb');if units[id]==null:quit(1);return
	var group:=assemble(units)
	if failed:
		for unit in units.values():unit.free()
		group.free();quit(2);return
	var side:Node3D=group.duplicate();root.remove_child(group)
	board=SubViewport.new();board.size=Vector2i(1600,820);board.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(board);sheet=Control.new();board.add_child(sheet)
	sans.font_names=PackedStringArray(['Malgun Gothic']);bold.font_names=sans.font_names;bold.font_weight=700;mono.font_names=PackedStringArray(['Consolas'])
	for id in units:
		var cam:=camera_for(units[id],Vector2i(430,245),Vector3(.7071,.57735,.7071),6.8,Vector3(0,1.8,0));singles[id]=cam.get_viewport()
	rect(0,0,1600,820,Color('eeefe8'));rect(42,25,35,4,Color('b4784d'));lab(89,13,'CITIES_DO   /   ROLLING STOCK     06',18,muted,mono)
	lab(40,47,'급행열차  |  양끝 운전실 6량 편성',43,ink,bold);lab(43,116,'차량별 원본 두 종류를 연결한 모습  ·  마지막 운전실만 180° 회전',20,tone,sans)
	lab(1364,52,'30.00 m',39,ink,bold);rect(38,167,1524,355,Color('faf9f4'));rect(38,535,1524,225,Color('faf9f4'))
	lab(60,179,'01   /   조립 전경',20,tone,bold);lab(60,542,'02   /   측면과 이음매 5곳',20,tone,bold)
	panel(camera_for(group,Vector2i(1470,293),Vector3(-.45,.61,1.55),7.7,Vector3(0,1.5,0)),Vector2(60,215))
	var origin:=Vector2(59,589);var cam:=camera_for(side,Vector2i(1470,148),Vector3(0,0,1),3.9,Vector3(0,1.68,0));panel(cam,origin)
	var x:=-15.0
	for l in [5.5,4.75,4.75,4.75,4.75,5.5]:
		x+=l;if x>=15:break
		var px:float=origin.x+cam.unproject_position(Vector3(x,0,0)).x;rect(px-1,729,2,17,Color('b4784d'))
	lab(42,771,'운전실차  5.50 m × 2     +     객차  4.75 m × 4',22,ink,bold);lab(1160,774,'접촉면 간격  0.000 m',20,tone,sans)
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	for id in singles:
		var img:Image=singles[id].get_texture().get_image();var file:=repo.path_join(SOURCE+str(id)+'/preview.png')
		if img==null or img.get_size()!=Vector2i(430,245):quit(3);return
		var occupied:=img.get_used_rect()
		if not occupied.has_area() or not Rect2i(8,8,414,229).encloses(occupied) or img.save_png(file)!=OK:push_error('Unit preview framing '+id);quit(3);return
	var img:=board.get_texture().get_image();var file:=repo.path_join(SOURCE+CAB+'/consist-preview.png')
	if img==null or img.get_size()!=board.size or img.save_png(file)!=OK:quit(3);return
	print('PASS ',checks,' source/consist checks; five matching collar profiles, no interpenetration; 30 m. ',file);quit()
