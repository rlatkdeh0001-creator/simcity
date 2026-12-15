extends SceneTree
## Compare forced parallel and serial buckets, including retained historical views.
const CORE_PATH := "res://simulation/HappinessCore.cs"
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL factor publication: ", what)

func _run() -> void:
	var rows := []
	for bucket in [0, 1]:
		for i in range(1, 161):
			rows.append({"id":75*i+bucket, "zone":"residential", "road":0, "level":1,
				"position":Vector2(i,bucket), "power":true, "water":true,
				"occupants":3, "eligible":3, "employed":1})
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/happiness_config.json"))
	var serial = load(CORE_PATH).new()
	var parallel = load(CORE_PATH).new()
	for core in [serial, parallel]:
		core.SetParallelWorkers(0 if core == serial else 4)
		core.Configure(config)
		core.SetWorld(rows, [], PackedFloat64Array([0, 0, 0, 180, 0]))
	var result: Dictionary = parallel.Tick(48, PackedInt64Array())
	_check(result == serial.Tick(48, PackedInt64Array()) and result.updates.size() == 160, "first bucket")
	var stats: Dictionary = parallel.CacheStats()
	if stats.has("score_materializations") and OS.get_processor_count() > 1:
		_check(stats.score_materializations == 160, "parallel path exercised")
	var old = parallel.CaptureCityReadView()
	var ref = serial.CaptureCityReadView()
	var frozen: Dictionary = ref.Preview(75)
	_check(not frozen.is_empty() and old.Preview(75) == frozen and old.Preview(76) == frozen, "both buckets")
	old.Inspect(75).factors.clear()
	old.Preview(76).factors.goods = -999.0
	_check(old.Inspect(75) == ref.Inspect(75) and old.Preview(76) == frozen and old.Preview(151) == frozen, "detached public factors")
	config.garbage = -4.5
	for core in [serial, parallel]:
		core.SetParallelWorkers(0)
		core.Configure(config)
	var change := PackedInt64Array([76, 0, 1])
	_check(parallel.Tick(48, change) == serial.Tick(48, change), "serial bucket after configuration")
	var current = parallel.CaptureCityReadView()
	var oracle = serial.CaptureCityReadView()
	_check(current.Preview(76).target == 0.0 and current.Preview(151).factors.garbage == -4.5, "outage and new configuration")
	for b: Dictionary in rows:
		_check(current.Preview(b.id) == oracle.Preview(b.id) and current.Inspect(b.id) == oracle.Inspect(b.id), "new row %s" % b.id)
		_check(old.Preview(b.id) == frozen and old.Inspect(b.id) == ref.Inspect(b.id), "immutable old row %s" % b.id)
	print("E5G_FACTORS checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
