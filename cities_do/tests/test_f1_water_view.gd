extends "res://tests/test_f1_screen.gd"

func pixel(image: Image, point: Vector2) -> Color:
	return image.get_pixelv(Vector2i(game.screen(point)))

func run():
	root.size = Vector2i(1920,1080)
	game = load("res://new_game.tscn").instantiate() # F7a: start scene is the main menu; 새 도시 = new_game.tscn
	game.paused = true
	root.add_child(game); current_scene = game
	await settle()
	game.city.update_unlock_radius(30000)
	var layer = game.world_renderer.map_water
	check(layer.boundary.size()==2,"two uninterrupted banks from river to sea")
	for path in layer.boundary:
		var transition := 0.0
		for j in range(1,path.size()):
			var prev:Array = path[j-1]
			var next:Array = path[j]
			check(not layer.outer(prev[0],next[0]),"no bank along map edge")
			if prev[2]!=next[2]: transition+=prev[0].distance_to(next[0])
		check(transition>=7.99 and transition<10,"32 m river/coast crossfade, plus at most two sample intervals: "+str(transition))
	var banks := preload("res://core/city_map.gd").water_polygons(Vector2(2500,2500))
	for i in [0,1]:
		var a: Vector2 = banks[i][11 if i==0 else 6]
		var b: Vector2 = banks[i][12 if i==0 else 7]
		var mid := (a+b)/2
		var normal := (b-a).rotated(PI/2).normalized()
		focus(mid,1.5)
		var image := await frame("")
		var sand := pixel(image,mid+normal*(.35 if i==0 else 2.0))
		var sample := mid+normal*7
		var shallow := pixel(image,sample)
		var repeating := pixel(image,sample+Vector2(16,0))
		print("WATER ",i," ",sand," ",shallow," ",repeating)
		check(sand.r>sand.b+.07 and sand.r>.6,"sandy waterline")
		check(shallow.b>shallow.g and shallow.g>shallow.r and near_color(repeating,shallow),"64 m world-aligned shallow period")
		var shades := {}
		for j in 32: shades[pixel(image,sample+Vector2(j*.25,0)).to_html()] = true
		check(shades.size()>3,"visible shallow ripples")
		if i==1:
			var blend := pixel(image,mid+normal*16)
			var deep := pixel(image,mid+normal*26)
			check(deep.g < blend.g and blend.g < shallow.g,"deep transition")
			focus(mid,.15)
			var far := await frame("")
			check(near_color(pixel(far,mid+normal*35),Color("34718a")),"deep mean at minimum zoom")
			check(near_color(pixel(far,mid+normal*6),Color("438698")),"shallow mean at minimum zoom")
			focus(mid,1)
			game.transit_view.underground=true; game.transit_view.sync_visibility()
			var muted := await frame("")
			check(pixel(muted,sample).s < shallow.s*.6,"underground muted water")
			game.transit_view.underground=false; game.transit_view.sync_visibility()
		else:
			var side := (b-a).normalized()*2
			var lots:Array = game.city.public_facilities.lots
			var renderer = game.world_renderer
			for kind in ["water","sewage"]:
				var lot := PackedVector2Array([mid-side,mid+side,mid+side-normal*4,mid-side-normal*4])
				renderer.map_water.sync(renderer,[{"engine":kind,"polygon":lot}])
				var suppressed := await frame("")
				check(pixel(suppressed,mid+normal*.35).b>.5 and pixel(suppressed,mid+normal*.35).r<.4,"quay interrupts ribbon")
				check(pixel(suppressed,mid+side*2+normal*.35).r>.6,"sand beyond quay")
				renderer.map_water.sync(renderer,lots)

	focus(Vector2(2200,2100),.5)
	var mouth := await frame("")
	for y in range(2060,2140,2):
		var color := pixel(mouth,Vector2(2200,y))
		check(color.b>color.g and color.g>color.r,"open estuary "+str(y))
	print("F1_WATER_VIEW checks=",checks," failures=",failures)
	quit(int(failures!=0))
