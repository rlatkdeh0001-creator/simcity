extends SceneTree

const City = preload("res://core/city_model.gd")
const CENTER := Vector2(1250, 1250)
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL F1 facilities: ", label)
	return ok

func official():
	var city = City.new(2500, 2500)
	city.map_id = 1
	city.unlock_radius_m = 1000.0
	return city

func _initialize() -> void:
	utilities()
	public_lots()
	tracks()
	print("F1_FACILITIES checks=", checks, " failures=", failures)
	quit(1 if failures else 0)

func utilities() -> void:
	var city = official()
	var origin := CENTER * 4.0
	var outside := origin + Vector2(1004, 0)
	check(city.power.add_plant(outside) == -1, "locked plant")
	check(city.water.add_facility(outside, "sewage") == -1, "locked sewage facility")
	check(city.power.add_plant(origin) == 1, "central plant, no skipped ID")
	check(city.water.add_facility(origin, "water") == 1, "central pump, no skipped ID")
	var detour := PackedVector2Array([origin, outside, origin + Vector2(960, 0)])
	for commit in [false, true]:
		check(not city.power.add_wire(detour, commit).ok, "wire intermediate point locked")
		check(not city.water.add_pipe(detour, commit).ok, "paired pipe intermediate point locked")
	check(city.power.wires.is_empty() and city.water.geometry.wires.is_empty(), "no partial utility edits")
	var edge := PackedVector2Array([origin, origin + Vector2(1000, 0)])
	check(city.power.add_wire(edge).ok and city.water.add_pipe(edge).ok, "inclusive radius in metres")
	city.unlock_radius_m = 1200.0
	check(city.power.add_wire(detour).ok and city.water.add_pipe(detour).ok, "live radius expansion")
	var legacy = City.new(100, 100)
	var connection := PackedVector2Array([Vector2(0, 200), Vector2(100, 200)])
	check(legacy.power.add_wire(connection).ok and legacy.water.add_pipe(connection).ok, "legacy boundary ports")

func public_lots() -> void:
	var city = City.new(2500, 2500)
	city.funds = 1000000
	var street := PackedVector2Array([Vector2(1450, 1250), Vector2(1550, 1250)])
	if not check(city.add_road(street, "local", true, 4).ok, "prebuilt frontage"): return
	var sites := {"power-wind": Vector2(1499, 1245), "subway-entrance-01": Vector2(1497, 1246.5),
		"bus-stop-01": Vector2(1505, 1247.8125), "train-station-01": Vector2(1498, 1243)}
	for id: String in sites:
		check(city.public_facilities.preview(id, sites[id], 0, true).ok, id + " otherwise legal")
	var funds: int = city.funds
	city.map_id = 1
	city.unlock_radius_m = 1000.0
	for id: String in sites:
		var preview: Dictionary = city.public_facilities.preview(id, sites[id], 0, true)
		check(not preview.ok and preview.reason == City.CityMap.LOCKED, id + " footprint or internal track locked")
		check(not city.public_facilities.place(id, sites[id], 0, true).ok, id + " commit rejected")
	check(city.funds == funds and city.public_facilities.lots.is_empty() and city.power.plants.is_empty() and city.transit_routes.is_empty(), "rejection is atomic")
	city.unlock_radius_m = 1200.0
	check(city.public_facilities.place("subway-entrance-01", sites["subway-entrance-01"], 0, true).ok, "station and platform unlocked together")

func tracks() -> void:
	var bend := PackedVector2Array([Vector2(1497.505,1242), Vector2(1498.505,1250), Vector2(1497.505,1258)])
	var end := PackedVector2Array([Vector2(1467.75,1250), Vector2(1499.75,1250)])
	var border = official()
	for commit in [false,true]:
		var tunnel: Dictionary = border.add_transit_route(bend, "metro", commit)
		check(not tunnel.ok and tunnel.reason == City.CityMap.LOCKED, "outer corner of joined metro extends beyond radius")
	check(border.transit_routes.is_empty(), "no partial metro at locked bend")
	for commit in [false,true]:
		check(border.add_transit_route(end, "rail", commit).ok, "flat rail end fits without a round road cap")
	var city = official()
	var river := PackedVector2Array([Vector2(1250, 1260), Vector2(1250, 1400)])
	var link := PackedVector2Array([river[0], Vector2(1250, 1280), river[1]])
	check(not city.add_external_link("rail", link, false).ok, "multi-segment ground rail cannot cross water")
	var bridge := PackedFloat64Array([10, 10])
	var edge := PackedVector2Array([Vector2(1499.5, 1240), Vector2(1499.5, 1260)])
	for commit in [false, true]:
		var crossing: Dictionary = city.add_transit_route(river, "rail", commit)
		check(not crossing.ok and crossing.reason == City.CityMap.WATER, "dry rail endpoints across water")
		check(not city.add_transit_route(edge, "rail", commit).ok, "ground track width reaches locked land")
		check(not city.add_transit_route(edge, "rail", commit, bridge).ok, "bridge width reaches locked land")
		check(not city.add_transit_route(edge, "metro", commit).ok, "metro width reaches locked land")
	var mixed := PackedVector2Array([river[0], Vector2(1250, 1360), Vector2(1250, 1440)])
	var plan: Dictionary = city.add_transit_route(mixed, "rail", false, PackedFloat64Array([0, 0, 10]))
	check(not plan.ok and plan.reason == City.CityMap.WATER, "raised tail cannot exempt a ground crossing")
	var low := PackedVector2Array([Vector2(1250,1320),river[1]])
	var low_plan: Dictionary = city.add_transit_route(low, "rail", false, PackedFloat64Array([0,10]))
	check(not low_plan.ok and low_plan.reason == City.CityMap.WATER, "rail retaining wall is not a bridge")
	check(city.transit_routes.is_empty() and city.next_transit_route_id == 1, "rejected tracks consume no ID")
	check(city.add_transit_route(river, "rail", false, bridge).ok, "elevated crossing allowed")
	check(city.add_transit_route(river, "metro", false).ok, "underground metro allowed")
	var dry := PackedVector2Array([CENTER, CENTER + Vector2(20, 0)])
	var track: Dictionary = city.add_transit_route(dry)
	if not check(track.ok, "dry ground track"): return
	check(not city.update_transit_route(track.route.id, river).ok, "cannot move ground rails into water")
	check(city.get_transit_route(track.route.id).points == dry, "rejected move leaves original track")
