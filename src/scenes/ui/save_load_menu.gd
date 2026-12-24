class_name SaveLoadMenu
extends FloatingPanel
## The save slot list (M7-T2; a floating panel since M20-T2), shown by the pause menu in one of two modes:
##   SAVE: a click on an empty slot writes the game there; a slot that already holds a save asks for a second
##         click before it is overwritten. Every slot is disabled while saving is not allowed (in battle).
##   LOAD: a click on a slot with a good save loads it (GameManager.load_game opens its scene). Empty,
##         damaged and old-version slots are disabled.
## Each slot shows "Slot N", then the day and when it was saved, "Empty", "Damaged save" or OLD_SAVE_TEXT. A save of
## a won game has WON_TEXT after the day.
## The number of slots comes from the rules data (save_slot_count). All saving and loading goes through
## GameManager; this only shows slots and sends clicks.

enum Mode { SAVE, LOAD }

const OLD_SAVE_TEXT := "Old save, from an earlier version"
const WON_TEXT := "★ Won"

signal saved(slot: int) ## The game was written to a slot.
signal loaded(slot: int) ## A slot was loaded and became the running game.
signal back_pressed

var mode: Mode = Mode.SAVE
## Slot that asked "click again to overwrite" (0 when none).
var _confirm_slot := 0

@onready var slot_list: VBoxContainer = %SlotList
@onready var status_label: Label = %Status
@onready var back_button: Button = %BackButton


func _ready() -> void:
	super._ready()
	back_button.pressed.connect(func() -> void: back_pressed.emit())


## Shows the list in a mode, read fresh from the save folder.
func open(new_mode: Mode) -> void:
	mode = new_mode
	_confirm_slot = 0
	status_label.text = ""
	refresh()
	open_panel()


## Updates the slot buttons from the files (one button per slot, made once).
func refresh() -> void:
	title = "Save Game" if mode == Mode.SAVE else "Load Game"
	var count := GameManager.get_save_slot_count()
	while slot_list.get_child_count() > count:
		var extra := slot_list.get_child(slot_list.get_child_count() - 1)
		slot_list.remove_child(extra)
		extra.free()
	for slot in range(slot_list.get_child_count() + 1, count + 1):
		var made := Button.new()
		made.name = "Slot%d" % slot
		made.custom_minimum_size = Vector2(420, 48)
		made.alignment = HORIZONTAL_ALIGNMENT_LEFT
		made.pressed.connect(_on_slot_pressed.bind(slot))
		slot_list.add_child(made)
	for slot in range(1, count + 1):
		var button := get_slot_button(slot)
		var info := describe_slot(slot)
		button.text = info["text"]
		if mode == Mode.SAVE:
			button.disabled = not GameManager.can_save()
		else:
			button.disabled = not info["loadable"]
	if mode == Mode.SAVE and not GameManager.can_save():
		status_label.text = "Saving is disabled during battles."
	elif mode == Mode.LOAD and GameManager.has_old_save():
		status_label.text = "Old saves can no longer be loaded."


## The slot's button, or null.
func get_slot_button(slot: int) -> Button:
	return slot_list.get_node_or_null("Slot%d" % slot) as Button


## {"text": the button text, "loadable": bool, "has_file": bool}.
func describe_slot(slot: int) -> Dictionary:
	if not GameManager.slot_exists(slot):
		return {"text": "Slot %d    Empty" % slot, "loadable": false, "has_file": false}
	var result := GameManager.read_slot(slot)
	if not result.ok:
		return {"text": "Slot %d    %s" % [slot, OLD_SAVE_TEXT if result.is_old_save else "Damaged save"], "loadable": false, "has_file": true}
	var text := "Slot %d    Day %d" % [slot, result.state.overworld.day]
	if result.state.location == GameState.Location.DUNGEON:
		text += " (dungeon)"
	if result.state.progress.won:
		text += "    " + WON_TEXT
	if result.saved_at > 0:
		text += "    " + format_timestamp(result.saved_at)
	return {"text": text, "loadable": true, "has_file": true}


## "2026-12-17 21:04" in the computer's time zone (bias_minutes from UTC; default: the system's).
static func format_timestamp(unix_seconds: int, bias_minutes: Variant = null) -> String:
	var bias: int = Time.get_time_zone_from_system().get("bias", 0) if bias_minutes == null else int(bias_minutes)
	var date := Time.get_datetime_dict_from_unix_time(unix_seconds + bias * 60)
	return "%04d-%02d-%02d %02d:%02d" % [date["year"], date["month"], date["day"], date["hour"], date["minute"]]


func _on_slot_pressed(slot: int) -> void:
	if mode == Mode.SAVE:
		_save(slot)
	else:
		_load(slot)


func _save(slot: int) -> void:
	if not GameManager.can_save():
		status_label.text = "Saving is disabled during battles."
		return
	if GameManager.slot_exists(slot) and _confirm_slot != slot:
		_confirm_slot = slot
		status_label.text = "Slot %d already has a save. Click it again to overwrite." % slot
		return
	_confirm_slot = 0
	var error := GameManager.save_game(slot)
	if error != OK:
		status_label.text = "Could not save to slot %d (%s)." % [slot, error_string(error)]
		Audio.play(&"error")
		return
	refresh()
	status_label.text = "Saved to slot %d." % slot
	Audio.play(&"save_done")
	saved.emit(slot)


func _load(slot: int) -> void:
	var result := GameManager.load_game(slot)
	if not result.ok:
		status_label.text = "Could not load: %s" % result.error
		refresh()
		return
	loaded.emit(slot)
