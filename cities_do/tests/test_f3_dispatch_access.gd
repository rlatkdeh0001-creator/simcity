extends "res://tests/test_f3_dispatch.gd"

func _initialize():
	Dispatch = load(SCRIPT)
	opposite_curbs()
	upstream_cut()
	super._initialize()

func district(asset: String, x: float):
	var city = Model.new(160, 100, 791)
	city.evaluate_milestones(100000)
	city.funds = 2000000
	check(city.add_road(PackedVector2Array([Vector2(5, 50.5), Vector2(150, 50.5)])).ok, "isolated two-way road")
	check(city.add_building(32, 47).ok, "home on north side")
	var depth: float = city.public_facilities.entries[asset].depth
	check(city.public_facilities.place(asset, Vector2(x, 52 + depth / 2), 0, true).ok, "south-side " + asset)
	return city

func opposite_curbs():
	var city = district("medical-clinic", 33)
	if city.public_facilities.lots.is_empty() or city.buildings.is_empty(): return
	var lot: Dictionary = city.public_facilities.lots[0]
	var home: Dictionary = city.buildings[0]
	check(lot.position.x == 33 and lot.front_direction == -home.front_direction, "opposite doors at same road offset")
	var dispatch = Dispatch.new()
	var fleet := {}
	check(dispatch.start(city, fleet, 7, "illness", lot, home), "ambulance can cross without a circuit")
	if fleet.is_empty(): return
	check(dispatch.advance(city, fleet, 1.0).is_empty() and fleet.has(7), "crossing takes time")
	if fleet.is_empty(): return
	var saved: Dictionary = bytes_to_var(var_to_bytes(fleet))
	var broken := saved.duplicate(true)
	broken[7].leg.curb_only = "yes"
	check(not Dispatch.valid(broken), "reject malformed curb crossing flag")
	broken = saved.duplicate(true)
	broken[7].leg.junctions = {-1: 0}
	check(not Dispatch.valid(broken), "reject junction outside the route")
	broken = saved.duplicate(true)
	broken[7].leg.distance += 1.0
	check(not Dispatch.valid(broken), "reject mismatched curb crossing length")
	check(Dispatch.valid(saved) and saved[7].position.is_equal_approx(Vector2(132, 205)), "valid mid-crossing save at curb speed")
	var fresh = Dispatch.new()
	check(fresh.advance(city, saved, 3.1) == [{"id": 7, "phase": "scene"}], "pickup at opposite curb")
	check(saved.has(7) and saved[7].returning and Dispatch.valid(saved), "valid return leg")
	check(fresh.advance(city, saved, 4.0) == [{"id": 7, "phase": "returned", "lot_id": lot.id}] and saved.is_empty(), "return across same street exactly once")

func upstream_cut():
	var city = district("fire-station", 76)
	if city.public_facilities.lots.is_empty() or city.buildings.is_empty(): return
	var lot: Dictionary = city.public_facilities.lots[0]
	var home: Dictionary = city.buildings[0]
	var original: int = lot.front_road_id
	check(city.demolish_road_unit(original, Vector2(18, 50.5)).ok, "cut before both doors")
	var live: int = home.front_road_id
	check(live >= 0 and live != original and lot.front_road_id == original, "only home rebound after split")
	var dispatch = Dispatch.new()
	var fleet := {}
	check(dispatch.start(city, fleet, 8, "fire", lot, home), "engine can still reach home on second fragment")
	if fleet.has(8):
		check(fleet[8].road_id == live and Dispatch.valid(fleet), "initial dispatch binds surviving road before movement")
		dispatch.advance(city, fleet, .1)
		check(fleet.has(8) and fleet[8].road_id == live and Dispatch.valid(fleet), "leaves on live frontage with valid checkpoint")
		check(dispatch.advance(city, fleet, 45) == [{"id": 8, "phase": "scene"}] and fleet.is_empty(), "engine arrives on surviving fragment")
	check(city.demolish_road_unit(live, Vector2(55, 50.5)).ok, "cut between doors")
	check(not dispatch.start(city, fleet, 9, "fire", lot, home) and fleet.is_empty(), "no route across missing road")