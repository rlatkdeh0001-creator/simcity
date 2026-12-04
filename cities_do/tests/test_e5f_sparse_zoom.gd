extends SceneTree
## Test the retained index directly; no main scene, texture imports or timing.
const Index = preload("res://core/building_visibility_chunks.gd")
const TILE := Vector2(14, 7)

class Member extends Node2D:
	var world_bounds: Rect2
	var visibility_cell: Vector2i
	var visibility_chunk

var index := Index.new()
var members: Array[Member] = []
var checks := 0
var failures := 0

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL " + label)

func add_member(cell: Vector2i, box: Rect2) -> Member:
	var m := Member.new()
	m.visibility_cell = cell
	m.world_bounds = box
	members.append(m)
	index.changed(m, Rect2())
	return m

func remove_member(m: Member):
	index.forget(m)
	members.erase(m)
	m.free()

func step(label: String, size: Vector2, origin: Vector2, zoom: float):
	var screen := Rect2(Vector2.ZERO, size)
	index.update(screen, origin, zoom, TILE)
	var wrong := []
	for m in members:
		var b := m.world_bounds
		var box := Rect2(origin + b.position * zoom, b.size * zoom)
		# Positive/zero: the actual legacy call. With both axes reversed, its
		# strict result requires both endpoints inside; use two zero-size rects
		# to witness that result without invoking Godot with unsupported extents.
		var expected := (screen.intersects(Rect2(box.position, Vector2.ZERO)) and screen.intersects(Rect2(box.end, Vector2.ZERO))) if zoom < 0 else screen.intersects(box)
		if m.visible != expected:
			wrong.append(m.visibility_cell)
	check(wrong.is_empty(), label + ": exhaustive visibility " + str(wrong))

func finish():
	while not members.is_empty():
		remove_member(members.back())
	print("RESULT %d/%d E5f sparse zoom checks passed" % [checks - failures, checks])
	quit(1 if failures else 0)

func _initialize():
	var a := add_member(Vector2i.ZERO, Rect2(0, 0, 16, 16))
	var b := add_member(Vector2i.ONE, Rect2(4000, 4000, 10, 10))
	var size := Vector2(411, 820)
	# Safe prior-stage RED: only a modest positive zoom here. Quit before ANY
	# demo-scale or singular query on a failing implementation (also on --work-bound-only).
	step("bounded sparse query", size, Vector2(4, 4), 0.25)
	check(a.visible and not b.visible, "sparse control has an inside and outside witness")
	var work: int = index.query_visits
	print("E5F_SPARSE_WORK visits=%d active=%d" % [work, index.chunks.size()])
	check(work > 0 and work <= index.chunks.size(), "sparse candidate work bounded by occupied chunks")
	if failures or OS.get_cmdline_user_args().has("--work-bound-only"):
		finish()
		return
	var tiny := 1.0 / 850.0
	step("411-wide demo fit", size, Vector2(360.5, 460 - 700 * tiny), tiny)
	check(a.visible and b.visible and index.query_visits <= 2, "tiny positive visits at most two candidates")
	# Scale the logical screen here too: even a mistaken inverse stays a small trial.
	step("tiny nonzero near strict edge", Vector2(0.01, 0.01), Vector2(-0.0001, 0.0005), 0.000001)
	check(not a.visible and b.visible, "forward fallback uses actual scale, not zero")
	size.x = 410
	step("410-wide collapsed projection", size, Vector2(360, 460), 0)
	check(a.visible and b.visible, "collapsed point inside")
	step("zero at strict edge", size, Vector2(0, 4), 0)
	check(not a.visible and not b.visible, "collapsed point on edge excluded")
	size.x = 409
	step("409-wide reversed demo fit", size, Vector2(359.5, 460 + 700 * tiny), -tiny)
	check(a.visible and b.visible, "reversed demo interior witnesses")
	step("reversed partly across boundary", size, Vector2(8, 8), -1)
	check(not a.visible and not b.visible, "no normalized-rectangle false positive")
	var old := a.world_bounds
	a.world_bounds = Rect2(-40, -40, 8, 8)
	index.changed(a, old)
	step("dirty while reversed", size, Vector2(8, 8), -1)
	check(a.visible and not b.visible, "edited bounds admitted without camera motion")
	remove_member(b)
	step("positive re-entry after removal", size, Vector2.ZERO, 1)
	check(not a.visible and index.nearby.size() <= 1, "previously visible member exits; removed chunk absent")
	step("ordinary pan", size, Vector2(48, 48), 1)
	check(a.visible, "member reappears")
	step("stationary", size, Vector2(48, 48), 1)
	check(index.member_visits == 0 and index.query_visits == 0, "stationary visits neither candidates nor members")
	remove_member(a)
	step("empty tiny", size, Vector2.ZERO, tiny)
	check(index.grid.is_empty() and index.nearby.is_empty() and index.query_visits == 0, "empty sparse camera probes nothing")
	step("empty zero", size, Vector2.ZERO, 0)
	check(index.member_visits == 0 and index.query_visits == 0, "empty zero work")
	# Positive control: many occupied chunks, small ordinary window. Don't replace
	# the empty-bin defect with an unconditional city scan on normal cameras.
	for i in range(64):
		add_member(Vector2i(i, 0), Rect2(i * 500, 0, 8, 8))
	step("dense local re-entry", size, Vector2(4, 4), 1)
	check(index.query_visits > 0 and index.query_visits < index.chunks.size() and index.nearby.size() < index.chunks.size(), "local camera uses the bounded grid window")
	step("collapse populated local grid", size, Vector2(4, 4), 0)
	check(members.back().visible, "previously remote member visible at collapsed interior point")
	step("restore populated local grid", size, Vector2(4, 4), 1)
	check(members.front().visible and not members.back().visible, "old candidates leave on grid re-entry")
	finish()
