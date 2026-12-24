class_name TurnCards
extends PanelContainer
## The commander's cards that change the turn order (M11-T3), so the timeline bar has something to preview.
## [PLACEHOLDER] until the full card hand of M11-T4 replaces it.
## A card for a whole side previews on hover and plays on click. A card aimed at one unit is picked with a
## click; then pointing at a unit (on the field or in the bar) previews, and clicking it plays. Right-click or
## clicking the card again puts it back. It only calls BattleState's queries and play_card().

var view: BattleView
var bar: TimelineBar
var selected := -1 ## Instance id of the card waiting for its target, -1 = none.
var _hovered_unit := TimelineBar.NO_UNIT

@onready var energy_label: Label = %Energy
@onready var cards: VBoxContainer = %Cards


## True for a card that can move turns on the timeline.
static func changes_turn_order(card: CardData) -> bool:
	match card.effect:
		Ids.EFFECT_ACT_NOW, Ids.EFFECT_DELAY, Ids.EFFECT_MODIFY_INITIATIVE:
			return true
		Ids.EFFECT_MODIFY_STAT:
			return card.stat == Ids.STAT_INI
	return false


func setup(battle_view: BattleView, timeline_bar: TimelineBar) -> void:
	view = battle_view
	bar = timeline_bar
	bar.unit_hovered.connect(hover_unit)
	bar.unit_clicked.connect(pick_unit)
	view.battle_input.unit_hovered.connect(hover_unit)
	view.battle_input.unit_picked.connect(pick_unit)
	view.battle_input.pick_cancelled.connect(cancel)


## Redraws the buttons for the current hand. Hidden without a deck or with no such card in hand.
func refresh() -> void:
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	var state := view.state
	var shown: Array[int] = []
	if state.deck != null and not state.is_battle_over and not state.is_commander_down():
		for instance_id in state.deck.hand:
			if changes_turn_order(state.deck.get_card(instance_id)):
				shown.append(instance_id)
	if not shown.has(selected) or state.check_card_turn() != ActionResult.ERR_NONE:
		_set_selected(-1)
	visible = not shown.is_empty()
	if not visible:
		return
	energy_label.text = "Energy %d" % state.deck.energy
	for instance_id in shown:
		cards.add_child(_make_button(instance_id))


func get_card_button(instance_id: int) -> Button:
	var node := cards.get_node_or_null("Card_%d" % instance_id)
	return node if node != null and not node.is_queued_for_deletion() else null


## Why the card cannot be picked at all now (empty = it can).
func unplayable_reason(instance_id: int) -> String:
	var state := view.state
	if state.check_card_turn() != ActionResult.ERR_NONE:
		return "only on the commander's turn"
	if not state.deck.can_afford(instance_id):
		return "not enough energy"
	var card := state.deck.get_card(instance_id)
	if not card.is_allowed_in(state.arena):
		return "not allowed here"
	if card.needs_target_choice() and BattleCards.valid_targets(state, card).is_empty():
		return "no target"
	return ""


## The mouse is on a card's button.
func hover_card(instance_id: int) -> void:
	if selected != -1 or not unplayable_reason(instance_id).is_empty():
		return
	var card := view.state.deck.get_card(instance_id)
	if card.needs_target_choice():
		view.hint_label.text = "%s: click the card, then point at a unit to see the new turn order." % card.display_name
	else:
		_preview(instance_id, BattleCards.NO_TARGET)


func leave_card() -> void:
	if selected == -1:
		bar.clear_preview()


## A click on a card: plays it, or picks it up to aim it.
func press_card(instance_id: int) -> void:
	if not unplayable_reason(instance_id).is_empty():
		return
	if instance_id == selected:
		cancel()
		return
	var card := view.state.deck.get_card(instance_id)
	if not card.needs_target_choice():
		_play(instance_id, BattleCards.NO_TARGET)
		return
	bar.clear_preview()
	_set_selected(instance_id)
	view.hint_label.text = "%s: point at a unit to preview, click to play. Right-click cancels." % card.display_name


func hover_unit(unit_id: int) -> void:
	_hovered_unit = unit_id
	if selected == -1:
		return
	if view.state.check_card(selected, unit_id) == ActionResult.ERR_NONE:
		_preview(selected, unit_id)
	else:
		bar.clear_preview()


func pick_unit(unit_id: int) -> void:
	if selected != -1 and view.state.check_card(selected, unit_id) == ActionResult.ERR_NONE:
		_play(selected, unit_id)


func cancel() -> void:
	if selected == -1:
		return
	_set_selected(-1)
	bar.clear_preview()
	view.hint_label.text = ""
	refresh()


func _set_selected(instance_id: int) -> void:
	selected = instance_id
	view.battle_input.picking = selected != -1
	for button: Button in cards.get_children():
		button.set_pressed_no_signal(button.get_meta("instance_id") == selected)


func _preview(instance_id: int, target_id: int) -> void:
	var state := view.state
	var card := state.deck.get_card(instance_id)
	var targets: Array[int] = []
	if card.needs_target_choice():
		targets.append(target_id)
	else:
		var side := Ids.SIDE_HERO if card.target == Ids.TARGET_ALL_ALLIES else Ids.SIDE_ENEMY
		for stack in state.get_stacks_on_side(side):
			targets.append(stack.unit_id)
	bar.show_preview(BattleCards.preview_timeline(state, instance_id, target_id, TimelineBar.TURNS), targets)


func _play(instance_id: int, target_id: int) -> void:
	_set_selected(-1)
	bar.clear_preview()
	var result := view.state.play_card(instance_id, target_id)
	view.hint_label.text = "" if result.ok else "Cannot do that: %s" % result.error
	view.battle_input.refresh()


func _make_button(instance_id: int) -> Button:
	var card := view.state.deck.get_card(instance_id)
	var button := Button.new()
	button.name = "Card_%d" % instance_id
	button.set_meta("instance_id", instance_id)
	button.text = "%s  (%d)" % [card.display_name, card.cost]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.toggle_mode = true
	button.set_pressed_no_signal(instance_id == selected)
	var reason := unplayable_reason(instance_id)
	button.disabled = not reason.is_empty()
	button.tooltip_text = card.description if reason.is_empty() else "%s\n(%s)" % [card.description, reason]
	button.mouse_entered.connect(hover_card.bind(instance_id))
	button.mouse_exited.connect(leave_card)
	button.pressed.connect(press_card.bind(instance_id))
	return button
