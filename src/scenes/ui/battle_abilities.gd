class_name BattleAbilities
extends AbilityBar
## The active unit's abilities in a v2 battle (M11-T4), with the uses left and the size of the effect now.
## Using one is the unit's action. An ability for a whole side is used on click; one aimed at a unit or a
## square is picked, then pointed like a card (BattleHand). It only calls BattleState.

const BUTTON_HEIGHT := 92.0 ## Room for the longer texts of the v2 battle.

var view: BattleView
var selected := &"" ## Ability waiting for its target.
var _unit_id := -1
var _shown: Array = []


func setup(battle_view: BattleView) -> void:
	view = battle_view
	ability_pressed.connect(press)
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
	var shown: Array = [_unit_id, selected]
	if unit != null:
		for ability: AbilityData in unit.type.abilities:
			var filled := _filled(unit, ability)
			var uses := unit.get_uses_left(ability.id)
			filled.display_name = "%s  (%d left)" % [ability.display_name, uses]
			if ability.amount != 0:
				filled.description = "Now %d. %s" % [absi(filled.get_battle_amount()), ability.description]
			abilities.append(filled)
			var reason := _reason(unit, ability)
			if reason.is_empty():
				usable.append(ability.id)
			else:
				reasons[ability.id] = reason
			shown.append([ability.id, uses, filled.get_battle_amount(), reason])
	if shown == _shown:
		return
	_shown = shown
	show_abilities(unit.type.display_name if unit != null else "", abilities, usable, reasons, selected)
	for ability in abilities:
		get_ability_button(ability.id).custom_minimum_size.y = BUTTON_HEIGHT


func press(ability_id: StringName) -> void:
	var unit := view.state.get_active_stack()
	if unit == null or view.is_ai_turn() or view.grid_view.is_animating():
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
		"point at a unit, click to use it" if ability.needs_target_choice() else "click the centre of the square"]
	refresh()


func hover_unit(unit_id: int) -> void:
	_aim(unit_id, BattleCards.NO_TILE)


func hover_tile(tile: Vector2i) -> void:
	_aim(BattleCards.NO_TARGET, tile)


func pick_unit(unit_id: int) -> void:
	if selected != &"" and view.battle_input.picking:
		_use(selected, unit_id)


func pick_tile(tile: Vector2i) -> void:
	if selected != &"" and view.battle_input.picking_tile:
		_use(selected, BattleCards.NO_TARGET, tile)


func cancel() -> void:
	if selected == &"":
		return
	_put_back()
	view.hint_label.text = ""
	refresh()


func _put_back() -> void:
	selected = &""
	view.battle_input.picking = false
	view.battle_input.picking_tile = false
	view.battle_input.refresh()


func _aim(unit_id: int, tile: Vector2i) -> void:
	var unit := view.state.get_active_stack()
	if selected == &"" or unit == null:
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


func _filled(unit: StackState, ability: AbilityData) -> AbilityData:
	return BattleCards.ability_for(ability, unit, view.state.rules)


func _reason(unit: StackState, ability: AbilityData) -> String:
	if unit.get_uses_left(ability.id) < 1:
		return "No uses left"
	if not ability.is_allowed_in(view.state.arena):
		return "Not allowed here"
	if ability.needs_target_choice() and BattleCards.valid_targets(view.state, ability, unit.side).is_empty():
		return "No target"
	return ""
