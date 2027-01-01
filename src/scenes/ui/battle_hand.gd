class_name BattleHand
extends Control
## The commander's hand in a battle (M11-T4): a slim fan of small cards showing picture, cost and what they do in
## icons (Glyph.effect, M20-T4, M27-T7), in the color of their kind (CardKind). The card under the mouse, or the one being aimed, grows to
## show its name and its text. ManaPanel shows the mana.
## It deals itself in on every commander turn, which has a new hand. Cards are greyed out when they cannot be
## played now (the tooltip says why) and the hand is hidden while it is empty (between the commander's turns),
## without a deck or once the commander has fallen.
## A card is always picked with a click first; then pointing at a unit (on the field or in the bar) or a tile previews, and
## clicking there plays it: on any unit of the side for a card for a whole side, on the commander for a draw
## (BattleCards.click_targets). Hovering a card for a whole side previews the new turn order already. Right-click or clicking the card again puts it back.
## Drawing cannot be missed (camilo, 2026-12-27): every commander turn the cards fly one by one out of the pile (DeckPile), turn over
## big above the hand under "Jan draws 5 cards", then drop into it, and a gold frame blinks around each until the mouse has
## been on the hand. A click skips the rest once all are out. What is left at the end of the turn flies back.
## It only calls BattleState's queries and play_card().

const CARD_SIZE := Vector2(80, 70)
const TEXT_LEFT := 8.0 ## Beside the colored strip.
const PADDING := 4.0
const LIFTED_WIDTH := 148.0 ## A lifted card grows at most to this, and upwards to fit its text.
const FAN_WIDTH := 680.0 ## More cards overlap to stay within this: the room between the unit panel and the Auto button.
const CARD_GAP := 4.0
const FAN_DEGREES := 0.0 ## Tilt between neighbours. Pixel pictures and letters break up when tilted.
const FAN_DROP := 2.0 ## Pixels a card sits lower per step from the middle, squared.
const LIFT := 8.0
const GREYED_MODULATE := Color(0.55, 0.55, 0.55, 0.95)
const DEAL_SECONDS := 0.36 ## The flight of one card.
const DEAL_STAGGER := 0.16
const REVEAL_SCALE := 2.0 ## New cards are shown this big at first, less when they would not fit the window.
const REVEAL_LIFT := 150.0 ## Pixels over the hand.
const REVEAL_HOLD := 0.8 ## Seconds they stay there once all have come.
const REVEAL_DROP := 0.25
const NEW_EDGE := 3 ## Width of the gold frame around a new card.
const NEW_BLINK := 0.9 ## Seconds from bright to bright.

var view: BattleView
var bar: TimelineBar
var pile: DeckPile
var selected := -1 ## Instance id of the card waiting for its target, -1 = none.
var deal_pending := false ## A new hand was drawn: the next refresh deals it in.
var deals := 0 ## Deal animations started (for tests).
var _hovered_unit := TimelineBar.NO_UNIT
var _lifted := -1 ## Instance id of the card under the mouse.
var _shown: Array = [] ## What the buttons show, to rebuild only when it changes.
var _deal_tweens: Array[Tween] = []
var _reveal: Tween ## The new cards, big over the hand, until they are in it.
var _all_out_in := 0.0 ## Seconds of the showing until the last card has come out.
var _has_new := false ## Nobody has looked at the new cards yet.
var _new_time := 0.0
var _title := Label.new()
var _draw_pile_size := 0 ## At the last deal: a bigger pile now means the discards were shuffled back.

@onready var cards: Control = %Cards


func _ready() -> void:
	_title.name = "NewCards"
	_title.theme_type_variation = &"BattleTitle"
	_title.add_theme_color_override("font_color", Palette.shared().menu_accent)
	_title.add_theme_font_size_override("font_size", 40)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.hide()
	add_child(_title)


func _process(delta: float) -> void:
	if not _has_new or not visible:
		return
	_new_time += delta
	var bright := 0.5 + 0.5 * cos(TAU * _new_time / NEW_BLINK)
	for card in cards.get_children():
		(card.get_node("New") as CanvasItem).modulate.a = lerpf(0.25, 1.0, bright)


## A click while the new cards are shown only puts them into the hand. While they still come out it does nothing: it was meant for
## the enemy turn before.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and is_revealing():
		if _reveal.get_total_elapsed_time() >= _all_out_in:
			_end_reveal()
		get_viewport().set_input_as_handled()


## True for a card that can move turns on the timeline.
static func changes_turn_order(card: CardData) -> bool:
	match card.effect:
		Ids.EFFECT_ACT_NOW, Ids.EFFECT_DELAY, Ids.EFFECT_MODIFY_INITIATIVE, Ids.EFFECT_DAMAGE:
			return true
		Ids.EFFECT_MODIFY_STAT:
			return card.stat == Ids.STAT_INI
	return false


func setup(battle_view: BattleView, timeline_bar: TimelineBar, deck_pile: DeckPile) -> void:
	view = battle_view
	pile = deck_pile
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
	if not is_revealing() and not (deal_pending and visible): # else the deal counts it down
		pile.show_state(state)
	if not visible:
		_drop_hand()
		_set_new(false)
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
	return is_revealing() or _deal_tweens.any(func(tween: Tween) -> bool: return tween.is_valid() and tween.is_running())


## True while the new cards are big over the hand.
func is_revealing() -> bool:
	return _reveal != null and _reveal.is_valid()


## True while the gold frames mark the cards as new.
func has_new_cards() -> bool:
	return _has_new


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
	if is_revealing():
		return
	if instance_id != _lifted:
		Audio.play(&"card_hover")
	_set_new(false)
	_lifted = instance_id
	_layout()
	if view.is_busy() or selected != -1 or not unplayable_reason(instance_id).is_empty():
		return
	var card := view.state.deck.get_card(instance_id)
	if not card.needs_target_choice() and not card.needs_tile_choice():
		_preview(instance_id, BattleCards.NO_TARGET)


func leave_card() -> void:
	if is_revealing():
		return
	_lifted = -1
	_layout()
	if selected == -1:
		bar.clear_preview()
		view.hide_damage_preview()


## A click on a card picks it up to aim it. It is played by the click on the field that follows.
func press_card(instance_id: int) -> void:
	if view.is_busy() or not unplayable_reason(instance_id).is_empty():
		return
	if instance_id == selected:
		cancel()
		return
	var card := view.state.deck.get_card(instance_id)
	view.cancel_aim()
	bar.clear_preview()
	selected = instance_id
	view.begin_aim(card)
	refresh()


func hover_unit(unit_id: int) -> void:
	_hovered_unit = unit_id
	if selected == -1:
		return
	var card := view.state.deck.get_card(selected)
	if card.needs_tile_choice():
		return
	if _can_pick(unit_id):
		view.show_aim(card, unit_id)
		_preview(selected, _target_for(unit_id))
	else:
		bar.clear_preview()
		view.show_aim(card)


func pick_unit(unit_id: int) -> void:
	if selected != -1 and _can_pick(unit_id):
		_play(selected, _target_for(unit_id))


## True when a click on this unit plays the selected card.
func _can_pick(unit_id: int) -> bool:
	return BattleCards.click_targets(view.state, view.state.deck.get_card(selected)).has(unit_id) \
		and view.state.check_card(selected, _target_for(unit_id)) == ActionResult.ERR_NONE


## The target the rules get for a click on this unit: none for a card that is not aimed at one unit.
func _target_for(unit_id: int) -> int:
	return unit_id if view.state.deck.get_card(selected).needs_target_choice() else BattleCards.NO_TARGET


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
	view.hide_damage_preview()
	view.battle_input.picking = false
	view.battle_input.picking_tile = false
	bar.clear_preview()
	view.battle_input.refresh()


func _preview(instance_id: int, target_id: int, target_tile := BattleCards.NO_TILE) -> void:
	var state := view.state
	var card := state.deck.get_card(instance_id)
	if card.effect == Ids.EFFECT_DAMAGE:
		view.show_damage_preview(BattleCards.damage_by_unit(state, card,
			state.commander.get_spell_power(), Ids.SIDE_HERO, target_id, target_tile), card.damage_type)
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
	_end_reveal()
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
	# It never covers the middle of its neighbours, so that the mouse can go on to them.
	var lifted_width := clampf(2.0 * step - 16.0, CARD_SIZE.x, LIFTED_WIDTH)
	for i in count:
		var card: Button = shown[i]
		var instance_id: int = card.get_meta("instance_id")
		var lifted := instance_id == _lifted or instance_id == selected
		var from_middle := i - (count - 1) * 0.5
		for part: String in ["Name", "Text"]:
			(card.get_node("Rows/" + part) as Label).visible = lifted
		card.size = Vector2(lifted_width, _lifted_height(card, lifted_width)) if lifted else CARD_SIZE
		card.position = Vector2((size.x - width) * 0.5 + i * step - (card.size.x - CARD_SIZE.x) * 0.5,
			size.y - card.size.y - (0.0 if lifted else maxf(0.0, LIFT - from_middle * from_middle * FAN_DROP)))
		card.pivot_offset = Vector2(card.size.x * 0.5, card.size.y)
		card.rotation_degrees = 0.0 if lifted else from_middle * FAN_DEGREES
		card.z_index = 1 if lifted else 0


## The card with its name and its whole text under the picture.
func _lifted_height(card: Button, width: float) -> float:
	var height := CARD_SIZE.y + PADDING
	for part: String in ["Name", "Text"]:
		var label := card.get_node("Rows/" + part) as Label
		height += PADDING + CardFace.text_height(label, width - TEXT_LEFT - PADDING)
	return height


func _set_new(is_new: bool) -> void:
	_has_new = is_new
	_new_time = 0.0
	for card in cards.get_children():
		(card.get_node("New") as CanvasItem).visible = is_new


## The commander draws: one card after another flies out of the pile, turns over big above the hand, and all drop into it.
func _deal() -> void:
	_set_new(true)
	if not view.animate:
		return
	deals += 1
	var pile_size := view.state.deck.draw_pile.size()
	if pile_size > _draw_pile_size and deals > 1:
		Audio.play(&"card_shuffle")
	_draw_pile_size = pile_size
	_end_reveal()
	var count := cards.get_child_count()
	var width := minf(FAN_WIDTH, CARD_SIZE.x + (CARD_SIZE.x + CARD_GAP) * (count - 1))
	var big := minf(REVEAL_SCALE, (get_viewport_rect().size.x - 2.0 * CARD_GAP) / width)
	cards.pivot_offset = Vector2(size.x * 0.5, size.y)
	cards.scale = Vector2(big, big)
	cards.position.y = -REVEAL_LIFT
	_title.text = "%s %s draws %d %s" % [Glyph.CARDS, view.state.commander.type.display_name, count,
		"card" if count == 1 else "cards"]
	_title.modulate.a = 1.0
	_title.position.y = size.y - REVEAL_LIFT - (CARD_SIZE.y + LIFT) * big - _title.get_combined_minimum_size().y
	_title.show()
	pile.show_count(DeckPile.count_of(view.state.deck) + count)
	var from := cards.get_global_transform().affine_inverse() * pile.global_position
	var index := 0
	for card: Control in cards.get_children():
		_fly(card, from, 1.0 / big, index * DEAL_STAGGER)
		index += 1
	_all_out_in = (count - 1) * DEAL_STAGGER + DEAL_SECONDS
	_reveal = create_tween().set_ignore_time_scale(true) # as long at 2x battle speed: it is there to be seen
	_reveal.tween_interval(_all_out_in + REVEAL_HOLD)
	_reveal.tween_property(cards, "scale", Vector2.ONE, REVEAL_DROP).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_reveal.parallel().tween_property(cards, "position:y", 0.0, REVEAL_DROP).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_reveal.parallel().tween_property(_title, "modulate:a", 0.0, REVEAL_DROP)
	_reveal.tween_callback(_end_reveal)


## One card from the pile to its place, face down until halfway.
func _fly(card: Control, from: Vector2, start_scale: float, delay: float) -> void:
	var place := card.position
	var back := DeckPile.make_back()
	card.add_child(back)
	card.modulate.a = 0.0
	# Scaling is around the middle of the lower edge.
	card.position = from - card.pivot_offset * (1.0 - start_scale)
	card.scale = Vector2(start_scale, start_scale)
	var tween := card.create_tween().set_ignore_time_scale(true)
	tween.tween_interval(delay)
	tween.tween_callback(func() -> void:
		card.modulate.a = 1.0
		pile.take_one()
		Audio.play(&"card_draw"))
	tween.tween_property(card, "position", place, DEAL_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_property(card, "scale:y", 1.0, DEAL_SECONDS * 0.5)
	tween.parallel().tween_property(card, "scale:x", 0.0, DEAL_SECONDS * 0.5)
	tween.parallel().tween_callback(back.hide).set_delay(DEAL_SECONDS * 0.5)
	tween.parallel().tween_property(card, "scale:x", 1.0, DEAL_SECONDS * 0.5).from(0.0).set_delay(DEAL_SECONDS * 0.5)
	_deal_tweens.append(tween)


## Everything in its place in the hand, at once.
func _end_reveal() -> void:
	if _reveal == null:
		return
	_reveal.kill()
	_reveal = null
	for tween in _deal_tweens:
		tween.kill()
	_deal_tweens.clear()
	for card: Control in cards.get_children():
		card.modulate.a = 1.0
		card.scale = Vector2.ONE
		var back := card.get_node_or_null("Back")
		if back != null:
			card.remove_child(back)
			back.queue_free()
	cards.scale = Vector2.ONE
	cards.position.y = 0.0
	_title.hide()
	pile.show_state(view.state)
	_layout()


## The turn is over: the cards that are left go back to the pile.
func _drop_hand() -> void:
	_end_reveal()
	_shown = []
	_lifted = -1
	for card: Button in cards.get_children():
		if card.is_queued_for_deletion():
			continue
		if not view.animate:
			card.queue_free()
			continue
		card.reparent(get_parent())
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		(card.get_node("New") as CanvasItem).hide()
		var tween := card.create_tween().set_ignore_time_scale(true)
		tween.tween_property(card, "global_position", pile.global_position, REVEAL_DROP) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(card.queue_free)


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
	button.tooltip_text = "" if reason.is_empty() else reason
	button.theme_type_variation = &"ChosenButton" if instance_id == selected else &"HandCard"
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, CardKind.frame(CardKind.of(card), instance_id == selected))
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
	rows.add_theme_constant_override("separation", 2)
	var picture := CardArt.picture(card)
	rows.add_child(picture)
	picture.add_child(CardTile.corner_badge("Cost", str(card.cost), &"CardCost"))
	if card.is_trait():
		var star := TraitStar.create(card.rarity)
		picture.add_child(star)
		star.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 1)
	var brief := IconLine.create(Glyph.effect(card, BattleCards.scaled_amount(card, view.state.commander.get_spell_power())), "Brief")
	brief.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brief.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rows.add_child(brief)
	rows.add_child(_label("Name", card.display_name))
	var text := _label("Text", UnitSheet.card_text(card, view.state.commander.get_spell_power()), &"MutedLabel")
	for label: Label in [rows.get_node("Name"), text]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(text)
	button.add_child(_new_frame())
	button.mouse_entered.connect(hover_card.bind(instance_id))
	button.mouse_exited.connect(leave_card)
	button.pressed.connect(press_card.bind(instance_id))
	return button


## The gold frame around a new card.
func _new_frame() -> Panel:
	var box := StyleBoxFlat.new()
	box.anti_aliasing = false
	box.draw_center = false
	box.border_color = Palette.shared().menu_accent
	box.set_border_width_all(NEW_EDGE)
	box.set_expand_margin_all(NEW_EDGE)
	var frame := Panel.new()
	frame.name = "New"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", box)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.visible = _has_new
	return frame


func _label(node_name: String, text: String, variation := &"") -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme_type_variation = variation
	return label
