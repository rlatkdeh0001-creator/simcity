extends "res://tests/test_road_junction_spacing_input.gd"

# Input.parse_input_event passes through Window before the viewport. In contrast,
# aim_pointer pushes an absolute position straight into the same viewport.
func window_motion(point: Vector2, relative := Vector2.ZERO):
 var motion := InputEventMouseMotion.new()
 motion.position = point
 motion.global_position = point
 motion.relative = relative
 motion.screen_relative = relative
 Input.parse_input_event(motion)
 Input.flush_buffered_events()

func button(point: Vector2, index: MouseButton, down: bool):
 var event := InputEventMouseButton.new()
 event.position = point
 event.global_position = point
 event.button_index = index
 event.pressed = down
 root.push_input(event, true)

func run():
 root.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
 root.size = VIEWPORT_SIZE
 game = load("res://main.tscn").instantiate()
 game.city = fixture(false, false)
 game.paused = true
 root.add_child(game)
 current_scene = game
 await settle()
 await select_lanes(2)
 game.road_grid_enabled = false
 game.map_zoom = 1
 game.origin += Vector2(960, 370) - game.screen(Vector2(44, 43))
 var parked := Vector2(VIEWPORT_SIZE) / 2
 var target: Vector2
 for gap in [13.99, 14.0]:
  game.road_drawer.cancel()
  var start := FIRST_T + Vector2(gap / 4.0, 0)
  target = start + Vector2(0, 20)
  await click(game.screen(start))
  verify(game.road_drawer.anchors.size() == 1 and game.road_drawer.anchors[0].is_equal_approx(start), "map click anchors the road")

  # No frame or OS cursor movement between samples: force the precise interleaving.
  window_motion(parked - Vector2.RIGHT, Vector2.RIGHT)
  verify(game.pointer.is_equal_approx(game.world(parked - Vector2.RIGHT)), "first window movement reaches the stroke")
  window_motion(parked)
  verify(game.pointer.is_equal_approx(game.world(parked)), "new window aim needs no relative delta")
  aim_pointer(game.screen(target))
  var plan: Dictionary = game.road_drawer.preview()
  verify(plan.ok == (gap >= 14) and plan.points[-1].is_equal_approx(target), "absolute viewport aim resolves the %.2fm split-record T" % gap)
  window_motion(parked)
  window_motion(parked)
  var after: Dictionary = game.road_drawer.preview()
  verify(game.pointer.is_equal_approx(target) and after.ok == plan.ok and after.points == plan.points, "stationary window repeats preserve the preview: " + str(after.points))

 var moved := parked + Vector2(12, 8)
 window_motion(moved)
 verify(game.pointer.is_equal_approx(game.world(moved)), "changed absolute window position resumes aiming even with zero delta")
 aim_pointer(game.screen(target))
 window_motion(moved, Vector2.RIGHT)
 verify(game.pointer.is_equal_approx(game.world(moved)), "relative motion at the previous absolute position is not stale")
 aim_pointer(game.categories[1].get_global_rect().get_center())
 verify(root.gui_get_hovered_control() != null and game.pointer.is_equal_approx(game.world(moved)), "HUD hover does not aim through the control")
 aim_pointer(game.screen(target))
 var before: Vector2 = game.origin
 var delta := Vector2(20, 10)
 button(moved, MOUSE_BUTTON_MIDDLE, true)
 window_motion(moved + delta, delta)
 button(moved + delta, MOUSE_BUTTON_MIDDLE, false)
 verify(game.origin == before + delta and not game.panning and game.pointer.is_equal_approx(target), "middle drag pans without redirecting the stroke")
 var end := target + Vector2(0, 4)
 var count: int = game.city.roads.size()
 button(game.screen(end), MOUSE_BUTTON_LEFT, true)
 button(game.screen(end), MOUSE_BUTTON_LEFT, false)
 verify(game.city.roads.size() == count + 1 and game.city.roads[-1].points[-1].is_equal_approx(end), "confirmation uses its own position without a preceding motion")
 game.queue_free()
 await process_frame
 print("RESULT %d/%d native road pointer checks passed" % [checks - failures, checks])
 quit(1 if failures else 0)
