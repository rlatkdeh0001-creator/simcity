extends SceneTree
## Frozen at 803572f: hash ordered (ID, owner frame, u, v, exact polygon vertices).
## Neither the optional bounds field nor timing is part of the geometry oracle.
const City = preload("res://core/city_model.gd")
const Parcels = preload("res://core/road_parcels.gd")
const BASELINE := {
	"mixed": [1151, "01117d82dd8f768ebaac0e473033c37e381affe772a49a9116b6792307e648e5"],
	"added": [1259, "af31caccb18c8787ebe84d190be4ad72ecc5de2e6ab6a7822a26757cc7e8160e"],
	"moved": [1445, "c75a7f7ad7476f286fafb82f405236bee870468a62b5b8b311d07af9ccfcaf32"],
	"removed": [1341, "7ec2cc2ecb8ea6b465f600395ce452c5b4bee2f8ad095530218d407347dd6b6d"],
}
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func snapshot(city, label: String) -> void:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var exact_bounds := true
	for id: String in city.zoning_grid.parcels:
		var parcel: Dictionary = city.zoning_grid.parcels[id]
		digest.update(var_to_bytes([id, parcel.id, parcel.frame.id, parcel.frame.road_index, parcel.u, parcel.v, parcel.polygon]))
		exact_bounds = exact_bounds and parcel.get("bounds") == Parcels.bounds(parcel.polygon)
	var result := [city.zoning_grid.count(), digest.finish().hex_encode()]
	print("ZONING_LAYOUT ", label, " ", JSON.stringify(result))
	check(result == BASELINE.get(label), label + ": same count, ownership, ID order and bit-exact polygons as main")
	check(exact_bounds, label + ": saved bounds match the current polygons")

func road(points: Array, id: int, levels: Array = []) -> Dictionary:
	var record := {"points":PackedVector2Array(points), "kind":"local", "width":2.5, "lanes":2, "parcel_id":id}
	if not levels.is_empty():record["heights_m"] = PackedFloat64Array(levels)
	return record

func run() -> void:
	var city = City.new(112,112)
	# Append restored roads in their ownership order, as in the retained fixture.
	city.roads.append(road([Vector2(5,32),Vector2(88,32)],11))
	city.roads.append(road([Vector2(21,32),Vector2(21,76)],14))
	city.roads.append(road([Vector2(8,40),Vector2(51,40),Vector2(75,49)],19))
	city.roads.append(road([Vector2(30,18),Vector2(30,70)],25,[10,10]))
	city.roads.append(road([Vector2(40,18),Vector2(40,70)],29,[-10,-10]))
	city.roads.append(road([Vector2(55,16),Vector2(55,80)],37,[0,-10]))
	city.next_road_id=40
	city._update_zoning_for_road({})
	check(not city.junctions.is_empty(), "fixture contains real junction geometry")
	snapshot(city,"mixed")
	var edit: Dictionary = city.add_road(PackedVector2Array([Vector2(79,25),Vector2(93,52)]))
	check(edit.ok,"actual road addition accepted")
	snapshot(city,"added")
	# A restored edit can retain IDs but change the world polygons and cross buckets.
	city.roads[0].points=PackedVector2Array([Vector2(5,64),Vector2(88,64)])
	city._update_zoning_for_road(city.roads[0])
	snapshot(city,"moved")
	var region:=Rect2i(28,55,20,19)
	var hits: Array = city.zoning_grid.parcels_in(region).map(func(p):return p.id)
	var exact: Array = city.zoning_grid.parcels.values().filter(func(p):return Rect2(region).intersects(Parcels.bounds(p.polygon))).map(func(p):return p.id)
	hits.sort();exact.sort()
	check(not exact.is_empty() and hits==exact,"spatial query after moving a road matches a full polygon scan")
	# Older city checkpoints have the same polygons/IDs but no derived bounds.
	if not exact.is_empty():
		var old_record: Dictionary = city.zoning_grid.parcels[exact.front()]
		old_record.erase("bounds")
		var restored_hits: Array = city.zoning_grid.parcels_in(region).map(func(p):return p.id)
		restored_hits.sort()
		check(restored_hits==exact and old_record.get("bounds")==Parcels.bounds(old_record.polygon),"old checkpoint regenerates missing bounds without changing membership")
	city.roads.remove_at(1)
	city._update_zoning_for_road({})
	snapshot(city,"removed")
	print("RESULT %d/%d zoning rebuild parity checks passed" % [checks-failures,checks])
	quit(int(failures != 0))
