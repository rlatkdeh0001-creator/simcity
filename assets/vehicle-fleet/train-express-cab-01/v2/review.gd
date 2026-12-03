extends "../review.gd"
## Same standalone review project as ../review.gd. Writes only v2 previews.
const REV=SOURCE+CAB+'/v2/'

func sheet_init(dims:Vector2i):
	board=SubViewport.new();board.size=dims;board.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(board)
	sheet=Control.new();board.add_child(sheet)

func nose_dims(n:Node3D)->Vector2:
	# Godot forward +Z. First full-height centre point marks the roof shoulder.
	var tip:=-INF;var nose_z:=-INF;var shoulder:=-INF;var pts:=PackedVector3Array()
	for m in n.find_children('*','MeshInstance3D',true,false):
		for k in m.mesh.get_surface_count():
			for v in m.mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]:
				var p:Vector3=m.global_transform*v;pts.append(p);nose_z=maxf(nose_z,p.z)
	for p in pts:
		if absf(p.z-nose_z)<.0002:tip=maxf(tip,p.y)
		if absf(p.y-3.4)<.0002:shoulder=maxf(shoulder,p.z)
	return Vector2(nose_z-shoulder,tip)

func run():
	var here:=ProjectSettings.globalize_path('res://');repo=here.path_join('../../../..').simplify_path()
	var old:=load_glb(SOURCE+CAB+'/vehicle.glb');var cab:=load_glb(REV+'vehicle.glb');var car:=load_glb(SOURCE+CAR+'/vehicle.glb')
	if not old or not cab or not car:quit(1);return
	root.add_child(old);root.add_child(cab);var before:=nose_dims(old);var after:=nose_dims(cab);root.remove_child(old);root.remove_child(cab)
	check(before.distance_to(Vector2(2.60,.96))<.001 and after.distance_to(Vector2(2.42,1.36))<.001,'Side profile GLB measurements')
	var units:Dictionary={};units[CAB]=cab;units[CAR]=car;var train:=assemble(units);car.free();root.remove_child(train)
	if failed:quit(2);return
	sans.font_names=PackedStringArray(['Malgun Gothic']);bold.font_names=sans.font_names;bold.font_weight=700;mono.font_names=PackedStringArray(['Consolas'])
	sheet_init(Vector2i(1560,790));var comp:=board
	rect(0,0,1560,790,Color('eeefe8'));rect(44,27,34,4,Color('b4784d'));lab(91,14,'CITIES_DO   /   CAB PROFILE STUDY',18,muted,mono)
	lab(42,48,'운전실 코  |  측면 비교',44,ink,bold);lab(46,119,'같은 축척과 레일 높이에서 본 운전실차  ·  두 차량 모두 길이 5.50 m',21,tone,sans)
	var unit:SubViewport=camera_for(cab.duplicate(),Vector2i(430,245),Vector3(.7071,.57735,.7071),6.8,Vector3(0,1.8,0)).get_viewport()
	for i in 2:
		var n:Node3D=[old,cab][i];var x:=40+i*748;rect(x,180,730,555,Color('faf9f4'))
		lab(x+25,196,['01   /   수정 전','02   /   수정 후'][i],24,tone,bold)
		n.rotation_degrees.y=-90;var pos:=Vector2(x+12,258);var cam:=camera_for(n,Vector2i(706,387),Vector3(0,0,1),3.92,Vector3(0,1.70,0));panel(cam,pos)
		var zero:=pos+cam.unproject_position(Vector3(0,0,0));rect(x+64,zero.y,602,1,Color('a5b1a6'))
		var dim:Vector2=[before,after][i];lab(x+31,673,'코 길이  %.2f m       코끝 상단  %.2f m'%[dim.x,dim.y],23,ink,bold)
	lab(43,748,'코 길이: 앞면에서 지붕 최고점이 시작되는 곳까지     /     코끝 상단 높이: 레일 윗면 기준',18,muted,sans)
	sheet_init(Vector2i(1600,760));var consist:=board
	rect(0,0,1600,760,Color('eeefe8'));rect(42,25,35,4,Color('b4784d'));lab(89,13,'CITIES_DO   /   ROLLING STOCK     06',18,muted,mono)
	lab(40,47,'급행열차  |  운전실 v2 편성',43,ink,bold);lab(42,119,'운전실차 2량과 기존 객차 4량  ·  뒤쪽 운전실은 180° 회전',21,tone,sans);lab(1360,51,'30.00 m',39,ink,bold)
	rect(38,174,1524,511,Color('faf9f4'));var profile:Node3D=train.duplicate()
	panel(camera_for(train,Vector2i(1470,292),Vector3(-.45,.61,1.55),7.7,Vector3(0,1.5,0)),Vector2(60,185))
	panel(camera_for(profile,Vector2i(1470,174),Vector3(0,0,1),4.3,Vector3(0,1.68,0)),Vector2(60,491))
	lab(42,704,'운전실차  5.50 m × 2     +     객차  4.75 m × 4',22,ink,bold);lab(1128,707,'양끝 운전실  ·  이음매 5곳',19,tone,sans)
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	for item in [[unit,'preview.png'],[comp,'nose-side-by-side.png'],[consist,'consist-preview.png']]:
		var vp:SubViewport=item[0];var img:=vp.get_texture().get_image()
		if img==null or img.get_size()!=vp.size or img.save_png(repo.path_join(REV+item[1]))!=OK:quit(3);return
	print('PASS ',checks,' engine checks. Old and new nose (length, top): ',before,' -> ',after,'; 3 native previews.');quit(0)
