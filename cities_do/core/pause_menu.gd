extends CanvasLayer
## F7a Esc menu (DECISION_KO.md B: same centred card as the other screens). Opened by Esc
## only when no tool or window has something to cancel (bottom_ui.esc_has_work). While it
## is visible bottom_ui keeps simulated time at zero and ignores map input.
const Style = preload("res://core/menu_style.gd")
const Text = preload("res://core/menu_text.gd")
const Slots = preload("res://core/save_slots.gd")
const SaveLoadPanel = preload("res://core/save_load_panel.gd")
const SettingsPanel = preload("res://core/settings_panel.gd")
const WIDTH := 440.0

var game: Node
var root: Control
var card: PanelContainer
var resume_button: Button
var save_button: Button
var load_button: Button
var settings_button: Button
var menu_button: Button
var quit_button: Button
var save_load: Control
var settings: Control
var image: Image = null

func _init():
	name = "PauseMenuLayer"
	layer = 100 # above the HUD and the F5b bankruptcy layer (90)

func _ready():
	root = Control.new(); root.name = "PauseMenu"; root.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = Style.card(root); card.name = "PauseCard"
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.custom_minimum_size.x = WIDTH
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH; card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var column := VBoxContainer.new(); column.add_theme_constant_override("separation", 12); card.add_child(column)
	var title := Style.label(column, Text.text("pause_title"), 28, true); title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resume_button = Style.button(column, Text.text("resume"), 56, "primary"); resume_button.name = "Resume"
	save_button = Style.button(column, Text.text("save"), 56); save_button.name = "Save"
	load_button = Style.button(column, Text.text("load"), 56); load_button.name = "Load"
	settings_button = Style.button(column, Text.text("settings"), 56); settings_button.name = "Settings"
	menu_button = Style.button(column, Text.text("to_menu"), 56); menu_button.name = "ToMainMenu"
	quit_button = Style.button(column, Text.text("quit"), 56); quit_button.name = "Quit"
	resume_button.pressed.connect(close)
	save_button.pressed.connect(func(): open_save_load(false))
	load_button.pressed.connect(func(): open_save_load(true))
	settings_button.pressed.connect(open_settings)
	menu_button.pressed.connect(func(): game.leave_game(false))
	quit_button.pressed.connect(func(): game.leave_game(true))
	save_load = SaveLoadPanel.new(); root.add_child(save_load)
	save_load.closed.connect(func():
		card.show()
		save_button.grab_focus())
	settings = SettingsPanel.new(); root.add_child(settings)
	settings.closed.connect(func():
		card.show()
		settings_button.grab_focus())
	get_viewport().size_changed.connect(center)
	visible = false

func center():
	if card == null: return
	card.reset_size()
	# Centre on the map area above the bottom dock so the card never covers the HUD rows.
	var area_height: float = root.size.y
	if game != null and game.get("dock") != null and game.dock.is_visible_in_tree():
		area_height = minf(area_height, game.dock.global_position.y)
	card.position = Vector2((root.size.x - card.size.x) / 2, maxf(16.0, (area_height - card.size.y) / 2))

func is_open() -> bool: return visible

func open(owner_game: Node):
	game = owner_game
	# The viewport still holds the last game frame without this card: keep it as the thumbnail.
	image = Slots.capture_image(game.get_viewport(), game.thumbnail_bottom())
	save_load.hide()
	settings.hide()
	card.show()
	visible = true
	center.call_deferred()
	resume_button.grab_focus()

func open_settings():
	card.hide()
	settings.open()

func open_save_load(focus_list: bool):
	card.hide()
	save_load.open(game, image, focus_list)

func close():
	save_load.hide()
	settings.hide()
	visible = false

## Esc while open: the settings card (= 취소), or the save card's dialog then the save card,
## then the menu itself.
func back():
	if settings.visible: settings.back()
	elif save_load.visible: save_load.back()
	else: close()
