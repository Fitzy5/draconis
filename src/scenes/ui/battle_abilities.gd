class_name BattleAbilities
extends AbilityBar
## The active unit's abilities in a battle (M11-T4), with the uses left, or the mana a hero pays, and the size of the effect now.
## Using one costs one of the unit's actions. An ability is always picked first and used by the click on a
## unit or an area that follows, like a card (BattleHand). It only calls BattleState.

var view: BattleView
var selected := &"" ## Ability waiting for its target.
var _unit_id := -1
var _shown: Array = []


func setup(battle_view: BattleView) -> void:
	view = battle_view
	ability_pressed.connect(press)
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
	if selected != &"" and (unit == null or unit.unit_id != _unit_id):
		cancel()
	_unit_id = unit.unit_id if unit != null else -1
	var abilities: Array[AbilityData] = []
	var usable: Array[StringName] = []
	var reasons := {}
	var prices := {}
	var shown: Array = [_unit_id, selected]
	if unit != null:
		for ability: AbilityData in unit.type.abilities:
			var filled := _filled(unit, ability)
			var uses := unit.get_uses_left(ability.id)
			prices[ability.id] = "%s%d" % [Glyph.MANA, ability.mana_cost] if state.pays_mana(unit) else "×%d" % uses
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
	if shown == _shown:
		return
	_shown = shown
	show_abilities(abilities, usable, reasons, selected, prices)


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
	view.cancel_aim()
	selected = ability_id
	view.begin_aim(_filled(unit, ability))
	refresh()


func hover_unit(unit_id: int) -> void:
	_aim(unit_id, BattleCards.NO_TILE)


func hover_tile(tile: Vector2i) -> void:
	_aim(BattleCards.NO_TARGET, tile)


func pick_unit(unit_id: int) -> void:
	if view.battle_input.picking and selected != &"" and _can_pick(unit_id):
		_use(selected, _target_for(unit_id))


func pick_tile(tile: Vector2i) -> void:
	if view.battle_input.picking_tile and selected != &"":
		_use(selected, BattleCards.NO_TARGET, tile)


func cancel() -> void:
	if selected == &"":
		return
	_put_back()
	view.hint_label.text = ""
	refresh()


func _put_back() -> void:
	selected = &""
	view.hide_damage_preview()
	view.battle_input.picking = false
	view.battle_input.picking_tile = false
	view.battle_input.refresh()


func _aim(unit_id: int, tile: Vector2i) -> void:
	var unit := view.state.get_active_stack()
	if unit == null or selected == &"":
		return
	var filled := _filled(unit, unit.type.get_ability(selected))
	view.show_aim(filled, unit_id, tile)
	if not filled.needs_tile_choice():
		if not _can_pick(unit_id):
			return
		unit_id = _target_for(unit_id)
	if filled.effect == Ids.EFFECT_DAMAGE \
			and BattleCards.check_ability(view.state, unit.unit_id, selected, unit_id, tile) == ActionResult.ERR_NONE:
		view.show_damage_preview(BattleCards.damage_by_unit(view.state, filled, 0, unit.side, unit_id, tile))


## True when a click on this unit may use the selected ability.
func _can_pick(unit_id: int) -> bool:
	var unit := view.state.get_active_stack()
	return BattleCards.click_targets(view.state, unit.type.get_ability(selected), unit.side).has(unit_id)


## The target the rules get for a click on this unit: none for an ability that is not aimed at one unit.
func _target_for(unit_id: int) -> int:
	var ability := view.state.get_active_stack().type.get_ability(selected)
	return unit_id if ability.needs_target_choice() else BattleCards.NO_TARGET


func _use(ability_id: StringName, target_id := BattleCards.NO_TARGET, tile := BattleCards.NO_TILE) -> void:
	var action := CombatAction.ability(view.state.active_unit_id, ability_id, target_id, tile)
	if view.state.check_action(action) != ActionResult.ERR_NONE:
		return
	_put_back()
	view.hint_label.text = ""
	view.state.apply_action(action)
	view.battle_input.refresh()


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
	if not ability.is_allowed_in(view.state.arena):
		return "Not allowed here"
	match BattleCards.check_price(view.state, unit, ability):
		ActionResult.ERR_NOT_ENOUGH_MANA:
			return "Not enough mana"
		ActionResult.ERR_NO_USES_LEFT:
			return "No uses left"
	if ability.needs_target_choice() and BattleCards.valid_targets(view.state, ability, unit.side).is_empty():
		return "No target"
	return ""
