extends SceneTree

# More homes than the default route cache, all initially missing frontage.
const HOMES := 257
const OFFICE := HOMES + 1
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		failures += 1
		printerr("FAIL frontage ", label)

func witness(p, phase: String):
	var data := var_to_bytes([p.ExportState(), p.GetRng().state])
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	print("FRONTAGE_STATE ", phase, " ", ctx.finish().hex_encode())

func run():
	var p = load("res://simulation/PopulationState.cs").new()
	p.Initialize(51)
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/population_config.json"))
	config.commercial_jobs = [1, 1, 1, 1, 1]
	p.Configure(config)
	p.ConfigureLaborPolicy({"enabled":true})
	var people := []
	var homes := []
	var world := []
	var packed_rows := PackedInt64Array()
	for id in range(1, HOMES + 1):
		people.append({"id":id, "household_id":id, "education":id % 5, "age_years":30.0, "origin":"fixture", "workplace_id":-1, "job_stage":-1})
		homes.append({"id":id, "home_id":id})
		world.append({"id":id, "zone":"residential", "position":Vector2(id, 0), "front_road_id":-1})
		packed_rows.append_array(PackedInt64Array([id, 0, 2, 1]))
	world.append({"id":OFFICE, "zone":"commercial", "position":Vector2.ZERO, "front_road_id":10})
	packed_rows.append_array(PackedInt64Array([OFFICE, 1, 2, 1]))
	var roads := [{"parcel_id":10, "kind":"local", "points":PackedVector2Array([Vector2.ZERO, Vector2(300, 0)])}]
	p.ImportState(people, homes, {})
	p.PrepareLaborWorld(world, roads)
	p.EnableGeometryTransport(packed_rows)
	p.SyncManaged()
	var seed_state: int = p.GetRng().state
	p.MatchJobs()
	var first: Dictionary = p.LaborRoadDiagnostics()
	for tick in range(3):
		p.MatchJobs()
	var last: Dictionary = p.LaborRoadDiagnostics()
	print("FRONTAGE_COUNTS ", first.candidate_builds, " ", last.candidate_builds, " ", last.cached_homes)
	check(last.candidate_builds == 0 and last.cached_homes == 0, "invalid home cache churn")
	check(last.route_searches == 0 and p.GetLaborRoadDistance(1, OFFICE) == -1, "no road fallback")
	var state: Dictionary = p.ExportState()
	check(state.people.size() == HOMES and state.people.all(func(row): return row.workplace_id == -1), "invalid homes unassigned")
	witness(p, "invalid")
	world[0].front_road_id = 10
	p.PrepareLaborWorld(world, roads)
	p.MatchJobs()
	state = p.ExportState()
	check(state.people[0].workplace_id == OFFICE and state.people[0].job_stage == 0, "restored road hires in stage order")
	check(state.people.slice(1).all(func(row): return row.workplace_id == -1), "others remain unassigned")
	check(p.LaborRoadDiagnostics().route_searches == 1, "one valid source")
	check(p.GetLaborRoadDistance(1, OFFICE) == 4, "reachable distance")
	check(p.LaborRoadDiagnostics().route_searches == 1, "invalid homes evicted valid route")
	witness(p, "connected")
	p.PrepareLaborWorld(world, [])
	p.MatchJobs()
	check(p.ExportState().people[0].workplace_id == OFFICE and p.GetRng().state == seed_state, "incumbent and RNG retained")
	witness(p, "disconnected")
	print("FRONTAGE_FAILURES ", failures)
	quit(int(failures > 0))
