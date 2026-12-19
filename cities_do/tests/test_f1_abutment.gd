extends "res://tests/test_f1_screen.gd"
## The deck can have valid asphalt commands but still be covered by the fill's end wall.
const Profile = preload("res://core/road_profile.gd")

# The exposed end facing the camera still closes the fill under the deck.
func check_end_faces(road:Dictionary,center:Vector2):
	var renderer=game.world_renderer.elevated
	var wall:=renderer.texture("retaining-wall-01/wall.png") as Texture2D
	var exposed:=0
	for piece in renderer.decks:
		if not piece.road.source_ids.has(road.parcel_id):continue
		for c in piece.commands:
			if c.get("texture")!=wall:continue
			var a:Vector2=c.polygon[0]
			var b:Vector2=c.polygon[1]
			if a.distance_to(b)<game.tile.x*road.width:continue # Longitudinal sides are 4m or shorter.
			exposed+=1
			check((a+b)/2==renderer.project(center-Vector2(12.5,0),5),"only the west fill has a visible end")
	check(exposed==1,"retain the outward wall under the deck")

func run():
	if DisplayServer.get_name()=="headless":quit(1);return
	root.size=Vector2i(1920,1080)
	game=load("res://new_game.tscn").instantiate() # F7a: start scene is the main menu; 새 도시 = new_game.tscn
	game.paused=true
	root.add_child(game);current_scene=game
	await settle()
	game.city.update_unlock_radius(30000)
	var seen:=0
	for road:Dictionary in game.city.roads:
		if road.kind=="local":print("LOCAL ",road.parcel_id," ",road.points," heights=",road.heights_m)
		if road.kind!="highway" or not Height.raised(road):continue
		print("SOURCE id=",road.parcel_id," ",road.points," heights=",road.heights_m)
		seen+=1
		var center:Vector2=(road.points[0]+road.points[-1])/2
		check_end_faces(road,center)
		focus(center,1.65)
		var image:=await frame("")
		for sign_x in [-1,1]:
			var toe:Vector2=road.points[0 if sign_x<0 else -1]
			check(toe==center+Vector2(sign_x*21,0),"84m from center to ground")
			var seam:=toe-Vector2(sign_x*8.5,0)
			check(is_equal_approx(Height.height_at(road,seam),5.0),"5m transition "+str(seam))
			var sample:=seam+Vector2(sign_x*0.5,0)
			var pixels:=[]
			for direction in [-1,1]:
				for lane in [0,1]:
					var point:=sample+Vector2(0,direction*Profile.lane_center_metres(road,direction,lane)/4)
					var at:=Vector2i(game.screen(point)-Vector2(0,metre()*game.map_zoom*Height.height_at(road,point)))
					var pixel:=image.get_pixelv(at)
					pixels.append(pixel.to_html(false))
					check(near_color(pixel,Color("4c5659")),"asphalt on road %s at %s pixel %s"%[road.parcel_id,point,at])
			print("ABUT id=",road.parcel_id," seam=",seam," sample=",sample," lanes=",pixels)
		if center.x!=1250:
			for dy in [-10,10]:
				var at:=center+Vector2(0,dy)
				var props=game.world_renderer.street_props
				var lamps:Array=props.poles.filter(func(p):return p.data.kind=="ped-signal-01" and p.data.point.distance_to(at*4)<20 and p.sprite.texture!=null and p.sprite.is_visible_in_tree())
				print("SIGNAL ",at," poles=",lamps.size())
				check(not lamps.is_empty(),"signal sprites at "+str(at))
	check(seen==3,"both diamonds and the trumpet")
	print("F1_ABUTMENT checks=",checks," failures=",failures)
	quit(int(failures!=0))
