extends SceneTree
const Model = preload("res://core/city_model.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)

func _initialize():
	var city = Model.new(2500, 2500)
	check(city.has_method("update_unlock_radius"), "map unlock state")
	if failures == 0: verify(city)
	print("F1_MAP checks=", checks, " failures=", failures)
	quit(int(failures != 0))

func verify(city):
	verify_join(Vector2(1076,1076),1,Model.CityMap.LOCKED)
	verify_join(Vector2(1300,1310),-1,Model.CityMap.WATER)
	var outside := PackedVector2Array([Vector2(1550,1250),Vector2(1570,1250)])
	# The topology exists before map access is enabled, like a prebuilt interchange.
	check(city.add_road(outside).ok, "authored street")
	var selection := PackedVector2Array([Vector2(1549,1242),Vector2(1571,1242),Vector2(1571,1258),Vector2(1549,1258)])
	check(city.zoning_grid.count()>0, "real parcels")
	city.map_id = 1
	city.update_unlock_radius(0)
	check(city.unlock_radius_m == 1000.0, "start")
	check(city.map_error(PackedVector2Array([Vector2(1500,1250)])) == "", "inclusive edge")
	check(city.map_error(PackedVector2Array([Vector2(1450,1450)])) != "", "circle not square")
	check(city.paint_zones(selection, "residential").changed == 0 and city.zone_designations.is_empty(), "locked parcels")
	var path := PackedVector2Array([Vector2(1480,1250),Vector2(1510,1250)])
	var before: int = city.next_road_id
	check(not city.add_road(path,"local",false).ok and not city.add_road(path).ok, "locked street")
	check(not city.add_elevated_road(path,PackedFloat64Array([10,10])).ok, "locked deck")
	check(not city.add_road(PackedVector2Array([Vector2(1499.75,1240),Vector2(1499.75,1260)])).ok, "road width reaches locked land")
	check(city.next_road_id == before, "no rejected edit")
	city.update_unlock_radius(3000)
	check(is_equal_approx(city.unlock_radius_m,1610.0), "growth")
	city.update_unlock_radius(500)
	check(is_equal_approx(city.unlock_radius_m,1610.0), "no shrink")
	check(city.add_road(path,"local",false).ok, "street unlocked")
	check(city.paint_zones(selection, "residential").changed > 0, "existing parcels unlocked")
	city.update_unlock_radius(10000)
	check(not city.map_error(PackedVector2Array([Vector2.ZERO]),true).is_empty(), "corner still locked at 10k")
	city.update_unlock_radius(15000)
	check(is_equal_approx(city.unlock_radius_m,4050.0), "half growth at 15k")
	city.update_unlock_radius(30000)
	check(city.unlock_radius_m == 7100.0, "full radius at 30k")
	check(city.map_error(PackedVector2Array([Vector2.ZERO]),true).is_empty(), "corner unlocked")
	city.update_unlock_radius(31000)
	check(city.unlock_radius_m == 7100.0, "radius capped after 30k")
	check(not city.add_road(PackedVector2Array([Vector2(1000,2350),Vector2(1300,2350)])).ok, "sea")
	var river = Model.new(2500,2500)
	river.map_id = 1
	river.update_unlock_radius(0)
	var crossing := PackedVector2Array([Vector2(1250,1260),Vector2(1250,1400)])
	for point in crossing: check(river.map_error(PackedVector2Array([point])) == "", "dry bank")
	check(not river.add_road(crossing).ok, "crossing between dry endpoints")
	for h in [0,-5,-10]:
		var result: Dictionary = river.add_elevated_road(crossing,PackedFloat64Array([h,h]),"local",false)
		check(not result.ok and result.reason.contains("다리"), "not a bridge: %s" % h)
	check(not river.add_elevated_road(PackedVector2Array([crossing[0],Vector2(1250,1354),crossing[1]]),PackedFloat64Array([0,0,10])).ok, "dry elevated tail does not exempt earlier water")
	var shallow := PackedVector2Array([Vector2(1250,1322),Vector2(1250,1360)])
	check(not river.add_elevated_road(shallow,PackedFloat64Array([0,10]),"local",false).ok, "raised earth fill is not a bridge")
	var bridge := PackedVector2Array([crossing[0],Vector2(1250,1292),Vector2(1250,1368),crossing[1]])
	var built: Dictionary = river.add_elevated_road(bridge,PackedFloat64Array([0,10,10,0]))
	check(built.ok and not river.roads.is_empty(), "raised bridge: " + str(built.get("reason")))
	var resized = Model.new(3000,3000)
	resized.map_id = 1
	resized.update_unlock_radius(0)
	check(resized.map_error(PackedVector2Array([Vector2(1500,1605)])).contains("다리"), "normalized river scales")

func verify_join(corner: Vector2, direction: int, reason: String):
	var first := PackedVector2Array([corner + Vector2(20*direction,0),corner])
	var last := PackedVector2Array([corner,corner + Vector2(0,20*direction)])
	for height_path in [false,true]:
		var city = Model.new(2500,2500)
		city.map_id = 1
		city.update_unlock_radius(0)
		check(city.add_road(last,"local",false,4).ok, "isolated second ribbon fits")
		check(city.add_road(first,"local",true,6).ok, "first ribbon fits")
		var revision: int = city.road_topology_revision
		for commit in [false,true]:
			var result: Dictionary = city.add_elevated_road(last,PackedFloat64Array([0,0]),"local",commit,4) if height_path else city.add_road(last,"local",commit,4)
			check(not result.ok and result.reason == reason, "pavement extends beyond allowed land %s: %s" % [corner,result.reason])
		check(city.road_topology_revision == revision and city.roads.size() == 1, "no partial join")
