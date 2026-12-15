extends RefCounted
## The meter runs BEFORE the next network solve. Editing a wire, removing a
## consumer or publishing a level-up cannot retroactively change that bill.
## Keep the period's scalar totals and stable account IDs per billing group.
## Never persist graph nodes, load arrays, consumer results, routes or objects.
const WATER_PORTS = ["water_import_port","water_export_port","sewage_export_port"]
const RATES = preload("res://core/power_grid.gd").RATES
const POWER_TOTALS = ["generation_kw","demand_kw","supplied_kw","import_kw","export_kw"]
const WATER_TOTALS = ["demand_m3_day","water_supplied_m3_day","water_import_m3_day","water_export_m3_day",
	"sewage_generated_m3_day","sewage_treated_m3_day","sewage_export_m3_day","unhandled_sewage_m3_day",
	"expense_doth_day","revenue_doth_day"]
const POWER_DISPLAY = ["imported_kwh","exported_kwh","pending_doth"]
const WATER_DISPLAY = ["supplied_m3","treated_m3","pending_doth"]

static func _scalars(source: Dictionary, keys: Array) -> Dictionary:
	var row := {}
	for key in keys: row[key] = float(source[key])
	return row

static func _port(port: Dictionary) -> Dictionary:
	return {"id":port.id,"development":port.development}

static func basis(cadence) -> Dictionary:
	var power := []
	for group in cadence.power_snapshot.groups:
		var row := _scalars(group,POWER_TOTALS)
		row.accounts = PackedInt64Array(group.consumers)
		if not group.ports.is_empty(): row.port = _port(group.trade_port)
		power.append(row)
	var water := []
	for group in cadence.water_snapshot.groups:
		var row := {"water_capacity":group.water_capacity,"sewage_capacity":group.sewage_capacity,
			"accounts":PackedInt64Array(group.consumers),"sewage_generated":group.sewage_generated,
			"demand":group.demand,"returns":float(cadence.returned_demand.get(group.id,0)),
			"water_import":group.water_import,"water_export":group.water_export,"sewage_export":group.sewage_export}
		if group.has("water_import_port"):
			for key in WATER_PORTS: row[key] = _port(group[key])
		water.append(row)
	# Demand includes unconnected lots. Display counters are latched separately
	# at each publication and can lag the live, continuously billed counters.
	return {"power":power,"water":water,"water_totals":_scalars(cadence.water_snapshot,WATER_TOTALS),
		"power_display":_scalars(cadence.power_snapshot.display,POWER_DISPLAY),
		"water_display":_scalars(cadence.water_snapshot.display,WATER_DISPLAY)}

static func _valid(row: Variant, numbers: Array, ports: Array) -> bool:
	if not row is Dictionary: return false
	for k in numbers:
		if not row.get(k) is float or not is_finite(row[k]): return false
	for k in ports:
		if not row.get(k) is Dictionary or not row[k].get("id") is String or not RATES.has(row[k].get("development")): return false
	return true

static func _restore_service(snapshot: Dictionary, water: bool) -> bool:
	# Recreate indicators from the period's uniform group allocation, not the
	# newly solved wiring. Never patch the grid's own last_state or its nodes.
	var membership := {}
	for group in snapshot.groups:
		for id in group.consumers:
			if membership.has(id): return false
			membership[id] = group.id
	snapshot.consumers = snapshot.consumers.duplicate(true)
	for id in snapshot.consumers:
		var service: Dictionary = snapshot.consumers[id]
		service.group = membership.get(id,-1)
		service.connected = service.group != -1
		service.node = -1
		var group: Dictionary = snapshot.groups[service.group] if service.connected else {}
		if not water:
			service.ratio = group.get("ratio",0.0)
			service.powered = service.ratio >= 1.0 - 0.000001
			service.supplied_kw = service.demand_kw * service.ratio
		else:
			service.water_ratio = group.get("water_ratio",0.0)
			service.sewage_ratio = group.get("sewage_ratio",0.0)
			var external := group.has("water_import_port")
			service.has_water = (external or group.get("water_capacity",0) > 0) and service.water_ratio >= 1.0 - 0.000001
			service.has_sewage = (external or group.get("sewage_capacity",0) > 0) and service.sewage_ratio >= 1.0 - 0.000001
			service.water_supplied_m3_day = service.demand_m3_day * service.water_ratio
			service.sewage_generated_m3_day = service.water_supplied_m3_day * service.return_ratio
			service.sewage_handled_m3_day = service.sewage_generated_m3_day * service.sewage_ratio
	return true

static func resume_period(cadence, prior: Variant) -> bool:
	if not prior is Dictionary or not prior.get("power") is Array or not prior.get("water") is Array: return false
	var current := basis(cadence)
	var published: bool = prior.has("water_totals")
	if published:
		if not _valid(prior.water_totals,WATER_TOTALS,[]) or not _valid(prior.get("power_display"),POWER_DISPLAY,[]) or not _valid(prior.get("water_display"),WATER_DISPLAY,[]): return false
		cadence.power_snapshot = cadence.power_snapshot.duplicate()
		cadence.power_snapshot.display = _scalars(prior.power_display,POWER_DISPLAY)
		cadence.water_snapshot.display = _scalars(prior.water_display,WATER_DISPLAY)
		cadence.water_snapshot.merge(_scalars(prior.water_totals,WATER_TOTALS),true)
	if current.power != prior.power:
		var groups := []
		var imported := 0.0
		var exported := 0.0
		for row in prior.power:
			if not row is Dictionary or not _valid(row,POWER_TOTALS,["port"] if row.has("port") else []): return false
			if published and not row.get("accounts") is PackedInt64Array: return false
			var group := _scalars(row,POWER_TOTALS)
			group.id = groups.size()
			group.ports = []
			group.consumers = Array(row.accounts) if published else []
			group.ratio = group.supplied_kw / group.demand_kw if group.demand_kw > 0 else 1.0
			if row.has("port"):
				group.ports.append(row.port)
				group.trade_port = row.port
			imported += row.import_kw
			exported += row.export_kw
			groups.append(group)
		# Preserve the last published totals for the paused HUD, not the grid's cache.
		if not published: cadence.power_snapshot = cadence.power_snapshot.duplicate()
		cadence.power_snapshot.groups = groups
		cadence.power_snapshot.import_kw = imported
		cadence.power_snapshot.export_kw = exported
		if published and not _restore_service(cadence.power_snapshot,false): return false
	if current.water != prior.water:
		var groups := []
		cadence.returned_demand.clear()
		for row in prior.water:
			if not row is Dictionary: return false
			var ports := WATER_PORTS if row.has("water_import_port") else []
			if not _valid(row,["demand","returns","water_capacity","sewage_capacity","water_import","water_export","sewage_export"],ports): return false
			var group: Dictionary = row.duplicate()
			group.id = groups.size()
			if published and (not row.get("accounts") is PackedInt64Array or not _valid(row,["sewage_generated"],[])): return false
			group.consumers = Array(row.accounts) if published else []
			group.erase("accounts")
			group.water_supplied = minf(group.demand,group.water_capacity + group.water_import)
			group.water_ratio = group.water_supplied / group.demand if group.demand > 0 else 1.0
			group.sewage_generated = row.sewage_generated if published else row.returns * group.water_ratio
			group.sewage_treated = minf(group.sewage_generated,group.sewage_capacity)
			group.sewage_ratio = (group.sewage_treated + group.sewage_export) / group.sewage_generated if group.sewage_generated > 0 else 1.0
			cadence.returned_demand[group.id] = row.returns
			group.erase("returns")
			groups.append(group)
		cadence.water_snapshot.groups = groups
		if published and not _restore_service(cadence.water_snapshot,true): return false
	return true
