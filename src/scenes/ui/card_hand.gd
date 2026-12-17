class_name CardHand
extends PanelContainer
## The heroes' hand along the bottom of the combat HUD: energy left this round, then one card per
## card in hand (in hand order) with its energy cost, name and rules text.
## A card is greyed out and cannot be pressed when it cannot be played now: not enough energy, blocked
## in this arena, no valid target, or it is not a hero's turn. Its tooltip says why. The selected card
## (waiting for its target) has a thick purple outline. Hidden when the battle has no deck.
## Display only: pressing a card emits `card_pressed`; dragging a card carries
## {"card_instance_id": id} to whatever accepts the drop (UnitPanel).

signal card_pressed(instance_id: int)

const CARD_SIZE := Vector2(122, 150)
const COST_COLOR := Color(1.0, 0.85, 0.3)
const GREYED_MODULATE := Color(0.45, 0.45, 0.45, 0.85)
const SELECTED_BORDER := Color(0.75, 0.3, 1.0)
const CARD_COLOR := Color(0.16, 0.15, 0.2)

@onready var energy_label: Label = %EnergyLabel
@onready var cards: HBoxContainer = %Cards


## Redraws the hand. `playable`: instance ids that can be played now (empty when no hero can act).
## `reasons`: instance id -> why it cannot be played (tooltip). `selected`: the selected card or -1.
func show_hand(deck: Deck, max_energy: int, playable: Array[int], reasons: Dictionary, selected: int) -> void:
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	visible = deck != null
	if deck == null:
		return
	energy_label.text = "Energy\n%d / %d" % [deck.energy, max_energy]
	for instance_id in deck.hand:
		var card := deck.get_card(instance_id)
		cards.add_child(_make_card(instance_id, card, playable.has(instance_id),
			reasons.get(instance_id, ""), instance_id == selected))


## The button of a card in hand, or null.
func get_card_button(instance_id: int) -> Button:
	var node := cards.get_node_or_null("Card_%d" % instance_id)
	return node if node != null and not node.is_queued_for_deletion() else null


## Instance ids of the cards on screen, left to right.
func get_shown_ids() -> Array[int]:
	var ids: Array[int] = []
	for child in cards.get_children():
		if not child.is_queued_for_deletion():
			ids.append(child.get_meta("instance_id"))
	return ids


func _make_card(instance_id: int, card: CardData, can_play: bool, reason: String, selected: bool) -> Button:
	var button := Button.new()
	button.name = "Card_%d" % instance_id
	button.set_meta("instance_id", instance_id)
	button.custom_minimum_size = CARD_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not can_play
	button.tooltip_text = card.description if can_play else "%s\n(%s)" % [card.description, reason]
	var style := StyleBoxFlat.new()
	style.bg_color = CARD_COLOR
	style.set_corner_radius_all(6)
	style.set_border_width_all(3 if selected else 1)
	style.border_color = SELECTED_BORDER if selected else Color(0.5, 0.5, 0.55)
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state_name, style)
	if not can_play:
		button.modulate = GREYED_MODULATE

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	button.add_child(rows)
	rows.add_child(_label("Cost", str(card.cost), 20, COST_COLOR))
	rows.add_child(_label("Name", card.display_name, 15, Color.WHITE))
	var text := _label("Text", card.description, 11, Color(0.85, 0.85, 0.85))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(text)

	button.pressed.connect(func() -> void: card_pressed.emit(instance_id))
	button.set_drag_forwarding(func(_at: Vector2) -> Variant: return _drag_card(button, instance_id, card),
		Callable(), Callable())
	return button


func _drag_card(button: Button, instance_id: int, card: CardData) -> Variant:
	if button.disabled:
		return null
	var preview := Label.new()
	preview.text = "%s (%d)" % [card.display_name, card.cost]
	preview.add_theme_font_size_override("font_size", 18)
	button.set_drag_preview(preview)
	return {"card_instance_id": instance_id}


func _label(node_name: String, text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
