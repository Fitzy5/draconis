class_name BattleAI
extends RefCounted
## Decisions for a unit the computer plays in a battle: the enemy army, or either side in a simulation.
## Stateless, read-only, no dice: the same battle always gets the same answer. It never returns an
## illegal action: moves come from BattleState.get_reachable_anchors(), attacks and abilities follow the rules check_action() applies, measured
## from the place the unit moves to.
##
## Everything is compared in one unit, power (PowerRating.stat_power per HP), using average damage:
##   attack   = power of the HP the target loses - power of the HP its retaliation costs the attacker;
##   damage   = power of the HP enemies lose - power of the HP friends and the user lose (areas hit both);
##   heal     = power of the HP restored;
##   a status = what it changes in the hits the unit deals or takes, for as many turns as it lasts.
## So a big hit on dear creatures beats a small one, and nothing is gained by hitting for more than a stack has.
##
## A turn [PLACEHOLDER], within the unit's actions (BattleState):
##   1. Can it attack somebody in its range from any place it can reach and still pay for? It takes the best attack; equal ones go to the
##      shortest move, so a unit already well placed does not move. Melee is free, so a creature walks and strikes. A
##      shooter with one action shoots from where it stands; one with two may first step into range or
##      away from an adjacent enemy.
##   2. An ability is used too when an action is left for it: before an attack from where the unit stands, else after. When the attack needs that action, it replaces the
##      attack only if it is worth more, together with a free attack from where the unit stands. A heal waits until
##      all of it is needed.
##   3. Nobody to attack: a worthwhile ability, and a walk toward the nearest place it could attack from (by walking
##      distance for its footprint, or in a straight line when flying). With one action the ability comes first.
##   4. DEFEND with an action that is left over.
## A commander, on either side, is careful while its army lives: it only attacks when it gains more than it loses, and does not
## advance. Retaliation never stops any other unit, so battles always move on.
## UnitTypeData.ai_profile is not read: having shots left or not decides how a stack plays (4b.4.2).
##
## Cards (simulated commanders): call choose_card() and play the answer until it returns {}, then choose_actions().


## The next orders for the active unit, to apply in this order: an optional MOVE, then at most one other. Ask again
## while the unit still has its turn: what it does next depends on how the attack went. [] once the battle is over;
## [] and an error when the battle is missing or `unit_id` is not the active unit (a programmer error).
static func choose_actions(battle: BattleState, unit_id: int) -> Array[CombatAction]:
	var actions: Array[CombatAction] = []
	if battle == null:
		push_error("BattleAI.choose_actions: battle is null")
		return actions
	if battle.is_battle_over:
		return actions
	var stack := battle.get_active_stack()
	if stack == null or stack.unit_id != unit_id:
		push_error("BattleAI.choose_actions: unit %d is not the active unit (active: %d)"
			% [unit_id, battle.active_unit_id])
		return actions

	var view := View.new(battle, stack)
	var is_commander := unit_id == battle.commander_unit_id or stack.type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER
	var careful := is_commander and view.friends.size() > 1
	var left := battle.get_actions_left()
	var shot_cost := battle.get_action_cost(stack, CombatAction.ATTACK)
	var places: Dictionary[Vector2i, int] = {stack.anchor: 0}
	var here := places.duplicate()
	places.merge(battle.get_reachable_anchors(unit_id))
	var attack: Attack = null
	if battle.check_use_left(CombatAction.ATTACK) == ActionResult.ERR_NONE:
		attack = _best_attack(view, places if left > shot_cost else here)
		if attack != null and careful and attack.value <= 0.0:
			attack = null
	var can_use := battle.check_use_left(CombatAction.ABILITY) == ActionResult.ERR_NONE
	var ability := _best_ability(view) if can_use else null

	if attack != null:
		var cost := shot_cost + (0 if attack.place == stack.anchor else 1)
		if ability != null and attack.place == stack.anchor and left > cost:
			return [CombatAction.ability(unit_id, ability.id, ability.target_id, ability.tile)] # then the attack
		if ability != null and left - cost < 1:
			var instead := ability.value
			if shot_cost == 0:
				var strike := _best_attack(view, here)
				instead += maxf(strike.value, 0.0) if strike != null else 0.0
			if instead > attack.value:
				return [CombatAction.ability(unit_id, ability.id, ability.target_id, ability.tile)]
		_add_move(actions, stack, attack.place)
		actions.append(CombatAction.attack(unit_id, attack.target_id))
		return actions

	var may_walk := not careful and battle.check_use_left(CombatAction.ATTACK) == ActionResult.ERR_NONE
	if may_walk and (ability == null or left > 1):
		view.place = _approach(view, places)
		if view.place != stack.anchor:
			_add_move(actions, stack, view.place)
			left -= 1
			ability = _best_ability(view) if can_use and left > 0 else null
	if ability != null:
		actions.append(CombatAction.ability(unit_id, ability.id, ability.target_id, ability.tile))
	elif left > 0:
		actions.append(CombatAction.defend(unit_id))
	elif actions.is_empty():
		actions.append(CombatAction.end_turn(unit_id))
	return actions


## The next card the commander should play now: {"instance_id": int, "target_id": int, "target_tile": Vector2i}, the
## arguments of BattleState.play_card(). {} when no card is worth playing or none can be played (not the
## commander's turn, no card left to play this turn, commander down, battle over). One card at a time, because each
## one changes the battle: play it and ask again. It takes the card with the most value it can pay for and never saves
## mana for a later turn or for a hero [PLACEHOLDER] (ties: cheaper, then lower instance id). Drawing comes last,
## and only while the deck has cards the next hand would not hold anyway.
static func choose_card(battle: BattleState) -> Dictionary:
	if battle == null:
		push_error("BattleAI.choose_card: battle is null")
		return {}
	if battle.check_card_turn() != ActionResult.ERR_NONE:
		return {}
	var view := View.new(battle, battle.get_active_stack())
	var best: Use = null
	var best_id := -1
	var best_cost := 0
	var draw_id := -1
	var hand := battle.deck.hand.duplicate()
	hand.sort()
	for instance_id: int in hand:
		if not battle.deck.can_afford(instance_id):
			continue
		var card := battle.deck.get_card(instance_id)
		if card.effect == Ids.EFFECT_DRAW:
			if draw_id == -1 and battle.get_next_hand_size() < battle.deck.size():
				draw_id = instance_id
			continue
		var use := _best_use(view, card, battle.commander.get_spell_power())
		if use == null:
			continue
		if best == null or use.value > best.value or (use.value == best.value and card.cost < best_cost):
			best = use
			best_cost = card.cost
			best_id = instance_id
	if best != null:
		return {"instance_id": best_id, "target_id": best.target_id, "target_tile": best.tile}
	if draw_id != -1:
		return {"instance_id": draw_id, "target_id": BattleCards.NO_TARGET, "target_tile": BattleCards.NO_TILE}
	return {}


# --- Attacks and moves ----------------------------------------------------------------------

## The best attack from any of the places. Ties: cheaper move, then lower row, then lower column, then the
## enemy with the lower id. Null when nobody can be attacked.
static func _best_attack(view: View, places: Dictionary[Vector2i, int]) -> Attack:
	var stack := view.user
	var shoots := stack.can_shoot()
	var sweeps := not shoots and stack.type.has_trait(Ids.TRAIT_MULTI_STRIKE)
	var charges := TraitRules.has(stack, Ids.SPECIAL_CHARGE)
	var best: Attack = null
	var best_key: Array = []
	for place: Vector2i in places:
		var walked := places[place] + view.battle.get_tiles_walked() if charges else 0
		var distances: Dictionary[int, int] = {}
		var has_adjacent := false
		for foe: StackState in view.foes:
			distances[foe.unit_id] = view.distance_from(place, foe)
			has_adjacent = has_adjacent or distances[foe.unit_id] == 1
		var target_id := -1
		var target_value := 0.0
		var sum := 0.0
		for foe: StackState in view.foes:
			var distance := distances[foe.unit_id]
			if not Damage.can_attack_at(stack, distance):
				continue
			var value := view.attack_value(foe, has_adjacent, walked, distance) \
				+ view.cone_value(place, foe, has_adjacent, walked, distance)
			sum += value
			if target_id == -1 or value > target_value:
				target_id = foe.unit_id
				target_value = value
		if target_id == -1:
			continue
		var key: Array = [-(sum if sweeps else target_value), places[place], place.y, place.x]
		if best == null or key < best_key:
			best_key = key
			best = Attack.new()
			best.place = place
			best.target_id = target_id
			best.value = sum if sweeps else target_value
	return best


## Where to go when nobody can be attacked this turn: the place with the shortest way left to one it could attack
## from. When allies hold all of those it queues up behind them; when walls cut it off it just gets as close
## as it can. Ties: cheaper move (staying is free), then lower row, then lower column.
static func _approach(view: View, places: Dictionary[Vector2i, int]) -> Vector2i:
	var stack := view.user
	var grid := view.battle.grid
	var flying := stack.type.has_trait(Ids.TRAIT_FLYING)
	var goals: Array[Vector2i] = []
	for foe: StackState in view.foes:
		for tile in grid.tiles_around(foe.anchor, foe.type.size, stack.get_reach() + stack.type.size - 1):
			var steps := view.distance_from(tile, foe)
			if steps >= 1 and Damage.can_attack_at(stack, steps):
				goals.append(tile)
	var foe_tiles := view.tiles_of(view.foes)
	var ally_tiles := view.tiles_of(view.friends)
	var way_left: Dictionary[Vector2i, int] = Pathfinding.costs_to_goals(grid, goals, stack.anchor, stack.type.size,
		flying, foe_tiles, ally_tiles)
	if not way_left.has(stack.anchor):
		way_left = Pathfinding.costs_to_goals(grid, goals, stack.anchor, stack.type.size, flying, foe_tiles)
	var cut_off := not way_left.has(stack.anchor)

	var best := stack.anchor
	var best_key: Array = []
	for place: Vector2i in places:
		if not cut_off and not way_left.has(place):
			continue
		var left: int = view.nearest_foe_distance(place) if cut_off else way_left[place]
		var key: Array = [left, places[place], place.y, place.x]
		if best_key.is_empty() or key < best_key:
			best_key = key
			best = place
	return best


static func _add_move(actions: Array[CombatAction], stack: StackState, place: Vector2i) -> void:
	if place != stack.anchor:
		actions.append(CombatAction.move(stack.unit_id, place))


# --- Abilities and cards --------------------------------------------------------------------

## The user's most valuable ability from view.place, or null when none is worth using.
static func _best_ability(view: View) -> Use:
	var best: Use = null
	for ability: AbilityData in view.user.type.abilities:
		if BattleCards.check_price(view.battle, view.user, ability) != ActionResult.ERR_NONE:
			continue
		var filled := BattleCards.ability_for(ability, view.user, view.battle.rules)
		var use := _best_use(view, filled, 0, true)
		if use != null and (best == null or use.value > best.value):
			best = use
			best.id = ability.id
	return best


## The best target for a card or a filled-in ability, or null when it cannot be used or does no good.
## `no_waste` skips heals that would restore less than they could (an ability has few uses).
static func _best_use(view: View, definition: EffectData, power: int, no_waste: bool = false) -> Use:
	var target_ids: Array[int] = [BattleCards.NO_TARGET]
	var tiles: Array[Vector2i] = [BattleCards.NO_TILE]
	if definition.needs_target_choice():
		target_ids = BattleCards.valid_targets(view.battle, definition, view.user.side)
	elif definition.needs_tile_choice():
		tiles = view.area_centres(definition.area_size)
	var best: Use = null
	for target_id in target_ids:
		for tile in tiles:
			var value := view.use_value(definition, power, target_id, tile, no_waste)
			if value > 0.0 and (best == null or value > best.value):
				best = Use.new()
				best.value = value
				best.target_id = target_id
				best.tile = tile
	if best != null and BattleCards.check_use(view.battle, definition, view.user.side, best.target_id,
			best.tile) != ActionResult.ERR_NONE:
		return null # Not in this arena, or a stat stacks do not have: no other target would help.
	return best


## An attack from a place.
class Attack:
	extends RefCounted
	var place := Vector2i.ZERO
	var target_id: int = -1
	var value: float = 0.0


## A card or ability with its target.
class Use:
	extends RefCounted
	var id: StringName = &"" ## Abilities only.
	var target_id: int = BattleCards.NO_TARGET
	var tile: Vector2i = BattleCards.NO_TILE
	var value: float = 0.0


## What things are worth to the unit that decides. Lives for one decision, so it can keep what it worked out.
class View:
	extends RefCounted
	var battle: BattleState
	var user: StackState
	var place := Vector2i.ZERO ## Where the user will stand when it finishes its turn.
	var friends: Array[StackState] = [] ## Living units on the user's side, the user included.
	var foes: Array[StackState] = []
	var _attack_values: Dictionary[Vector4i, float] = {}
	var _threats: Dictionary[int, float] = {}
	var _power_per_hp: Dictionary[UnitTypeData, float] = {} ## By stat block: the player's may be raised.

	func _init(new_battle: BattleState, new_user: StackState) -> void:
		battle = new_battle
		user = new_user
		place = user.anchor
		friends = battle.get_stacks_on_side(user.side)
		foes = battle.get_stacks_on_side(_other_side(user.side))

	func distance_from(from: Vector2i, other: StackState) -> int:
		return battle.grid.footprint_distance(from, user.type.size, other.anchor, other.type.size)

	func nearest_foe_distance(from: Vector2i) -> int:
		var distances := foes.map(func(foe: StackState) -> int: return distance_from(from, foe))
		return distances.min()

	func tiles_of(stacks: Array[StackState]) -> Dictionary[Vector2i, bool]:
		var tiles: Dictionary[Vector2i, bool] = {}
		for stack: StackState in stacks:
			if stack != user:
				for tile: Vector2i in battle.grid.footprint_tiles(stack.anchor, stack.type.size):
					tiles[tile] = true
		return tiles

	## Power of `amount` HP taken off (or given back to) a stack.
	func hp_value(stack: StackState, amount: float) -> float:
		if not _power_per_hp.has(stack.type):
			_power_per_hp[stack.type] = PowerRating.stat_power(stack.type, battle.rules) / float(stack.type.hp)
		return minf(amount, stack.get_total_hp()) * _power_per_hp[stack.type]

	## One attack of the user on `foe` after walking this many tiles, retaliation and special traits
	## included. `walked` only matters to a unit that charges.
	func attack_value(foe: StackState, enemy_adjacent: bool, walked: int, distance: int) -> float:
		var far := TraitRules.far_shot_multiplier(user, distance)
		var key := Vector4i(foe.unit_id, int(enemy_adjacent), walked, int(far < 1.0))
		if not _attack_values.has(key):
			_attack_values[key] = _work_out_attack(foe, enemy_adjacent, walked, far)
		return _attack_values[key]

	## What a mass attack on `foe` from this place takes from the others in its cone.
	func cone_value(from: Vector2i, foe: StackState, enemy_adjacent: bool, walked: int, distance: int) -> float:
		var value := 0.0
		var cone := AttackShape.cone_targets(battle, user, from, foe)
		if cone.is_empty():
			return value
		var hit := Damage.expected_unresisted(user, enemy_adjacent,
			_multiplier(user, foe, walked) * TraitRules.far_shot_multiplier(user, distance), battle.rules)
		for other in cone:
			value += hp_value(other, AttackShape.cone_amount(user, other, hit, battle.rules))
		return value

	func _work_out_attack(foe: StackState, enemy_adjacent: bool, walked: int, far: float) -> float:
		var amount := Damage.expected_stack_damage(user, foe, enemy_adjacent, _multiplier(user, foe, walked) * far,
			battle.rules)
		var value := hp_value(foe, amount)
		if TraitRules.has(user, Ids.SPECIAL_SPLASH):
			for other in TraitRules.splash_targets(battle, foe):
				value += hp_value(other, amount * TraitRules.find(user, Ids.SPECIAL_SPLASH).amount / 100.0)
		if TraitRules.has(foe, Ids.SPECIAL_THORNS) and not user.can_shoot() and amount < foe.get_total_hp():
			value -= hp_value(user, amount * TraitRules.find(foe, Ids.SPECIAL_THORNS).amount / 100.0)
		if user.can_shoot() or not Damage.can_retaliate(foe, user):
			return value
		var survivors := ceilf(maxf(foe.get_total_hp() - amount, 0.0) / foe.type.hp)
		return value - hit_value(foe, user, -1, 0, true) * survivors / foe.count

	## What one hit of `attacker` on `target` takes at full strength, no retaliation for it.
	## ATK (-1 = as it is) and more physical resistance for the target can be given to ask "what if".
	func hit_value(attacker: StackState, target: StackState, atk: int = -1, resistance: int = 0,
			is_retaliation := false) -> float:
		var amount := Damage.expected_stack_damage(attacker, target, false, _multiplier(attacker, target, 0, is_retaliation),
			battle.rules, is_retaliation, resistance)
		if atk >= 0:
			amount *= Damage.stack_attack_mod(atk, battle.rules) \
				/ Damage.stack_attack_mod(attacker.get_stat(Ids.STAT_ATK), battle.rules)
		return hp_value(target, amount)

	## Damage effects and special traits together.
	func _multiplier(attacker: StackState, target: StackState, walked: int, is_retaliation := false) -> float:
		return attacker.get_damage_multiplier() \
			* TraitRules.hit_multiplier(battle, attacker, target, attacker.can_shoot() and not is_retaliation, walked,
				is_retaliation)

	## The best hit a unit has on any living enemy of its own: what one of its turns is worth.
	func threat(stack: StackState) -> float:
		if not _threats.has(stack.unit_id):
			_threats[stack.unit_id] = _best_hit(stack, -1)
		return _threats[stack.unit_id]

	func _best_hit(stack: StackState, atk: int) -> float:
		var best := 0.0
		for enemy: StackState in _enemies_of(stack):
			best = maxf(best, hit_value(stack, enemy, atk))
		return best

	## The worst hit a unit can take from one enemy that could get to it on its next turn.
	func _worst_hit(stack: StackState, more_resistance: int) -> float:
		var worst := 0.0
		for enemy: StackState in _enemies_of(stack):
			if _can_reach(enemy, stack):
				worst = maxf(worst, hit_value(enemy, stack, -1, more_resistance))
		return worst

	## Rough check, ignoring walls and other units.
	func _can_reach(stack: StackState, enemy: StackState) -> bool:
		return battle.get_distance(stack, enemy) <= stack.get_stat(Ids.STAT_MOV) + stack.get_reach()

	func _is_engaged(stack: StackState) -> bool:
		return _enemies_of(stack).any(func(enemy: StackState) -> bool: return _can_reach(stack, enemy))

	func _enemies_of(stack: StackState) -> Array[StackState]:
		return foes if stack.side == user.side else friends

	## Tiles an area could be centred on to touch at least one foe.
	func area_centres(area_size: int) -> Array[Vector2i]:
		var found: Dictionary[Vector2i, bool] = {}
		for foe: StackState in foes:
			for tile: Vector2i in battle.grid.footprint_tiles(foe.anchor, foe.type.size) \
					+ battle.grid.tiles_around(foe.anchor, foe.type.size, BattleCards.area_reach(area_size)):
				found[tile] = true
		var centres: Array[Vector2i] = []
		centres.assign(found.keys())
		return centres

	## What the user's side gains from a card or a filled-in ability on this target. Not above 0 = do not use it.
	func use_value(definition: EffectData, power: int, target_id: int, tile: Vector2i, no_waste: bool) -> float:
		match definition.effect:
			Ids.EFFECT_DAMAGE:
				return _damage_value(definition, power, target_id, tile)
			Ids.EFFECT_ACT_NOW:
				var ally := battle.stacks[target_id]
				if not _is_engaged(ally):
					return 0.0
				return threat(ally) * (battle.timeline.get_next_at(target_id) - battle.timeline.now) \
					/ Timeline.interval_for(battle.timeline.get_ini(target_id), battle.rules)
			Ids.EFFECT_DELAY:
				return threat(battle.stacks[target_id])
		var total := 0.0
		for stack: StackState in _targets(definition, target_id):
			if definition.effect == Ids.EFFECT_HEAL:
				var amount := BattleCards.heal_amount(battle, definition, power, stack.side)
				var missing := stack.start_count * stack.type.hp - stack.get_total_hp()
				if missing >= amount or not no_waste:
					total += mini(missing, amount) * hp_value(stack, 1.0)
			else:
				var change := _status_value(definition, stack)
				total += change if stack.side == user.side else -change
		return total

	func _targets(definition: EffectData, target_id: int) -> Array[StackState]:
		if definition.needs_target_choice():
			return [battle.stacks[target_id]]
		return friends if BattleCards.target_side(definition, user.side) == user.side else foes

	## An area counts the user where it will stand, not where it stands now. Felling the user is never worth it.
	func _damage_value(definition: EffectData, power: int, target_id: int, tile: Vector2i) -> float:
		var damages := BattleCards.damage_by_unit(battle, definition, power, user.side, target_id, tile)
		if definition.needs_tile_choice() and place != user.anchor:
			damages.erase(user.unit_id)
			if battle.grid.footprint_distance(tile, 1, place, user.type.size) <= BattleCards.area_reach(definition.area_size):
				damages[user.unit_id] = BattleCards.damage_by_unit(battle, definition, power, user.side, target_id,
					user.anchor)[user.unit_id]
		if damages.get(user.unit_id, 0) >= user.get_total_hp():
			return 0.0
		var total := 0.0
		for unit_id: int in damages:
			var stack := battle.stacks[unit_id]
			var value := hp_value(stack, damages[unit_id])
			total += -value if stack.side == user.side else value
		return total

	## What a stat, INI or % damage change is worth to the stack that gets it (negative for a debuff). 0 when it
	## already has one of the same kind that is as strong.
	func _status_value(definition: EffectData, stack: StackState) -> float:
		var kind := BattleCards.status_kind(definition)
		if stack.has_modifier(kind) and (definition.duration_turns > 0 or stack.statuses.is_outdone(kind,
				BattleCards.status_add(definition), BattleCards.status_mult(definition))):
			return 0.0
		var stat := BattleCards.changed_stat(definition)
		var turns := definition.duration_turns if definition.duration_turns > 0 else battle.rules.ai_battle_turns
		if stat == Ids.STAT_DAMAGE_PCT:
			var before := stack.statuses.get_mult(kind)
			return turns * threat(stack) * (BattleCards.status_mult(definition) / before - 1.0) if _is_engaged(stack) else 0.0
		if not Ids.STACK_STATS.has(stat):
			return 0.0
		var after := stack.get_stat_with(stat, kind, BattleCards.status_add(definition),
			BattleCards.status_mult(definition))
		match stat:
			Ids.STAT_ATK:
				return turns * (_best_hit(stack, after) - threat(stack)) if _is_engaged(stack) else 0.0
			Ids.STAT_RESIST:
				return turns * (_worst_hit(stack, 0) - _worst_hit(stack, after - stack.get_stat(stat)))
			Ids.STAT_INI:
				return turns * threat(stack) * (maxi(after, 1) / float(maxi(stack.get_stat(stat), 1)) - 1.0)
			Ids.STAT_MOV: # The part of a turn's walk it saves, while there is a walk to make.
				if _is_engaged(stack):
					return 0.0
				var mov := stack.get_stat(stat)
				return turns * threat(stack) * (after - mov) / float(maxi(mov, 1))
		return 0.0 # RNG: no card changes it.

	static func _other_side(side: StringName) -> StringName:
		return Ids.SIDE_ENEMY if side == Ids.SIDE_HERO else Ids.SIDE_HERO
