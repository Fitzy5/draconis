class_name BattleAbilities
extends AbilityBar
## The active unit's abilities in a battle (M11-T4), with the uses left and the size of the effect now.
## Using one costs one of the unit's actions. An ability for a whole side is used on click; one aimed at a unit or a
## area is picked, then pointed like a card (BattleHand). On a champion's turn its slotted cards are listed
## under the abilities (M11-T6): playing one costs an action too, with its MAG, and one already played
## is greyed out until it is back. It only calls BattleState.

var view: BattleView
var selected := &"" ## Ability waiting for its target.
var selected_card := -1 ## Instance id of the champion card waiting for its target, -1 = none.
var _unit_id := -1
var _shown: Array = []


func setup(battle_view: BattleView) -> void:
	view = battle_view
	ability_pressed.connect(press)
	card_pressed.connect(press_card)
	view.timeline_bar.unit_hovered.connect(hover_unit)
	view.timeline_bar.unit_clicked.connect(pick_unit)
	var input := view.battle_input
	input.unit_hovered.connect(hover_unit)
	input.unit_picked.connect(pick_unit)
	input.tile_hovered.connect(hover_tile)
	input.tile_picked.connect(pick_tile)
	input.pick_cancelled.connect(cancel)


func refresh() -> void:
	var state := view.state
	var unit := state.get_active_stack()
	if state.is_battle_over or view.is_ai_turn():
		unit = null
	if (selected != &"" or selected_card != -1) and (unit == null or unit.unit_id != _unit_id):
		cancel()
	_unit_id = unit.unit_id if unit != null else -1
	var abilities: Array[AbilityData] = []
	var usable: Array[StringName] = []
	var reasons := {}
	var shown: Array = [_unit_id, selected, selected_card]
	if unit != null:
		for ability: AbilityData in unit.type.abilities:
			var filled := _filled(unit, ability)
			var uses := unit.get_uses_left(ability.id)
			filled.display_name = "%s  (%d left)" % [ability.display_name, uses]
			if ability.is_class_power:
				filled.description = ability.description.format({"amount": _shown_amount(unit, filled)})
			elif ability.amount != 0:
				filled.description = "Now %d%s. %s" % [_shown_amount(unit, filled), "%" if ability.is_percent else "",
					ability.description]
			abilities.append(filled)
			var reason := _reason(unit, ability)
			if reason.is_empty():
				usable.append(ability.id)
			else:
				reasons[ability.id] = reason
			shown.append([ability.id, uses, filled.amount, reason])
	var card_ids: Array[int] = []
	if unit != null:
		card_ids = state.get_champion_cards(unit.unit_id)
		for instance_id in card_ids:
			shown.append([instance_id, _card_reason(unit, instance_id)])
	if shown == _shown:
		return
	_shown = shown
	show_abilities(unit.type.display_name if unit != null else "", abilities, usable, reasons, selected)
	for instance_id in card_ids:
		var reason := _card_reason(unit, instance_id)
		add_card_button(instance_id, state.get_champion_card(instance_id), reason.is_empty(), reason,
			instance_id == selected_card)
	if not card_ids.is_empty():
		title_label.text = "%s (1 action)" % unit.type.display_name


func press(ability_id: StringName) -> void:
	var unit := view.state.get_active_stack()
	if unit == null or view.is_ai_turn() or view.is_busy():
		return
	if ability_id == selected:
		cancel()
		return
	var ability := unit.type.get_ability(ability_id)
	if ability == null or not _reason(unit, ability).is_empty():
		return
	if not ability.needs_target_choice() and not ability.needs_tile_choice():
		_use(ability_id)
		return
	view.cancel_aim()
	selected = ability_id
	view.battle_input.picking = ability.needs_target_choice()
	view.battle_input.picking_tile = ability.needs_tile_choice()
	view.show_aim(_filled(unit, ability))
	view.hint_label.text = "%s: %s. Right-click cancels." % [ability.display_name,
		"point at a unit, click to use it" if ability.needs_target_choice() else "click the centre of the area"]
	refresh()


## A click on a slotted card: plays it, or picks it up to aim it.
func press_card(instance_id: int) -> void:
	var unit := view.state.get_active_stack()
	if unit == null or view.is_ai_turn() or view.is_busy():
		return
	if instance_id == selected_card:
		cancel()
		return
	if not view.state.get_champion_cards(unit.unit_id).has(instance_id) \
			or not _card_reason(unit, instance_id).is_empty():
		return
	var card := view.state.get_champion_card(instance_id)
	if not card.needs_target_choice() and not card.needs_tile_choice():
		_play_card(instance_id)
		return
	view.cancel_aim()
	view.timeline_bar.clear_preview()
	selected_card = instance_id
	view.battle_input.picking = card.needs_target_choice()
	view.battle_input.picking_tile = card.needs_tile_choice()
	view.show_aim(card)
	view.hint_label.text = "%s: %s. Right-click cancels." % [card.display_name,
		"point at a unit, click to play" if card.needs_target_choice() else "click the centre of the area"]
	refresh()


func hover_unit(unit_id: int) -> void:
	_aim(unit_id, BattleCards.NO_TILE)


func hover_tile(tile: Vector2i) -> void:
	_aim(BattleCards.NO_TARGET, tile)


func pick_unit(unit_id: int) -> void:
	if not view.battle_input.picking:
		return
	if selected != &"":
		_use(selected, unit_id)
	elif selected_card != -1:
		_play_card(selected_card, unit_id)


func pick_tile(tile: Vector2i) -> void:
	if not view.battle_input.picking_tile:
		return
	if selected != &"":
		_use(selected, BattleCards.NO_TARGET, tile)
	elif selected_card != -1:
		_play_card(selected_card, BattleCards.NO_TARGET, tile)


func cancel() -> void:
	if selected == &"" and selected_card == -1:
		return
	_put_back()
	view.hint_label.text = ""
	refresh()


func _put_back() -> void:
	if selected_card != -1:
		view.timeline_bar.clear_preview()
	selected = &""
	selected_card = -1
	view.battle_input.picking = false
	view.battle_input.picking_tile = false
	view.battle_input.refresh()


func _aim(unit_id: int, tile: Vector2i) -> void:
	var unit := view.state.get_active_stack()
	if unit == null:
		return
	if selected_card != -1:
		_aim_card(unit, unit_id, tile)
		return
	if selected == &"":
		return
	var filled := _filled(unit, unit.type.get_ability(selected))
	view.show_aim(filled, unit_id, tile)
	if filled.effect == Ids.EFFECT_DAMAGE \
			and BattleCards.check_ability(view.state, unit.unit_id, selected, unit_id, tile) == ActionResult.ERR_NONE:
		view.show_damage_preview(filled.display_name,
			BattleCards.damage_by_unit(view.state, filled, 0, unit.side, unit_id, tile))


func _use(ability_id: StringName, target_id := BattleCards.NO_TARGET, tile := BattleCards.NO_TILE) -> void:
	var action := CombatAction.ability(view.state.active_unit_id, ability_id, target_id, tile)
	if view.state.check_action(action) != ActionResult.ERR_NONE:
		return
	_put_back()
	view.hint_label.text = ""
	view.state.apply_action(action)
	view.battle_input.refresh()


func _aim_card(unit: StackState, unit_id: int, tile: Vector2i) -> void:
	var state := view.state
	var card := state.get_champion_card(selected_card)
	view.show_aim(card, unit_id, tile)
	view.timeline_bar.clear_preview()
	if state.check_champion_card(unit.unit_id, selected_card, unit_id, tile) != ActionResult.ERR_NONE:
		return
	if card.effect == Ids.EFFECT_DAMAGE:
		view.show_damage_preview(card.display_name,
			BattleCards.damage_by_unit(state, card, unit.type.mag, unit.side, unit_id, tile))
	if not BattleHand.changes_turn_order(card):
		return
	var targets: Array[int] = []
	if card.needs_target_choice():
		targets.append(unit_id)
	view.timeline_bar.show_preview(BattleCards.preview_champion_timeline(state, unit.unit_id, selected_card,
		unit_id, TimelineBar.TURNS, tile), targets)


func _play_card(instance_id: int, target_id := BattleCards.NO_TARGET, tile := BattleCards.NO_TILE) -> void:
	var unit_id := view.state.active_unit_id
	if view.state.check_champion_card(unit_id, instance_id, target_id, tile) != ActionResult.ERR_NONE:
		return
	_put_back()
	view.hint_label.text = ""
	view.state.play_champion_card(unit_id, instance_id, target_id, tile)
	view.battle_input.refresh()


func _card_reason(unit: StackState, instance_id: int) -> String:
	var state := view.state
	var spent := UnitSheet.use_reason(state, BattleState.CARD_USE)
	if not spent.is_empty():
		return spent
	if state.is_champion_card_played(instance_id):
		var rounds := state.get_champion_card_wait(instance_id)
		return "Used: back once your whole army has had %s" % ("a turn" if rounds == 1 else "%d turns" % rounds)
	var card := state.get_champion_card(instance_id)
	if not card.is_allowed_in(state.arena):
		return "Not allowed here"
	if card.needs_target_choice() and BattleCards.valid_targets(state, card, unit.side).is_empty():
		return "No target"
	if card.effect == Ids.EFFECT_DRAW and state.is_commander_down():
		return "The commander has fallen"
	return ""


func _filled(unit: StackState, ability: AbilityData) -> AbilityData:
	return BattleCards.ability_for(ability, unit, view.state.rules)


## X as the player reads it: without a sign, and for a heal with what passives add.
func _shown_amount(unit: StackState, filled: AbilityData) -> int:
	if filled.effect == Ids.EFFECT_HEAL:
		return BattleCards.heal_amount(view.state, filled, 0, unit.side)
	return absi(filled.amount)


func _reason(unit: StackState, ability: AbilityData) -> String:
	var spent := UnitSheet.use_reason(view.state, CombatAction.ABILITY)
	if not spent.is_empty():
		return spent
	if unit.get_uses_left(ability.id) < 1:
		return "No uses left"
	if not ability.is_allowed_in(view.state.arena):
		return "Not allowed here"
	if ability.needs_target_choice() and BattleCards.valid_targets(view.state, ability, unit.side).is_empty():
		return "No target"
	return ""
