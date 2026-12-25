class_name AbilityBar
extends PanelContainer
## The active unit's abilities in a battle (M6-T3): a title, then one button per ability it knows with its name and
## rules text, and a champion's slotted cards under them (M11-T6, add_card_button). BattleAbilities extends it with
## what the buttons do.
## A button is greyed out and cannot be pressed when the ability cannot be used now: blocked in this
## arena (an overworld-only ability in a dungeon battle), or no valid target. Its tooltip says why.
## The selected ability (waiting for its target) has a thick gold frame.
## Hidden when no unit can act or the unit has no abilities.
## Display only: pressing a button emits `ability_pressed` or `card_pressed`.

signal ability_pressed(ability_id: StringName)
signal card_pressed(instance_id: int)

const BUTTON_SIZE := Vector2(208, 52)
const GREYED_MODULATE := Color(1.0, 1.0, 1.0, 0.7)

@onready var title_label: Label = %TitleLabel
@onready var buttons: VBoxContainer = %Buttons


## Redraws the bar. `unit_name`: whose abilities these are. `usable`: ids that can be used now.
## `reasons`: id -> why it cannot be used (tooltip). `selected`: the selected ability or &"".
func show_abilities(unit_name: String, abilities: Array[AbilityData], usable: Array[StringName],
		reasons: Dictionary, selected: StringName) -> void:
	for child in buttons.get_children():
		buttons.remove_child(child)
		child.queue_free()
	visible = not abilities.is_empty()
	title_label.text = "%s (1 action)" % unit_name
	for ability in abilities:
		buttons.add_child(_make_button(ability, usable.has(ability.id), reasons.get(ability.id, ""),
			ability.id == selected))


## The button of an ability on screen, or null.
func get_ability_button(ability_id: StringName) -> Button:
	var node := buttons.get_node_or_null("Ability_%s" % ability_id)
	return node if node != null and not node.is_queued_for_deletion() else null


## Adds a button for a slotted card under the abilities and shows the bar.
func add_card_button(instance_id: int, card: CardData, can_use: bool, reason: String, selected: bool) -> Button:
	visible = true
	var button := _make_action_button("Card_%d" % instance_id, "Card: %s" % card.display_name, card.description,
		can_use, reason, selected)
	button.set_meta("instance_id", instance_id)
	button.pressed.connect(func() -> void: card_pressed.emit(instance_id))
	buttons.add_child(button)
	return button


## The button of a slotted card on screen, or null.
func get_card_button(instance_id: int) -> Button:
	var node := buttons.get_node_or_null("Card_%d" % instance_id)
	return node if node != null and not node.is_queued_for_deletion() else null


## Instance ids of the slotted cards on screen, top to bottom.
func get_shown_card_ids() -> Array[int]:
	var ids: Array[int] = []
	for child in buttons.get_children():
		if not child.is_queued_for_deletion() and child.has_meta("instance_id"):
			ids.append(child.get_meta("instance_id"))
	return ids


## Ability ids on screen, top to bottom.
func get_shown_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for child in buttons.get_children():
		if not child.is_queued_for_deletion() and child.has_meta("ability_id"):
			ids.append(child.get_meta("ability_id"))
	return ids


func _make_button(ability: AbilityData, can_use: bool, reason: String, selected: bool) -> Button:
	var button := _make_action_button("Ability_%s" % ability.id, ability.display_name, ability.description,
		can_use, reason, selected)
	button.set_meta("ability_id", ability.id)
	button.pressed.connect(func() -> void: ability_pressed.emit(ability.id))
	return button


func _make_action_button(node_name: String, title: String, description: String, can_use: bool, reason: String,
		selected: bool) -> Button:
	var button := Button.new()
	button.name = node_name
	button.custom_minimum_size = BUTTON_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not can_use
	button.tooltip_text = description if can_use else "%s\n(%s)" % [description, reason]
	if selected:
		button.theme_type_variation = &"ChosenButton"
	if not can_use:
		button.modulate = GREYED_MODULATE

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	rows.add_theme_constant_override("separation", 0)
	button.add_child(rows)
	rows.add_child(_label("Name", title))
	# Only why it cannot be used: the rules text is in the tooltip.
	if not can_use:
		var text := _label("Text", reason, &"MutedLabel")
		text.clip_text = true
		rows.add_child(text)
	return button


func _label(node_name: String, text: String, variation := &"") -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme_type_variation = variation
	return label
