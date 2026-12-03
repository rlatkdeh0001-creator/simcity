extends "../v2/review.gd"
## Isolated review project and camera/light functions shared with the v2 capture.
const CURRENT=SOURCE+CAB+'/v3/'

func run():
	var here:=ProjectSettings.globalize_path('res://');repo=here.path_join('../../../..').simplify_path()
	var old:=load_glb(REV+'vehicle.glb');var cab:=load_glb(CURRENT+'vehicle.glb');var car:=load_glb(SOURCE+CAR+'/vehicle.glb')
	if not old or not cab or not car:quit(1);return
	root.add_child(old);root.add_child(cab);var before:=nose_dims(old);var after:=nose_dims(cab);root.remove_child(old);root.remove_child(cab)
	check(before.distance_to(after)<.001 and after.distance_to(Vector2(2.42,1.36))<.001,'Approved nose profile dimensions')
	var units:Dictionary={};units[CAB]=cab;units[CAR]=car;var train:=assemble(units);car.free();root.remove_child(train)
	if failed:quit(2);return
	var spec=JSON.parse_string(FileAccess.get_file_as_string(repo.path_join(CURRENT+'spec.json')));var w=spec.windscreen
	sans.font_names=PackedStringArray(['Malgun Gothic']);bold.font_names=sans.font_names;bold.font_weight=700;mono.font_names=PackedStringArray(['Consolas'])
	sheet_init(Vector2i(1500,1110));var comp:=board
	rect(0,0,1500,1110,Color('eeefe8'));rect(40,25,32,4,Color('b4784d'));lab(85,12,'CITIES_DO   /   CAB GLAZING',18,muted,mono)
	lab(38,46,'운전실 앞창',44,ink,bold);lab(40,115,'같은 코 윤곽에서 비교한 기존 앞창과 한 장으로 확대한 앞창',21,tone,sans)
	var unit:SubViewport=camera_for(cab.duplicate(),Vector2i(430,245),Vector3(.7071,.57735,.7071),6.8,Vector3(0,1.8,0)).get_viewport()
	for i in 2:
		var x:=40+720*i;rect(x,175,700,834,Color('faf9f4'));lab(x+25,189,['수정 전   /   v2','수정 후   /   v3'][i],26,ink,bold)
		var n:Node3D=[old,cab][i];var side:Node3D=n.duplicate();side.rotation_degrees.y=-90
		lab(x+25,250,'01    측면',19,muted,bold);panel(camera_for(side,Vector2i(650,257),Vector3(0,0,1),3.96,Vector3(0,1.7,0)),Vector2(x+25,284))
		rect(x+25,557,650,1,Color('ccd3ca'));lab(x+25,577,'02    앞 45°',19,muted,bold)
		panel(camera_for(n,Vector2i(650,365),Vector3(.7071,.52,.7071),6.05,Vector3(0,1.7,0)),Vector2(x+25,617))
	lab(41,1037,'앞창 중앙 경사 길이  %.2f m    /    폭  %.2f–%.2f m'%[w.centreline_length_m,w.bottom_top_width_m[0],w.bottom_top_width_m[1]],22,ink,bold)
	lab(975,1041,'코 길이 2.42 m   ·   차량 길이 5.50 m 유지',19,tone,sans)
	sheet_init(Vector2i(1600,760));var consist:=board
	rect(0,0,1600,760,Color('eeefe8'));rect(42,25,35,4,Color('b4784d'));lab(89,13,'CITIES_DO   /   ROLLING STOCK     06',18,muted,mono)
	lab(40,47,'급행열차  |  운전실 v3 편성',43,ink,bold);lab(42,119,'운전실차 2량과 기존 객차 4량  ·  뒤쪽 운전실은 180° 회전',21,tone,sans);lab(1360,51,'30.00 m',39,ink,bold)
	rect(38,174,1524,511,Color('faf9f4'));var profile:Node3D=train.duplicate()
	panel(camera_for(train,Vector2i(1470,292),Vector3(-.45,.61,1.55),7.7,Vector3(0,1.5,0)),Vector2(60,185))
	panel(camera_for(profile,Vector2i(1470,174),Vector3(0,0,1),4.3,Vector3(0,1.68,0)),Vector2(60,491))
	lab(42,704,'운전실차  5.50 m × 2     +     객차  4.75 m × 4',22,ink,bold);lab(1128,707,'양끝 운전실  ·  이음매 5곳',19,tone,sans)
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	for item in [[unit,'preview.png'],[comp,'windscreen-comparison.png'],[consist,'consist-preview.png']]:
		var vp:SubViewport=item[0];var img:=vp.get_texture().get_image()
		if img==null or img.get_size()!=vp.size or img.save_png(repo.path_join(CURRENT+item[1]))!=OK:quit(3);return
	print('PASS ',checks,' current GLB and actual assembled consist; preserved noses ',before,' / ',after);quit()
