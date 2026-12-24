class_name AutoCombat
extends RefCounted
## Settles a battle from army power instead of playing it (ROADMAP 4b.4.9). Stateless.
##   r      = player_power / enemy_power
##   p_win  = r^e / (r^e + 1)            (e = auto_win_exponent, 2)
##   winner = Rng.chance(p_win)
##   winner loses clamp(auto_loss_scale * (loser / winner)^auto_loss_exponent, auto_loss_min, auto_loss_max)
##   of its total HP, spread over its stacks in proportion to their power, whole creatures removed; the
##   commander loses the same share of HP (at least 1 HP left after a win). The loser loses everything.
## Works on a BattleState, fresh (right after setup) or in progress, and ends it: the result then goes
## through BattleState.get_result() and GameState.apply_battle_result() like a played battle, so there
## is one write-back path.
##
## Powers are PowerRating's, on the living units as they stand (wounded stacks count less, battle effects
## are ignored, the banner counts). The hero bonus is what the commander's skills and cards add, so a fallen commander, whose
## cards are locked, gives none.
##
## How the winner's losses are spread:
##   - Each stack's share of the HP to lose follows its power (without the slotted cards of a champion: a card
##     must not cost its champion more HP). A share bigger than the stack takes all of it,
##     and the rest goes to the other stacks.
##   - A creature stack loses the whole creatures its share pays for, its wounded top creature first. What the
##     shares leave over then buys at most one more creature per stack, the closest to complete first. So the
##     total never goes above the HP to lose, and a survivor never gets a new wound.
##   - A champion is one unit that keeps its wounds between battles, so it loses HP, not a whole creature. It
##     falls only when its share covers all its HP.

## Slack for float shares that should be whole numbers (59.999999 HP pays for 60).
const HP_EPSILON := 0.000001


## What happened, for the result screen (losses per stack are also in the BattleState afterwards).
class Result:
	extends RefCounted
	var p_win: float = 0.0 ## The odds shown before the player confirmed.
	var player_won: bool = false
	## Battle unit id -> creatures lost, for every stack and champion (both sides) alive before, 0 included.
	## A stack that split earlier in the battle is listed once, under its first id (BattleState.get_whole_stack).
	var losses: Dictionary[int, int] = {}
	var champion_hp_lost: Dictionary[int, int] = {} ## Battle unit id -> HP lost, for the same champions.
	var commander_hp_lost: int = 0


## r^e / (r^e + 1). 0 when the player has no power, 1 when only the enemy has none.
static func win_chance(player_power: float, enemy_power: float, rules: RulesConfig) -> float:
	if rules == null:
		push_error("AutoCombat.win_chance: needs rules")
		return 0.0
	if player_power <= 0.0:
		return 0.0
	if enemy_power <= 0.0:
		return 1.0
	# The same formula divided by r^e, so a huge ratio cannot overflow.
	return 1.0 / (1.0 + pow(enemy_power / player_power, rules.auto_win_exponent))


## Share of total HP the winner loses. The maximum for a winner without power.
static func winner_loss_fraction(winner_power: float, loser_power: float, rules: RulesConfig) -> float:
	if rules == null:
		push_error("AutoCombat.winner_loss_fraction: needs rules")
		return 0.0
	if winner_power <= 0.0:
		return rules.auto_loss_max
	var ratio := maxf(loser_power, 0.0) / winner_power
	return clampf(rules.auto_loss_scale * pow(ratio, rules.auto_loss_exponent), rules.auto_loss_min, rules.auto_loss_max)


## Power of the player's living units: (stacks + champions) * (1 + hero bonus) + commander (4b.4.8).
## A champion counts with its slotted cards, also after the commander has fallen: it can still play them.
static func player_power(battle: BattleState) -> float:
	if not _is_usable(battle, "player_power"):
		return 0.0
	var units := 0.0
	for unit in _army_units(battle, Ids.SIDE_HERO):
		units += PowerRating.champion_power(unit, battle.get_champion_cards(unit.unit_id).size(), battle.rules,
			battle.commander.gear)
	if battle.is_commander_down():
		return units
	# The commander's HP during a battle is in its stack; CommanderState keeps the HP from before it.
	var rider := CommanderState.new()
	rider.type = battle.commander.type
	rider.gear = battle.commander.gear
	rider.current_hp = battle.stacks[battle.commander_unit_id].get_total_hp()
	var bonus := PowerRating.hero_bonus(battle.commander, _average_card_tier(battle.deck), battle.rules)
	return units * (1.0 + bonus) + PowerRating.commander_power(rider, battle.rules)


## Power of the living enemy stacks.
static func enemy_power(battle: BattleState) -> float:
	if not _is_usable(battle, "enemy_power"):
		return 0.0
	return PowerRating.stacks_power(_army_units(battle, Ids.SIDE_ENEMY), battle.rules)


## The odds for the battle as it stands, without rolling.
static func preview(battle: BattleState) -> float:
	if not _is_usable(battle, "preview"):
		return 0.0
	return win_chance(player_power(battle), enemy_power(battle), battle.rules)


## Rolls the winner with the battle's Rng (one roll), applies the losses to the battle's stacks and ends it.
## Emits the events a played battle would: damaged, creatures_killed and went_down per unit that lost HP,
## turn_ended if a turn was in progress, then battle_ended.
## Returns null (and reports an error), changing nothing, for a battle not set up or already over.
static func resolve(battle: BattleState) -> Result:
	if not _is_usable(battle, "resolve"):
		return null
	var player := player_power(battle)
	var enemy := enemy_power(battle)
	var result := Result.new()
	result.p_win = win_chance(player, enemy, battle.rules)
	result.player_won = battle.rng.chance(result.p_win)

	var winner := Ids.SIDE_HERO if result.player_won else Ids.SIDE_ENEMY
	var winner_power := player if result.player_won else enemy
	var loser_power := enemy if result.player_won else player
	var fraction := winner_loss_fraction(winner_power, loser_power, battle.rules)
	var gear: GearState = battle.commander.gear if result.player_won else null
	var hp_lost := _winner_losses(_army_units(battle, winner), fraction, battle.rules, gear)
	for stack: StackState in battle.get_stacks_on_side(_other_side(winner)):
		hp_lost[stack.unit_id] = stack.get_total_hp()
	if result.player_won and not battle.is_commander_down():
		var commander_hp := battle.stacks[battle.commander_unit_id].get_total_hp()
		hp_lost[battle.commander_unit_id] = mini(roundi(fraction * commander_hp), commander_hp - 1)

	var counts_before: Dictionary[int, int] = {}
	for unit_id: int in battle.stacks:
		var whole := battle.get_whole_stack(unit_id)
		if unit_id != battle.commander_unit_id and whole.split_from == -1 and not whole.is_dead():
			counts_before[unit_id] = whole.count

	var unit_ids := hp_lost.keys()
	unit_ids.sort()
	for unit_id: int in unit_ids:
		var stack := battle.stacks[unit_id]
		_apply_loss(battle, stack, hp_lost[unit_id])
		if unit_id == battle.commander_unit_id:
			result.commander_hp_lost = hp_lost[unit_id]
			continue
		if stack.type.kind == Ids.UNIT_KIND_CHAMPION:
			result.champion_hp_lost[unit_id] = hp_lost[unit_id]
	for unit_id: int in counts_before:
		result.losses[unit_id] = counts_before[unit_id] - battle.get_whole_stack(unit_id).count
	_end_battle(battle, winner)
	return result


# --- Losses ---------------------------------------------------------------------------------

## HP each of the winner's units loses (unit id -> HP), as described at the top of this file. `gear` is the player's
## when the player won, else null.
static func _winner_losses(units: Array[StackState], fraction: float, rules: RulesConfig,
		gear: GearState) -> Dictionary[int, int]:
	var shares := _split_by_power(units, fraction, rules, gear)
	var lost: Dictionary[int, int] = {}
	var left_over := 0.0
	var creatures: Array[StackState] = []
	for unit in units:
		var share := shares[unit.unit_id]
		if unit.type.kind == Ids.UNIT_KIND_CHAMPION:
			lost[unit.unit_id] = mini(floori(share + HP_EPSILON), unit.get_total_hp())
			continue
		lost[unit.unit_id] = _whole_creatures_hp(unit, share)
		left_over += share - lost[unit.unit_id]
		creatures.append(unit)

	# How much of its next creature each stack's own share has already paid for.
	var progress: Dictionary[int, float] = {}
	for unit in creatures:
		progress[unit.unit_id] = (shares[unit.unit_id] - lost[unit.unit_id]) / _next_creature_hp(unit, lost[unit.unit_id])
	creatures.sort_custom(func(a: StackState, b: StackState) -> bool:
		var progress_a := progress[a.unit_id]
		var progress_b := progress[b.unit_id]
		return progress_a > progress_b if progress_a != progress_b else a.unit_id < b.unit_id)
	for unit in creatures:
		if lost[unit.unit_id] >= unit.get_total_hp():
			continue
		var price := _next_creature_hp(unit, lost[unit.unit_id])
		if price <= left_over + HP_EPSILON:
			lost[unit.unit_id] += price
			left_over -= price
	return lost


## `fraction` of the units' total HP, split in proportion to their power (unit id -> HP). No share goes above
## the unit's HP: what does not fit is split again over the others.
static func _split_by_power(units: Array[StackState], fraction: float, rules: RulesConfig,
		gear: GearState) -> Dictionary[int, float]:
	var shares: Dictionary[int, float] = {}
	var to_lose := 0.0
	for unit in units:
		to_lose += fraction * unit.get_total_hp()
	var open := units.duplicate()
	while not open.is_empty():
		var per_power := to_lose / PowerRating.stacks_power(open, rules, gear)
		var full := open.filter(func(unit: StackState) -> bool:
			return per_power * PowerRating.stack_power(unit, rules, gear) >= unit.get_total_hp())
		if full.is_empty():
			for unit in open:
				shares[unit.unit_id] = per_power * PowerRating.stack_power(unit, rules, gear)
			break
		for unit: StackState in full:
			shares[unit.unit_id] = float(unit.get_total_hp())
			to_lose -= unit.get_total_hp()
			open.erase(unit)
	return shares


## HP of the whole creatures `share` pays for, the wounded top creature first.
static func _whole_creatures_hp(stack: StackState, share: float) -> int:
	var budget := floori(share + HP_EPSILON)
	if budget < stack.top_hp:
		return 0
	var full_ones := mini((budget - stack.top_hp) / stack.type.hp, stack.count - 1)
	return stack.top_hp + full_ones * stack.type.hp


## HP of the creature that would go after `already_lost` HP of whole creatures.
static func _next_creature_hp(stack: StackState, already_lost: int) -> int:
	return stack.top_hp if already_lost == 0 else stack.type.hp


# --- Ending the battle ----------------------------------------------------------------------

## Takes the HP off the stack and reports it.
static func _apply_loss(battle: BattleState, stack: StackState, amount: int) -> void:
	if amount <= 0:
		return
	var killed := stack.take_damage(amount)
	_emit(battle, {"type": BattleState.EVENT_DAMAGED, "unit_id": stack.unit_id, "amount": amount, "hp": stack.get_total_hp()})
	if killed > 0:
		_emit(battle, {"type": BattleState.EVENT_CREATURES_KILLED, "unit_id": stack.unit_id, "killed": killed, "count": stack.count})
	if stack.is_dead():
		if battle.timeline.has_unit(stack.unit_id):
			battle.timeline.remove_unit(stack.unit_id)
		_emit(battle, {"type": BattleState.EVENT_WENT_DOWN, "unit_id": stack.unit_id})


## Leaves the battle as BattleState does after its last turn: nobody active, no effects, outcome set.
static func _end_battle(battle: BattleState, winner: StringName) -> void:
	var active := battle.active_unit_id
	battle.active_unit_id = -1
	battle.active_has_moved = false
	if active != -1:
		_emit(battle, {"type": BattleState.EVENT_TURN_ENDED, "unit_id": active})
	battle.is_battle_over = true
	battle.outcome = winner
	var unit_ids := battle.stacks.keys()
	unit_ids.sort()
	for unit_id: int in unit_ids:
		var stack := battle.stacks[unit_id]
		for kind: StringName in stack.statuses.clear(stack):
			_emit(battle, {"type": BattleState.EVENT_STATUS_REMOVED, "unit_id": unit_id, "kind": kind})
	_emit(battle, {"type": BattleState.EVENT_BATTLE_ENDED, "outcome": winner})


static func _emit(battle: BattleState, event: Dictionary) -> void:
	battle.event_log.append(event)
	battle.event_added.emit(event)


# --- Helpers --------------------------------------------------------------------------------

static func _is_usable(battle: BattleState, caller: String) -> bool:
	if battle == null or battle.rules == null:
		push_error("AutoCombat.%s: needs a battle that was set up" % caller)
		return false
	if battle.is_battle_over:
		push_error("AutoCombat.%s: the battle is already over" % caller)
		return false
	return true


## Living stacks and champions of a side; the commander is handled apart.
static func _army_units(battle: BattleState, side: StringName) -> Array[StackState]:
	var units: Array[StackState] = []
	for stack: StackState in battle.get_stacks_on_side(side):
		if stack.unit_id != battle.commander_unit_id:
			units.append(stack)
	return units


static func _other_side(side: StringName) -> StringName:
	return Ids.SIDE_ENEMY if side == Ids.SIDE_HERO else Ids.SIDE_HERO


## Average tier of the cards in the commander's deck, whatever pile they are in; 0 without cards.
static func _average_card_tier(deck: Deck) -> float:
	if deck == null or deck.size() == 0:
		return 0.0
	var total := 0.0
	for pile: Array[int] in [deck.draw_pile, deck.hand, deck.discard_pile]:
		for instance_id in pile:
			total += deck.get_card(instance_id).tier
	return total / deck.size()
