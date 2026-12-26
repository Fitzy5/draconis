extends Control
## Game over (the commander fell or a main objective was missed, M8-T1; a floating panel over the map since M20-T2): Load Last Save loads the newest good save
## (GameManager.newest_save_slot) and opens its scene; it is disabled, with a note, when there is no save.
## Main Menu ends the game. All loading goes through GameManager.

@onready var over_panel: FloatingPanel = %OverPanel
@onready var reason_label: Label = %Reason
@onready var load_button: Button = %LoadButton
@onready var load_info: Label = %LoadInfo
@onready var menu_button: Button = %MenuButton


func _ready() -> void:
	PlaceSound.screen(&"game_over")
	load_button.pressed.connect(_on_load_pressed)
	menu_button.pressed.connect(GameManager.quit_to_main_menu)
	var rules := GameManager.get_content().rules
	if GameManager.game != null and not GameManager.game.is_defeated() and GameManager.game.is_out_of_time(rules):
		reason_label.text = "You ran out of time.\n%s: day %d was the last day." % [
			GameManager.game.progress.get_objective(GameManager.game.overworld, rules)["title"], GameManager.game.overworld.day - 1]
	refresh()
	over_panel.open_panel()


## Enables Load Last Save when there is a save, and says which one it loads.
func refresh() -> void:
	var slot := GameManager.newest_save_slot()
	load_button.disabled = slot == 0
	load_button.tooltip_text = "No saved game yet" if slot == 0 else ""
	if slot != 0:
		load_info.text = GameManager.describe_save(slot)
	else:
		load_info.text = "No save this version can load." if GameManager.has_old_save() else "No saved game yet."
	(menu_button if load_button.disabled else load_button).grab_focus.call_deferred()


func _on_load_pressed() -> void:
	var result := GameManager.load_newest_save()
	if not result.ok:
		load_info.text = "Could not load: %s" % result.error
		refresh.call_deferred()
