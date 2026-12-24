class_name AbilityBar
extends PanelContainer
## The active hero's abilities in the combat HUD (bottom left, M6-T3): a title, then one button per
## ability the hero knows with its name and rules text. Using one is the hero's action for the turn.
## A button is greyed out and cannot be pressed when the ability cannot be used now: blocked in this
## arena (an overworld-only ability in a dungeon battle), or no valid target. Its tooltip says why.
## The selected ability (waiting for its target) has a thick purple outline.
## Hidden when no hero can act or the hero has no abilities.
## In a v2 battle a champion's slotted cards are listed under its abilities (M11-T6, add_card_button).
## Display only: pressing a button emits `ability_pressed` or `card_pressed`.

signal ability_pressed(ability_id: StringName)
signal card_pressed(instance_id: int)

const BUTTON_SIZE := Vector2(230, 0)
const GREYED_MODULATE := Color(0.45, 0.45, 0.45, 0.85)
const SELECTED_BORDER := Color(0.75, 0.3, 1.0)
const BUTTON_COLOR := Color(0.14, 0.17, 0.22)

@onready var title_label: Label = %TitleLabel
@onready var buttons: VBoxContainer = %Buttons


## Redraws the bar. `hero_name`: whose abilities these are. `usable`: ids that can be used now.
## `reasons`: id -> why it cannot be used (tooltip). `selected`: the selected ability or &"".
func show_abilities(hero_name: String, abilities: Array[AbilityData], usable: Array[StringName],
		reasons: Dictionary, selected: StringName) -> void:
	for child in buttons.get_children():
		buttons.remove_child(child)
		child.queue_free()
	visible = not abilities.is_empty()
	title_label.text = "%s's abilities (ends the turn)" % hero_name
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
	var style := StyleBoxFlat.new()
	style.bg_color = BUTTON_COLOR
	style.set_corner_radius_all(5)
	style.set_content_margin_all(6)
	style.set_border_width_all(3 if selected else 1)
	style.border_color = SELECTED_BORDER if selected else Color(0.5, 0.5, 0.55)
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state_name, style)
	if not can_use:
		button.modulate = GREYED_MODULATE

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	button.add_child(rows)
	rows.add_child(_label("Name", title, 15, Color.WHITE))
	var text := _label("Text", description if can_use else reason, 11, Color(0.85, 0.85, 0.85))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(BUTTON_SIZE.x - 12, 0)
	rows.add_child(text)
	# Buttons do not grow with child containers, so size it to its rows.
	button.custom_minimum_size.y = 74
	return button


func _label(node_name: String, text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
