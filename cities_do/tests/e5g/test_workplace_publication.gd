extends SceneTree

# Compare immutable worker publications to the direct, uncached workplace API.
var checks := 0
var failures := 0
var history := []

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL workplace ", label)

func capture(p, label: String):
	var direct: Dictionary = p.WorkplaceInfo(2)
	var view = p.CaptureCityReadView()
	var row: Dictionary = view.WorkplaceInfo(2)
	check(row == direct, label + " vs direct")
	check(view.GetRngState() == p.GetRng().state, label + " random stream")
	history.append([view, direct.duplicate(true)])
	for key in ["slots", "filled", "inbound_reserved", "free_slots"]:
		if row.has(key):
			row[key][0] = 999
	check(view.WorkplaceInfo(2) == direct, label + " detached arrays")
	return direct

func building(id: int, zone: String, x: int):
	return {"id":id, "zone":zone, "position":Vector2(x, 0), "front_road_id":10}

func run():
	var p = load("res://simulation/PopulationState.cs").new()
	p.Initialize(51)
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/population_config.json"))
	config.commercial_jobs = [1, 1, 1, 1, 1]
	p.Configure(config)
	p.ConfigureLaborPolicy({"enabled":true})
	p.ImportState([{"id":1, "household_id":1, "education":1, "age_years":25.0, "origin":"fixture", "workplace_id":-1, "job_stage":-1}], [{"id":1, "home_id":1}], {})
	var roads := [{"parcel_id":10, "kind":"local", "points":PackedVector2Array([Vector2.ZERO, Vector2(10, 0)])}]
	var world := [building(1, "residential", 0), building(2, "commercial", 1)]
	p.PrepareLaborWorld(world, roads)
	p.EnableGeometryTransport(PackedInt64Array([1, 0, 2, 1, 2, 1, 2, 1]))
	p.SyncManaged()
	var initial: Dictionary = capture(p, "initial")
	check(initial.inbound_reserved == [0, 0, 0, 0, 0], "enabled zeros")
	check(capture(p, "warm") == initial, "warm equality")
	for stage in range(5):
		p.ApplyLaborCommutingPlan([{"workplace_id":2, "stage":stage, "count":1}], [])
		var row: Dictionary = capture(p, "reserve %d" % stage)
		check(row.inbound_reserved[stage] == 1 and row.free_slots[stage] == 0, "concrete reservation")
		check(capture(p, "warm reserved") == row, "unchanged reservation")
	p.ApplyLaborCommutingPlan([], [])
	check(capture(p, "release") == initial, "released zero state")
	p.MatchJobs()
	check(capture(p, "filled").filled.count(1) == 1, "filled transition")
	p.RecordBuilding(2, 1, 2, 2)
	p.SyncManaged()
	check(capture(p, "upgrade").slots == [2, 2, 2, 2, 2], "capacity transition")
	p.ApplyLaborCommutingPlan([{"workplace_id":2, "stage":4, "count":2}], [])
	check(capture(p, "two reserved").inbound_reserved[4] == 2, "two reserved")
	p.RecordBuilding(2, 1, 2, 1)
	p.SyncManaged()
	capture(p, "before reconciliation")
	p.MatchJobs()
	check(capture(p, "shrink").inbound_reserved[4] == 1, "reservation clamped")
	p.PrepareLaborWorld([world[0]], roads)
	p.RemoveBuilding(2)
	p.SyncManaged()
	p.MatchJobs()
	check(capture(p, "removed").is_empty(), "removed key")
	p.PrepareLaborWorld(world, roads)
	p.RecordBuilding(2, 1, 2, 1)
	p.SyncManaged()
	check(capture(p, "restored").inbound_reserved == initial.inbound_reserved, "clean re-add")
	p.ConfigureLaborPolicy({"enabled":false})
	var disabled: Dictionary = capture(p, "disabled")
	check(not disabled.has("inbound_reserved") and not disabled.has("free_slots"), "legacy shape")
	p.ConfigureLaborPolicy({"enabled":true})
	p.PrepareLaborWorld(world, roads)
	check(capture(p, "enabled").inbound_reserved == initial.inbound_reserved, "re-enabled zeros")
	for item in history:
		check(item[0].WorkplaceInfo(2) == item[1], "retained publication")
	print("E5G_WORKPLACE checks=", checks, " failures=", failures)
	quit(int(failures != 0))
