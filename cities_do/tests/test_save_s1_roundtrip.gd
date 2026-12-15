extends SceneTree

const Save = preload("res://core/save_game.gd")
const Fixture = preload("res://tests/save_s1_fixture.gd")
const Parity = preload("res://tests/test_city_worker_parity.gd")
const CANONICAL := ["buildings", "population", "happiness", "rng_state", "appearance_state",
	"clock_seconds", "funds", "next_id", "development_elapsed", "development_cursor", "society_elapsed"]
const SECTIONS := ["model", "population", "happiness", "view"]
const VIEW := {"map_zoom":0.75, "origin":Vector2(640.5, -80.25), "simulation_speed":3.0}
var checks := 0
var failed := 0
var control
var branch
var fixture
var paths := []

func _initialize(): _run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL SAVE_S1_ROUNDTRIP ", label)
	return ok

func _run():
	for city_seed in Fixture.SEEDS:
		fixture = Fixture.new()
		var passed: bool = _scenario(city_seed)
		Fixture.close(control)
		Fixture.close(branch)
		for path: String in paths:
			for suffix in ["", ".tmp", ".bak"]:
				if FileAccess.file_exists(path + suffix):
					_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix)) == OK, "remove " + path + suffix)
		paths.clear()
		if not passed:
			_check(false, "incomplete seed %d: %s" % [city_seed, fixture.error])
			break
	print("SAVE_S1_ROUNDTRIP checks=%d failed=%d" % [checks, failed])
	quit(1 if failed else 0)

func _scenario(city_seed: int) -> bool:
	control = fixture.town(city_seed)
	branch = fixture.town(city_seed)
	for city in [control, branch]:
		if not _check(Fixture.ready(city), "full-city worker boot"): return false
		if not _check(city.rng.seed == city_seed and city.appearance_rng.seed == (city_seed ^ 0x5f3759df)
				and city.population.rng.seed == (city_seed ^ 0x71294), "independent RNG streams"): return false
	for day in range(1, 6):
		for tick in range((day-1)*Fixture.DAY+1, day*Fixture.DAY+1):
			if not fixture.advance_pair(control, branch, tick): return false
			if not fixture.running(branch.transit_state, tick): return false
			if not _check(control.transit_state == branch.transit_state, "train/bus state at tick %d" % tick): return false
		if not _check(Fixture.ready(control) and Fixture.ready(branch), "idle day %d" % day): return false
		if not _compare_day(day, city_seed): return false
		if day == 2 and not _round_trip(city_seed): return false
	print("S1 seed=", city_seed, " day=", branch.clock.day(), " ticks=", 5*Fixture.DAY,
		" parcels=", branch.zoning_grid.count(), " departures=", fixture.departures, " stuck=0")
	return true

# The raw worker checkpoint also contains worker-private caches and stale copies of
# main-owned meters. Keep the full export contract, but compare this one key at the
# authoritative save boundary (worker checkpoint + main overrides, persistent only).
func _snapshot(city) -> Dictionary:
	var state: Dictionary = city.simulation.export_validation_state()
	var keys: Array = CANONICAL + Parity.WORKER_ONLY_EXPORT_KEYS
	if not _check(state.size() == keys.size() and state.has_all(keys), "complete export key set"): return {}
	var raw: Dictionary = state.checkpoint
	if not _check(raw.has_all(["model", "population", "population_config", "happiness", "happiness_vars"])
			and raw.population == state.population and raw.happiness == state.happiness, "worker checkpoint roots"): return {}
	var sections: Dictionary = Save.capture_sections(city, VIEW.duplicate())
	if not _check(sections.size() == SECTIONS.size() and sections.has_all(SECTIONS), "four sections"): return {}
	var model: Dictionary = sections.model
	if not _check(sections.population.population == state.population and sections.population.population_config == raw.population_config
			and sections.happiness.happiness == state.happiness and model.buildings == state.buildings
			and model.transit_state == state.transit_state, "authoritative worker values"): return {}
	if not _check(model.funds == city.funds and model.power.imported_kwh == city.power.imported_kwh
			and model.water.imported_water_m3 == city.water.imported_water_m3 and model.utilities.elapsed == city.clock.game_seconds
			and model.economic_ledger.days == city.economic_ledger.days and model._treasury_recovered == city._treasury_recovered,
			"main overrides including realized ledger"): return {}
	state.checkpoint = sections
	return state

func _compare_day(day: int, city_seed: int) -> bool:
	var a := _snapshot(control)
	var b := _snapshot(branch)
	if a.is_empty() or b.is_empty(): return false
	var context := "seed %d day %d " % [city_seed, day]
	if not _check(branch.clock.day() == day and b.population.rng_seed == (city_seed ^ 0x71294)
			and not b.population.people.is_empty() and not b.population.households.is_empty()
			and not b.happiness.states.is_empty() and not b.external_infrastructure.is_empty()
			and branch.loans.interest_total > 0 and branch.power.imported_kwh > 0
			and branch.water.imported_water_m3 > 0 and branch.water.exported_sewage_m3 > 0,
			context + "populated, serviced and billed"): return false
	for key in a:
		if key == "checkpoint":
			if not _same_sections(a.checkpoint, b.checkpoint, context): return false
		elif not _check(var_to_bytes(a[key]) == var_to_bytes(b[key]), context + key): return false
	return true

func _same_sections(a: Dictionary, b: Dictionary, context: String) -> bool:
	if not _check(b.size() == SECTIONS.size() and b.has_all(SECTIONS), context + "section names"): return false
	for key in SECTIONS:
		if var_to_bytes(a[key]) != var_to_bytes(b[key]):
			for field in a[key]:
				if not b[key].has(field) or var_to_bytes(a[key][field]) != var_to_bytes(b[key][field]):
					return _check(false, context + key + "." + field)
			return _check(false, context + key + " keys/order")
	return true

func _hashes(header: Dictionary) -> Dictionary:
	var hashes := {}
	for entry: Dictionary in header.get("sections", []):
		var digest: String = entry.get("sha256", "")
		if entry.name not in SECTIONS or hashes.has(entry.name) or digest.length() != 64 or not digest.is_valid_hex_number(): return {}
		hashes[entry.name] = digest
	return hashes

func _round_trip(city_seed: int) -> bool:
	for tag in ["original", "resaved"]:
		var path := "user://s1-roundtrip-%d-%d-%s.cdsave" % [OS.get_process_id(), city_seed, tag]
		for suffix in ["", ".tmp", ".bak"]:
			if not _check(not FileAccess.file_exists(path + suffix), "unused test path"): return false
		paths.append(path)
	var previous = branch
	var before: Dictionary = Save.capture_sections(previous, VIEW.duplicate())
	if not _check(before.size() == 4 and before.has_all(SECTIONS), "pre-save checkpoint"): return false
	var admissions := Fixture.admissions(previous)
	if not _check(admissions == [false, true, false, true], "reciprocal road and rail rules"): return false
	var saved: Dictionary = Save.save(previous, paths[0], VIEW.duplicate())
	if not _check(saved.ok, "save: " + str(saved.get("error", ""))): return false
	Fixture.close(previous)
	branch = null
	var loaded: Dictionary = Save.load_game(paths[0], true)
	if not _check(loaded.ok, "load: " + str(loaded.get("error", ""))): return false
	branch = loaded.city
	if not _check(branch != previous and Fixture.ready(branch) and not loaded.recovered and loaded.view == VIEW, "fresh worker and view"): return false
	var again: Dictionary = Save.save(branch, paths[1], loaded.view)
	if not _check(again.ok, "resave: " + str(again.get("error", ""))): return false
	var first := _hashes(saved.header)
	if not _check(first.size() == 4 and first == _hashes(loaded.header) and first == _hashes(again.header)
			and FileAccess.file_exists(paths[1]), "four identical SHA-256 values"): return false
	for key in SECTIONS:
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(var_to_bytes(before[key]))
		if not _check(first[key] == digest.finish().hex_encode(), "raw section SHA-256: " + key): return false
	if not _same_sections(before, Save.capture_sections(branch, loaded.view), "immediate reload "): return false
	if not _check(Fixture.admissions(branch) == admissions, "overlap and crossing both orders after load"): return false
	var old_grid = previous.zoning_grid
	var grid = branch.zoning_grid
	if not _check(grid != old_grid and grid.count() > 0 and grid.frames == old_grid.frames
			and grid.parcels.keys() == old_grid.parcels.keys() and grid.parcels == old_grid.parcels
			and branch.zone_designations == previous.zone_designations and grid.parcels.has_all(branch.zone_designations.keys()),
			"regenerated frames, ordered parcel IDs, cells and zoning"): return false
	if not _check(branch.buildings.size() == Fixture.ZONES.size(), "private lots restored"): return false
	for i in branch.buildings.size():
		var lot: Dictionary = branch.buildings[i]
		var old: Dictionary = previous.buildings[i]
		if not _check(lot.id == old.id and lot.zone == Fixture.ZONES[i] and lot.frame == old.frame
				and lot.frame == grid.frames.get(lot.frame.id) and lot.front_road_id == old.front_road_id
				and lot.front_road_id == branch.roads[1].parcel_id and lot.front_direction == old.front_direction
				and lot.front_direction == -lot.frame.outward, "lot %d frontage" % lot.id): return false
	return true
