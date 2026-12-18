extends RefCounted
## Only names in KEEP may reach the worker's property binder. A new variable
## needs a decision here even when its entire component is reconstructed.
const Model = preload("res://core/city_model.gd")
const GRID = "bounds plants wires ports next_id revision imported_kwh exported_kwh pending_doth"
const GRAPH = "nodes adjacency graph_revision _network_cache last_state"
const KEEP = {
	"service_events": "state rng",
	"model": "difficulty city_name funds width height map_id unlock_radius_m progress service_events appearance_rng rng config clock population_enabled happiness_enabled " +
		"buildings roads road_topology_revision zone_designations next_id next_road_id external_infrastructure next_external_link_id public_facilities " +
		"transit_routes next_transit_route_id transit_lines next_transit_line_id transit_state population happiness commuting _commuting_generation society_elapsed development_elapsed development_cursor " +
		"loans _treasury_recovered _tax_production _tax_day_economy economic_ledger _upkeep_day _upkeep_per_day power water utilities trade neighbor_towns",
	"config": "size_weights score_threshold neighbor_chance max_chain road_access_distance road_width zoning_depth parcel_block_length parcel_turn_degrees parcel_max_deviation development_interval_seconds development_max_steps development_checks_per_step",
	"clock": "game_seconds",
	"public_facilities": "lots",
	"power": GRID,
	"water.geometry": GRID,
	"water": "geometry tariffs pending_doth water_purchase_doth sewage_disposal_doth water_sales_doth facilities supplied_m3 treated_m3 imported_water_m3 exported_water_m3 exported_sewage_m3",
	"utilities": "started elapsed next_power next_water",
	"loans": "config principal carry last_command_result last_day negative_days evaluated_day bankrupt interest_total forced_repayment_total",
	"economic_ledger": "seconds days",
	"commuting": "planner",
	"commuting.planner": "_config _day _neighbors",
	# Core and citizen RNG travel via ExportCityCheckpoint, not Object serialization.
	"population": "core config rng",
	"happiness": "core dirty last_count signature city_average supply_changes",
}
const REBUILD = {
	"service_events": "markers notices",
	"model": "catalog simulation _detached_worker zoning_grid zoning_lattices road_crosswalks road_stop_lines intersection_regions road_pavement road_asphalt road_medians road_lane_marks road_branch_edge_marks road_direction_arrows junction_pavement junction_asphalt junctions road_joins road_visuals _commuting_summary _labor_world_dirty society_frozen_cycles _loan_view",
	"zoning_grid": "chunks frames parcels",
	"catalog": "entries lodging_by_id",
	"public_facilities": "balance entries subway_platform owner_reference city",
	"public_facilities.balance": "values units valid",
	"power": GRAPH,
	"water.geometry": GRAPH,
	"utilities": "owner power_dirty water_dirty power_generation water_generation power_snapshot water_snapshot returned_demand export_price_dirty _export_multiplier",
	"utilities.power_cache": "loads buildings inputs",
	"utilities.water_cache": "loads buildings inputs",
	"commuting": "last_plan last_apply _stamp",
	"population": "_people _households _workplaces _views _legacy_hash _config_hash _depth _geometry_transport _labor_owner _labor_enabled _read_view people households workplaces next_person next_household elapsed_days birth_day tick_active demand_full_scans",
	"happiness": "owner records bound _read_view background_enabled _worker_supplies",
}

static func _path(parent: String, key: String) -> String:
	return key if parent == "model" else parent + "." + key

static func audit(city) -> Array:
	var errors := []
	var components := {"model":city}
	for path: String in KEEP.keys() + REBUILD.keys():
		if components.has(path): continue
		var component = city
		for part in path.split("."):
			component = component.get_meta(part) if component.has_meta(part) else component.get(part)
		components[path] = component
	for path: String in components:
		var names: Array = Array(KEEP.get(path, "").split(" ", false)) + Array(REBUILD.get(path, "").split(" ", false))
		for field in components[path].get_property_list():
			if int(field.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var key := str(field.name)
				if not names.has(key): errors.append(path + "." + key)
				else: names.erase(key)
		for leftover in names: errors.append(path + "." + leftover)
	return errors

static func _select(snapshot: Dictionary, path: String) -> Dictionary:
	var result := {}
	for key in KEEP[path].split(" "):
		if not snapshot.values.has(key): continue
		var child := _path(path,key)
		var value: Variant = snapshot.values[key]
		result[key] = _select(value,child) if KEEP.has(child) else value
	return result

static func split(checkpoint: Dictionary, view: Dictionary) -> Dictionary:
	return {
		"model": _select(checkpoint.model,"model"),
		"population": {"population":checkpoint.population,"population_config":checkpoint.population_config},
		"happiness": {"happiness":checkpoint.happiness,"happiness_vars":_select(checkpoint.happiness_vars,"happiness")},
		"view": view,
	}

# Construct binding instructions ourselves; never accept such instructions from disk.
static func _wrap(values: Dictionary, path: String, target) -> Dictionary:
	var allowed: PackedStringArray = KEEP[path].split(" ")
	var bound := {}
	for key in values:
		if path == "utilities" and key == "meter_period": continue # ledger input; never a property
		if path == "model" and key in ["coordinator_elapsed","worker_next_id"]: continue # coordinator-only state
		if not key is String or key not in allowed: return {}
		if path == "model" and key in ["population","happiness"]: return {}
		if path == "happiness" and key == "core": return {}
	for key in allowed:
		if not values.has(key): continue # missing optional fields retain constructor defaults
		var value: Variant = values[key]
		var child := _path(path,key)
		var base: Variant = target.get(key)
		if KEEP.has(child):
			if not value is Dictionary: return {}
			value = _wrap(value,child,base)
			if value.is_empty(): return {}
		elif base is RandomNumberGenerator:
			if not value is Dictionary or not value.get("seed") is int or not value.get("state") is int: return {}
			value = {"__city_rng":true,"seed":value.seed,"state":value.state}
		elif value is Dictionary and (value.has("__city_rng") or value.has("__city_object")):
			return {}
		elif base == null:
			if value != null and not (value is int or value is float): return {}
		elif typeof(base) != typeof(value): return {}
		elif value is Array and base.is_typed():
			for element in value:
				if typeof(element) != base.get_typed_builtin(): return {}
		bound[key] = value
	return {"__city_object":true,"values":bound}

static func join(sections: Dictionary) -> Dictionary:
	var p: Dictionary = sections.population
	var h: Dictionary = sections.happiness
	if not p.get("population") is Dictionary or not p.get("population_config") is Dictionary: return {}
	if not h.get("happiness") is Dictionary or not h.get("happiness_vars") is Dictionary: return {}
	var fresh = Model.new()
	var model := _wrap(sections.model,"model",fresh)
	var happiness_vars := _wrap(h.happiness_vars,"happiness",fresh.happiness)
	if model.is_empty() or happiness_vars.is_empty(): return {}
	return {"model":model,"population":p.population,"population_config":p.population_config,
		"happiness":h.happiness,"happiness_vars":happiness_vars}
