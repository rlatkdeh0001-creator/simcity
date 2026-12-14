extends SceneTree
## Worker publication: a steady tick must not repack geometry or recreate the
## same score for every preview. Compare every result with full snapshots.
const Model = preload("res://core/city_model.gd")
const Adapter = preload("res://core/city_simulation_worker.gd")
class Counted extends Adapter:
	var snapshots := 0
	func _geometry_snapshot() -> Dictionary:
		snapshots += 1
		return super._geometry_snapshot()

var failures := 0
var checks := 0
func expect(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL " + label)

func _initialize():
	run.call_deferred()

func run():
	var city = Model.new(100,100,42)
	assert(city.add_road(PackedVector2Array([Vector2(10,40),Vector2(42,40)])).ok)
	var parcel: Dictionary = city.zoning_grid.parcels.values()[0]
	var row: Dictionary = city.add_building_at(parcel.center).building
	city.population.enable_geometry_transport(city.buildings)
	var snapshot: Dictionary = Adapter.capture(city)
	var fast = Counted.new()
	var full = Adapter.new()
	if fast.has_method("use_owned_geometry"): fast.call("use_owned_geometry")
	for worker in [fast,full]: assert(worker.boot(snapshot.duplicate(true)).ok)
	var update := row.duplicate(true)
	update.level = 2
	var changes := [{},{},{"supplies":{row.id:{"has_power":true,"has_water":true}}},{},
		{"building_ops":[{"kind":"update","id":row.id,"record":update}]},
		{"world":{"roads":city.roads.duplicate(true)}},{},
		{"building_ops":[{"kind":"remove","id":row.id}]},{}]
	for i in range(changes.size()):
		var delta: Dictionary = changes[i]
		delta.merge({"base_tick":i,"base_revision":i,"revision":i+1})
		var a: Dictionary = fast.run_step(delta.duplicate(true),2,i+1)
		var b: Dictionary = full.run_step(delta.duplicate(true),2,i+1)
		assert(a.ok and b.ok)
		expect(a.building_upserts == b.building_upserts and a.building_removals == b.building_removals and fast.previous == full.previous,"exact geometry %d" % i)
		expect(fast.city.buildings == full.city.buildings and fast.city.happiness.core.ExportCityCheckpoint() == full.city.happiness.core.ExportCityCheckpoint(),"state %d" % i)
		if i == 1: expect(fast.snapshots == 1,"steady geometry rebuilt")
	var core = load("res://simulation/HappinessCore.cs").new()
	core.SetParallelWorkers(0)
	var rows := []
	for id in range(1,301):
		rows.append({"id":id,"zone":"residential","position":Vector2(id,0),"road":0,"level":1,"power":id%2==0,"water":true,"eligible":3,"employed":1,"occupants":3})
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/happiness_config.json"))
	core.Configure(config)
	core.SetWorld(rows,[],PackedFloat64Array([0,0,0,400,0]))
	core.Tick(48,PackedInt64Array())
	var view = core.CaptureCityReadView()
	var stats: Dictionary = core.CacheStats()
	expect(stats.get("score_materializations",stats.target_evaluations) <= 2,"repeated cold preview materialization")
	var original: Dictionary = view.Preview(2)
	var expected: Dictionary = core.Score({"employment":1.0/3.0,"power":true,"water":true})
	expect(original == expected and view.Preview(1).target == 0.0,"public score and supply gate")
	original.factors.goods = -1000.0
	var bucket: Dictionary = view.Inspect(150)
	bucket.factors.clear()
	expect(view.Preview(4) == expected and view.Inspect(150).factors == expected.factors,"detached dictionaries")
	config.garbage = -4.5
	core.Configure(config)
	core.Tick(48,PackedInt64Array([2,0,1]))
	var later = core.CaptureCityReadView()
	expect(later.Preview(2).target == 0.0 and later.Preview(4).factors.garbage == -4.5 and view.Preview(2) == expected,"configuration and prior publication")
	print("E5G_PUBLICATION checks=%d failures=%d" % [checks,failures])
	quit(int(failures > 0))
