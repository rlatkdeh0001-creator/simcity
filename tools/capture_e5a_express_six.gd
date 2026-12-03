extends "capture_rail_freight.gd"
## Reuse the native stage/model/bounds renderer used as common.gd by station v2.
## Run against cities_do, not the isolated station art-review project. No manual
## car placement, pose repair, sprite enlargement or concept-model fallback.
const RailCity = preload("res://tests/transit_operations_fixture.gd")
const Operations = preload("res://core/transit_operations.gd")
const Planner = preload("res://core/transit_line_planner.gd")
const RailView = preload("res://core/transit_view.gd")
const CAB := "train-express-cab-01"
const CAR := "train-express-car-01"
const STATION := "res://assets/facilities/train-station-01-v2.glb"
const FRAME := Vector2i(1920, 1080)
const OUTPUT := "res://../artifacts/e5a-express-six-20261203"
const EPS := 0.002 # metres; straight imported-mesh/float32 geometry
var failed := false

func gate(ok: bool, description: String) -> bool:
	checks += 1
	if not ok:
		failed = true
		printerr("FAIL E5A: ", description)
	return ok

func world(p: Vector2, h := 0.0) -> Vector3:
	return Vector3(p.x, h, p.y)

func mean_position(poses: Array) -> Vector2:
	var p := Vector2.ZERO
	for row: Dictionary in poses: p += Vector2(row.position)
	return p / poses.size()

func snapshots(city) -> Dictionary:
	var lots: Array = city.public_facilities.lots
	if not gate(lots.size() == 2, "two placed stations required"): return {}
	var line: Dictionary = city.create_transit_line("rail", [lots[0].id, lots[1].id])
	if not gate(line.get("ok", false) and not line.get("line", {}).get("turnback", false), "real closed operating line: %s" % line): return {}
	var id: int = line.line.id
	var op := Operations.new()
	op.advance(city, 0.5)
	var state: Dictionary = city.transit_state
	if not gate(state.visible.size() == 6 and state.trains.has(id), "production must spawn six cars; got %d" % state.visible.size()): return {}
	var stopped: Array = state.visible.duplicate(true)
	op.advance(city, 0.5)
	var train: Dictionary = state.trains[id]
	if not gate(state.lines[id].status == "dwelling" and train.speed == 0 and train.distance == 0 and state.visible == stopped, "unchanged six-car dwell across accepted steps"): return {}
	# Select on centreline progress, not on which sample gives the best coupler gaps.
	# The first diagonal section of this closed line is inside a real 60 m bend.
	for tick in range(240):
		op.advance(city, 0.5)
		var sample := Planner.sample(train.plan, train.distance)
		if absf(Vector2(sample.heading).y) < 0.70: continue
		if not gate(state.lines[id].status == "running" and train.speed > 0 and train.departures > 0 and state.visible.size() == 6, "moving six-car service on bend"): return {}
		print("E5A curve chainage=%.3f m speed=%.3f m/s route=%d" % [train.distance, train.speed, sample.route_id])
		return {"station": stopped, "curve": state.visible.duplicate(true), "line_id": id, "curve_route": sample.route_id}
	gate(false, "operating line never reached the first bend within 120 simulation seconds")
	return {}

func placed_station(v: SubViewport, lot: Dictionary, spec: Dictionary) -> Node3D:
	var f: Vector2 = lot.front_direction
	var yaw := rad_to_deg(atan2(f.x, f.y))
	var n := model(v, spec.model, world(lot.position * 4), yaw)
	if not gate(n.find_child("StationFront", true, false) != null and n.find_child("StationRear", true, false) != null, "intact native front and rear station layers"): return null
	# As in the station v2 inspection, strips on this straight are physical 12 m
	# double-track modules, with only the terminal buffers hidden on the repeats.
	var rail := entry("facilities", "rail-track-01")
	if not gate(ResourceLoader.exists(rail.model, "PackedScene"), "imported double-track model"): return null
	for x in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		var piece := model(v, rail.model, n.to_global(Vector3(x, 0, -float(spec.track_midline_blender_y_m))), yaw + 90.0)
		for buffer in piece.find_children("EndBuffer*", "MeshInstance3D", true, false): buffer.hide()
		var railhead := piece.find_child("Rail_0_0_-1", true, false) as MeshInstance3D
		if not gate(railhead != null and absf(bounds(railhead).end.y) < EPS, "rail model top at wheel datum"): return null
	return n

func rendered_tracks(route: Dictionary) -> Array:
	var paths: Array = []
	for offset: float in route.track_offsets_m: paths.append(RailView.track_path(route.points, offset))
	return paths

func curved_track(v: SubViewport, paths: Array, city) -> bool:
	# Use the route renderer's own offset paths, triangles, metric UVs and strip
	# texture. Lift its flat x/y map vertices into x/z for the inspection camera.
	var pieces: Array = []
	for path: PackedVector2Array in paths:
		RailView.append_track(pieces, path, false, false, RailView.boundary(city), [])
	var texture := load("res://assets/rail/rail-track-01/strip.png") as Texture2D
	if not gate(texture != null and not pieces.is_empty(), "native rail strip geometry and texture"): return false
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.texture_repeat = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(mat)
	for tri: Dictionary in pieces:
		for i: int in tri.indices:
			surface.set_uv(tri.uv[i]); surface.set_normal(Vector3.UP)
			surface.add_vertex(world(tri.points[i] * 4.0))
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = surface.commit(); v.add_child(mesh_node)
	return true

func nearest(path: PackedVector2Array, p: Vector2) -> Dictionary:
	var best := {"gap": INF, "axis": Vector2.ZERO}
	for i in range(1, path.size()):
		var a := path[i-1] * 4.0; var b := path[i] * 4.0
		var gap := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
		if gap < best.gap: best = {"gap": gap, "axis": a.direction_to(b)}
	return best

func station_fit(station: Node3D, cars: Array[Node3D]) -> bool:
	# Compare the actual baked car mesh envelopes with actual platform paving,
	# in station space, rather than comparing declared lengths to metadata.
	var envelope := AABB()
	for car in cars:
		var meshes := car.find_children("*", "MeshInstance3D", true, false)
		if car is MeshInstance3D: meshes.append(car)
		for m: MeshInstance3D in meshes:
			var box: AABB = (station.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
			envelope = box if not envelope.has_volume() else envelope.merge(box)
	if not gate(envelope.size.distance_to(Vector3(30, 3.4, 3)) < EPS and absf(envelope.position.y) < EPS, "mesh envelope at rail top: %s" % envelope): return false
	var platform := AABB(); var best_gap := INF
	for group_name in ["StationFront", "StationRear"]:
		var group := station.find_child(group_name, true, false)
		var deck := AABB()
		for m: MeshInstance3D in group.find_children("PlatformPaving*", "MeshInstance3D", true, false):
			var box: AABB = (station.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
			deck = box if not deck.has_volume() else deck.merge(box)
		if not gate(deck.has_volume(), "station paving: " + group_name): return false
		var gap := maxf(deck.position.z - envelope.end.z, envelope.position.z - deck.end.z)
		if gap < best_gap: best_gap = gap; platform = deck
	print("E5A station envelope=", envelope, " platform=", platform, " platform gap=", best_gap)
	return gate(absf(best_gap - 0.30) < EPS and absf(platform.end.y - 1.10) < EPS and absf(envelope.position.x - platform.position.x - 1.0) < EPS and absf(platform.end.x - envelope.end.x - 1.0) < EPS, "1 m at each platform end; 0.30 m lateral clearance")

func inspect(v: SubViewport, poses: Array, line_id: int, host: Dictionary, station: Node3D) -> bool:
	var curved := station == null
	var paths := rendered_tracks(host)
	if not gate(paths.size() == 2, "real double track"): return false
	var lane := 0 if nearest(paths[0], poses[0].position).gap < nearest(paths[1], poses[0].position).gap else 1
	var cam := v.get_camera_3d()
	var cars: Array[Node3D] = []
	var axes: Array[Vector2] = []
	var pixels := PackedVector2Array()
	var turn := 0.0
	for i in range(6):
		var row: Dictionary = poses[i]
		var cab := i == 0 or i == 5
		var id := CAB if cab else CAR
		var p: Vector2 = row.position; var h: Vector2 = row.heading
		if not gate(row.asset_id == id and row.id == "%d:%d" % [line_id, i] and row.line_id == line_id and row.route_id == host.id and row.kind == "rail", "published car identity/order/host: %s" % row): return false
		if not gate(p.is_finite() and absf(h.length() - 1.0) < EPS and absf(row.height_m) < EPS and row.length_m == (5.5 if cab else 4.75) and row.width_m == 3.0, "published metric pose %d" % i): return false
		var tangent := nearest(paths[lane], p)
		var axis := -h if i == 5 else h # only for comparison; NEVER flip the model here
		var forward: Vector2 = poses[0].position - poses[5].position
		if not gate(tangent.gap <= (0.09 if curved else EPS) and absf(axis.dot(tangent.axis)) > 0.998 and axis.dot(forward) > 0, "car %d off rail or wrong heading (%.4f m)" % [i, tangent.gap]): return false
		axes.append(axis)
		var car := model(v, "res://assets/vehicles/%s.glb" % id, world(p, row.height_m), rad_to_deg(atan2(h.x, h.y)))
		car.add_to_group(&"e5a_capture_cars")
		cars.append(car)
		var box := bounds(car)
		for k in range(8):
			var pt := box.get_endpoint(k); var s := cam.unproject_position(pt)
			if not gate(not cam.is_position_behind(pt) and Rect2(Vector2.ZERO, Vector2(FRAME)).grow(-24).has_point(s), "full car %d must fit in frame" % i): return false
		pixels.append(cam.unproject_position(car.position + Vector3.UP * 2.0))
		if station != null:
			# Centre of the roof and near-side window belt must see the camera
			# across the empty track; don't hide either station canopy to pass.
			var eye := cam.global_basis.z
			var side := car.global_basis.x * signf(car.global_basis.x.dot(eye))
			for probe: Vector3 in [car.position + Vector3.UP * 3.3, car.position + side * 1.45 + Vector3.UP * 2.1]:
				for m: MeshInstance3D in station.find_children("*", "MeshInstance3D", true, false):
					if m.get_aabb().intersects_segment(m.to_local(probe), m.to_local(probe + eye * 80.0)) != null:
						return gate(false, "station obscures car %d: %s" % [i, m.name])
		if i == 0: continue
		var previous := cars[i-1]
		var end_name := "Rear" if i == 5 else "Front"
		var a := previous.find_child("CouplerContactRear", true, false) as Node3D
		var b := car.find_child("CouplerContact" + end_name, true, false) as Node3D
		var aa := previous.find_child("CouplerAnchorRear", true, false) as Node3D
		var bb := car.find_child("CouplerAnchor" + end_name, true, false) as Node3D
		if not gate(a != null and b != null and aa != null and bb != null, "authored sockets at join %d" % i): return false
		var gap := a.global_position.distance_to(b.global_position)
		var body_gap := aa.global_position.distance_to(bb.global_position)
		var angle := axes[i-1].angle_to(axis)
		# The production solver uses rigid chords: the centres can sit slightly
		# inside the bend, but mating contact heads must share a point ON the rail axis.
		var pin := Vector2(a.global_position.x, a.global_position.z)
		var expected_body_gap := 0.19 * cos(angle / 2.0)
		var collar_px := cam.unproject_position(aa.global_position).distance_to(cam.unproject_position(bb.global_position))
		print("E5A %s joint %d: head_gap=%.4f m anchor_gap=%.4f m yaw=%.2f deg" % ["curve" if curved else "station", i, gap, body_gap, rad_to_deg(angle)])
		if not gate(gap < EPS and absf(body_gap - expected_body_gap) < EPS and nearest(paths[lane], pin).gap < EPS and absf(a.global_position.y - 1.0) < EPS, "coupler geometry at join %d" % i): return false
		if not gate(collar_px >= 6.0, "coupling %d too small to inspect (%.1f px)" % [i, collar_px]): return false
		var yaw_ok := absf(angle) < EPS
		if curved: yaw_ok = absf(angle) >= deg_to_rad(2.0) and absf(angle) <= deg_to_rad(9.0) and (i == 1 or turn * angle > 0.0)
		if not gate(yaw_ok, "relative yaw at join %d" % i): return false
		turn += angle
		if not gate(pixels[i].distance_to(pixels[i-1]) >= 155, "insufficient on-screen detail at join %d" % i): return false
	if not gate(pixels[0].distance_to(pixels[5]) > 1100, "full consist too small"): return false
	return gate(absf(turn) > deg_to_rad(18), "all six articulate on one bend") if curved else station_fit(station, cars)

func render_view(city, data: Dictionary, curved: bool) -> Image:
	var poses: Array = data.curve if curved else data.station
	var lot: Dictionary = city.public_facilities.lots[0]
	var host_id: int = data.curve_route if curved else lot.internal_route_id
	var host: Dictionary = {}
	for route: Dictionary in city.transit_routes:
		if route.id == host_id: host = route; break
	if not gate(not host.is_empty(), "published route exists"): return null
	var center := mean_position(poses)
	var axis: Vector2 = Vector2(poses[5].position).direction_to(poses[0].position)
	var side := Vector2(-axis.y, axis.x)
	var across: Vector2 = (host.points[0] + host.points[-1]) * 2.0 - center
	if not curved and side.dot(across) < 0: side = -side
	var aim := world(center, 1.6)
	var offset := world(side * 40.0 + axis * 8.0, 37.0 if curved else 49.0)
	var v := stage(Vector2.ZERO, FRAME, 22.0, aim, offset)
	# Fit the live preview even on a smaller desktop; the saved native render
	# target stays at its original resolution with no resampling or cropping.
	var holder := v.get_parent() as SubViewportContainer
	var fit := minf(float(root.size.x) / FRAME.x, float(root.size.y) / FRAME.y)
	holder.scale = Vector2.ONE * fit
	holder.position = (Vector2(root.size) - Vector2(FRAME) * fit) * 0.5
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var station: Node3D
	if curved:
		if not curved_track(v, rendered_tracks(host), city): return null
	else:
		var spec := entry("facilities", "train-station-01")
		if not gate(spec.model == STATION and spec.version == "v2", "catalog selects approved station v2"): return null
		station = placed_station(v, lot, spec)
		if station == null: return null
	if not inspect(v, poses, data.line_id, host, station): return null
	for i in range(2): await RenderingServer.frame_post_draw
	var image := v.get_texture().get_image()
	if not gate(image != null and not image.is_empty() and image.get_size() == FRAME, "native viewport readback"): return null
	# A lit coach roof can be uniform across this patch. Compare with the same
	# viewport minus the train: even detailed platform scenery cannot pass for a car.
	for car in get_nodes_in_group(&"e5a_capture_cars"):
		if car.get_viewport() == v: car.hide()
	for i in range(2): await RenderingServer.frame_post_draw
	var empty := v.get_texture().get_image()
	for row: Dictionary in poses:
		var px := Vector2i(v.get_camera_3d().unproject_position(world(row.position, 2.0)))
		var changed := 0
		for dx in range(-40, 41, 4):
			for dy in range(-22, 23, 4):
				var at := px + Vector2i(dx, dy)
				if image.get_pixelv(at).to_rgba32() != empty.get_pixelv(at).to_rgba32(): changed += 1
		if not gate(changed >= 60, "car absent or obscured: %s (%d of 252 samples changed)" % [row.id,changed]): return null
	holder.queue_free()
	return image

func save_pair(stopped: Image, running: Image) -> bool:
	var dir := ProjectSettings.globalize_path(OUTPUT).simplify_path()
	var a := dir.path_join("station.png"); var b := dir.path_join("curve.png")
	if not gate(not FileAccess.file_exists(a) and not FileAccess.file_exists(b), "refusing to replace an existing capture"): return false
	if not gate(DirAccess.make_dir_recursive_absolute(dir) == OK, "cannot create " + dir): return false
	if not gate(stopped.save_png(a) == OK, "cannot save " + a):
		if FileAccess.file_exists(a): DirAccess.remove_absolute(a)
		return false
	if not gate(running.save_png(b) == OK, "cannot save " + b):
		DirAccess.remove_absolute(a)
		if FileAccess.file_exists(b): DirAccess.remove_absolute(b)
		return false
	print("E5A saved ", a, " and ", b)
	return true

func run():
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if not gate(arg in ["--fixture-check", "--save-captures"], "unknown fixture argument: " + arg): quit(1); return
	var save := args.has("--save-captures") and not args.has("--fixture-check")
	if not gate(DisplayServer.get_name() != "headless", "native GL display required in both modes"): quit(1); return
	for path: String in [STATION, "res://assets/vehicles/%s.glb" % CAB, "res://assets/vehicles/%s.glb" % CAR]:
		if not gate(ResourceLoader.exists(path, "PackedScene"), "imported model required: " + path): quit(1); return
	var city = RailCity.rail_city()
	var data := snapshots(city)
	if data.is_empty(): quit(1); return
	var stopped := await render_view(city, data, false)
	if stopped == null: quit(1); return
	await process_frame
	var running := await render_view(city, data, true)
	if running == null or failed: quit(1); return
	if save and not save_pair(stopped, running): quit(1); return
	print("E5A_EXPRESS_SIX_PASS checks=%d mode=%s saved=%d" % [checks, "save" if save else "rehearsal", 2 if save else 0])
	quit(0)
