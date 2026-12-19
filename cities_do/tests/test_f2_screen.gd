extends "res://tests/test_underground_road_ui.gd"
## Actual main scene and viewport input; only an explicit new capture directory saves images.
const SIZE := Vector2i(1920, 1080)
var directory := ""
var frames: Dictionary = {}
var policy_only := false

func run():
	var args := OS.get_cmdline_user_args()
	policy_only = args.has("--policy-only")
	if not args.has("--fixture-check"):
		for arg in args:
			if arg.begins_with("--capture-dir="): directory = arg.trim_prefix("--capture-dir=")
	if DisplayServer.get_name() == "headless" or (not directory.is_empty() and DirAccess.dir_exists_absolute(directory)):
		printerr("F2_SCREEN needs a native window and a new capture directory")
		quit(1); return
	root.size = SIZE
	game = load("res://new_game.tscn").instantiate() # F7a: start scene is the main menu; 새 도시 = new_game.tscn
	root.add_child(game); current_scene = game
	game.toggle_pause()
	var city = game.city
	check(game.paused and city.map_id == 1 and not city.roads.is_empty(), "official map paused at startup")
	# No tick has been submitted. Use the synchronous model for a deterministic census.
	city.simulation.shutdown()
	city.simulation = null
	city.population.detach_read_view()
	city.happiness.detach_read_view()
	city.population_enabled = false
	city.happiness_enabled = false
	census(320)
	game.refresh()
	await settle()
	var category: Button = game.find_child("Bottom_education", true, false)
	await click(category.get_global_rect().get_center())
	await settle()
	var primary: Button = game.drawer_box.get_node_or_null("Tool_elementary")
	var high: Button = game.drawer_box.get_node_or_null("Tool_high_school")
	var college: Button = game.drawer_box.get_node_or_null("Tool_college")
	check(primary != null and high != null and college != null and game.drawer.visible, "education drawer opens via viewport")
	if not failures: await exercise(primary, high, college)
	if not failures: await policies()
	if not failures and not directory.is_empty():
		check(frames.size() == (2 if policy_only else 3) and DirAccess.make_dir_recursive_absolute(directory) == OK, "new output directory")
		if not failures:
			for name: String in frames:
				var path := directory.path_join(name + ".png")
				check(not FileAccess.file_exists(path) and frames[name].save_png(path) == OK, name + " saved")
	print("F2_SCREEN checks=", checks, " failures=", failures)
	quit(int(failures != 0))

func census(total:int):
	var city = game.city
	for i in range(city.population.stats().population, total): city.population.core.AddPerson(i + 1, 0, 30, "immigrant")
	city.update_unlock_radius(city.population.stats().population)
	city.evaluate_milestones(city.population.stats().population)
	game.refresh_status()

func exercise(primary: Button, high: Button, college: Button):
	var city = game.city
	var funds: int = city.funds
	check(game.population_label.text == "320" and city.progress.stage == 0, "before threshold")
	check(not primary.disabled and high.disabled and college.disabled, "only primary school available")
	check(game.drawer_scroll.get_global_rect().encloses(high.get_global_rect()), "school card fully in view")
	await click(high.get_global_rect().get_center())
	high.pressed.emit()
	check(game.drawer.visible and game.mode != "public_placement" and game.public_controller.asset_id.is_empty(), "locked click and forced signal ignored")
	check(not game.public_controller.begin("high-school"), "direct tool entry blocked")
	check(high.has_node("LockBand") and high.picture.material != null and high.picture.modulate.a == 1.0, "opaque grayscale with population strip")
	if failures: return
	check(high.required.text == "500" and college.required.text == "2,500" and high.required.get_parent().get_child_count()==3, "lock + residents + population")
	primary.set_unaffordable(true)
	await settle()
	check(not primary.disabled and primary.picture.material != null and not primary.has_node("LockBand"), "short funds: grayscale only, click still available")
	primary.set_unaffordable(false)
	var away := InputEventMouseMotion.new()
	away.position = Vector2(420, 220); away.global_position = away.position
	root.push_input(away, true)
	await settle()
	await frame("02-locked")
	census(499)
	check(not game.milestone_notice.visible and city.funds==funds,"no early notice")
	game.toggle_pause()
	census(500)
	var frozen:float=city.clock.game_seconds
	await settle()
	check(city.progress.stage == 1 and city.funds == funds + 5000 and game.population_label.text == "500", "threshold reached with grant")
	check(not high.disabled and not high.get_node("LockBand").visible and high.picture.material==null and college.disabled, "open drawer updates in place")
	var notice = game.milestone_notice
	check(notice.visible and game.paused and game.pause_button.button_pressed and notice.confirm.has_focus(),"modal pauses and takes focus")
	check(game.pause_button.get_theme_stylebox("pressed").bg_color==Color("36b7ff"),"pause indicator uses selected blue")
	check(notice.title.text=="마을" and notice.grant.text.contains("5,000") and notice.gallery.get_child_count()==4,"title, grant and new facilities")
	check(notice.panel.get_global_rect().get_center().distance_to(Vector2(SIZE.x/2.0,(SIZE.y-196)/2.0))<1 and notice.confirm.size.y>=40,"centered above HUD and full-size confirm")
	for card in notice.gallery.get_children(): check(card.picture.texture!=null and card.is_visible_in_tree(),"real thumbnail")
	await click(game.pause_button.get_global_rect().get_center())
	await key(KEY_ESCAPE)
	check(game.paused and notice.visible and city.clock.game_seconds==frozen,"modal blocks HUD and escape, time frozen")
	await frame("01-milestone")
	await click(notice.confirm.get_global_rect().get_center()); await settle()
	check(not game.paused and not notice.visible and city.clock.game_seconds>frozen,"confirm resumes")
	game.toggle_pause()
	city.evaluate_milestones(300); city.evaluate_milestones(500)
	check(not notice.visible and city.funds==funds+5000,"no repeat notice or grant")
	await click(high.get_global_rect().get_center())
	check(game.mode == "public_placement" and game.public_controller.asset_id == "high-school", "newly enabled card arms placement")

func policies():
	var city = game.city
	var notice = game.milestone_notice
	census(3000)
	for count in [8,3]:
		await settle()
		check(notice.visible and game.paused and notice.gallery.get_child_count()==count,"ordered milestone queue")
		await click(notice.confirm.get_global_rect().get_center())
	check(game.paused and not notice.visible,"manual pause preserved")
	await click(game.economy_button.get_global_rect().get_center()); await settle()
	var budget = game.budget_window
	await click(budget.tabs[3].get_global_rect().get_center()); await settle()
	var enterprise = budget.find_child("Policy_enterprise",true,false)
	var education = budget.find_child("Policy_education",true,false)
	var transit = budget.find_child("Policy_transit",true,false)
	check(budget.visible and education!=null and education.is_visible_in_tree() and transit.disabled,"policies open, transit not available")
	check(not budget.policy.cards.patrol.disabled and not budget.policy.cards.recycling.disabled and budget.policy.cards.local.disabled,"patrol and recycling connected, local production still blocked")
	if failures: return
	var reason = transit.find_child("NoService", true, false)
	check(reason != null and reason.is_visible_in_tree() and reason.text == "여객 노선 필요", "transit requirement visible without hover")
	await click(enterprise.get_global_rect().get_center()); await settle()
	check(city.progress.slots[0].id=="enterprise" and city.progress.slots[0].active,"activate via card")
	await click(education.get_global_rect().get_center()); await settle()
	check(city.progress.slots[0].id=="education" and city.progress.slots[0].remaining==3,"replace via card")
	city.clock.game_seconds=86400
	city._assess_tax_boundary(); city._assess_loan_boundary(); city.economic_changed.emit()
	await settle()
	check(city.progress.slots[0].remaining==2 and enterprise.disabled and budget.find_child("Slot_1",true,false).disabled and budget.find_child("Slot_2",true,false).disabled,"replacement cooldown and locked slots")
	for dims in [SIZE,Vector2i(1280,820)]:
		root.size=dims; await settle()
		var cards = budget.find_children("Policy_*","Button",true,false)
		check(cards.size()==12 and root.size==dims,"twelve cards in native viewport")
		var rects:Array[Rect2]=[]
		for card in cards:
			var rect:Rect2=card.get_global_rect()
			check(card.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dims)).encloses(rect) and rect.size.y>=40 and not rects.any(func(other):return other.intersects(rect)),"visible "+str(card.name))
			rects.append(rect)
		check(rects.all(func(r):return r.size==rects[0].size and budget.policy.get_global_rect().encloses(r)),"uniform grid inside policy viewport")
		print("CARDS ",dims," size=",rects[0].size)
		if policy_only: await frame("policy-%d"%dims.x,dims)
		elif dims==SIZE: await frame("03-policy")
	await click(education.get_global_rect().get_center()); await settle()
	check(not city.progress.slots[0].active,"can turn off during replacement cooldown")
	# Later unlocks include landmarks with additional site requirements.
	# Their unlock announcement uses the real art, not the disabled drawer state.
	city.evaluate_milestones(100000)
	for stage in range(4,9):
		await settle()
		check(notice.visible and notice.number.text=="%d단계"%stage and notice.confirm.has_focus(),"notice above budget %d"%stage)
		for card in notice.gallery.get_children():
			check(card.picture.texture!=null and not card.disabled and notice.panel.get_global_rect().encloses(card.get_global_rect()),"gallery inside small window")
		await click(notice.confirm.get_global_rect().get_center())
	check(budget.visible and not notice.visible and game.paused,"last confirmation restores underlying budget")

func frame(label: String,expected:Vector2i=SIZE):
	if policy_only and not label.begins_with("policy-"): return
	await RenderingServer.frame_post_draw
	check(root.size == expected, label + " native viewport")
	if failures or directory.is_empty(): return
	var image := root.get_texture().get_image()
	check(image != null and image.get_size() == expected, label + " framebuffer dimensions")
	frames[label] = image
