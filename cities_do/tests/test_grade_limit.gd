extends SceneTree
## A single grade cap for all profiles. Segment grade and run rounding are distinct.
const Height = preload("res://core/road_height.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _initialize():
	for kind in ["local", "highway", "rail"]:
		check(Height.grade_for(kind) == 0.15, kind + " grade limit")
		for rise in [-10, -5, 5, 10]:
			var raw := absi(rise) / 0.15
			var rounded := 68 if absi(rise) == 10 else 36
			var label := "%s %+dm " % [kind, rise]
			check(Height.minimum_ramp_m(rise, kind) == rounded, label + "4m rounding")
			var h := PackedFloat64Array([0, rise])
			for length in [floorf(raw), raw, ceilf(raw), rounded - 0.01, rounded, rounded + 1]:
				var points := PackedVector2Array([Vector2.ZERO, Vector2(length / 4.0, 0)])
				var expected := "경사가 너무 급합니다" if length < raw else ("경사로 길이가 부족합니다" if length < rounded else "")
				check(Height.profile_error(points, h, kind) == expected, label + str(length))
		# First piece sits at exactly 15%; the full two-piece run is long enough.
		var split := PackedVector2Array([Vector2.ZERO, Vector2(5.0 / 0.15 / 4.0, 0), Vector2(17, 0)])
		var heights := PackedFloat64Array([0, 5, 10])
		check(Height.profile_error(split, heights, kind) == "", kind + " 15% segment")
		split[1].x = 8
		check(Height.profile_error(split, heights, kind) == "경사가 너무 급합니다", kind + " steep middle segment")
	print("GRADE_LIMIT checks=", checks, " failures=", failures)
	quit(int(failures != 0))
