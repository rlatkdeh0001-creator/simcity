extends SceneTree

const City = preload("res://core/city_model.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL F4 power: ", label)
	return ok

func _initialize():
	placement(town())
	generation(town())
	legacy(town())
	trading(town())
	print("F4_POWER checks=", checks, " failures=", failures)
	quit(int(failures != 0))

func town():
	var city = City.new(100, 100, 42)
	city.evaluate_milestones(25000)
	city.funds = 1000000
	var street := PackedVector2Array([Vector2(2, 40), Vector2(90, 40)])
	check(city.add_road(street, "local", true, 4).ok, "local frontage")
	if check(city.add_building_at(Vector2(41, 36.5), "residential").ok, "private load"):
		city.buildings[0].power_demand_kw = 100.0
	return city

func placement(city):
	var lots = city.public_facilities
	var grid = city.power
	var recycle: Dictionary = lots.place("waste-recycling-center", Vector2(28, 34))
	check(recycle.ok and grid.plants.is_empty(), "recycling is not a generator")
	var result: Dictionary = lots.place("waste-incinerator", Vector2(12, 34))
	if not check(result.ok, "place incinerator"): return
	if not check(grid.plants.size() == 1, "incinerator installs a wire endpoint"): return
	var lot: Dictionary = result.record
	var plant: Dictionary = grid.plants[0]
	check(plant.id == lot.utility_id and plant.public_lot_id == lot.id, "bidirectional lot link")
	check(plant.public_polygon == lot.polygon and plant.position == lot.position * 4, "lot footprint and metre position")
	check(plant.output_kw == 0.0 and not grid.snap(plant.position).is_empty(), "idle plant is connectable at zero kW")
	city.demolish("public_facility", lot.id)
	check(grid.plants.is_empty() and grid.snap(plant.position).is_empty(), "demolition removes unwired endpoint")

func generation(city):
	var lots = city.public_facilities
	var grid = city.power
	if not check(lots.has_method("sync_waste_power"), "accept published waste kW by lot ID"): return
	var recycle: Dictionary = lots.place("waste-recycling-center", Vector2(28, 34))
	if not check(recycle.ok, "recycling lot ID distinct from generator"): return
	var result: Dictionary = lots.place("waste-incinerator", Vector2(12, 34))
	if not check(result.ok, "place generator beside recycling"): return
	var lot: Dictionary = result.record
	var house: Dictionary = city.buildings[0]
	lots.sync_waste_power({lot.id: 40.5})
	check(grid.plants[0].output_kw == 40.5 and not city.power_state().consumers[house.id].powered, "unwired plant cannot supply a load")
	var wire: Dictionary = grid.add_wire(PackedVector2Array([lot.position * 4, Vector2(164, 148)]))
	if not check(wire.ok, "wire plant to house"): return
	var cadence = city.utilities
	cadence.start()
	var prior: Dictionary = cadence.power_snapshot
	check(prior.consumers[house.id].supplied_kw == 40.5 and not house.has_power, "fractional kW reach the solver")
	var rev: int = grid.revision
	lots.sync_waste_power({lot.id: 40.5})
	check(grid.revision == rev and not cadence.power_dirty, "unchanged publication keeps warm cache")
	lots.sync_waste_power({lot.id: 2000.0})
	check(grid.plants[0].output_kw == 1500.0 and cadence.power_dirty, "clamp to rated output and invalidate power")
	check(prior.groups[prior.consumers[house.id].group].plants[0].output_kw == 40.5, "published plant stays frozen until next solve")
	var period: float = cadence.PERIOD / city.Clock.SCALE
	var full: Dictionary = cadence.advance(period, true).power
	check(house.has_power and full.consumers[house.id].supplied_kw == 100.0 and not full.routes.is_empty(), "next live solve supplies house and flow routes")
	lots.sync_waste_power({recycle.record.id: 250.0})
	var off: Dictionary = cadence.advance(period, true).power
	check(grid.plants.size() == 1 and grid.plants[0].output_kw == 0.0, "absent ID resets power; recycling ignored")
	check(not house.has_power and off.routes.is_empty() and grid.wires.size() == 1, "zero output drops service without deleting wire")
	lots.sync_waste_power({lot.id: 120.0})
	check(cadence.advance(period, true).power.consumers[house.id].powered, "existing wire resumes service")
	check(grid.remove_wire(wire.wire.id) and not cadence.advance(period, true).power.consumers[house.id].powered, "cut wire invalidates live delivery")
	check(grid.add_wire(wire.wire.points).ok and cadence.advance(period, true).power.consumers[house.id].powered, "rewiring restores delivery without a new kW publication")
	city.demolish("public_facility", lot.id)
	lots.sync_waste_power({lot.id: 120.0})
	check(not cadence.advance(period, true).power.consumers[house.id].powered and grid.plants.is_empty(), "stale publication cannot resurrect demolished generation")

func legacy(city):
	var lots = city.public_facilities
	var grid = city.power
	var regular: int = grid.add_plant(Vector2(360, 300), 75.0)
	# Before F4, these were ordinary public records with no corresponding plant.
	var old: Dictionary = lots.preview("waste-incinerator", Vector2(12, 34))
	if not check(old.ok and regular > 0, "legacy lot alongside conventional plant"): return
	var lot: Dictionary = old.record
	lot.id = city.next_id
	city.next_id += 1
	lots.lots.append(lot)
	var funds: int = city.funds
	var next_id: int = city.next_id
	lots.sync_waste_power({})
	if not check(grid.plants.size() == 2 and lot.utility_id == grid.plants[1].id, "restore missing legacy plant even when idle"): return
	check(grid.plants[1].output_kw == 0.0 and city.funds == funds and city.next_id == next_id, "no free generation, construction charge or new lot ID")
	var utility_id: int = lot.utility_id
	check(grid.add_wire(PackedVector2Array([lot.position * 4, Vector2(164, 148)])).ok, "legacy endpoint accepts wire")
	lots.sync_waste_power({lot.id: 130.0})
	check(grid.plants.size() == 2 and lot.utility_id == utility_id and city.power_state().consumers[city.buildings[0].id].powered, "restored endpoint reuses wire and stable ID")
	lots.sync_waste_power({lot.id: -1.0})
	check(grid.plants[1].output_kw == 0.0, "negative kW rejected")
	city.demolish("public_facility", lot.id)
	check(grid.plants.size() == 1 and grid.plants[0].id == regular and grid.plants[0].output_kw == 75.0, "legacy removal leaves conventional plant intact")

func trading(city):
	var grid = city.power
	var lots = city.public_facilities
	var wind: Dictionary = lots.place("power-wind", Vector2(28, 38 - float(lots.entries["power-wind"].depth) / 2))
	if not check(wind.ok and grid.plants[0].output_kw == wind.record.capacity.average_output_kw, "ordinary generator retains rated CSV average"): return
	var a: Dictionary = lots.place("waste-incinerator", Vector2(12, 34))
	var b: Dictionary = lots.place("waste-incinerator", Vector2(60, 34))
	if not check(a.ok and b.ok, "two incinerators"): return
	check(grid.add_wire(PackedVector2Array([a.record.position * 4, Vector2(164, 148)])).ok, "tie first plant to demand")
	var wire: Dictionary = grid.add_wire(PackedVector2Array([a.record.position * 4, grid.ports[0].position]))
	if not check(wire.ok, "tie first incinerator to a trading port"): return
	check(not grid.set_output(a.record.utility_id, 900.0), "manual power controls cannot create unfuelled generation")
	check(grid.set_output(grid.plants[0].id, 80.0), "manual controls still work for ordinary plants")
	var revision: int = grid.revision
	lots.sync_waste_power({a.record.id: 135.0, b.record.id: 1500.0})
	check(grid.revision == revision + 1, "publish both outputs in one grid revision")
	check(city.advance_power(1.0).export_kw == 35.0 and grid.exported_kwh == 35.0, "only wired generation above local demand is sold")
	lots.sync_waste_power({b.record.id: 1500.0})
	check(city.advance_power(1.0).import_kw == 100.0 and grid.imported_kwh == 100.0, "loss of wired output resumes actual imports")
