extends SceneTree
## Exercise both normal play and --developer-tools. Only inject unmodified F5/F9
## into an opted-out game in the same disposable S1Screen- environment as the native test.
const Save = preload("res://core/save_game.gd")

func _initialize():
	run.call_deferred()

func run():
	root.size = Vector2i(1280,820)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var isolated := OS.get_user_data_dir().replace("\\", "/").get_file().begins_with("S1Screen-")
	for paused in [false, true]:
		game.paused = paused
		for code in [KEY_W, KEY_ESCAPE, KEY_F5, KEY_F9]:
			var shortcut: bool = code in [KEY_F5, KEY_F9]
			if shortcut and not isolated: continue
			for down in [true, false]:
				var event := InputEventKey.new()
				event.keycode = code
				event.pressed = down
				event.echo = shortcut and down and game.developer_tools_enabled()
				root.push_input(event, true)
		for i in 12: await process_frame
	if Save.calls != 0:
		push_error("FAIL save/load calls during ordinary frames: %d" % Save.calls)
		quit(1); return
	print("RESULT 1/1 save S1 idle checks passed; calls=0, developer=%s, guarded shortcuts=%s" % [game.developer_tools_enabled(), isolated])
	quit()
