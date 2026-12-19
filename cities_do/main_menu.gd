extends Control
## F7a main menu (s1-B, DECISION_KO.md B, user order "새 도시를 맨 위로"): the 'CITIES_DO'
## logo text over an 880x416 centred card. Left: 새 도시 · 이어하기 · 불러오기 · 설정 · 종료.
## Right: the newest save (thumbnail 446x252, city, population, real save time).
## Background is the plain #142b37 (no title art exists; no fake picture).
const Style = preload("res://core/menu_style.gd")
const Text = preload("res://core/menu_text.gd")
const Slots = preload("res://core/save_slots.gd")
const SaveLoadPanel = preload("res://core/save_load_panel.gd")
const SettingsPanel = preload("res://core/settings_panel.gd")
const Settings = preload("res://core/game_settings.gd")
const Music = preload("res://core/music_player.gd")
const CARD := Vector2(880, 416)

var logo: Label
var card: PanelContainer
var new_button: Button
var continue_button: Button
var load_button: Button
var settings_button: Button
var quit_button: Button
var preview: PanelContainer
var preview_thumb: TextureRect
var preview_name: Label
var preview_line: Label
var save_load: Control
var settings: Control
var status_label: Label
var latest: Dictionary = {}

func _ready():
	# Developer HUD capture runs (tools/capture_*.py pass --capture-bottom-ui without a scene)
	# keep opening the game directly, exactly as before the menu existed.
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-bottom-ui="):
			get_tree().change_scene_to_file.call_deferred("res://new_game.tscn")
			return
	Slots.menu_session = true
	# F7b: saved settings (volume, window) once per run, then the shared music player.
	Settings.startup(get_tree())
	Music.ensure(get_tree())
	name = "MainMenu"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new(); background.name = "Background"; background.color = Style.BG; background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background); background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new(); stack.name = "Stack"; stack.add_theme_constant_override("separation", 32); add_child(stack)
	stack.set_anchors_preset(Control.PRESET_CENTER)
	stack.grow_horizontal = Control.GROW_DIRECTION_BOTH; stack.grow_vertical = Control.GROW_DIRECTION_BOTH
	logo = Style.label(stack, Text.text("logo"), 72, true); logo.name = "Logo"; logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	card = Style.card(stack); card.name = "MenuCard"; card.custom_minimum_size = CARD
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 24); card.add_child(row)
	var buttons := VBoxContainer.new(); buttons.add_theme_constant_override("separation", 12); buttons.custom_minimum_size.x = 320; row.add_child(buttons)
	new_button = Style.button(buttons, Text.text("new_city"), 64); new_button.name = "NewCity"
	continue_button = Style.button(buttons, Text.text("continue"), 64, "primary"); continue_button.name = "Continue"
	load_button = Style.button(buttons, Text.text("load"), 64); load_button.name = "Load"
	settings_button = Style.button(buttons, Text.text("settings"), 64); settings_button.name = "Settings"
	quit_button = Style.button(buttons, Text.text("quit"), 64); quit_button.name = "Quit"
	new_button.pressed.connect(start_new_city)
	continue_button.pressed.connect(continue_latest)
	load_button.pressed.connect(open_load)
	settings_button.pressed.connect(open_settings)
	quit_button.pressed.connect(func(): get_tree().quit())
	preview = Style.card(row, Style.ACCENT, 16); preview.name = "ContinuePreview"; preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var info := VBoxContainer.new(); info.add_theme_constant_override("separation", 8); preview.add_child(info)
	preview_thumb = Style.thumbnail(info, Vector2(446, 252)); preview_thumb.name = "ContinueThumbnail"
	preview_name = Style.label(info, "", 22, true); preview_name.custom_minimum_size.x = 446
	preview_line = Style.label(info, "", 20); preview_line.custom_minimum_size.x = 446
	status_label = Style.label(stack, "", 20, false, Style.RED); status_label.name = "Status"; status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.custom_minimum_size.y = 28; status_label.modulate.a = 1.0; status_label.text = ""
	save_load = SaveLoadPanel.new(); add_child(save_load)
	save_load.closed.connect(func():
		refresh()
		load_button.grab_focus())
	settings = SettingsPanel.new(); add_child(settings)
	settings.closed.connect(func():
		$Stack.show()
		settings_button.grab_focus())
	refresh()
	center.call_deferred()
	get_viewport().size_changed.connect(center)

func center():
	var stack: Control = $Stack
	stack.reset_size()
	stack.position = (size - stack.size) / 2

func refresh():
	latest = Slots.latest()
	var has := not latest.is_empty()
	continue_button.disabled = not has
	# Enter default: 이어하기 when a save exists (s1-B), otherwise 새 도시.
	if has:
		Style.load_thumbnail(preview_thumb, latest.thumb)
		preview_name.text = latest.label
		preview_line.text = Text.text("preview_line") % [SaveLoadPanel.format_number(latest.population), Slots.clock_text(latest.saved_unix)]
		continue_button.grab_focus()
	else:
		preview_thumb.texture = null
		preview_name.text = Text.text("no_saves")
		preview_line.text = ""
		new_button.grab_focus()

func _unhandled_key_input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and (save_load.visible or settings.visible):
		if settings.visible: settings.back()
		else: save_load.back()
		get_viewport().set_input_as_handled()

func start_new_city():
	if get_tree().change_scene_to_file("res://new_game.tscn") != OK: show_error(Text.text("new_city_failed"))

func continue_latest():
	latest = Slots.latest()
	if latest.is_empty(): return
	var result := Slots.open(get_tree(), latest.path)
	if not result.ok: show_error(result.error)

func open_settings():
	status_label.text = ""
	$Stack.hide()
	settings.open()

func open_load():
	status_label.text = ""
	save_load.open(null)

func show_error(text: String):
	status_label.text = text
