extends RefCounted
## Explicit idle boundary only. Never attach the file's objects to the live city.
const Adapter = preload("res://core/city_simulation_worker.gd")
const Fields = preload("res://core/save_fields.gd")
const Meter = preload("res://core/save_meter.gd")
const Model = preload("res://core/city_model.gd")
const Coordinator = preload("res://core/city_simulation.gd")
const Guard = preload("res://simulation/SaveCheckpointGuard.cs")
const RAIL_STEP = preload("res://core/transit_operations.gd").STEP
const BUS_STEP = preload("res://core/traffic_simulation.gd").FIXED_STEP

static func _drain(city) -> bool:
	var sim = city.simulation
	if sim == null:
		if city.population.tick_active: return false
		if city.happiness.background_enabled:
			city.happiness.suspend_background()
			city.happiness.publish_boundary()
		return true
	if sim._stopped or sim._publishing or sim._replaying: return false
	# A loan and a following paid edit need separate publications. Reuse the
	# coordinator's zero-time edit barrier; do not advance an extra society tick.
	var remaining: int = sim.queued_edit_count() + 3
	while remaining > 0:
		remaining -= 1
		sim.worker.Suspend()
		if not sim.is_ready() or not sim.get_fault().is_empty(): return false
		if sim.has_pending() and not sim._publish(): return false
		if sim.queued_edit_count() == 0 and sim._revision == sim._submitted_revision: return true
		if city.loans.bankrupt: return false
		sim._replay_edits()
		if sim._revision != sim._submitted_revision:
			var requested: bool = sim._loan_flush_requested
			sim._loan_flush_requested = true
			var accepted: bool = sim._submit(city,0.0)
			sim._loan_flush_requested = requested
			if not accepted: return false
	return false

static func capture(city, view: Dictionary) -> Dictionary:
	if not _drain(city): return {}
	var checkpoint := Adapter.capture(city)
	if checkpoint.is_empty(): return {}
	var sections := Fields.split(checkpoint,view)
	var phase: float = city.simulation._elapsed if city.simulation != null else city.get_meta(&"saved_phase",0.0)
	if phase != 0.0: sections.model.coordinator_elapsed = phase
	if city.utilities.started:
		sections.model.utilities.meter_period = Meter.basis(city.utilities)
	# The worker can reuse a canceled edit's ID for automatic construction while
	# a manual placement on main must use the higher, already allocated ID.
	var worker_id: int = sections.model.next_id
	if city.simulation == null and city.get_meta(&"saved_main_next_id",0) == city.next_id:
		worker_id = city.get_meta(&"saved_worker_next_id",city.next_id)
	if worker_id != city.next_id: sections.model.worker_next_id = worker_id
	if city.simulation != null:
		# Revisions and resolved ratios aren't part of the worker's input journal.
		var m: Dictionary = sections.model
		m.city_name = city.city_name
		m.unlock_radius_m = maxf(m.unlock_radius_m, city.unlock_radius_m)
		m.road_topology_revision = city.road_topology_revision
		m.next_external_link_id = city.next_external_link_id
		# F5c contracts settle on main; the worker copy and its funds lag main's payments.
		m.trade = city.trade.duplicate(true)
		m.neighbor_towns = city.neighbor_towns.duplicate(true) # F5d: main-owned like trade
		m.funds = city.funds
		# A create+remove pair can cancel out of the journal after consuming an ID.
		m.next_id = city.next_id
		if city.buildings.size() != m.buildings.size(): return {}
		for i in city.buildings.size():
			var main: Dictionary = city.buildings[i]
			var saved: Dictionary = m.buildings[i]
			if main.id != saved.id: return {}
			for key in Coordinator.UTILITY_KEYS:
				if main.has(key): saved[key] = main[key]
	return sections

static func _failed(message: String) -> Dictionary:
	return {"ok":false,"code":"invalid_state","error":message}

static func _residual(value: Variant, step: float, tolerance: float = 0.0) -> bool:
	return value is float and is_finite(value) and value >= -tolerance and value < step

static func _valid_model(m: Dictionary) -> bool:
	if not m.has_all(["width","height","clock","funds","rng","appearance_rng","roads","buildings","next_id","next_road_id"]): return false
	if m.width <= 0 or m.height <= 0 or not m.clock.get("game_seconds") is float or not is_finite(m.clock.game_seconds): return false
	# S1 saves predating the official map have neither field, regardless of size.
	if m.has("map_id") != m.has("unlock_radius_m"): return false
	var map_id: int = m.get("map_id",0)
	var radius: float = m.get("unlock_radius_m",0.0)
	if map_id not in [0,1] or not is_finite(radius): return false
	if map_id == 0 and radius != 0.0: return false
	if map_id == 1 and (radius < Model.CityMap.radius(0) or radius > Model.CityMap.radius(int(Model.CityMap.data.unlock.population))): return false
	if not Model.validate_transit_lines(m.get("transit_lines",[])).is_empty(): return false
	if m.has("progress") and not Model.Progress.valid(m.progress,m.get("transit_lines",[]),true): return false
	if m.has("service_events") and not Model.ServiceEvents.valid(m.service_events):return false
	if m.has("trade") and not Model.Trade.valid(m.trade):return false # F5b and older saves have no contracts
	if m.has("neighbor_towns") and not Model.NeighborTowns.valid(m.neighbor_towns):return false # F5c and older saves keep the seeded start
	if not Model.TransitRoutes.snapshot_error(m.get("transit_routes",[]),m.width,m.height).is_empty(): return false
	var transit: Dictionary = m.get("transit_state",{})
	if not transit.get("seconds") is float or not is_finite(transit.seconds): return false
	for key in ["trains","lines","bus"]:
		if not transit.get(key) is Dictionary: return false
	if not _residual(transit.get("accumulator",0.0),RAIL_STEP,0.0000001): return false
	if not _residual(transit.bus.get("accumulator",0.0),BUS_STEP,0.0000001): return false
	var config: Dictionary = m.get("config",{})
	var interval: float = config.get("development_interval_seconds",2.0)
	var block: float = config.get("parcel_block_length",8.0)
	# Neither a vanishing subdivision nor an unbounded step can be consumed safely.
	if not is_finite(interval) or interval < RAIL_STEP or interval > 3600.0: return false
	if not is_finite(block) or block < 0.01: return false
	if not _residual(m.get("coordinator_elapsed",0.0),interval): return false
	for road: Dictionary in m.roads:
		if not road.has_all(["points","kind","width","lanes","parcel_id"]): return false
		for key in ["points","zoning_source_points"]:
			if not road.has(key): continue
			if not road[key] is PackedVector2Array or road[key].size() < 2: return false
			for point: Vector2 in road[key]:
				if not point.is_finite() or point.x < 0 or point.y < 0 or point.x > m.width or point.y > m.height: return false
	var worker_id: Variant = m.get("worker_next_id",m.next_id)
	if not m.next_id is int or not worker_id is int or worker_id < 1 or worker_id > m.next_id: return false
	var used := {}
	for b: Dictionary in m.buildings:
		if not b.has_all(["id","level","x","y","size","zone"]) or b.zone not in ["residential","commercial","industrial"]: return false
		if not b.id is int or b.id in used or b.id >= worker_id: return false
		used[b.id] = b
	for lot in m.get("public_facilities",{}).get("lots",[]):
		if not lot is Dictionary or not lot.has_all(["id","public_asset_id","position","polygon"]): return false
		if not lot.id is int or lot.id in used or lot.id >= worker_id: return false
		used[lot.id] = lot
	var waste:Dictionary=m.get("service_events",{}).get("state",{}).get("waste",{})
	if not waste.is_empty() and not Model.ServiceEvents.Waste.valid_lots(waste,used):return false
	for grid in [m.get("power",{}),m.get("water",{}).get("geometry",{})]:
		for wire in grid.get("wires",[]):
			if not wire is Dictionary or not wire.get("samples") is Array: return false
			for sample in wire.samples:
				if not sample is Dictionary or not sample.has_all(["position","service"]): return false
	return true

static func _valid_cores(checkpoint: Dictionary) -> bool:
	var p: Dictionary = checkpoint.population
	var h: Dictionary = checkpoint.happiness
	if not p.get("people") is Array or not p.get("households") is Array: return false
	if not p.get("rng_seed") is int or not p.get("rng_state") is int: return false
	if not h.has_all(["configuration","buildings","facilities","roads","states","assignments","elapsed","next_day","bucket","assigned","city_happiness"]): return false
	if not h.states is Dictionary or not h.roads is PackedFloat64Array: return false
	for row in h.states.values():
		if not row is Dictionary:return false
		var credit:Variant=row.get("garbage_credit",0.0)
		if not Model.ServiceEvents.Waste.quantity(credit) or credit>Model.ServiceEvents.Waste.Rules.data.happiness_loss+1e-8:return false
	# Import alone doesn't exercise the next day's loop or bucket lookup.
	if not h.bucket is int or h.bucket < 0 or h.bucket >= 75: return false
	if not h.elapsed is float or not is_finite(h.elapsed) or h.elapsed < 0.0: return false
	if not h.next_day is float or not is_finite(h.next_day) or h.next_day <= h.elapsed: return false
	var day: float = Model.Clock.GAME_SECONDS_PER_DAY
	if h.next_day + day <= h.next_day or h.next_day - h.elapsed > day + 1e-8: return false
	if fmod(h.next_day,day) != 0.0: return false
	if not h.configuration is Dictionary or not h.buildings is Array or not h.facilities is Array or not h.assignments is Array: return false
	if not p.get("workplaces",{}) is Dictionary: return false
	if p.has("tax_policy"):
		var tax: Variant = p.tax_policy
		if not tax is Dictionary or not tax.get("policy") is Dictionary or not tax.policy.get("enabled") is bool: return false
		for key in ["last_basis","last_assessed","last_collected"]:
			if not tax.get(key) is Array or tax[key].size() != 9: return false
		for key in ["household_finances","moving_state"]:
			if not tax.get(key,{}) is Dictionary: return false
	if p.has("labor_policy"):
		if not p.labor_policy is Dictionary or not p.labor_policy.get("inbound") is Array or not p.labor_policy.get("outbound") is Array: return false
	for person in p.people:
		if not person is Dictionary or not person.has_all(["id","household_id","age_years","education","origin","workplace_id","job_stage"]): return false
		if not person.has("education_target"):
			if person.has("education_days") or person.has("education_wait_days") or person.has("education_ended"):return false
			continue # Pre-F3 saves and residents with no course history.
		for key in ["education_target","education_days","education_wait_days"]:
			if not person.get(key) is int or person[key]<0:return false
		var life:Dictionary=Model.ServiceEvents.Life.data
		if not person.get("education_ended") is bool or person.education_target>life.study_years.size():return false
		if person.education_target==0:
			if not person.education_ended or person.education_days!=0 or person.education_wait_days!=0:return false
		elif person.education_ended or person.education!=mini(2,person.education_target-1):return false
		elif person.education_days>=life.study_years[person.education_target-1]*Model.Clock.DAYS_PER_YEAR:return false
		elif person.education_wait_days>=life.max_wait_years*Model.Clock.DAYS_PER_YEAR:return false
	for household in p.households:
		if not household is Dictionary or not household.has_all(["id","home_id"]): return false
	return Guard.new().CanImport(p,checkpoint.population_config,h)

static func _restore_appearance(city) -> bool:
	var assets := {}
	for entry in city.catalog.all_appearances(): assets[entry.id] = true
	for b in city.buildings:
		var id: String = b.get("asset_id","")
		if id.is_empty() or assets.has(id): continue
		var matches: Array = city.catalog.eligible(b)
		if matches.is_empty(): return false
		b.asset_id = matches[0] # No RNG consumption on migration.
		push_warning("없는 건물 %s을 같은 크기의 %s로 교체했습니다." % [id,b.asset_id])
	return true

static func restore(sections: Dictionary, restart_worker: bool) -> Dictionary:
	var checkpoint := Fields.join(sections)
	if not checkpoint.is_empty() and checkpoint.population.get("tax_policy") is Dictionary:
		var version: Variant = checkpoint.population.tax_policy.get("version")
		if not version is int: return _failed("세금 저장 버전이 올바르지 않습니다.")
		if version != 1:
			return {"ok":false,"code":"newer_version" if version > 1 else "old_version","error":"지원하지 않는 세금 저장 버전입니다."}
	if checkpoint.is_empty() or not _valid_model(sections.model) or not _valid_cores(checkpoint):
		return _failed("도시 저장 내용이 올바르지 않습니다.")
	var m: Dictionary = sections.model
	# Early F2 saves could enable a penalty without its benefit. Keep the swap timer.
	if m.has("progress"):
		var progress:Dictionary = m.progress.duplicate(true)
		for slot:Dictionary in progress.slots:
			if slot.active and Model.Progress.eligibility(slot.id,m.get("transit_lines",[])) == "pending":
				slot.active = false
				checkpoint.happiness_vars.values.dirty = true
		checkpoint.model.values.progress = progress
	# Rebuild with the original order, including off-ground rail exclusions. Do not
	# treat the rebuild as a player edit (generation counters and orientation).
	var layout = Model.new(m.width,m.height,m.rng.seed)
	for lot in m.get("public_facilities",{}).get("lots",[]):
		if not layout.public_facilities.entries.has(lot.public_asset_id): return _failed("등록되지 않은 공공시설입니다.")
	var geometry := {}
	for key in ["map_id","unlock_radius_m","config","roads","transit_routes","zone_designations"]:
		if checkpoint.model.values.has(key): geometry[key] = checkpoint.model.values[key]
	Adapter._restore_object(layout,{"values":geometry})
	layout._update_zoning_for_road({})
	if layout.zone_designations != m.get("zone_designations",{}): return _failed("도로와 구획 지정이 맞지 않습니다.")
	var adapter = Adapter.new()
	if not adapter.boot(checkpoint).ok: return _failed("도시를 구성할 수 없습니다.")
	var city = adapter.city
	city._detached_worker = false
	for key in Fields.REBUILD.model.split(" "):
		if key.begins_with("road_") or key.begins_with("junction") or key.begins_with("zoning_") or key == "intersection_regions":
			city.set(key,layout.get(key))
	if not _restore_appearance(city): return _failed("같은 크기로 대체할 건물이 없습니다.")
	city.public_facilities.sync_waste_power(Model.ServiceEvents.Waste.power(city.service_events.state.waste))
	city.power.rebuild()
	city.water.geometry.rebuild()
	if city.utilities.started:
		# Metering reads the last service totals before solving its next period.
		# Reconstruct those totals without re-timing an outage observation.
		var changes: Dictionary = city.happiness.supply_changes.duplicate(true)
		city.utilities.started = false
		city.utilities.start()
		if m.utilities.has("meter_period") and not Meter.resume_period(city.utilities,m.utilities.meter_period):
			return _failed("계량 기준이 올바르지 않습니다.")
		for i in city.buildings.size():
			var row: Dictionary = city.buildings[i]
			var prior: Dictionary = m.buildings[i]
			for key in Coordinator.UTILITY_KEYS:
				if prior.has(key): row[key] = prior[key]
				else: row.erase(key)
		city.happiness.supply_changes = changes
	city.utilities.mark_dirty()
	if restart_worker:
		# initialize() synchronously takes an owned copy before starting the thread.
		city.next_id = m.get("worker_next_id",m.next_id)
		city.enable_simulation_worker()
		city.next_id = m.next_id
		city.simulation.worker.Suspend()
		if not city.simulation.is_ready():
			city.simulation.shutdown()
			return _failed("저장한 도시의 시뮬레이션을 다시 시작할 수 없습니다.")
		city.simulation._elapsed = m.get("coordinator_elapsed",0.0)
	else:
		if m.has("coordinator_elapsed"): city.set_meta(&"saved_phase",m.coordinator_elapsed)
		if m.has("worker_next_id"):
			city.set_meta(&"saved_main_next_id",m.next_id)
			city.set_meta(&"saved_worker_next_id",m.worker_next_id)
	return {"ok":true,"city":city,"view":sections.view}
