extends SceneTree

const City = preload("res://core/city_model.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL F2 facilities: ", label)
	return ok

func _initialize():
	var city = City.new(120, 100)
	city.funds = 1000000
	var street := PackedVector2Array([Vector2(2, 40), Vector2(110, 40)])
	if check(city.add_road(street, "local", true, 4).ok, "local frontage"):
		school(city)
		landmark(city)
	print("F2_FACILITIES checks=", checks, " failures=", failures)
	quit(int(failures != 0))

func school(city):
	var lots = city.public_facilities
	var point := Vector2(48, 35.5)
	city.evaluate_milestones(499)
	var funds: int = city.funds
	var next: int = city.next_id
	check(lots.locked_reason("elementary-school").is_empty(), "primary school available at start")
	check(lots.preview("high-school", point, 0, true).code == "locked", "preview locked below stage one")
	check(lots.place("high-school", point, 0, true).code == "locked", "direct placement cannot bypass stage")
	check(city.funds == funds and city.next_id == next and lots.lots.is_empty(), "lock consumes no cash, ID or lot")
	city.evaluate_milestones(500)
	city.evaluate_milestones(0)
	check(lots.preview("high-school", point, 0, true).ok, "same site legal after population falls")
	funds = city.funds
	check(lots.place("high-school", point, 0, true).ok and city.funds == funds - lots.price("high-school"), "place and charge once")
	check(not lots.locked_reason("technical-college").is_empty(), "later tier still locked")
	lots.entries["bus-stop-01"].unlock_default = false
	check(not lots.locked_reason("bus-stop-01").is_empty(), "independent default lock remains")

func landmark(city):
	var lots = city.public_facilities
	var point := Vector2(70, 33.5)
	for i in 5:
		if not check(lots.place("park-pocket-2x2", Vector2(10 + i * 5, 36.5), 0, true).ok, "park %d" % i): return
	city.evaluate_milestones(4999)
	check(lots.preview("park-large-8x8", point, 0, true).code=="locked", "large park in auxiliary catalog is also gated")
	check(lots.preview("clock-square", point, 0, true).code == "locked", "parks alone insufficient")
	city.evaluate_milestones(5000)
	check(city.facility_stage("park-large-8x8")==4 and lots.locked_reason("park-large-8x8").is_empty(), "large park unlocks at stage four")
	city.evaluate_milestones(0)
	check(lots.remove(lots.lots.back().id), "remove fifth park")
	check(lots.place("clock-square", point, 0, true).code == "locked", "landmark still requires parks")
	check(lots.place("park-pocket-2x2", Vector2(30, 36.5), 0, true).ok, "restore park")
	check(lots.place("clock-square", point, 0, true).ok, "reached stage, not current census, unlocks landmark")
	check(lots.preview("clock-square", Vector2(92, 33.5), 0, true).code == "locked", "landmark remains unique")
