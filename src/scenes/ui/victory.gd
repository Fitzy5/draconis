extends Control
## Victory (M17-T5): shown once the city is taken, over the map. The last story moment, days, battles won and
## the army that is left.
## Save Game opens the slot list, so the won game can be kept (its slot is marked as won); Main Menu ends the game.
## It only shows GameManager's game; saving goes through SaveLoadMenu.

@onready var victory_panel: FloatingPanel = %VictoryPanel
@onready var text_label: Label = %Text
@onready var days_label: Label = %Days
@onready var battles_label: Label = %Battles
@onready var army_box: GridContainer = %Army
@onready var champions_label: Label = %Champions
@onready var save_button: Button = %SaveButton
@onready var menu_button: Button = %MenuButton
@onready var slots: SaveLoadMenu = %SaveLoadMenu


func _ready() -> void:
	PlaceSound.screen(&"victory")
	save_button.pressed.connect(_show_slots)
	menu_button.pressed.connect(GameManager.quit_to_main_menu)
	slots.back_pressed.connect(_show_victory)
	slots.closed.connect(_show_victory)
	refresh()
	_show_victory()


## Fills the numbers and the army from the running game. Nothing to show without one.
func refresh() -> void:
	var game := GameManager.game
	if game == null:
		return
	text_label.text = "%s is taken." % Visuals.place_name(Ids.OBJECT_RED_CASTLE)
	for beat: StoryBeatData in GameManager.get_content().story.get_all():
		if beat.trigger == Ids.BEAT_CASTLE_TAKEN:
			text_label.text = beat.text
			game.progress.mark_beat_seen(beat.id)
	days_label.text = "Days: %d" % game.overworld.day
	battles_label.text = "Battles won: %d" % game.progress.battles_won
	for chip in army_box.get_children():
		army_box.remove_child(chip)
		chip.queue_free()
	for stack in game.army.stacks:
		army_box.add_child(UnitFace.chip(stack, GameManager.get_content().rules, game.commander))
	var names: PackedStringArray = [game.commander.type.display_name]
	for champion in game.army.champions:
		names.append(champion.type.display_name)
	champions_label.text = ", ".join(names)


func _show_victory() -> void:
	slots.hide()
	victory_panel.open_panel()
	victory_panel.reset_size()
	save_button.grab_focus.call_deferred()


func _show_slots() -> void:
	victory_panel.hide()
	slots.open(SaveLoadMenu.Mode.SAVE)
