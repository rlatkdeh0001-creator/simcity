extends SceneTree
## E4e §8.5. Real viewport input; imaging is separately opt-in.
const MAIN := preload("res://main.tscn")
const TABS := ["양방향", "편도", "중앙분리"]
const NAMES := [["RoadLane_2", "RoadLane_3", "RoadLane_4", "RoadLane_5", "RoadLane_6", "RoadLane_7", "RoadLane_8"], ["RoadOneWay_1", "RoadOneWay_2", "RoadOneWay_3", "RoadOneWay_4"], ["RoadCenter_4", "RoadCenter_6", "RoadCenter_8"]]
var game
var checks := 0
var failed := 0
var capture_dir := ""
var frames := {}

func _initialize() -> void:
 run.call_deferred()

func check(ok: bool, label: String) -> bool:
 checks += 1
 if not ok:
  failed += 1
  print("FAIL ", label)
 return ok

func settle() -> void:
 for i in range(4): await process_frame

func control(id: String) -> Control:
 return game.find_child(id, true, false) as Control

func move_mouse(p: Vector2) -> void:
 var e := InputEventMouseMotion.new()
 e.position = p; e.global_position = p
 root.push_input(e, true)

func click(button: Control) -> bool:
 if not check(button != null and button.is_visible_in_tree(), "control is visible: %s" % button): return false
 var p := button.get_global_rect().get_center()
 move_mouse(p)
 var hovered := root.gui_get_hovered_control()
 if not check(root.get_visible_rect().has_point(p) and (hovered == button or (hovered != null and button.is_ancestor_of(hovered))), "viewport click belongs to " + str(button.name)): return false
 for down: bool in [true, false]:
  var e := InputEventMouseButton.new()
  e.position = p; e.global_position = p; e.pressed = down; e.button_index = MOUSE_BUTTON_LEFT
  e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
  root.push_input(e, true)
 await settle()
 return true

func tool_state() -> Array:
 return [game.mode, game.road_lanes, game.road_drawer.travel_dir, game.road_drawer.center_tool, game.road_drawer.target_height_m, game.road_drawer.kind, game.road_grid_enabled, game.road_drawer.anchors.duplicate(), game.map_zoom]

func fixed_rects() -> Array[Rect2]:
 var result: Array[Rect2] = []
 for id in ["RoadHeightControls", "Underground", "Ground", "Elevated", "RoadGridToggle", "RoadModePalette", "Bottom_road"]:
  result.append(control(id).get_global_rect())
 return result

func strip_is(index: int, size: Vector2i) -> void:
 var tabs := control("RoadKindTabs")
 var strip := control("RoadCardStrip") as ScrollContainer
 var got := []
 for child: Control in strip.get_node("Cards").get_children():
  if not child.is_visible_in_tree(): continue
  got.append(str(child.name))
  check(strip.get_global_rect().grow(.5).encloses(child.get_global_rect()), "entire card fits: " + str(child.name))
 check(got == NAMES[index] and not strip.get_h_scroll_bar().visible and strip.scroll_horizontal == 0, "%s shows exact ordered cards without scroll at %s: %s" % [TABS[index], size, got])
 for i in range(TABS.size()):
  var tab := tabs.get_child(i) as Button
  check(tab.text == TABS[i] and tab.size == Vector2(112,44) and tab.get_theme_font_size("font_size") >= 18 and tab.button_pressed == (i == index), "kind tab label, dimensions and selected state: " + TABS[i])
 var rect := tabs.get_global_rect()
 check(is_equal_approx(rect.position.x, game.drawer.get_global_rect().position.x) and is_equal_approx(rect.end.y, game.drawer.get_global_rect().position.y), "tabs attach to the top-left of the drawer")
 var line_box: Rect2 = game.road_modes.get_global_rect()
 check(not line_box.intersects(rect) and not line_box.intersects(game.drawer.get_global_rect()) and not line_box.intersects(game.dock.get_global_rect()) and game.road_modes.offset_bottom == -388.0, "line palette is 44px higher with zero overlap")

func heights_are_hidden() -> void:
 var value := control("HeightValue")
 var block := control("RoadHeightControls")
 check(not control("HeightMinus").is_visible_in_tree() and not control("HeightPlus").is_visible_in_tree(), "unavailable height adjustments are hidden")
 check(is_equal_approx(value.get_global_rect().get_center().x, block.get_global_rect().get_center().x), "height value remains centered in the fixed block")

func remember(tag: String, index: int) -> void:
 if capture_dir.is_empty() or failed > 0: return
 var tabs := control("RoadKindTabs")
 move_mouse(Vector2(root.size.x * .5, 220))
 await settle()
 await RenderingServer.frame_post_draw
 var image := root.get_texture().get_image()
 if not check(image != null and image.get_size() == root.size, "actual viewport image size: " + tag): return
 var region: Rect2 = game.drawer.get_global_rect().merge(tabs.get_global_rect()).merge(game.road_modes.get_global_rect()).grow(8)
 var start := Vector2i(region.position.floor()).max(Vector2i.ZERO)
 var end := Vector2i(region.end.ceil()).min(root.size)
 var crop := Rect2i(start, end-start)
 frames[tag] = [image, crop, {"size":[root.size.x,root.size.y], "tab":TABS[index], "lanes":game.road_lanes, "height_m":game.road_drawer.target_height_m, "travel_dir":game.road_drawer.travel_dir, "center_tool":game.road_drawer.center_tool, "height_minus_visible":control("HeightMinus").is_visible_in_tree(), "height_plus_visible":control("HeightPlus").is_visible_in_tree(), "crop":[start.x,start.y,crop.size.x,crop.size.y]}]

func scenario(size: Vector2i, small: bool) -> void:
 if not await click(control("Bottom_road")): return
 var tabs := control("RoadKindTabs")
 if not check(tabs != null and tabs.is_visible_in_tree() and tabs.get_child_count() == 3, "three approved kind tabs exist at %s" % size): return
 strip_is(0, size)
 if not await click(control("RoadLane_4")): return
 if not small: await remember("ordinary-1920", 0)
 else: await remember("small-1280", 0)
 var rects := fixed_rects()
 if not await click(control("Elevated")): return
 check(control("HeightPlus").is_visible_in_tree() and control("HeightMinus").is_visible_in_tree(), "bidirectional tool shows both height buttons")
 if not await click(control("HeightPlus")): return
 check(game.road_drawer.target_height_m == 15, "ordinary plus acts through viewport input")
 if not await click(control("HeightMinus")): return
 check(game.road_drawer.target_height_m == 10, "ordinary minus acts through viewport input")
 var ordinary := tool_state()
 if not await click(tabs.get_child(1) as Button): return
 strip_is(1, size)
 check(tool_state() == ordinary and fixed_rects() == rects, "browse one-way without changing tool, height, grid, stroke, camera or fixed buttons")
 if not await click(control("RoadOneWay_2")): return
 check(game.mode == "road" and game.road_drawer.travel_dir == 1 and game.road_lanes == 2 and game.road_drawer.target_height_m == 0, "one-way card, not the tab, selects the tool")
 heights_are_hidden()
 check((control("Elevated") as Button).disabled and (control("Underground") as Button).disabled and not (control("Ground") as Button).disabled and fixed_rects() == rects, "one-way mode buttons retain policy and rects")
 if not small: await remember("one-way-1920", 1)
 var directed := tool_state()
 if not await click(tabs.get_child(2) as Button): return
 strip_is(2, size)
 check(tool_state() == directed, "browse median without replacing the one-way tool")
 for lanes in [4,6,8]:
  var card := control("RoadCenter_%d" % lanes) as Button
  var label := card.get_node_or_null("NameBand/AssetName") as Label
  var title := "중앙분리 %d차선" % lanes
  var display: Control = label if label != null else card
  var font_size := display.get_theme_font_size("font_size")
  var needed := display.get_theme_font("font").get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
  var available := display.size.x if label != null else display.size.x-card.get_theme_stylebox("normal").get_minimum_size().x
  check(card.tooltip_text == title and display.get("text") == title and font_size >= 18 and needed <= available + .01 and card.get_meta("thumbnail_asset_id") == "road-center-%d" % lanes, "renamed median card keeps its identity and fits: %s (%s needs %s in %s, id %s)" % [title, display.get("text"), needed, available, card.get_meta("thumbnail_asset_id")])
 if not await click(control("RoadCenter_6")): return
 if not await click(control("Elevated")): return
 check(game.road_lanes == 6 and game.road_drawer.center_tool and game.road_drawer.target_height_m == 10 and fixed_rects() == rects, "median elevated selection keeps all other button rects")
 heights_are_hidden()
 if not small: await remember("median-1920", 2)
 game.select_road_lanes(3, 1)
 await settle()
 strip_is(1, size)
 game.select_road_lanes(5)
 await settle()
 strip_is(0, size)
 check(fixed_rects() == rects and control("HeightMinus").is_visible_in_tree() and control("HeightPlus").is_visible_in_tree(), "programmatic tool selection synchronizes tabs and restores ordinary buttons: %s vs %s" % [fixed_rects(),rects])
 if not await click(tabs.get_child(2) as Button): return
 if not await click(control("Bottom_transport")): return
 check(not tabs.is_visible_in_tree() and game.transport_tabs.is_visible_in_tree(), "switching category hides road tabs and keeps transport tabs")
 if not await click(control("Bottom_road")): return
 strip_is(0, size)
 check(not game.transport_tabs.is_visible_in_tree(), "browsed tab is not restored when opening from a non-road tool")

func run() -> void:
 var args := OS.get_cmdline_user_args()
 var small := "--e4e-small" in args
 var size := Vector2i(1280,820) if small else Vector2i(1920,1080)
 if not "--fixture-check" in args:
  for arg in args:
   if arg.begins_with("--e4e-capture-dir="): capture_dir = arg.trim_prefix("--e4e-capture-dir=")
 if not capture_dir.is_empty() and not check(capture_dir.is_absolute_path() and DirAccess.dir_exists_absolute(capture_dir) and DisplayServer.get_name() != "headless" and DisplayServer.window_get_size() == size and RenderingServer.get_current_rendering_driver_name() == "opengl3", "native OpenGL capture at the exact window resolution"):
  finish(); return
 if DisplayServer.get_name() == "headless": root.size = size
 game = MAIN.instantiate()
 game.paused = true
 root.add_child(game)
 await settle()
 if check(root.size == size, "fixture viewport at %s (actual %s)" % [size, root.size]):
  await scenario(size, small)
 if failed == 0 and not capture_dir.is_empty() and check(frames.size() == (1 if small else 3), "only approved compositions are ready"):
  for tag: String in frames:
   var frame: Array = frames[tag]
   var file := capture_dir.path_join(tag)
   if not check(not FileAccess.file_exists(file + ".png") and not FileAccess.file_exists(file + "-crop.png") and not FileAccess.file_exists(file + ".json"), "fresh capture destinations"): break
   var image: Image = frame[0]
   var crop := image.get_region(frame[1])
   var state := FileAccess.open(file + ".json", FileAccess.WRITE)
   if not check(state != null and image.save_png(file+".png") == OK and crop.save_png(file+"-crop.png") == OK, "write exact native frame and 1:1 crop: " + tag): break
   state.store_string(JSON.stringify(frame[2])); state.close()
 finish()

func finish() -> void:
 if is_instance_valid(game): game.free()
 print("RESULT %d/%d road menu tab checks passed" % [checks-failed, checks])
 quit(1 if failed > 0 or checks == 0 else 0)
