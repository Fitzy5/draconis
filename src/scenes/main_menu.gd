extends Control
## Main menu (M8-T1, a floating panel since M20-T2) over a slowly turning view of the map (MapBackdrop):
## New Game, Continue, Sound, Display, Look, Quit.
##   New Game asks for the class of the commander (ClassPanel), then starts with the starter army and starter cards from the rules data on the overworld.
##   Continue loads the newest good save (GameManager.newest_save_slot); it is hidden when there is none.
##   The line under it says which slot, day and save time it will load, or that the only saves are from an older
##   version of the game.
##   Sound opens the volume panel (M21-T2).
##   Display opens the choice of fullscreen and resolution.
##   Look opens the sliders of the filter over the 3D view (WorldFilter).
##   Quit closes the game.
## All game logic goes through GameManager; this only shows buttons and sends clicks.

signal quit_requested ## Quit was pressed (the game closes unless `quit_on_request` is off, as in tests).

var quit_on_request := true
var new_game_seed := 0 ## Seed for New Game; 0 picks one from the clock (tests set a fixed one).

@onready var menu_panel: FloatingPanel = %MenuPanel
@onready var new_game_button: Button = %NewGameButton
@onready var class_panel: ClassPanel = %ClassPanel
@onready var continue_button: Button = %ContinueButton
@onready var continue_info: Label = %ContinueInfo
@onready var sound_button: Button = %SoundButton
@onready var sound_panel: SoundPanel = %SoundPanel
@onready var display_button: Button = %DisplayButton
@onready var display_panel: DisplayPanel = %DisplayPanel
@onready var look_button: Button = %LookButton
@onready var look_panel: LookPanel = %LookPanel
@onready var quit_button: Button = %QuitButton
@onready var status_label: Label = %Status


func _ready() -> void:
	PlaceSound.screen(&"main_menu")
	new_game_button.pressed.connect(func() -> void: class_panel.open(GameManager.get_content()))
	class_panel.commander_chosen.connect(_on_commander_chosen)
	continue_button.pressed.connect(_on_continue_pressed)
	sound_button.pressed.connect(sound_panel.open_panel)
	display_button.pressed.connect(display_panel.open_panel)
	look_button.pressed.connect(look_panel.open_panel)
	quit_button.pressed.connect(_on_quit_pressed)
	refresh()
	menu_panel.open_panel()
	(continue_button if continue_button.visible else new_game_button).grab_focus.call_deferred()


## Shows or hides Continue from the save folder.
func refresh() -> void:
	var slot := GameManager.newest_save_slot()
	continue_button.visible = slot != 0
	continue_info.text = ""
	if slot != 0:
		continue_info.text = GameManager.describe_save(slot)
	elif GameManager.has_old_save():
		continue_info.text = "Your saves are from an older version and can no longer be loaded."
	continue_info.visible = continue_info.text != ""
	status_label.visible = status_label.text != ""
	menu_panel.reset_size()


func _on_commander_chosen(commander_id: StringName) -> void:
	if GameManager.start_new_game(new_game_seed, commander_id) == null:
		_show_status("Could not start a new game (see the log).")


func _on_continue_pressed() -> void:
	var result := GameManager.load_newest_save()
	if not result.ok:
		_show_status("Could not load: %s" % result.error)
		refresh()


func _show_status(text: String) -> void:
	status_label.text = text
	status_label.show()


func _on_quit_pressed() -> void:
	quit_requested.emit()
	if quit_on_request:
		get_tree().quit()
