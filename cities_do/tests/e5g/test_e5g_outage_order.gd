extends SceneTree
## Run unchanged in both staged projects. All times below are accepted game seconds.
## At 1x, 1/8 second gives exactly 3 game seconds; the default society step is 48.
const Model = preload("res://core/city_model.gd")
const FRAME := 0.125
const EPS := 1.0e-9 # Money and volumes only. Clocks, deadlines and flags are exact.

var city
var home: Dictionary
var line: PackedVector2Array
var wire_id: int
var live: bool
var limited: bool
var scene_owned: bool
var label: String
var publications: int
var checks := 0
var failures := 0
var setup_failures := 0
var completed := 0

func _initialize() -> void:
	_run.call_deferred()

func _setup(ok: bool, what: String) -> bool:
	if not ok:
		setup_failures += 1
		printerr("SETUP_FAIL %s %s" % [label, what])
	return ok

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL %s clock=%s meter=%s %s" % [label, city.clock.game_seconds, city.utilities.elapsed, what])

func _near(actual: float, expected: float, what: String) -> void:
	_check(absf(actual - expected) < EPS, "%s got=%.12f expected=%.12f" % [what, actual, expected])

func _meter(seconds: float) -> Dictionary:
	# Mirror main.gd on both versions. The candidate's default public path
	# deliberately invalidates retained loads and would miss the live cache.
	if scene_owned:
		return city.call(&"advance_utilities", seconds, true)
	return city.advance_utilities(seconds)

func _fixture() -> bool:
	city = Model.new(100, 100, 42)
	home = {}
	publications = 0
	var arity := -1
	for method: Dictionary in city.get_method_list():
		if method.name == "advance_utilities":
			arity = method.args.size()
			break
	if not _setup(arity == 1 or arity == 2, "known advance_utilities signature"):
		return false
	scene_owned = live and arity == 2
	print("E5G_PATH %s arity=%d scene_owned=%s" % [label, arity, scene_owned])
	if not _setup(Model.Clock.SCALE == 24.0 and city.config.development_interval_seconds == 2.0,
			"production clock and society interval"):
		return false
	if not _setup(city.add_road(PackedVector2Array([Vector2(10, 40), Vector2(90, 40)])).ok, "road"):
		return false
	for parcel: Dictionary in city.zoning_grid.parcels.values():
		if parcel.center.distance_to(Vector2(50, 40)) > 8.0:
			continue
		var placed: Dictionary = city.add_building_at(parcel.center, "residential")
		if placed.ok:
			home = placed.building
			break
	if not _setup(not home.is_empty(), "road-front home"):
		return false
	# Exactly 1 kWh/s and 0.1 m³/s from the y_min neighbor. No disposal charge.
	home.power_demand_kw = 3600.0
	home.water_demand_m3_day = 8640.0
	home.sewage_return_ratio = 0.0
	city.population.enable_geometry_transport(city.buildings)
	city.population.sync(city.buildings)
	line = PackedVector2Array([Vector2(200, 0), Vector2(200, 160)])
	var installed: Dictionary = city.power.add_wire(line)
	if not _setup(installed.ok and city.water.add_pipe(line).ok, "independent import links"):
		return false
	wire_id = installed.wire.id
	city.funds = 0 if limited else 10
	city.power.pending_doth = 0.15 if limited else 0.0
	city.water.pending_doth = 0.15 if limited else 0.0
	# A pre-supplied budget fixture avoids a boot supply upsert: the threshold
	# must invalidate the clean cached solve with no grid or building edit.
	if limited:
		city.utilities.start()
	if live:
		city.enable_simulation_worker()
		var sim = city.simulation
		if not _setup(sim != null and sim.worker != null, "native facade"):
			return false
		sim.worker.Suspend() # Join boot; this must not submit or mint credit.
		if not _setup(sim.is_ready() and sim.worker.GetWorkerThread() > 0
				and sim.worker.GetWorkerThread() != OS.get_thread_caller_id(), "native thread: " + sim.get_fault()):
			return false
	if not limited:
		city.utilities.start() # Ordinary main._ready ordering: attach, then solve.
	var boot := _meter(0.0)
	if not _setup(home.get("has_power", false) and home.get("has_water", false)
			and boot.power.import_kw == 3600.0 and boot.water.water_import_m3_day == 8640.0,
			"T0 actual power and water imports"):
		return false
	_sample(boot, 0)
	return _setup(city.society_changed.connect(_publication) == OK, "society observer")

func _publication() -> void:
	# In the live frame this signal is AFTER publication but BEFORE automatic
	# resubmission. Export only in this idle slot, never read worker-owned rows.
	publications += 1
	var t := publications * 48
	var outage := t == (144 if live else 96)
	var before_meter := t - (48 if live else 3)
	_check(city.clock.game_seconds == t and city.utilities.elapsed == before_meter,
			"publication %d precedes its frame meter" % publications)
	_check(home.has_power == (before_meter < 48 or before_meter >= 96) and home.has_water,
			"older society result preserves current main service")
	if live:
		var sim = city.simulation
		_check(not sim.has_pending() and sim.get_published_tick() == publications, "idle published slot")
		var state: Dictionary = sim.export_validation_state()
		sim.worker.SetValidationGate(true) # Export opens it; hold the next real submission.
		var rows: Array = state.get("buildings", [])
		_check(state.get("clock_seconds", -1) == t and rows.size() == 1 and rows[0].id == home.id
				and rows[0].get("has_power") == (not outage) and rows[0].get("has_water") == true,
				"published detached flags at %d expected power=%s water=true" % [t, not outage])
		if rows.size() == 1:
			print("E5G_WORKER %s tick=%d clock=%s power=%s water=%s" % [label, sim.get_published_tick(),
					state.get("clock_seconds"), rows[0].get("has_power"), rows[0].get("has_water")])
	# The society owner consumes the *preceding* resolved row. The live owner
	# additionally has one already submitted tick; don't backdate either edge.
	var episode: Dictionary = city.happiness.inspect(home.id)
	_check(not episode.is_empty() and (episode.get("outage_since", -1) == t if outage
			else not episode.has("outage_since")), "published outage episode at %d" % t)
	print("E5G_SOCIETY %s clock=%s meter=%s outage_since=%s" % [label, city.clock.game_seconds,
			city.utilities.elapsed, episode.get("outage_since", "-")])

func _sample(snapshot: Dictionary, t: int) -> void:
	var u = city.utilities
	var expected_clock := ceili(t / 48.0) * 48 if live else t
	_check(city.clock.game_seconds == expected_clock and u.elapsed == t, "accepted clock and metering credit at %d" % t)
	var p := 1 + floori(t / 48.0)
	var w := 1 + floori((t + 24) / 48.0)
	_check(u.power_generation == p and u.water_generation == w and u.next_power == 48 * p
			and u.next_water == 48 * w - 24, "staggered generations and deadlines at %d" % t)
	var on := t < 48 or t >= 96
	var power: Dictionary = snapshot.power.consumers[home.id]
	var water: Dictionary = snapshot.water.consumers[home.id]
	_check(is_same(city.find_building(home.id), home) and home.has_power == on
			and home.power_ratio == (1.0 if on else 0.0) and power.powered == on
			and power.ratio == home.power_ratio and power.connected == (on or limited)
			and snapshot.power.import_kw == (3600.0 if on else 0.0), "resolved power at %d" % t)
	_check(home.has_water and home.water_ratio == 1.0 and water.has_water and water.water_ratio == 1.0,
			"water independent of power outage at %d" % t)
	if not limited and ((t >= 12 and t < 48) or (t >= 60 and t < 96)):
		_check(u.power_dirty, "wire edit still pending at %d" % t)
	if limited and (t == 45 or t == 93):
		_check(not u.power_dirty, "budget edge must exercise a clean grid")
	if t % 48 == 0:
		_check(not u.power_dirty, "power dirty cleared at deadline")

	# Topology: the disconnected snapshot bills no power for (48,96],
	# including the frame that restores the wire's service. Budget: at 45s
	# only .012 remains. Power costs .0072; only .0048 buys water (0.12 m³).
	var kwh := minf(t, 48.0) + maxf(t - 96.0, 0.0)
	var m3 := t * 0.1
	if limited and t >= 48:
		# At 60s we inject cash, not a solve. The intact group still has
		# demand, so paid volume resumes before its next zero-duration solve.
		kwh = 48.0 + maxf(t - 60.0, 0.0)
		m3 = 4.62 + maxf(t - 60.0, 0.0) * 0.1
	var carry := 0.15 if limited else 0.0
	var cash := (1 if t >= 60 else 0) if limited else 10
	_near(city.power.imported_kwh, kwh, "power-first kWh")
	_near(city.water.imported_water_m3, m3, "water residual m³")
	_near(city.water.supplied_m3, m3, "delivered m³")
	_near(city.power.pending_doth, carry - kwh * 0.0024, "power carry")
	_near(city.water.pending_doth, carry - m3 * 0.04, "water carry")
	_check(city.funds == cash, "integer treasury")
	_near(city.treasury_balance(), cash + 2 * carry - kwh * 0.0024 - m3 * 0.04, "unclamped treasury")
	if t % 48 == 0:
		_near(snapshot.power.display.imported_kwh, kwh, "power display latched after billing")
	if t % 48 == 24:
		_near(snapshot.water.display.supplied_m3, m3, "water display latched after billing")


func _exercise() -> bool:
	var sim = city.simulation
	if live:
		sim.worker.SetValidationGate(true)
		city.advance_society(2.0)
		if not _setup(sim.has_pending() and sim.worker.IsBusy(), "gated first step"):
			return false
		_sample(_meter(2.0), 0)
		city.advance_society(2.0) # Busy cycle is dropped, not deferred credit.
		_sample(_meter(2.0), 0)
		_check(city.society_frozen_cycles == 1 and sim.get_published_tick() == 0, "one dropped cycle")
		city.advance_society(2.0 - FRAME)
		_sample(_meter(2.0 - FRAME), 0)
	for t in range(3, 145, 3):
		if live and t % 48 == 3:
			sim.worker.Suspend() # Completion alone cannot grant even one frame.
			if not _setup(sim.worker.IsComplete(), "completed step: " + sim.get_fault()):
				return false
			_sample(_meter(FRAME), t - 3)
		city.advance_society(FRAME) # Normal publish -> submit -> meter order.
		var snapshot := _meter(FRAME)
		if live:
			_check(sim.has_pending() and sim.worker.IsBusy() and sim.get_published_tick() == ceili(t / 48.0),
					"real pending successor during accepted metering")
		if t == 12 and not limited:
			if not _setup(city.power.remove_wire(wire_id), "cut actual import wire"):
				return false
		if t == 60:
			if limited:
				city.funds += 1
			elif not _setup(city.power.add_wire(line).ok, "replace actual import wire"):
				return false
		if t == 12 or t == 60:
			snapshot = _meter(0.0) # Dirty and paused: no instant solve.
		_sample(snapshot, t)
		if t == 48 or t == 96:
			print("E5G_EDGE %s clock=%s meter=%s power=%s water=%s kWh=%.9f m3=%.9f" % [label,
					city.clock.game_seconds, city.utilities.elapsed, home.has_power, home.has_water,
					city.power.imported_kwh, city.water.imported_water_m3])
	if live:
		# Drain the restoration submission without issuing a fifth tick.
		if not _setup(sim.validation_publish(), "final publication: " + sim.get_fault()):
			return false
		_check(not sim.has_pending() and sim.get_published_tick() == 4 and city.clock.game_seconds == 192
				and city.utilities.elapsed == 144, "drained restoration has unspent credit")
		sim.resume()
		# A 96s request can spend the last 48s of published credit once, not twice.
		_sample(_meter(4.0), 192)
		_sample(_meter(FRAME), 192)
	_check(publications == (4 if live else 3), "all society observations")
	return true

func _run() -> void:
	for worker_mode in [false, true]:
		for budget_mode in [false, true]:
			live = worker_mode
			limited = budget_mode
			label = ("live" if live else "sync") + ("/budget" if limited else "/wire")
			if _fixture() and _exercise():
				completed += 1
			if city.society_changed.is_connected(_publication):
				city.society_changed.disconnect(_publication)
			if city.simulation != null:
				city.simulation.shutdown()
			city = null
			home = {}
	print("RESULT e5g_outage_order cases=%d checks=%d behavior_failures=%d setup_failures=%d" % [completed, checks, failures, setup_failures])
	quit(2 if setup_failures > 0 or completed != 4 else (1 if failures > 0 else 0))
