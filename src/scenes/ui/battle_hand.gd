class_name BattleHand
extends Control
## The commander's hand in a battle (M11-T4): a slim fan of cards showing picture, cost and name (M20-T4, M27-T7)
## in the color of their kind (CardKind). The card under the mouse, or the one being aimed, lifts and grows to show its text. ManaPanel shows the mana.
## It deals itself in on every commander turn, which has a new hand. Cards are greyed out when they cannot be
## played now (the tooltip says why) and the hand is hidden while it is empty (between the commander's turns),
## without a deck or once the commander has fallen.
## A card for a whole side (or a draw) plays on click; hovering it previews the new turn order. A card aimed at
## one unit or an area is picked with a click; then pointing at a unit (on the field or in the bar) or a tile
## previews, and clicking plays. Right-click or clicking the card again puts it back.
## It only calls BattleState's queries and play_card().

const CARD_SIZE := Vector2(144, 116)
const TEXT_LEFT := 12.0 ## Beside the colored strip.
const PADDING := 4.0
const LIFTED_HEIGHT := 260.0 ## A lifted card grows upwards at least to this, and more to fit a long text.
const FAN_WIDTH := 680.0 ## More cards overlap to stay within this: the room between the unit panel and the Auto button.
const CARD_GAP := 4.0
const FAN_DEGREES := 0.0 ## Tilt between neighbours. Pixel pictures and letters break up when tilted.
const FAN_DROP := 2.0 ## Pixels a card sits lower per step from the middle, squared.
const LIFT := 8.0
const GREYED_MODULATE := Color(0.55, 0.55, 0.55, 0.95)
const DEAL_SECONDS := 0.22
const DEAL_STAGGER := 0.07

var view: BattleView
var bar: TimelineBar
var selected := -1 ## Instance id of the card waiting for its target, -1 = none.
var deal_pending := false ## A new hand was drawn: the next refresh deals it in.
var deals := 0 ## Deal animations started (for tests).
var _hovered_unit := TimelineBar.NO_UNIT
var _lifted := -1 ## Instance id of the card under the mouse.
var _shown: Array = [] ## What the buttons show, to rebuild only when it changes.
var _deal_tweens: Array[Tween] = []
var _draw_pile_size := 0 ## At the last deal: a bigger pile now means the discards were shuffled back.

@onready var cards: Control = %Cards


## True for a card that can move turns on the timeline.
static func changes_turn_order(card: CardData) -> bool:
	match card.effect:
		Ids.EFFECT_ACT_NOW, Ids.EFFECT_DELAY, Ids.EFFECT_MODIFY_INITIATIVE, Ids.EFFECT_DAMAGE:
			return true
		Ids.EFFECT_MODIFY_STAT:
			return card.stat == Ids.STAT_INI
	return false


func setup(battle_view: BattleView, timeline_bar: TimelineBar) -> void:
	view = battle_view
	bar = timeline_bar
	bar.unit_hovered.connect(hover_unit)
	bar.unit_clicked.connect(pick_unit)
	var input := view.battle_input
	input.unit_hovered.connect(hover_unit)
	input.unit_picked.connect(pick_unit)
	input.tile_hovered.connect(hover_tile)
	input.tile_picked.connect(pick_tile)
	input.pick_cancelled.connect(cancel)


## Brings the panel up to date with the hand.
func refresh() -> void:
	var state := view.state
	visible = state.deck != null and not state.is_battle_over and not state.is_commander_down() \
		and not state.deck.hand.is_empty()
	if selected != -1 and (not visible or not state.deck.hand.has(selected)
			or not unplayable_reason(selected).is_empty()):
		cancel()
	if not visible:
		return
	var shown: Array = []
	for instance_id in state.deck.hand:
		shown.append([instance_id, unplayable_reason(instance_id), instance_id == selected])
	if shown != _shown or deal_pending:
		_shown = shown
		_rebuild()
	if deal_pending:
		deal_pending = false
		_deal()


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


func is_dealing() -> bool:
	return _deal_tweens.any(func(tween: Tween) -> bool: return tween.is_valid() and tween.is_running())


## Why the card cannot be picked at all now (empty = it can).
func unplayable_reason(instance_id: int) -> String:
	var state := view.state
	var locked := state.check_card_turn()
	if locked == ActionResult.ERR_CARD_LIMIT:
		return "already used an ability card this turn"
	if locked == ActionResult.ERR_NO_ACTIONS:
		return "no actions left"
	if locked != ActionResult.ERR_NONE or view.is_ai_turn():
		return "only on the commander's turn"
	if not state.deck.can_afford(instance_id):
		return "not enough mana"
	var card := state.deck.get_card(instance_id)
	if not card.is_allowed_in(state.arena):
		return "not allowed here"
	if card.needs_target_choice() and BattleCards.valid_targets(state, card).is_empty():
		return "no target"
	return ""


## The mouse is on a card's button.
func hover_card(instance_id: int) -> void:
	if instance_id != _lifted:
		Audio.play(&"card_hover")
	_lifted = instance_id
	_layout()
	if view.is_busy() or selected != -1 or not unplayable_reason(instance_id).is_empty():
		return
	var card := view.state.deck.get_card(instance_id)
	if card.needs_target_choice():
		view.hint_label.text = "%s: click the card, then point at a unit." % card.display_name
	elif card.needs_tile_choice():
		view.hint_label.text = "%s: click the card, then place its area, %d tiles wide." % [card.display_name,
			card.area_size]
	else:
		_preview(instance_id, BattleCards.NO_TARGET)


func leave_card() -> void:
	_lifted = -1
	_layout()
	if selected == -1:
		bar.clear_preview()


## A click on a card: plays it, or picks it up to aim it.
func press_card(instance_id: int) -> void:
	if view.is_busy() or not unplayable_reason(instance_id).is_empty():
		return
	if instance_id == selected:
		cancel()
		return
	var card := view.state.deck.get_card(instance_id)
	if not card.needs_target_choice() and not card.needs_tile_choice():
		_play(instance_id, BattleCards.NO_TARGET)
		return
	view.cancel_aim()
	bar.clear_preview()
	selected = instance_id
	view.battle_input.picking = card.needs_target_choice()
	view.battle_input.picking_tile = card.needs_tile_choice()
	view.show_aim(card)
	view.hint_label.text = "%s: %s. Right-click cancels." % [card.display_name,
		"point at a unit, click to play" if card.needs_target_choice() else "click the centre of the area"]
	refresh()


func hover_unit(unit_id: int) -> void:
	_hovered_unit = unit_id
	if selected == -1:
		return
	var card := view.state.deck.get_card(selected)
	if not card.needs_target_choice():
		return
	if view.state.check_card(selected, unit_id) == ActionResult.ERR_NONE:
		_preview(selected, unit_id)
		view.show_aim(card, unit_id)
	else:
		bar.clear_preview()
		view.show_aim(card)


func pick_unit(unit_id: int) -> void:
	if selected != -1 and view.state.deck.get_card(selected).needs_target_choice() \
			and view.state.check_card(selected, unit_id) == ActionResult.ERR_NONE:
		_play(selected, unit_id)


func hover_tile(tile: Vector2i) -> void:
	if selected == -1:
		return
	var card := view.state.deck.get_card(selected)
	if not card.needs_tile_choice():
		return
	view.show_aim(card, BattleCards.NO_TARGET, tile)
	if view.state.check_card(selected, BattleCards.NO_TARGET, tile) == ActionResult.ERR_NONE:
		_preview(selected, BattleCards.NO_TARGET, tile)
	else:
		bar.clear_preview()


func pick_tile(tile: Vector2i) -> void:
	if selected != -1 and view.state.deck.get_card(selected).needs_tile_choice() \
			and view.state.check_card(selected, BattleCards.NO_TARGET, tile) == ActionResult.ERR_NONE:
		_play(selected, BattleCards.NO_TARGET, tile)


func cancel() -> void:
	if selected == -1:
		return
	_put_back()
	view.hint_label.text = ""
	refresh()


func _put_back() -> void:
	selected = -1
	view.battle_input.picking = false
	view.battle_input.picking_tile = false
	bar.clear_preview()
	view.battle_input.refresh()


func _preview(instance_id: int, target_id: int, target_tile := BattleCards.NO_TILE) -> void:
	var state := view.state
	var card := state.deck.get_card(instance_id)
	if card.effect == Ids.EFFECT_DAMAGE:
		view.show_damage_preview(card.display_name, BattleCards.damage_by_unit(state, card,
			state.commander.get_spell_power(), Ids.SIDE_HERO, target_id, target_tile))
	if not changes_turn_order(card):
		return
	var targets: Array[int] = []
	if card.needs_target_choice():
		targets.append(target_id)
	elif card.effect != Ids.EFFECT_DAMAGE:
		var side := Ids.SIDE_HERO if card.target == Ids.TARGET_ALL_ALLIES else Ids.SIDE_ENEMY
		for stack in state.get_stacks_on_side(side):
			targets.append(stack.unit_id)
	bar.show_preview(BattleCards.preview_timeline(state, instance_id, target_id, TimelineBar.TURNS, target_tile),
		targets)


func _play(instance_id: int, target_id: int, target_tile := BattleCards.NO_TILE) -> void:
	_put_back()
	var result := view.state.play_card(instance_id, target_id, target_tile)
	Audio.play(&"card_play" if result.ok else &"error")
	view.hint_label.text = "" if result.ok else "Cannot do that: %s" % result.error
	view.battle_input.refresh()


func _rebuild() -> void:
	for tween in _deal_tweens:
		tween.kill()
	_deal_tweens.clear()
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	for instance_id in view.state.deck.hand:
		cards.add_child(_make_card(instance_id))
	_layout()


## Places the cards in their fan, along the bottom of the hand.
func _layout() -> void:
	var shown: Array = cards.get_children().filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())
	var count := shown.size()
	var step := CARD_SIZE.x + CARD_GAP
	if count > 1:
		step = minf(step, (FAN_WIDTH - CARD_SIZE.x) / (count - 1))
	var width := CARD_SIZE.x + step * maxi(count - 1, 0)
	for i in count:
		var card: Button = shown[i]
		var instance_id: int = card.get_meta("instance_id")
		var lifted := instance_id == _lifted or instance_id == selected
		var from_middle := i - (count - 1) * 0.5
		var height := _lifted_height(card) if lifted else CARD_SIZE.y
		card.size = Vector2(CARD_SIZE.x, height)
		card.position = Vector2((size.x - width) * 0.5 + i * step,
			size.y - height - (LIFT if lifted else maxf(0.0, LIFT - from_middle * from_middle * FAN_DROP)))
		card.pivot_offset = Vector2(CARD_SIZE.x * 0.5, height)
		card.rotation_degrees = 0.0 if lifted else from_middle * FAN_DEGREES
		card.z_index = 1 if lifted else 0
		(card.get_node("Rows/Text") as Label).visible = lifted


func _lifted_height(card: Button) -> float:
	var text := card.get_node("Rows/Text") as Label
	var text_size := text.get_theme_font("font").get_multiline_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT,
		CARD_SIZE.x - TEXT_LEFT - PADDING, text.get_theme_font_size("font_size"))
	return maxf(LIFTED_HEIGHT, CARD_SIZE.y + text_size.y + PADDING)


func _deal() -> void:
	if not view.animate:
		return
	deals += 1
	if view.state.deck.draw_pile.size() > _draw_pile_size and deals > 1:
		Audio.play(&"card_shuffle")
	_draw_pile_size = view.state.deck.draw_pile.size()
	var index := 0
	for card: Control in cards.get_children():
		card.scale = Vector2(0.05, 1.0)
		card.modulate.a = 0.0
		var tween := card.create_tween().set_parallel(true)
		var delay := index * DEAL_STAGGER
		tween.tween_property(card, "scale", Vector2.ONE, DEAL_SECONDS).set_delay(delay)
		tween.tween_property(card, "modulate:a", 1.0, DEAL_SECONDS).set_delay(delay)
		tween.tween_callback(Audio.play.bind(&"card_draw")).set_delay(delay)
		_deal_tweens.append(tween)
		index += 1


func _make_card(instance_id: int) -> Button:
	var card := view.state.deck.get_card(instance_id)
	var reason := unplayable_reason(instance_id)
	var button := Button.new()
	button.name = "Card_%d" % instance_id
	button.set_meta("instance_id", instance_id)
	button.size = CARD_SIZE
	button.set_meta(UiSounds.HOVER_META, &"") # cards have their own sounds
	button.set_meta(UiSounds.CLICK_META, &"")
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not reason.is_empty()
	button.tooltip_text = card.description if reason.is_empty() else "%s\n(%s)" % [card.description, reason]
	button.theme_type_variation = &"ChosenButton" if instance_id == selected else &"HandCard"
	var kind := CardKind.of(card)
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, CardKind.frame(kind, instance_id == selected))
	if not reason.is_empty():
		button.self_modulate = GREYED_MODULATE
	# The greying is on the content, so the deal animation can fade the whole button.
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(PADDING))
	rows.offset_left = TEXT_LEFT
	if not reason.is_empty():
		rows.modulate = GREYED_MODULATE
	button.add_child(rows)
	rows.add_theme_constant_override("separation", 0)
	var picture := CardArt.picture(card, 2)
	rows.add_child(picture)
	# The cost sits on the corner of the picture.
	var badge := ColorRect.new()
	badge.name = "Badge"
	badge.color = Palette.shared().menu_back
	badge.size = Vector2(24, 24)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.add_child(badge)
	var cost := _label("Cost", str(card.cost), &"CardCost")
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	badge.add_child(cost)
	var kind_icon := CardKind.icon(kind)
	picture.add_child(kind_icon)
	kind_icon.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	if card.is_trait():
		var star := TraitStar.create(card.rarity)
		picture.add_child(star)
		star.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	var name_label := _label("Name", card.display_name)
	name_label.clip_text = true
	rows.add_child(name_label)
	var text := _label("Text", card.description, &"MutedLabel")
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.clip_text = true
	text.add_theme_constant_override("line_spacing", 0)
	rows.add_child(text)
	button.mouse_entered.connect(hover_card.bind(instance_id))
	button.mouse_exited.connect(leave_card)
	button.pressed.connect(press_card.bind(instance_id))
	return button


func _label(node_name: String, text: String, variation := &"") -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme_type_variation = variation
	return label
