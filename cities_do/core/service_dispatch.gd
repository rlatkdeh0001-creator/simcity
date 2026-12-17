extends RefCounted
## Worker-owned lane geometry; only value types in the caller's fleet. Distances in metres.
const Network = preload("res://core/traffic_network.gd")
const Profile = preload("res://core/road_profile.gd")
const Height = preload("res://core/road_height.gd")
const Frontage = preload("res://core/building_frontage.gd")
const Regional = preload("res://core/regional_exchange.gd")
const STEP = Traffic.FIXED_STEP
const CURB_SPEED := 3.0
const ASSET := {"fire": "fire-engine-01", "crime": "police-car-01", "corpse": "hearse-01", "waste": "truck-dump-07",
	"illness": "car-minivan-08"} # Temporary until ambulance art is registered.
const TRANSPORT := ["illness", "corpse", "waste"]

# The curb is partway along the last lane, not necessarily at a junction or dead end.
class Traffic extends "res://core/commuter_micro.gd":
	func _constraint(car: Dictionary, occupancy: Dictionary) -> Dictionary:
		var limit := super._constraint(car, occupancy)
		var room: float = maxf(0.0, car.stop_distance - car.distance) + car.min_gap
		return {"gap": room, "speed": 0.0} if room < limit.gap else limit

var network := Network.new()
var topology: Variant
var lane_keys := []
var lane_by_key := {}
var street := preload("res://core/street_controls.gd").new()
var street_key: Variant
var bindings := {}
static var assets := _load_assets()

static func _load_assets() -> Dictionary:
	var result := {}
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/vehicles/catalog.json"))
	for asset: Dictionary in catalog.vehicles:
		if asset.id in ASSET.values(): result[asset.id] = asset
	return result

func _prepare(city) -> bool:
	var key := hash(city.roads)
	if key != topology:
		topology = key
		network.build(city.roads)
		lane_keys.clear()
		lane_by_key.clear()
		for lane in network.lanes:
			var road: Dictionary = city.roads[lane.road] if lane.road >= 0 else {}
			# The topology key encodes position and height, unlike the build-local junction ID.
			var node: Variant = network.junctions[lane.junction].key if lane.junction >= 0 else -1
			var identity := hash([road.get("parcel_id"), road.get("heights_m"), lane.direction,
				node, lane.curve.get_baked_points()])
			lane_keys.append(identity)
			# Never guess between two candidates sharing a fingerprint.
			lane_by_key[identity] = -1 if lane_by_key.has(identity) else lane.id
	return network.errors.is_empty() and not network.lanes.is_empty()

# Sample the worker's street controls and scheduled buses at the accepted society
# boundary. Bus pocket lanes have different IDs, so use the actual rear on our lane.
func _obstacles(city, traffic: Traffic, fleet: Dictionary):
	var key := hash([topology, city.transit_routes])
	if key != street_key:
		street_key = key
		street.build(city)
		bindings = street.bind(network)
	street.apply(traffic, bindings, city.transit_state.get("street_controls", {}))
	var buses: Array = city.transit_state.bus.get("visible", [])
	if buses.is_empty(): return
	var used := {}
	for trip: Dictionary in fleet.values():
		for id: int in trip.leg.route + trip.back.get("route", []): used[id] = true
	for id: int in used:
		var lane: Dictionary = network.lanes[id]
		if lane.road < 0: continue
		for bus: Dictionary in buses:
			var p: Vector2 = bus.position
			var at: float = lane.curve.get_closest_offset(Vector3(p.x, 0, p.y))
			if network.sample(id, at).distance_to(p) > bus.width_m / 2: continue
			if network.tangent(id, at).dot(bus.heading) < .7: continue
			if absf(Height.height_at(city.roads[lane.road], p / 4) - bus.height_m) > 2: continue
			traffic.street_stops.get_or_add(id, []).append(maxf(0, at - bus.length_m / 2))

# Lane numbers alone are not proof of connectivity after demolition/reconstruction.
func _current(leg: Dictionary, trip: Dictionary = {}) -> bool:
	var route: Array = leg.route
	# Keep the previous junction IDs by connector slot, even across a cold restore.
	# The return leg can become active within this same advance.
	if not leg.get_or_add("junctions", {}) is Dictionary: return false
	var remap := {}
	for i in route.size():
		var lane: int = lane_by_key.get(leg.keys_at_start[i], -1)
		if lane < 0: return false
		if i and not lane in network.lanes[route[i-1]].next: return false
		route[i] = lane
		var junction: int = network.lanes[lane].junction
		if junction >= 0:
			var old: Variant = leg.junctions.get(i, junction)
			if not old is int or remap.get(old, junction) != junction: return false
			remap[old] = junction
			leg.junctions[i] = junction
	if trip.is_empty() or trip.car.is_empty(): return true
	var car: Dictionary = trip.car
	car.route = route
	car.lane = route[car.route_index]
	for i in trip.held.size():
		if not remap.has(trip.held[i]): return false
		trip.held[i] = remap[trip.held[i]]
	# Rebuild rather than rekey in place: one new ID may be another old ID.
	for claims: Dictionary in [trip.waiting, car.clearing]:
		if claims.is_empty(): continue
		var updated := {}
		for old in claims:
			if not remap.has(old): return false
			updated[remap[old]] = claims[old]
		claims.assign(updated)
	if car.has("short_pair"):
		for field in ["first", "second"]:
			if not remap.has(car.short_pair[field]): return false
			car.short_pair[field] = remap[car.short_pair[field]]
	return true

func _access(city, row: Dictionary) -> Array:
	var polygon: PackedVector2Array = city.footprint(row)
	var front: Vector2 = row.front_direction
	var road_index: int = city.roads.find_custom(func(r): return r.parcel_id == row.get("front_road_id", -1))
	var faces := Frontage.candidates(polygon, [city.roads[road_index]] if road_index >= 0 else [], city.config.road_access_distance)
	if not faces.any(func(face): return face.front.dot(front) > .999):
		# A split leaves the old ID on the first fragment. Only the original
		# entrance face can bind a replacement; never snap to a nearby corner.
		var nearest := INF
		road_index = -1
		for face in Frontage.candidates(polygon, city.roads, city.config.road_access_distance):
			if face.front.dot(front) > .999 and face.gap < nearest:
				nearest = face.gap
				road_index = city.roads.find_custom(func(r): return r.parcel_id == face.road)
		if road_index < 0: return []
	var road: Dictionary = city.roads[road_index]
	var center := Vector2.ZERO
	for p in polygon: center += p
	center /= polygon.size()
	var foot := Vector2.ZERO
	var best := INF
	for i in range(1, road.points.size()):
		var q := Geometry2D.get_closest_point_to_segment(center, road.points[i-1], road.points[i])
		if q.distance_squared_to(center) < best:
			foot = q
			best = q.distance_squared_to(center)
	var curb: Vector2 = (foot + foot.direction_to(center) * road.width * .5) * Network.METRES_PER_CELL
	var access := []
	for lane in network.lanes:
		if lane.road != road_index or lane.index != Profile.direction_count(road, lane.direction) - 1: continue
		var at: float = lane.curve.get_closest_offset(Vector3(foot.x * 4, 0, foot.y * 4))
		if at <= 0 or at >= lane.length: continue
		var point := network.sample(lane.id, at)
		if point.distance_to(foot * 4) > road.width * 2: continue
		access.append({"lane": lane.id, "at": at, "curb": curb, "foot": foot})
	return access

func _route(starts: Array, ends: Array) -> Dictionary:
	var best := {}
	for a: Dictionary in starts:
		for b: Dictionary in ends:
			# Opposite doors share a lane station. Keep the lane as a topology
			# witness, but traverse the road width at curb speed, not a circuit.
			if a.lane == b.lane and absf(a.at - b.at) < .001 and a.foot.distance_to(b.foot) < .001:
				var center: Vector2 = a.foot * Network.METRES_PER_CELL
				if (a.curb - center).dot(b.curb - center) < 0:
					return {"route": [a.lane], "start": a.at, "distance": a.curb.distance_to(b.curb),
						"origin": a.curb, "target": b.curb, "keys_at_start": [lane_keys[a.lane]], "curb_only": true}
			# A* returns a trivial path to the same lane. For an upstream curb
			# require an actual directed cycle, including a closed lane's self-edge.
			var wrap: bool = a.lane == b.lane and a.at >= b.at
			var sources: Array = network.lanes[a.lane].next if wrap else [a.lane]
			for source: int in sources:
				var route := network.route(source, b.lane)
				if route.is_empty(): continue
				if wrap: route.push_front(a.lane)
				var distance: float = b.at - a.at
				for i in range(route.size() - 1): distance += network.lanes[route[i]].length
				if distance <= 0 or distance >= best.get("distance", INF): continue
				best = {"route": route, "start": a.at, "distance": distance, "origin": a.curb, "target": b.curb,
					"keys_at_start": route.map(func(lane): return lane_keys[lane])}
	return best

func _export_route(city, scene: Array) -> Dictionary:
	# Group directed lanes at the same authored road end, not just the same side
	# of the map. Only some highway lanes have a path through the ramps.
	var ports := {}
	for lane in network.lanes:
		if lane.road < 0: continue
		var road: Dictionary = city.roads[lane.road]
		var points: PackedVector2Array = road.points
		for entering in [true, false]:
			var first: bool = entering == (lane.direction == 1)
			var foot := points[0 if first else -1]
			var terminal := foot * Network.METRES_PER_CELL
			if terminal != (lane.start if entering else lane.end): continue
			if Regional.endpoint_edge(foot, points[1 if first else -2], city.width, city.height).is_empty(): continue
			var key := Vector2i(road.parcel_id, 0 if first else 1)
			var port: Dictionary = ports.get_or_add(key, {"entry": [], "exit": []})
			port["entry" if entering else "exit"].append({"lane": lane.id, "at": 0.0 if entering else lane.length,
				"curb": terminal, "foot": foot})
	var best := {}
	var shortest := INF
	var keys := ports.keys()
	keys.sort() # Stable road ID, then endpoint, breaks exact ties.
	for key in keys:
		var port: Dictionary = ports[key]
		if port.entry.is_empty() or port.exit.is_empty(): continue
		var leg := _route(port.entry, scene)
		if leg.is_empty(): continue
		var back := _route(scene, port.exit)
		if back.is_empty() or leg.distance + back.distance >= shortest: continue
		shortest = leg.distance + back.distance
		best = {"leg": leg, "back": back}
	return best

func start_waste(city, fleet: Dictionary, event_id: int, lot: Dictionary, building: Dictionary) -> bool:
	return start(city, fleet, event_id, "waste", lot, building)

func start(city, fleet: Dictionary, event_id: int, kind: String, lot: Dictionary, building: Dictionary) -> bool:
	if event_id < 0 or fleet.has(event_id) or not ASSET.has(kind) or not _prepare(city): return false
	var scene := _access(city, building)
	if scene.is_empty(): return false
	var leg: Dictionary
	var back := {}
	var position: Vector2
	var direction: Vector2
	if lot.is_empty():
		if kind != "waste": return false
		var route := _export_route(city, scene)
		if route.is_empty(): return false
		leg = route.leg
		back = route.back
		# Both legs reference the same terminal, but drive on their own lane.
		position = network.sample(leg.route[0], 0)
		direction = network.tangent(leg.route[0], 0)
	else:
		if kind == "waste" and (lot.id <= 0 or not city.public_facilities.lots.any(func(row): return row.id == lot.id)): return false
		var station := _access(city, lot)
		leg = _route(station, scene)
		if leg.is_empty(): return false
		if kind in TRANSPORT:
			back = _route(scene, station)
			if back.is_empty(): return false
		position = leg.origin
		direction = lot.front_direction
	var clock: Dictionary = {} if fleet.is_empty() else fleet.values()[0]
	fleet[event_id] = {"kind": kind, "lot_id": lot.get("id", 0), "building_id": building.id,
		"returning": false, "back": back,
		"leg": leg, "car": {}, "position": position, "direction": direction,
		"held": [], "waiting": {}, "elapsed": clock.get("elapsed", 0.0), "credit": clock.get("credit", 0.0),
		"road_id": city.roads[network.lanes[leg.route[0]].road].parcel_id, "elevation": 0.0, "stage": "queued"}
	_admit(fleet, event_id)
	return true

func _admit(fleet: Dictionary, id: int):
	var trip: Dictionary = fleet[id]
	var merge := network.sample(trip.leg.route[0], trip.leg.start)
	for other_id: int in fleet:
		var other: Dictionary = fleet[other_id]
		if id == other_id or other.stage == "queued": continue
		var gap: float = (assets[ASSET[trip.kind]].length_m + assets[ASSET[other.kind]].length_m) / 2 + 2
		var nearest := Geometry2D.get_closest_point_to_segment(other.position, trip.position, merge)
		if nearest.distance_to(other.position) < gap: return
	trip.stage = "enter"

static func _is_export(trip: Dictionary) -> bool:
	return trip.kind == "waste" and trip.lot_id == 0

func _endpoints_present(city, trip: Dictionary) -> bool:
	var lots: Array = city.public_facilities.lots
	if _is_export(trip):
		var back: Dictionary = trip.leg if trip.returning else trip.back
		var exit_lane: Dictionary = network.lanes[back.route[-1]]
		if exit_lane.road < 0 or exit_lane.end != back.target: return false
		if not trip.returning:
			var entry: Dictionary = network.lanes[trip.leg.route[0]]
			if entry.road != exit_lane.road or entry.start != exit_lane.end: return false
	elif not lots.any(func(row): return row.id == trip.lot_id): return false
	if trip.returning and trip.kind in ["illness", "waste"]: return true
	if trip.kind == "waste" and lots.any(func(row): return row.id == trip.building_id): return true
	return city.buildings.any(func(row): return row.id == trip.building_id)

func advance(city, fleet: Dictionary, seconds: float) -> Array:
	var events := []
	if fleet.is_empty() or seconds <= 0 or not is_finite(seconds): return events
	var connected := _prepare(city)
	for id: int in fleet.keys():
		var trip: Dictionary = fleet[id]
		if not connected or not _current(trip.leg, trip) or (not trip.back.is_empty() and not _current(trip.back)) \
				or not _endpoints_present(city, trip):
			events.append({"id": id, "phase": "cancelled"})
			fleet.erase(id)
	if fleet.is_empty(): return events
	var traffic := Traffic.new(network)
	_obstacles(city, traffic, fleet)
	var credit: float = fleet.values()[0].credit + seconds
	traffic.elapsed = fleet.values()[0].elapsed
	for id: int in fleet:
		var trip: Dictionary = fleet[id]
		if not trip.car.is_empty(): traffic.vehicles.append(trip.car)
		for junction in trip.held: traffic.reservations[junction] = id
		for junction in trip.waiting: traffic.waiting["%d:%d" % [id, junction]] = trip.waiting[junction]
	while credit + .0000001 >= STEP and not fleet.is_empty():
		credit -= STEP
		traffic.update(STEP)
		for id: int in fleet.keys():
			var trip: Dictionary = fleet[id]
			if trip.stage == "queued":
				_admit(fleet, id)
				continue
			if _step(city, traffic, id, trip):
				events.append({"id": id, "phase": "returned", "lot_id": trip.lot_id} if trip.returning else {"id": id, "phase": "scene"})
				if trip.back.is_empty():
					fleet.erase(id)
				else:
					trip.returning = true
					trip.leg = trip.back
					trip.back = {}
					trip.stage = "enter"
	# Store each claim with its owner so erasing an event also releases the lane.
	for trip: Dictionary in fleet.values():
		trip.credit = 0.0 if credit < .0000001 else credit
		trip.elapsed = traffic.elapsed
		trip.held.clear()
		trip.waiting.clear()
	for junction in traffic.reservations:
		fleet[traffic.reservations[junction]].held.append(junction)
	for key: String in traffic.waiting:
		fleet[int(key.get_slice(":", 0))].waiting[int(key.get_slice(":", 1))] = traffic.waiting[key]
	return events

func _step(city, traffic: Traffic, id: int, trip: Dictionary) -> bool:
	var leg: Dictionary = trip.leg
	if trip.stage == "enter":
		trip.road_id = city.roads[network.lanes[leg.route[0]].road].parcel_id
		if leg.get("curb_only", false): trip.stage = "leave"
	if trip.stage == "drive":
		var car: Dictionary = trip.car
		trip.position = traffic.position(car)
		trip.direction = traffic.heading(car)
		var lane: Dictionary = network.lanes[car.lane]
		var road_index: int = lane.road if lane.road >= 0 else network.lanes[lane.from].road
		trip.road_id = city.roads[road_index].parcel_id
		trip.elevation = Height.height_at(city.roads[road_index], trip.position / 4)
		if car.stop_distance - car.distance < .02:
			traffic.remove_vehicle(id)
			trip.car = {}
			# An export leaves the map on its exit lane, without crossing the median.
			if trip.returning and _is_export(trip): return true
			trip.stage = "leave"
		return false
	var target: Vector2 = leg.target if trip.stage == "leave" else network.sample(leg.route[0], leg.start)
	if trip.position != target:
		trip.direction = trip.position.direction_to(target)
		trip.position = trip.position.move_toward(target, CURB_SPEED * STEP)
		if trip.position != target: return false
	if trip.stage == "leave": return true
	traffic.next_id = id
	trip.car = traffic.spawn(assets[ASSET[trip.kind]], leg.route, leg.start)
	if not trip.car.is_empty():
		trip.car.stop_distance = leg.distance
		trip.stage = "drive"
	return false

static func poses(fleet: Dictionary) -> Array:
	var result := []
	for id: int in fleet:
		var trip: Dictionary = fleet[id]
		if trip.stage == "queued": continue
		var asset: Dictionary = assets[ASSET[trip.kind]]
		result.append({"id": "service-%d" % id, "kind": "service", "asset_id": asset.id,
			"position": trip.position, "heading": trip.direction, "height_m": trip.elevation,
			"road_id": trip.road_id, "length_m": asset.length_m, "width_m": asset.width_m})
	return result

# Validate before installing a detached checkpoint. Actual lane membership is
# checked against the rebuilt network by _current, never by dereferencing a save ID.
static func valid(fleet: Variant) -> bool:
	if not fleet is Dictionary: return false
	var held := {}
	for id in fleet:
		if not id is int or id < 0 or not fleet[id] is Dictionary: return false
		var trip: Dictionary = fleet[id]
		if not ASSET.has(trip.get("kind")) or not trip.get("returning") is bool: return false
		for field in ["lot_id", "building_id", "road_id"]:
			if not trip.get(field) is int or trip[field] < 0: return false
		if not trip.get("position") is Vector2 or not trip.position.is_finite(): return false
		if not trip.get("direction") is Vector2 or not trip.direction.is_normalized(): return false
		if not trip.get("elevation") is float or not is_finite(trip.elevation): return false
		if not _nonnegative(trip.get("credit")) or trip.credit >= STEP: return false
		if not _nonnegative(trip.get("elapsed")) or not trip.get("held") is Array or not trip.get("waiting") is Dictionary: return false
		for junction in trip.held:
			if not junction is int or junction < 0 or held.has(junction): return false
			held[junction] = id
		for junction in trip.waiting:
			if not junction is int or junction < 0 or not _nonnegative(trip.waiting[junction]) or trip.waiting[junction] > trip.elapsed: return false
		if not _valid_leg(trip.get("leg")) or not trip.get("back") is Dictionary: return false
		if trip.returning and trip.kind not in TRANSPORT: return false
		if trip.kind in TRANSPORT and not trip.returning:
			if not _valid_leg(trip.back) or trip.back.origin != trip.leg.target or trip.back.target != trip.leg.origin: return false
		elif not trip.back.is_empty(): return false
		if _is_export(trip):
			if not trip.returning and trip.leg.start != 0.0: return false
			if trip.leg.get("curb_only", false) or trip.back.get("curb_only", false): return false
		if not trip.get("car") is Dictionary or trip.get("stage") not in ["queued", "enter", "drive", "leave"]: return false
		if trip.stage == "drive":
			if not _valid_car(id, trip): return false
		elif not trip.car.is_empty() or not trip.held.is_empty() or not trip.waiting.is_empty(): return false
	return true

static func _nonnegative(value: Variant) -> bool:
	return value is float and is_finite(value) and value >= 0.0

static func _valid_leg(leg: Variant) -> bool:
	if not leg is Dictionary or not leg.get("route") is Array or leg.route.is_empty(): return false
	if not leg.get("keys_at_start") is Array or leg.route.size() != leg.keys_at_start.size(): return false
	for i in leg.route.size():
		if not leg.route[i] is int or leg.route[i] < 0 or not leg.keys_at_start[i] is int: return false
	for field in ["origin", "target"]:
		if not leg.get(field) is Vector2 or not leg[field].is_finite(): return false
	if not _nonnegative(leg.get("start")) or not _nonnegative(leg.get("distance")) or leg.distance <= 0: return false
	if not leg.get("curb_only", false) is bool or not leg.get("junctions", {}) is Dictionary: return false
	for slot in leg.get("junctions", {}):
		if not slot is int or slot < 0 or slot >= leg.route.size(): return false
		if not leg.junctions[slot] is int or leg.junctions[slot] < 0: return false
	if leg.get("curb_only", false):
		return leg.route.size() == 1 and is_equal_approx(leg.distance, leg.origin.distance_to(leg.target))
	return true

static func _valid_car(id: int, trip: Dictionary) -> bool:
	var car: Dictionary = trip.car
	var route: Array = trip.leg.route
	if not car.get("id") is int or car.id != id or not car.get("asset_id") is String or car.asset_id != ASSET[trip.kind]: return false
	if not car.get("route") is Array or car.route != route or not car.get("route_index") is int: return false
	if car.route_index < 0 or car.route_index >= route.size() or not car.get("lane") is int or car.lane != route[car.route_index]: return false
	for field in ["speed", "distance", "progress", "stop_distance", "length", "accel", "brake", "time_gap", "min_gap", "max_speed"]:
		if not _nonnegative(car.get(field)): return false
	if car.get("state") not in ["stopped", "driving", "braking"]: return false
	if car.time_gap == 0 or car.brake == 0 or car.accel == 0 or car.max_speed == 0 or car.length != assets[car.asset_id].length_m: return false
	var total: float = trip.leg.start + car.distance
	if car.progress > total + .0001 or (car.route_index == 0 and absf(car.progress - total) > .0001): return false
	if car.stop_distance != trip.leg.distance or car.distance >= car.stop_distance or car.speed > car.max_speed: return false
	if not car.get("loop") is bool or car.loop or not car.get("arrived") is bool or car.arrived: return false
	if not car.get("clearing") is Dictionary: return false
	for junction in car.clearing:
		if not junction is int or junction < 0 or not _nonnegative(car.clearing[junction]): return false
	if car.has("short_pair"):
		if not car.short_pair is Dictionary: return false
		for field in ["approach", "first", "second"]:
			if not car.short_pair.get(field) is int or car.short_pair[field] < 0: return false
		if car.short_pair.approach + 4 >= route.size(): return false
	return true
