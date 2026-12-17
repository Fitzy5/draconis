class_name TurnOrderBar
extends PanelContainer
## The round's turn order across the top of the combat HUD: "Round n", then one chip per living unit in
## CombatState.initiative order (first to act on the left), each with its name and initiative roll.
## The unit whose turn it is gets a yellow border, units that already acted this round are dimmed, and a
## unit that goes down is taken out of the bar. Blue text = hero, red = enemy. Display only.

const HERO_COLOR := Color(0.55, 0.75, 1.0)
const ENEMY_COLOR := Color(1.0, 0.5, 0.45)
const ACTIVE_BORDER := Color(1.0, 0.85, 0.2)
const CHIP_COLOR := Color(0.08, 0.09, 0.12, 0.9)
const DONE_MODULATE := Color(1, 1, 1, 0.4)

@onready var round_label: Label = %RoundLabel
@onready var entries: HBoxContainer = %Entries


## Redraws the bar from the state.
func show_order(state: CombatState) -> void:
	for child in entries.get_children():
		entries.remove_child(child)
		child.queue_free()
	if state == null:
		round_label.text = ""
		return
	round_label.text = "Round %d" % state.round_number
	var still_to_act := state.initiative.remaining(state.units)
	for unit_id in get_shown_ids(state):
		var unit: UnitState = state.units[unit_id]
		var active := unit_id == state.active_unit_id and state.get_active_unit() != null
		entries.add_child(_make_chip(unit, state.initiative.rolls.get(unit_id, 0), active,
			not active and not still_to_act.has(unit_id)))


## Unit ids the bar shows, in order: this round's initiative order without the units that are down.
static func get_shown_ids(state: CombatState) -> Array[int]:
	var ids: Array[int] = []
	for unit_id in state.initiative.order:
		var unit: UnitState = state.units.get(unit_id)
		if unit != null and not unit.is_down:
			ids.append(unit_id)
	return ids


## Unit ids of the chips on screen now, left to right.
func get_chip_ids() -> Array[int]:
	var ids: Array[int] = []
	for chip in entries.get_children():
		if not chip.is_queued_for_deletion():
			ids.append(chip.get_meta("unit_id"))
	return ids


func _make_chip(unit: UnitState, roll: int, active: bool, done: bool) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.name = "Turn_%d" % unit.unit_id
	chip.set_meta("unit_id", unit.unit_id)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = CHIP_COLOR
	style.set_corner_radius_all(4)
	style.set_content_margin_all(5)
	if active:
		style.border_color = ACTIVE_BORDER
		style.set_border_width_all(3)
	chip.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.name = "Label"
	label.text = "%s  %d" % [unit.data.display_name, roll]
	label.add_theme_color_override("font_color", HERO_COLOR if unit.is_hero() else ENEMY_COLOR)
	label.add_theme_font_size_override("font_size", 14)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(label)
	if done:
		chip.modulate = DONE_MODULATE
	return chip
