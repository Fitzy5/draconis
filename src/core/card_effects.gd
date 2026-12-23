class_name CardEffects
extends RefCounted
## What each effect (Ids.CARD_EFFECTS) does, for cards and unit abilities alike, and the arena
## restriction for both. Stateless: changes go to the units (and deck) of a CombatState, and every
## change is returned as events (the CombatState.EVENT_ types). Nothing here writes to
## CombatState.event_log: whoever drives the play logs the events (CombatState for abilities through
## apply_action; CombatState.play_card() from M3-T3 for cards, which calls Deck.spend() and then
## apply() only after can_play() said yes). A rejected card or ability changes nothing.
##
## Effects [PLACEHOLDER] (numbers come from the definition and RulesConfig):
## - modify_stat: +amount (or -amount) to `stat` on each target for `duration_rounds` rounds, counting
##   the current round (StatusEffects.apply_for_rounds). Status kind = "<stat>_up" or "<stat>_down", so
##   using the same buff again refreshes it instead of stacking (StatusEffects refresh rule).
## - heal: each target heals `amount`, never above max HP; a down unit cannot be targeted.
## - damage: each target takes round(amount * its resistance to damage_type), at least
##   RulesConfig.min_damage. No hit roll, variance, crit, DEF or RES: card damage always lands.
## - draw: draws `amount` cards from CombatState.deck (fewer if the piles run out).
## Targets: "ally" / "enemy" = one living unit of the user's side / the other side (chosen by id);
## "all_allies" / "all_enemies" = every living unit of that side; "none" = no unit. For targets that need
## no choice the target id is ignored. A definition that needs the v2 battle (EffectData.works_in_v1) is refused
## with ERR_INVALID_ACTION. Cards are used by the heroes' side, only during a hero's turn.

const NO_TARGET := -1 ## Target id to pass when the definition needs no choice.


## False when the card or ability is blocked in this arena (it shows greyed out and cannot be used).
static func is_allowed_in_arena(definition: EffectData, arena: StringName) -> bool:
	if definition == null:
		push_error("CardEffects.is_allowed_in_arena: definition is null")
		return false
	return definition.is_allowed_in(arena)


## Unit ids (ascending) that may be chosen as the target when `side` uses the definition: living units
## of that side for "ally", of the other side for "enemy". Empty for "none" and the all_* targets,
## which need no choice. Cards are always used by Ids.SIDE_HERO.
static func valid_targets(definition: EffectData, state: CombatState, side: StringName = Ids.SIDE_HERO) -> Array[int]:
	var result: Array[int] = []
	if definition == null or state == null:
		push_error("CardEffects.valid_targets: definition and state are required (got %s %s)" % [definition, state])
		return result
	if not definition.needs_target_choice():
		return result
	var target_side := side if definition.target == Ids.TARGET_ALLY else _other_side(side)
	for unit: UnitState in state.get_units_on_side(target_side):
		result.append(unit.unit_id)
	return result


## Checks, without changing anything, that the heroes may play this card now on this target.
## Errors, in the order checked: ERR_BATTLE_OVER; ERR_INVALID_ACTION when it is not a hero's turn
## (or for a draw card when the battle has no deck); ERR_ARENA_BLOCKED; ERR_INVALID_TARGET.
## Energy is the Deck's check (Deck.spend), not this one.
static func can_play(card: CardData, state: CombatState, target_id: int) -> ActionResult:
	if card == null or state == null:
		push_error("CardEffects.can_play: card and state are required (got %s %s)" % [card, state])
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	if state.is_over():
		return ActionResult.failure(ActionResult.ERR_BATTLE_OVER)
	var active := state.get_active_unit()
	if active == null or active.side != Ids.SIDE_HERO:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	return _check_use(card, state, Ids.SIDE_HERO, target_id)


## Applies the card's effect and returns the events. Energy is not handled here. Checks can_play()
## first, so a call that is not allowed fails and changes nothing.
static func apply(card: CardData, state: CombatState, target_id: int) -> ActionResult:
	var check := can_play(card, state, target_id)
	if not check.ok:
		return check
	return ActionResult.success(_apply_effect(card, state, Ids.SIDE_HERO, target_id))


## Checks, without changing anything, that unit `user_id` may use this ability now on this target.
## Errors, in the order checked: ERR_BATTLE_OVER; ERR_UNKNOWN_UNIT; ERR_UNIT_DOWN; ERR_NOT_ACTIVE_UNIT
## (not the user's turn); ERR_INVALID_ACTION (the unit does not know the ability); ERR_ARENA_BLOCKED;
## ERR_INVALID_TARGET.
static func can_use_ability(ability: AbilityData, state: CombatState, user_id: int, target_id: int) -> ActionResult:
	if ability == null or state == null:
		push_error("CardEffects.can_use_ability: ability and state are required (got %s %s)" % [ability, state])
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	if state.is_over():
		return ActionResult.failure(ActionResult.ERR_BATTLE_OVER)
	var user: UnitState = state.units.get(user_id)
	if user == null:
		return ActionResult.failure(ActionResult.ERR_UNKNOWN_UNIT)
	if user.is_down:
		return ActionResult.failure(ActionResult.ERR_UNIT_DOWN)
	if state.get_active_unit() != user:
		return ActionResult.failure(ActionResult.ERR_NOT_ACTIVE_UNIT)
	if user.data.get_ability(ability.id) != ability:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	return _check_use(ability, state, user.side, target_id)


## Applies the ability's effect for its user and returns the events. Checks can_use_ability() first,
## so a call that is not allowed fails and changes nothing. Ending the turn is CombatState's job.
static func use_ability(ability: AbilityData, state: CombatState, user_id: int, target_id: int) -> ActionResult:
	var check := can_use_ability(ability, state, user_id, target_id)
	if not check.ok:
		return check
	return ActionResult.success(_apply_effect(ability, state, state.units[user_id].side, target_id))


## Damage a damage effect deals to this target: round(amount * resistance), at least rules.min_damage.
## Also for previews (nothing is rolled).
static func effect_damage(definition: EffectData, target: UnitState, rules: RulesConfig) -> int:
	var multiplier := target.data.get_resistance(definition.damage_type)
	return maxi(rules.min_damage, roundi(definition.amount * multiplier))


## Status kind used by a modify_stat effect: "<stat>_up" for a positive amount, "<stat>_down" otherwise.
static func status_kind(definition: EffectData) -> StringName:
	return StringName("%s_%s" % [definition.stat, "up" if definition.amount > 0 else "down"])


# --- Internals ------------------------------------------------------------------------------

## Arena, target and (for draw) deck checks shared by cards and abilities.
static func _check_use(definition: EffectData, state: CombatState, side: StringName, target_id: int) -> ActionResult:
	if not definition.works_in_v1():
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	if not definition.is_allowed_in(state.arena):
		return ActionResult.failure(ActionResult.ERR_ARENA_BLOCKED)
	if definition.needs_target_choice() and not valid_targets(definition, state, side).has(target_id):
		return ActionResult.failure(ActionResult.ERR_INVALID_TARGET)
	if definition.effect == Ids.EFFECT_DRAW and state.deck == null:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	return ActionResult.success()


## The units the effect lands on, ascending by id.
static func _targets(definition: EffectData, state: CombatState, side: StringName, target_id: int) -> Array[UnitState]:
	var result: Array[UnitState] = []
	match definition.target:
		Ids.TARGET_ALLY, Ids.TARGET_ENEMY:
			result.append(state.units[target_id])
		Ids.TARGET_ALL_ALLIES:
			result = state.get_units_on_side(side)
		Ids.TARGET_ALL_ENEMIES:
			result = state.get_units_on_side(_other_side(side))
	return result


static func _apply_effect(definition: EffectData, state: CombatState, side: StringName, target_id: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var targets := _targets(definition, state, side, target_id)
	match definition.effect:
		Ids.EFFECT_MODIFY_STAT:
			var kind := status_kind(definition)
			for unit: UnitState in targets:
				unit.statuses.apply_for_rounds(unit, kind, definition.stat, definition.amount, 1.0,
					state.round_number, definition.duration_rounds)
				events.append({"type": CombatState.EVENT_STATUS_ADDED, "unit_id": unit.unit_id, "kind": kind,
					"stat": definition.stat, "add": definition.amount,
					"until_round": unit.statuses.get_until_round(kind)})
		Ids.EFFECT_HEAL:
			for unit: UnitState in targets:
				var gained := unit.heal(definition.amount)
				events.append({"type": CombatState.EVENT_HEALED, "unit_id": unit.unit_id, "amount": gained,
					"hp": unit.current_hp})
		Ids.EFFECT_DAMAGE:
			for unit: UnitState in targets:
				var lost := unit.take_damage(effect_damage(definition, unit, state.rules))
				events.append({"type": CombatState.EVENT_DAMAGED, "unit_id": unit.unit_id, "amount": lost,
					"hp": unit.current_hp})
				if unit.is_down:
					events.append({"type": CombatState.EVENT_WENT_DOWN, "unit_id": unit.unit_id})
		Ids.EFFECT_DRAW:
			var hand_before := state.deck.hand.size()
			var drawn := state.deck.draw(definition.amount, state.rng)
			var drawn_ids: Array[int] = []
			drawn_ids.assign(state.deck.hand.slice(hand_before))
			events.append({"type": CombatState.EVENT_CARDS_DRAWN, "count": drawn, "instance_ids": drawn_ids})
	return events


static func _other_side(side: StringName) -> StringName:
	return Ids.SIDE_ENEMY if side == Ids.SIDE_HERO else Ids.SIDE_HERO
