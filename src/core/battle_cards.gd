class_name BattleCards
extends RefCounted
## Cards and abilities in a battle (ROADMAP 4b.4.4, 4b.4.6, 4b.4.7, 4b.4.13). Stateless.
## Changes go to the units,
## timeline and deck of a BattleState. Returns events and never writes event_log: BattleState logs them.
## Nothing here rolls dice, so previews are exact.
##
## Effects (X = EffectData.amount, N = duration_turns, power = the commander's SP or a champion's MAG;
## an ability goes through ability_for() first and then has power 0):
## - modify_stat: +X to `stat` for N of the target's own turns (StatusEffects turn rule). With is_percent, the stat
##   (base plus gear) is multiplied by 1 + X / 100 instead; a raise and a lowering multiply each other.
## - modify_initiative: the same for INI, and the timeline rescales the target's wait at once (4b.4.3).
## - damage_pct: the target's attacks and retaliations deal X% more (or less). Different effects multiply.
## - act_now: the target's next turn is now. It cannot aim at the unit whose turn it is.
## - delay: the target waits one full interval longer. It cannot aim at a unit that was delayed and has not taken a
##   turn since [PLACEHOLDER].
## - damage: round((X + per_sp * power) * what the resistance lets through), at least min_damage unless immune, off the total HP. No roll, crit,
##   ATK, resistance or % damage. With chain_count it then hits that many other enemies, nearest to the first one
##   first (ties: lower unit id), for chain_percent of the damage.
## - heal: X + per_sp * power HP, more for the player with passives (heal_amount); brings back creatures lost in this battle (StackState.heal).
## - draw: the commander's next hand has X more cards (it can play only one card a turn, so cards drawn into the
##   hand it has now would be wasted) [PLACEHOLDER].
## The status kind is "<stat>_up" or "<stat>_down", so a second buff of the same stat replaces the
## first (new values, also when they are weaker, and the longer duration) instead of adding up [PLACEHOLDER].
## Targets: ally / enemy = one living stack; all_allies / all_enemies = every living stack of that side; none;
## area = every living stack whose footprint touches the area: the chosen tile and everything around it that makes it
## area_size tiles wide (3 = the 6 tiles around it), both sides alike. It may hang over the grid's edge, not its centre.

const NO_TARGET := -1 ## Target id to pass when the definition is not aimed at one unit.
const HEAL_RESIST_KIND := &"skill_warm_hands" ## Status a healing card leaves with the skill Warm Hands.
const INI_DRAIN_KIND := &"skill_stolen_hours" ## Status of the enemy that loses initiative with the combo Stolen Hours.
const NO_TILE := Vector2i(-1, -1) ## Tile to pass when the definition is not aimed at a tile.


## Why a commander card cannot be played now (&"" = it can): not the commander's turn, commander down,
## no card left to play this turn, not in hand, wrong arena, bad target, not enough mana (the order is in BattleState.check_card).
static func check_card(battle: BattleState, instance_id: int, target_id: int, target_tile: Vector2i) -> StringName:
	var locked := battle.check_card_turn()
	if locked != ActionResult.ERR_NONE:
		return locked
	if not battle.deck.hand.has(instance_id):
		return ActionResult.ERR_NOT_IN_HAND
	var error := check_use(battle, battle.deck.get_card(instance_id), Ids.SIDE_HERO, target_id, target_tile)
	if error != ActionResult.ERR_NONE:
		return error
	return ActionResult.ERR_NONE if battle.deck.can_afford(instance_id) else ActionResult.ERR_NOT_ENOUGH_MANA


## Why `side` cannot use this definition on this target now (&"" = it can), whoever's turn it is:
## ERR_INVALID_ACTION (a draw without a deck); ERR_ARENA_BLOCKED;
## ERR_INVALID_TARGET (also an area that touches nobody).
static func check_use(battle: BattleState, definition: EffectData, side: StringName, target_id: int,
		target_tile: Vector2i) -> StringName:
	if definition.effect == Ids.EFFECT_DRAW and battle.deck == null:
		return ActionResult.ERR_INVALID_ACTION
	if not definition.is_allowed_in(battle.arena):
		return ActionResult.ERR_ARENA_BLOCKED
	if definition.needs_target_choice() and not valid_targets(battle, definition, side).has(target_id):
		return ActionResult.ERR_INVALID_TARGET
	if definition.needs_tile_choice() and (not battle.grid.in_bounds(target_tile)
			or area_targets(battle, target_tile, definition.area_size).is_empty()):
		return ActionResult.ERR_INVALID_TARGET
	return ActionResult.ERR_NONE


## Unit ids (ascending) that may be chosen as the target when `side` uses the definition. Empty when it is not
## aimed at one unit.
static func valid_targets(battle: BattleState, definition: EffectData, side: StringName = Ids.SIDE_HERO) -> Array[int]:
	var result: Array[int] = []
	if not definition.needs_target_choice():
		return result
	for stack: StackState in battle.get_stacks_on_side(target_side(definition, side)):
		if definition.effect == Ids.EFFECT_ACT_NOW and stack.unit_id == battle.active_unit_id:
			continue
		if definition.effect == Ids.EFFECT_DELAY and battle.timeline.is_delayed(stack.unit_id):
			continue
		result.append(stack.unit_id)
	return result


## Applies a definition used by `side` with this power (mana is Deck's, logging BattleState's). Returns the
## events. The caller has checked it: a use check_use() refuses is an error that changes nothing.
static func apply_card(battle: BattleState, definition: EffectData, power: int, target_id: int,
		target_tile: Vector2i, side: StringName = Ids.SIDE_HERO) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var error := check_use(battle, definition, side, target_id, target_tile)
	if error != ActionResult.ERR_NONE:
		push_error("BattleCards.apply_card: %s cannot be used now (%s)" % [definition.id, error])
		return events
	match definition.effect:
		Ids.EFFECT_MODIFY_STAT, Ids.EFFECT_MODIFY_INITIATIVE, Ids.EFFECT_DAMAGE_PCT:
			_apply_status(battle, definition, _targets(battle, definition, side, target_id), events)
		Ids.EFFECT_ACT_NOW:
			battle.timeline.act_now(target_id)
			events.append(_timeline_event([target_id]))
		Ids.EFFECT_DELAY:
			battle.timeline.delay(target_id, battle.rules)
			events.append(_timeline_event([target_id]))
		Ids.EFFECT_DAMAGE:
			var damages := damage_by_unit(battle, definition, power, side, target_id, target_tile)
			for unit_id: int in damages:
				events.append_array(battle.deal_damage(battle.stacks[unit_id], damages[unit_id]))
		Ids.EFFECT_HEAL:
			for stack: StackState in _targets(battle, definition, side, target_id):
				var before := stack.count
				var restored := battle.heal_stack(stack, heal_amount(battle, definition, power, side))
				events.append({"type": BattleState.EVENT_HEALED, "unit_id": stack.unit_id, "amount": restored,
					"hp": stack.get_total_hp(), "revived": stack.count - before, "count": stack.count})
				if definition is CardData and battle.get_perk(side, SkillData.PERK_HEAL_RESIST) > 0:
					events.append_array(battle.add_status(stack, HEAL_RESIST_KIND, Ids.STAT_RESIST,
						battle.get_perk(side, SkillData.PERK_HEAL_RESIST), battle.get_perk(side, SkillData.PERK_HEAL_RESIST_TURNS)))
		Ids.EFFECT_DRAW:
			battle.deck.next_hand_bonus += definition.amount
			events.append({"type": BattleState.EVENT_NEXT_HAND_RAISED, "count": definition.amount,
				"next_hand": battle.get_next_hand_size()})
	return events


## X + per_sp * power: HP healed, or damage before resistance.
static func scaled_amount(definition: EffectData, power: int) -> int:
	return definition.amount + definition.per_sp * power


## HP a heal used by `side` restores on each target: scaled_amount(), raised by the commander's passives (Healing Hands)
## on the player's side.
static func heal_amount(battle: BattleState, definition: EffectData, power: int, side: StringName) -> int:
	var amount := scaled_amount(definition, power)
	if side != Ids.SIDE_HERO or battle.commander == null:
		return amount
	return roundi(battle.commander.raise_by_passive(amount, Ids.PASSIVE_HEALING_PCT))


## Damage each unit would take (unit id -> amount before capping at its HP), in the order it lands. Exact, so
## it is also the preview. Empty for an effect other than damage.
static func damage_by_unit(battle: BattleState, definition: EffectData, power: int, side: StringName,
		target_id: int, target_tile: Vector2i) -> Dictionary[int, int]:
	var result: Dictionary[int, int] = {}
	if definition.effect != Ids.EFFECT_DAMAGE:
		return result
	if definition.needs_tile_choice():
		for unit_id in area_targets(battle, target_tile, definition.area_size):
			result[unit_id] = _damage_to(battle, unit_id, definition, power, 1.0, side)
		return result
	for stack: StackState in _targets(battle, definition, side, target_id):
		result[stack.unit_id] = _damage_to(battle, stack.unit_id, definition, power, 1.0, side)
	if definition.chain_count > 0:
		for unit_id in _nearest_allies_of(battle, battle.stacks[target_id]).slice(0, definition.chain_count):
			result[unit_id] = _damage_to(battle, unit_id, definition, power, definition.chain_percent / 100.0, side)
	return result


## How many tiles from its centre an area of this width reaches: 1 for 3, 2 for 5.
static func area_reach(area_size: int) -> int:
	@warning_ignore("integer_division")
	return area_size / 2


## The tiles of an area on the grid, its centre first.
static func area_tiles(battle: BattleState, centre: Vector2i, area_size: int) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = [centre]
	tiles.append_array(battle.grid.tiles_around(centre, 1, area_reach(area_size)))
	return tiles


## Unit ids touched by an area card centred on `centre` (every living stack whose footprint touches it),
## ascending.
static func area_targets(battle: BattleState, centre: Vector2i, area_size: int) -> Array[int]:
	var result: Array[int] = []
	for side: StringName in Ids.SIDES:
		for stack: StackState in battle.get_stacks_on_side(side):
			if battle.grid.footprint_distance(centre, 1, stack.anchor, stack.type.size) <= area_reach(area_size):
				result.append(stack.unit_id)
	result.sort()
	return result


## The next `count` turns if the commander played this card now (for the timeline bar hover): units it moves,
## and units it kills leave the bar (a card that would win shows the turns of the units left). The current order when the card cannot be played like this. Changes nothing.
static func preview_timeline(battle: BattleState, instance_id: int, target_id: int, count: int,
		target_tile: Vector2i = NO_TILE) -> Array[int]:
	if check_card(battle, instance_id, target_id, target_tile) != ActionResult.ERR_NONE:
		return battle.preview_turns(count)
	return _timeline_after(battle, battle.deck.get_card(instance_id), battle.commander.get_spell_power(), target_id, count,
		target_tile)


## preview_timeline for a card in the slots of the active champion (4b.4.13): the current order when it cannot
## be played like this. Changes nothing.
static func preview_champion_timeline(battle: BattleState, unit_id: int, instance_id: int, target_id: int,
		count: int, target_tile: Vector2i = NO_TILE) -> Array[int]:
	if check_champion_card(battle, unit_id, instance_id, target_id, target_tile) != ActionResult.ERR_NONE:
		return battle.preview_turns(count)
	return _timeline_after(battle, battle.get_champion_card(instance_id), battle.stacks[unit_id].type.mag,
		target_id, count, target_tile)


## The turns that would follow a checked card played with this power.
static func _timeline_after(battle: BattleState, card: CardData, power: int, target_id: int, count: int,
		target_tile: Vector2i) -> Array[int]:
	var after := battle.timeline.copy()
	match card.effect:
		Ids.EFFECT_ACT_NOW:
			after.act_now(target_id)
		Ids.EFFECT_DELAY:
			after.delay(target_id, battle.rules)
		Ids.EFFECT_DAMAGE:
			var damages := damage_by_unit(battle, card, power, Ids.SIDE_HERO, target_id, target_tile)
			for unit_id: int in damages:
				if damages[unit_id] >= battle.stacks[unit_id].get_total_hp():
					after.remove_unit(unit_id)
		Ids.EFFECT_MODIFY_STAT, Ids.EFFECT_MODIFY_INITIATIVE:
			if changed_stat(card) == Ids.STAT_INI:
				for stack: StackState in _targets(battle, card, Ids.SIDE_HERO, target_id):
					after.set_initiative(stack.unit_id,
						stack.get_stat_with(Ids.STAT_INI, status_kind(card), status_add(card), status_mult(card)))
	return after.preview_turns(count, battle.rules)


## X of an ability used by this stack now (4b.4.7), negative for a debuff.
## Stack ability (per_creature above 0): per_creature * living creatures. Champion ability (per_creature 0):
## the card formula with the champion's MAG as SP. Either way at most the matching card's value with
## SP = ability_sp_cap. A spell of an enemy commander (4k) and a power of a hero class use the whole MAG.
static func ability_amount(ability: AbilityData, stack: StackState, rules: RulesConfig) -> int:
	if ability.per_creature == 0:
		var whole_mag := ability.is_class_power or stack.type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER
		return scaled_amount(ability, stack.type.mag if whole_mag else mini(stack.type.mag, rules.ability_sp_cap))
	var cap := scaled_amount(ability, rules.ability_sp_cap)
	return signi(cap) * mini(ability.per_creature * stack.count, absi(cap))


## The ability with this stack's numbers filled in (X = ability_amount, no per_sp left), so everything above
## that takes a definition and a power works on it with power 0, previews too:
## damage_by_unit(battle, ability_for(...), 0, side, target_id, target_tile). A copy: the original is read-only.
static func ability_for(ability: AbilityData, stack: StackState, rules: RulesConfig) -> AbilityData:
	var filled := ability.duplicate() as AbilityData
	filled.amount = ability_amount(ability, stack, rules)
	filled.per_sp = 0
	return filled


## Why this unit cannot use the ability on this target (&"" = it can), the first that applies: ERR_UNKNOWN_UNIT;
## ERR_UNIT_DOWN; ERR_INVALID_ACTION (it does not know the ability); ERR_NO_USES_LEFT; then check_use()'s.
## Whose turn it is does not matter here: BattleState.check_action checks that first.
static func check_ability(battle: BattleState, unit_id: int, ability_id: StringName, target_id: int = NO_TARGET,
		target_tile: Vector2i = NO_TILE) -> StringName:
	var stack: StackState = battle.stacks.get(unit_id)
	if stack == null:
		return ActionResult.ERR_UNKNOWN_UNIT
	if stack.is_dead():
		return ActionResult.ERR_UNIT_DOWN
	var ability := stack.type.get_ability(ability_id)
	if ability == null:
		return ActionResult.ERR_INVALID_ACTION
	if stack.get_uses_left(ability_id) < 1:
		return ActionResult.ERR_NO_USES_LEFT
	return check_use(battle, ability, stack.side, target_id, target_tile)


## Why this champion cannot play this card from its slots now (&"" = it can), the first that applies:
## ERR_BATTLE_OVER; ERR_INVALID_ACTION (not started); ERR_UNKNOWN_UNIT; ERR_UNIT_DOWN; ERR_NOT_ACTIVE_UNIT;
## ERR_NOT_SLOTTED (not in this unit's slots); ERR_ALREADY_ACTED (it played a card
## this turn); ERR_NO_ACTIONS; ERR_ALREADY_PLAYED (not back yet); ERR_COMMANDER_DOWN (a draw card:
## nobody is left to play the commander's hand [PLACEHOLDER]); then check_use()'s. Mana does not matter.
static func check_champion_card(battle: BattleState, unit_id: int, instance_id: int, target_id: int = NO_TARGET,
		target_tile: Vector2i = NO_TILE) -> StringName:
	var locked := battle.check_unit_turn(unit_id)
	if locked != ActionResult.ERR_NONE:
		return locked
	if not battle.get_champion_cards(unit_id).has(instance_id):
		return ActionResult.ERR_NOT_SLOTTED
	var spent := battle.check_use_left(BattleState.CARD_USE)
	if spent != ActionResult.ERR_NONE:
		return spent
	if battle.is_champion_card_played(instance_id):
		return ActionResult.ERR_ALREADY_PLAYED
	var card := battle.get_champion_card(instance_id)
	if card.effect == Ids.EFFECT_DRAW and battle.is_commander_down():
		return ActionResult.ERR_COMMANDER_DOWN
	return check_use(battle, card, battle.stacks[unit_id].side, target_id, target_tile)


# --- Internals ------------------------------------------------------------------------------

static func _apply_status(battle: BattleState, definition: EffectData, targets: Array[StackState],
		events: Array[Dictionary]) -> void:
	var stat := changed_stat(definition)
	var kind := status_kind(definition)
	var add := status_add(definition)
	var mult := status_mult(definition)
	var moved: Array[int] = []
	for stack: StackState in targets:
		stack.statuses.apply(stack, kind, stat, add, mult, definition.duration_turns)
		events.append({"type": BattleState.EVENT_STATUS_ADDED, "unit_id": stack.unit_id, "kind": kind, "stat": stat,
			"add": add, "mult": mult, "turns": stack.statuses.get_turns_left(kind)})
		if battle.sync_initiative(stack):
			moved.append(stack.unit_id)
	if not moved.is_empty():
		events.append(_timeline_event(moved))
	if stat == Ids.STAT_INI and definition.amount > 0:
		for stack: StackState in targets:
			events.append_array(_after_initiative_gain(battle, stack))


## What the combos do for a unit whose initiative a card or ability has just raised: temporary HP, and the nearest enemy
## loses initiative.
static func _after_initiative_gain(battle: BattleState, stack: StackState) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if stack.get_perk(SkillData.PERK_TEMP_HP) > 0:
		var gain := maxi(stack.get_perk(SkillData.PERK_TEMP_HP),
			roundi(stack.start_count * stack.type.hp * stack.get_perk(SkillData.PERK_TEMP_HP_PCT) / 100.0))
		var before := stack.temp_hp
		stack.temp_hp = maxi(before, mini(before + gain, gain * stack.get_perk(SkillData.PERK_TEMP_HP_GAINS)))
		if stack.temp_hp > before:
			events.append({"type": BattleState.EVENT_TEMP_HP, "unit_id": stack.unit_id, "amount": stack.temp_hp - before,
				"temp_hp": stack.temp_hp})
	var drain := stack.get_perk(SkillData.PERK_INI_DRAIN)
	if drain > 0:
		var enemy := _nearest_to(battle, stack, battle.get_stacks_on_side(_other_side(stack.side)))
		if not enemy.is_empty():
			events.append_array(battle.add_status(battle.stacks[enemy[0]], INI_DRAIN_KIND, Ids.STAT_INI, -drain,
				stack.get_perk(SkillData.PERK_INI_DRAIN_TURNS)))
	return events


## What a stat, INI or % damage change adds to the stat, 0 when it multiplies it.
static func status_add(definition: EffectData) -> int:
	return 0 if _is_multiplier(definition) else definition.amount


## What it multiplies the stat by, 1.0 when it adds to it.
static func status_mult(definition: EffectData) -> float:
	return 1.0 + definition.amount / 100.0 if _is_multiplier(definition) else 1.0


static func _is_multiplier(definition: EffectData) -> bool:
	return definition.is_percent or definition.effect == Ids.EFFECT_DAMAGE_PCT


static func _timeline_event(unit_ids: Array[int]) -> Dictionary:
	return {"type": BattleState.EVENT_TIMELINE_CHANGED, "unit_ids": unit_ids}


## The entry of Ids.STACK_MODIFIERS a status effect changes.
static func changed_stat(definition: EffectData) -> StringName:
	match definition.effect:
		Ids.EFFECT_MODIFY_INITIATIVE:
			return Ids.STAT_INI
		Ids.EFFECT_DAMAGE_PCT:
			return Ids.STAT_DAMAGE_PCT
	return definition.stat


static func status_kind(definition: EffectData) -> StringName:
	return StringName("%s_%s" % [changed_stat(definition), "up" if definition.amount > 0 else "down"])


## The side a definition's ally / enemy targets are on when `side` uses it.
static func target_side(definition: EffectData, side: StringName) -> StringName:
	if definition.target == Ids.TARGET_ALLY or definition.target == Ids.TARGET_ALL_ALLIES:
		return side
	return _other_side(side)


static func _other_side(side: StringName) -> StringName:
	return Ids.SIDE_ENEMY if side == Ids.SIDE_HERO else Ids.SIDE_HERO


## The living units a one-unit or all_* definition lands on, ascending by id. Empty for area and none.
static func _targets(battle: BattleState, definition: EffectData, side: StringName, target_id: int) -> Array[StackState]:
	var result: Array[StackState] = []
	match definition.target:
		Ids.TARGET_ALLY, Ids.TARGET_ENEMY:
			result.append(battle.stacks[target_id])
			result.append_array(_spread_to(battle, definition, side, battle.stacks[target_id]))
		Ids.TARGET_ALL_ALLIES, Ids.TARGET_ALL_ENEMIES:
			result = battle.get_stacks_on_side(target_side(definition, side))
	return result


## Who else a card for one unit reaches (Draconic Grace for friends, Draconic Dusk for enemies): units of the target's side
## right beside it, the lowest ids first, the commander last. Only for cards that change a stat for some turns.
static func _spread_to(battle: BattleState, definition: EffectData, side: StringName, target: StackState) -> Array[StackState]:
	var others: Array[StackState] = []
	var spreads := battle.get_perk(side,
		SkillData.PERK_BUFF_SPREADS if definition.target == Ids.TARGET_ALLY else SkillData.PERK_HEX_SPREADS)
	if spreads == 0 or not definition is CardData or definition.duration_turns == 0:
		return others
	others = battle.get_stacks_on_side(target.side).filter(func(other: StackState) -> bool:
		return other != target and battle.get_distance(other, target) == 1)
	others.sort_custom(func(a: StackState, b: StackState) -> bool:
		var a_last := a.unit_id == battle.commander_unit_id
		return a.unit_id < b.unit_id if a_last == (b.unit_id == battle.commander_unit_id) else not a_last)
	return others.slice(0, spreads)


static func _damage_to(battle: BattleState, unit_id: int, definition: EffectData, power: int, share: float,
		side: StringName) -> int:
	var target := battle.stacks[unit_id]
	if definition is CardData and target.side != side and target.statuses.is_hexed():
		share *= 1.0 + battle.get_perk(side, SkillData.PERK_CARD_VS_HEXED) / 100.0
	var through := Damage.part_through(battle.stacks[unit_id].get_resistance(definition.damage_type, battle.rules))
	if through <= 0.0:
		return 0
	return maxi(battle.rules.min_damage, roundi(scaled_amount(definition, power) * share * through))


## The other living units on this unit's side, nearest first (ties: lower id).
static func _nearest_allies_of(battle: BattleState, stack: StackState) -> Array[int]:
	var others: Array[StackState] = battle.get_stacks_on_side(stack.side)
	others.erase(stack)
	return _nearest_to(battle, stack, others)


## The ids of these units, nearest to `stack` first (ties: lower id).
static func _nearest_to(battle: BattleState, stack: StackState, others: Array[StackState]) -> Array[int]:
	others.sort_custom(func(a: StackState, b: StackState) -> bool:
		var to_a := battle.get_distance(stack, a)
		var to_b := battle.get_distance(stack, b)
		return to_a < to_b if to_a != to_b else a.unit_id < b.unit_id)
	var ids: Array[int] = []
	for other: StackState in others:
		ids.append(other.unit_id)
	return ids
