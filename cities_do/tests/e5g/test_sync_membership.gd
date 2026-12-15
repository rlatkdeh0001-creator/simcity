extends SceneTree

# The packed path receives the entire ordered sequence every time, unlike
# the worker's geometry index. Both must still publish the same state.
var failures := 0
var comparisons := 0
var digest := HashingContext.new()

func _initialize():
	run.call_deferred()

func seed_core():
	var p = load("res://simulation/PopulationState.cs").new()
	p.Initialize(51)
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/population_config.json"))
	p.Configure(config)
	p.ConfigureLaborPolicy({"enabled":false})
	var people := []
	var homes := []
	for id in range(1, 5):
		people.append({"id":id, "household_id":id, "education":id % 5, "age_years":30.0, "origin":"fixture", "workplace_id":-1, "job_stage":-1})
		homes.append({"id":id, "home_id":1 if id <= 2 else 2})
	p.ImportState(people, homes, {})
	p.SetNextPerson(5)
	p.SetNextHousehold(5)
	return p

func flatten(rows: Array) -> PackedInt64Array:
	var data := PackedInt64Array()
	for row in rows:
		data.append_array(PackedInt64Array(row))
	return data

func equal(left, right, label: String):
	comparisons += 1
	var bytes := var_to_bytes(left)
	digest.update(bytes)
	if bytes != var_to_bytes(right):
		failures += 1
		printerr("FAIL membership ", comparisons, " ", label)

func compare(m, p, rows: Array, demand_first := false):
	var packed := flatten(rows)
	if demand_first:
		equal(m.DemandManaged(), p.Demand(packed), "before sync")
	for i in range(2):
		m.BeginTick()
		p.BeginTick()
		equal(m.SyncManaged(), p.SyncPacked(packed), "match request")
		m.MatchJobs()
		p.MatchJobs()
		equal(m.DemandManaged(), p.Demand(packed), "prepared demand")
		equal(m.SyncManaged(), p.SyncPacked(packed), "same tick")
		m.EndTick()
		p.EndTick()
		equal(m.ExportCityCheckpoint(), p.ExportCityCheckpoint(), "full checkpoint incl RNG")
		equal(m.StatsManaged(), p.Stats(), "employment")

func run():
	digest.start(HashingContext.HASH_SHA256)
	var m = seed_core()
	var p = seed_core()
	var rows := [[1,0,2,1], [2,0,2,1], [3,1,2,1], [4,2,2,1]]
	m.EnableGeometryTransport(flatten(rows))
	compare(m, p, rows)
	m.RemoveBuilding(3)
	m.RecordBuilding(5,1,2,1)
	rows.remove_at(2)
	rows.append([5,1,2,1])
	compare(m, p, rows)
	m.RecordBuilding(4,0,2,1)
	rows[2][1] = 0
	compare(m, p, rows, true)
	m.RecordBuilding(1,2,2,2)
	rows[0] = [1,2,2,2]
	compare(m, p, rows)
	m.RemoveBuilding(2)
	rows.remove_at(1)
	compare(m, p, rows, true)
	m.RecordBuilding(2,0,2,1)
	rows.append([2,0,2,1])
	m.RecordBuilding(1,2,2,1)
	rows[0][3] = 1
	compare(m, p, rows)
	rows.reverse()
	m.EnableGeometryTransport(flatten(rows))
	compare(m, p, rows)
	m.AdvanceManaged(48)
	p.AdvancePacked(48,flatten(rows))
	compare(m, p, rows)
	m.EnableGeometryTransport(PackedInt64Array())
	compare(m, p, [])
	# Leave the managed seed in place while swapping both workplaces in the packed input.
	var fixed := [[1,0,2,1], [2,0,2,1], [3,1,2,1], [4,2,2,1]]
	var other := [[1,0,2,1], [2,0,2,1], [7,2,2,1], [6,1,2,1]]
	m = seed_core()
	p = seed_core()
	m.EnableGeometryTransport(flatten(fixed))
	compare(m, p, fixed)
	for demand_first in [false, true]:
		var packed := flatten(other)
		if demand_first:
			equal(m.Demand(packed), p.Demand(packed), "packed before sync")
		m.BeginTick()
		p.BeginTick()
		equal(m.SyncPacked(packed), p.SyncPacked(packed), "packed despite managed transport")
		m.MatchJobs()
		p.MatchJobs()
		equal(m.Demand(packed), p.Demand(packed), "packed demand")
		m.EndTick()
		p.EndTick()
		equal(m.ExportCityCheckpoint(), p.ExportCityCheckpoint(), "swapped workplace IDs")
		equal(m.Stats(), p.Stats(), "packed employment")
		if demand_first:
			m.EnableGeometryTransport(flatten(fixed))
		compare(m, p, fixed, demand_first)
	print("MEMBERSHIP ", comparisons, " ", failures, " ", digest.finish().hex_encode())
	quit(int(failures > 0))
