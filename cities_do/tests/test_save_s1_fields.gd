extends SceneTree
const Model = preload("res://core/city_model.gd")
const Adapter = preload("res://core/city_simulation_worker.gd")

class FutureGrid extends "res://core/power_grid.gd":
	var unclassified_meter := 0.0

class FutureCity extends "res://core/city_model.gd":
	var unclassified_state := 0

var failures := 0
var checks := 0
func check(condition: bool, what: String):
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL S1 fields: ",what)

func _initialize():
	if not ResourceLoader.exists("res://core/save_fields.gd"):
		printerr("FAIL S1 fields: missing classification")
		quit(1)
		return
	var fields = load("res://core/save_fields.gd")
	var city = Model.new(100,100,42)
	var errors: Array = fields.audit(city)
	check(errors.is_empty(),str(errors))
	check(fields.audit(FutureCity.new()) == ["model.unclassified_state"],"negative: top-level")
	var future = Model.new()
	future.water.geometry = FutureGrid.new()
	check(fields.audit(future) == ["water.geometry.unclassified_meter"],"negative: nested grid")
	city.advance_utilities(0.25)
	var sections: Dictionary = fields.split(Adapter.capture(city),{})
	var m: Dictionary = sections.model
	for k in ["zoning_lattices","zoning_grid","road_visuals","_loan_view","_commuting_summary","simulation","_detached_worker"]:
		check(not m.has(k),k)
	for grid: Dictionary in [m.power,m.water.geometry]:
		for k in ["_network_cache","last_state","nodes","adjacency","graph_revision"]:
			check(not grid.has(k),k)
	for k in ["power_dirty","water_dirty","export_price_dirty","power_snapshot","water_snapshot","returned_demand"]:
		check(not m.utilities.has(k),k)
	check(m.utilities.elapsed == city.utilities.elapsed and m.utilities.next_water == city.utilities.next_water,"cadence")
	check(not sections.happiness.happiness_vars.has("_worker_supplies"),"worker mode")
	check(fields.join(sections).has("model"),"rebind")
	m.utilities.script = "unexpected"
	check(fields.join(sections).is_empty(),"reject unknown properties")
	m.utilities.erase("script")
	m.zone_designations = {"__city_object":true,"values":{"script":null}}
	check(fields.join(sections).is_empty(),"reject fake object")
	print("SAVE_S1_FIELDS checks=",checks," failures=",failures)
	quit(1 if failures else 0)
