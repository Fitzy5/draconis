class_name AbilityBar
extends PanelContainer
## The active unit's abilities in a battle (M6-T3): one button per ability it knows with its name, what it does in icons
## and its price; the rules text is the tooltip. BattleAbilities extends it with what the buttons do.
## A button is greyed out and cannot be pressed when the ability cannot be used now: blocked in this
## arena (an overworld-only ability in a dungeon battle), or no valid target. Its tooltip says why.
## The selected ability (waiting for its target) has a thick gold frame.
## Hidden when no unit can act or the unit has no abilities.
## Display only: pressing a button emits `ability_pressed`.

signal ability_pressed(ability_id: StringName)

const BUTTON_SIZE := Vector2(232, 28)
const GREYED_MODULATE := Color(1.0, 1.0, 1.0, 0.7)

@onready var buttons: VBoxContainer = %Buttons


## Redraws the bar. `usable`: ids that can be used now. `reasons`: id -> why it cannot be used (tooltip).
## `selected`: the selected ability or &"". `prices`: id -> what it costs or how often it is left.
func show_abilities(abilities: Array[AbilityData], usable: Array[StringName],
		reasons: Dictionary, selected: StringName, prices: Dictionary) -> void:
	for child in buttons.get_children():
		buttons.remove_child(child)
		child.queue_free()
	visible = not abilities.is_empty()
	for ability in abilities:
		buttons.add_child(_make_button(ability, usable.has(ability.id), reasons.get(ability.id, ""),
			ability.id == selected, prices.get(ability.id, "")))


## The button of an ability on screen, or null.
func get_ability_button(ability_id: StringName) -> Button:
	var node := buttons.get_node_or_null("Ability_%s" % ability_id)
	return node if node != null and not node.is_queued_for_deletion() else null


## Ability ids on screen, top to bottom.
func get_shown_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for child in buttons.get_children():
		if not child.is_queued_for_deletion() and child.has_meta("ability_id"):
			ids.append(child.get_meta("ability_id"))
	return ids


func _make_button(ability: AbilityData, can_use: bool, reason: String, selected: bool, price: String) -> Button:
	var button := Button.new()
	button.name = "Ability_%s" % ability.id
	button.custom_minimum_size = BUTTON_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not can_use
	button.tooltip_text = UnitSheet.break_lines(ability.description) + ("" if can_use else "\n(%s)" % reason)
	if selected:
		button.theme_type_variation = &"ChosenButton"
	if not can_use:
		button.modulate = GREYED_MODULATE
	button.set_meta("ability_id", ability.id)
	button.pressed.connect(func() -> void: ability_pressed.emit(ability.id))

	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
	row.add_theme_constant_override("separation", 8)
	button.add_child(row)
	var title := Label.new()
	title.name = "Name"
	title.text = ability.display_name
	title.clip_text = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	for part: Array in [["Brief", Glyph.effect(ability)], ["Price", price]]:
		var line := IconLine.create(part[1], part[0])
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE # the tooltip is that of the button
		row.add_child(line)
	return button
