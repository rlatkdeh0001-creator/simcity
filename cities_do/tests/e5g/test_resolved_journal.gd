extends "res://tests/e5g/test_e5g_outage_order.gd"
## Exercise independent resolved supply notifications, not building/grid edits.
## Reuse the supplied home and real thread; override the wire-cut scenario only.
func _run() -> void:
	for service in ["water", "power"]:
		live = true
		limited = true # Start both services before boot so no initial upsert dirties them.
		label = service
		if _fixture():
			city.society_changed.disconnect(_publication)
			city.funds = 10 # Stay on the positive side of the balance threshold.
			if _journal_case(service):
				completed += 1
		if city.simulation != null:
			city.simulation.shutdown()
		city = null
		home = {}
	print("E5G_JOURNAL cases=%d checks=%d failures=%d setup=%d" % [completed, checks, failures, setup_failures])
	quit(2 if completed != 2 or setup_failures else int(failures > 0))

func _journal_case(service: String) -> bool:
	var sim = city.simulation
	var u = city.utilities
	city.advance_society(2.0)
	if not _setup(sim.has_pending() and sim.validation_publish() and sim.get_published_tick() == 1, "first worker credit"):
		return false
	sim.resume()
	if not _setup(city.clock.game_seconds == 48.0 and u.elapsed == 0.0 and not u.power_dirty and not u.water_dirty, "warm retained service"):
		return false
	var power_rows: Dictionary = u.power_snapshot.consumers
	var water_rows: Dictionary = u.water_snapshot.consumers
	var key := "has_" + service
	home[key] = false
	sim.note_supply(home)
	_meter(0.5)
	_check(not home[key] and u.elapsed == 12.0, "no early overwrite")
	_meter(0.5)
	_check(home.has_water and home.has_power == (service == "water") and u.elapsed == 24.0, "water deadline")
	_meter(1.0)
	_check(home.has_water and home.has_power and u.elapsed == 48.0, "power deadline")
	_check(u.power_snapshot.consumers[home.id].powered and u.water_snapshot.consumers[home.id].has_water, "unchanged service")
	var unaffected: bool = is_same(power_rows, u.power_snapshot.consumers) if service == "water" else is_same(water_rows, u.water_snapshot.consumers)
	_check(not scene_owned or unaffected, "unaffected service stayed warm")
	city.advance_society(2.0)
	if not _setup(sim.has_pending() and sim.validation_publish() and sim.get_published_tick() == 2, "publish journal"):
		return false
	var state: Dictionary = sim.export_validation_state()
	var rows: Array = state.get("buildings", [])
	if not _setup(rows.size() == 1 and rows[0].id == home.id and state.clock_seconds == 96.0, "worker home"):
		return false
	_check(rows[0].has_power and rows[0].has_water, "coalesced worker flags")
	var episode: Dictionary = city.happiness.inspect(home.id)
	_check(not episode.is_empty() and not episode.has("outage_since"), "no artificial outage")
	return true
