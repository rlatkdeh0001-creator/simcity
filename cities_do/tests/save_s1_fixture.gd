extends RefCounted
## Real construction, regional utility purchases and scheduled services. No save API
## dependency: this fixture can also be exercised against an unsaved worker pair.
const Model = preload("res://core/city_model.gd")
const Clock = preload("res://core/city_clock.gd")
const SEEDS := [42, 9127]
const STEP := 2.0
const DAY := int(Clock.REAL_SECONDS_PER_DAY / STEP)
const ZONES := ["residential", "commercial", "industrial", "residential", "residential"]
var error := ""
var positions := {}
var moved_at := {}
var departures := {}

func _accepted(result: Dictionary, label: String) -> bool:
	if result.get("ok", false): return true
	error = "%s: %s" % [label, result]
	return false

func town(city_seed: int):
	var city = Model.new(100, 100, city_seed)
	city.city_name = "시드 %d" % city_seed
	if not _accepted(city.set_loan_amount(20000), "borrow"): return null
	if not _accepted(city.enable_taxation(), "taxation"): return null
	var streets := [[Vector2(2,40), Vector2(98,40)],
		[Vector2(10,62), Vector2(90,62)], [Vector2(90,62), Vector2(90,90)],
		[Vector2(90,90), Vector2(10,90)], [Vector2(10,90), Vector2(10,62)]]
	for pair in streets:
		if not _accepted(city.add_road(PackedVector2Array(pair), "local", true, 4), "street"): return null
	var stations := []
	var ends := PackedVector2Array()
	for x in [30, 70]:
		var station: Dictionary = city.public_facilities.place("train-station-01", Vector2(x,33), 0, true)
		if not _accepted(station, "station"): return null
		stations.append(station.record.id)
		var ports: PackedVector2Array = station.record.internal_points
		ends.append(ports[0] if absf(ports[0].x-50) < absf(ports[-1].x-50) else ports[-1])
	if not _accepted(city.add_transit_route(ends, "rail"), "station link"): return null
	if not _accepted(city.create_transit_line("rail", stations), "turnback line"): return null
	var stops := []
	var curb: float = city.RoadProfile.asphalt_width(city.roads[1]) / 2
	for pos in [Vector2(24,62+curb), Vector2(65,90-curb)]:
		var stop: Dictionary = city.public_facilities.place("bus-stop-01", pos)
		if not _accepted(stop, "bus stop"): return null
		stops.append(stop.record.id)
	if not _accepted(city.create_transit_line("bus", stops), "bus line"): return null
	for p: Dictionary in city.zoning_grid.parcels.values():
		if p.v != 0 or p.center.y < 62 or p.center.x < 32 or p.center.x > 68: continue
		if city.parcel_placement_error(p.frame, p.u, p.v, 2) != "": continue
		var zone: String = ZONES[city.buildings.size()]
		if not _accepted(city.paint_zones(city.Parcels.polygon(p.frame, p.u, p.v, 2), zone), "paint"): return null
		if not _accepted(city.add_building_at(p.center, zone), "lot"): return null
		if city.buildings.size() == ZONES.size(): break
	if city.buildings.size() != ZONES.size() or city.zone_designations.size() != ZONES.size()*4:
		error = "incomplete RCI lots"
		return null
	var wire := PackedVector2Array([city.power.ports[0].position, Vector2(96,248), Vector2(300,248)])
	var pipe := PackedVector2Array([city.water.geometry.ports[0].position, Vector2(96,248), Vector2(300,248)])
	if not _accepted(city.power.add_wire(wire), "wire"): return null
	if not _accepted(city.water.add_pipe(pipe), "pipe"): return null
	var regional := PackedVector2Array([Vector2(0,10), Vector2(80,10)])
	if not _accepted(city.add_transit_route(regional, "rail"), "regional rail"): return null
	city.utilities.start()
	for b: Dictionary in city.buildings:
		if not b.has_power or not b.has_water or not b.has_sewage:
			error = "not supplied: %s" % b
			return null
	city.enable_simulation_worker()
	return city

static func admissions(city) -> Array:
	# Collinear overlap is illegal; a perpendicular crossing is legal, in both orders.
	return [city.add_road(PackedVector2Array([Vector2(12,10),Vector2(68,10)]), "local", false).ok,
		city.add_road(PackedVector2Array([Vector2(14,2),Vector2(14,20)]), "local", false).ok,
		city.add_transit_route(PackedVector2Array([Vector2(12,40),Vector2(68,40)]), "rail", false).ok,
		city.add_transit_route(PackedVector2Array([Vector2(14,30),Vector2(14,50)]), "rail", false).ok]

static func ready(city) -> bool:
	if city == null or city.simulation == null: return false
	city.simulation.suspend()
	return city.simulation.is_ready() and not city.simulation.has_pending() and city.config.development_interval_seconds == STEP

static func close(city):
	if city == null or city.simulation == null: return
	city.simulation.suspend()
	if city.simulation.has_pending(): city.simulation.validation_publish()
	city.simulation.shutdown()

func advance_pair(a, b, tick: int) -> bool:
	# Submit the same fixed input to both independent workers before either join.
	for city in [a, b]:
		city.simulation.resume()
		city.advance_society(STEP)
	return _publish(a, tick) and _publish(b, tick)

func _publish(city, tick: int) -> bool:
	var sim = city.simulation
	var previous: int = sim.get_published_tick()
	if not sim.validation_publish() or sim.get_published_tick() != previous + 1:
		error = "worker publication at %d: %s" % [tick, sim.get_fault()]
		return false
	sim.resume()
	city.advance_utilities(STEP, true)
	if city.clock.game_seconds != tick * STEP * Clock.SCALE or city.utilities.elapsed != city.clock.game_seconds:
		error = "unearned time or lost utility credit at %d" % tick
		return false
	return true

# One regular service of each kind, no peak extras. Track every car, not just
# the first cab or a schedule clock which also advances on a blocked route.
func running(state: Dictionary, tick: int) -> bool:
	if state.trains.size() != 1 or state.bus.get("vehicles", []).size() != 1 or state.visible.size() != 7:
		error = "incomplete train/bus fleet at %d" % tick
		return false
	var current := {}
	for pose: Dictionary in state.visible:
		if current.has(pose.id) or (tick > 1 and not positions.has(pose.id)):
			error = "duplicate or replaced vehicle %s at %d" % [pose.id, tick]
			return false
		current[pose.id] = pose.position
		if tick == 1 or positions[pose.id] != pose.position: moved_at[pose.id] = tick
		# A full game hour without displacement is far beyond either stop dwell.
		if (tick - moved_at[pose.id]) * STEP * Clock.SCALE >= 3600:
			error = "stuck vehicle %s at %d" % [pose.id, tick]
			return false
	positions = current
	for vehicle in [state.trains.values()[0], state.bus.vehicles[0]]:
		var service: Dictionary = state.lines[vehicle.line_id]
		if service.status not in ["running", "dwelling"]:
			error = "line %d %s at %d" % [vehicle.line_id, service.status, tick]
			return false
		if tick % DAY == 0:
			if vehicle.departures <= departures.get(vehicle.line_id, 0):
				error = "no return departure on line %d at %d" % [vehicle.line_id, tick]
				return false
			departures[vehicle.line_id] = vehicle.departures
	return true
