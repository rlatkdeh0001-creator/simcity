extends SceneTree
## A newer preview must not replace the last tick's factors, even on first publication.
const CORE_PATH := "res://simulation/HappinessCore.cs"
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL stale factor: ", what)

func _case(workers: int) -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/happiness_config.json"))
	var h = load(CORE_PATH).new()
	h.SetParallelWorkers(workers)
	h.Configure(config)
	var rows := []
	for i in range(1,161):
		var id := 75 * i
		rows.append({"id":id, "zone":"residential", "road":0, "level":1,
			"position":Vector2(id,0), "power":true, "water":true,
			"occupants":13, "eligible":3, "employed":1, "students":[1,2,3,4]})
	for i in range(0,160):
		var next: Dictionary = rows[i].duplicate(true)
		next.id += 1
		rows.append(next)
	h.SetWorld(rows, [], PackedFloat64Array([0,0,0,180,0]))
	var tick: Dictionary = h.Tick(48, PackedInt64Array())
	var recorded: Dictionary = h.Inspect(75)
	_check(tick.updates.size() == 160 and recorded.initialized and recorded.factors.garbage == config.garbage, "initial score")
	config.garbage = -4.5
	h.Configure(config)
	var fresh: Dictionary = h.Preview(75)
	_check(fresh.factors.garbage == -4.5 and recorded.factors != fresh.factors, "different inputs")
	var restored = load(CORE_PATH).new()
	var saved: Dictionary = h.ExportCityCheckpoint()
	restored.ImportCityCheckpoint(saved)
	saved.states[75].factors.clear()
	for owner in [h, restored]:
		owner.SetParallelWorkers(workers)
		_check(owner.Preview(75) == fresh and owner.Inspect(75) == recorded, "separate preview and last evaluation")
		var root_view = owner.CaptureCityReadView()
		_check(root_view.Inspect(75) == recorded and root_view.Preview(75) == fresh, "older score on first publication")
		_check(root_view.Inspect(76).factors.is_empty() and not root_view.Preview(76).factors.is_empty(), "no evaluation yet")
		root_view.Inspect(75).factors.clear()
		root_view.Preview(75).factors.clear()
		owner.Tick(48, PackedInt64Array([76,0,1]))
		var updated = owner.CaptureCityReadView()
		_check(updated.Inspect(76) == owner.Inspect(76) and updated.Preview(76) == owner.Preview(76), "updated score and outage")
		_check(root_view.Inspect(75) == recorded and root_view.Preview(75) == fresh, "historical values detached")

func _run() -> void:
	for workers in [0,4]:
		_case(workers)
	print("STALE_FACTORS checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
