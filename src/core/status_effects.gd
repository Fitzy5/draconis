class_name StatusEffects
extends RefCounted
## Buffs and debuffs on one unit. Each effect's duration is counted either in that unit's own turns
## (apply, apply_defend) or in battle rounds (apply_for_rounds, used by cards and abilities).
## Each UnitState (v1) and StackState (v2) owns one StatusEffects (`statuses`). The owner is passed in as a
## parameter instead of stored, so there is no reference cycle. It is typed RefCounted because it may be
## either class; anything else is refused. Legal stats are Ids.STATS for a UnitState, Ids.STACK_MODIFIERS for a
## StackState.
## An active effect is applied as a stat modifier on the owner (UnitState.set_modifier with
## source = effect kind), so removing the effect restores the stat exactly.
##
## Duration rule: an effect applied for N turns is active during the owner's next N turns and
## everything in between, and is removed at the start of the owner's turn after those N.
## on_owner_turn_start() first removes effects with no turns left, then counts the turn that is
## starting against every effect still active. So:
##   apply +5 ATK for 2 -> turn 1 (active, 1 left) -> turn 2 (active, 0 left) -> turn 3 starts: gone.
## An effect applied during the owner's own turn is also active for the rest of that turn; that turn
## is not counted, because it had already started [PLACEHOLDER].
## Defend has 0 turns: active until the owner's next turn starts, then removed.
##
## Round rule (M3-T2) [PLACEHOLDER]: card and ability effects use apply_for_rounds(). An effect for N
## rounds is active from the moment it is applied until the end of round (current + N - 1), whoever's
## turn it is, and on_round_end() removes it. So "+1 MOV to all allies this round" (N = 1) is gone when
## this round ends, even for the unit that played it on its own turn, and "+3 ATK for 2 rounds" covers
## the rest of this round and all of the next one. Turns do not count round effects down.
##
## Placeholder rule: applying a kind that is already active refreshes it instead of stacking.
## The new values replace the old ones, and the duration becomes the longer of the two, so a
## refresh never shortens an effect [PLACEHOLDER].
## Defend is the effect kind DEFEND: DEF and RES (a StackState has no RES: DEF only) times
## RulesConfig.defend_multiplier until the next turn.
## A kind that is active with the other kind of timing (turns vs rounds) takes the new timing.
## CombatState calls on_owner_turn_start() at the start of the owner's turn and on_round_end() when a
## round ends. BattleState (v2) has no rounds: it only calls on_owner_turn_start().

const DEFEND := &"defend"


## One active effect.
class Effect:
	extends RefCounted
	var kind: StringName ## Identity for the refresh rule, e.g. &"atk_up" or DEFEND.
	var stats: Array[StringName] = [] ## Stats changed (Ids.STATS or Ids.STACK_MODIFIERS), all by the same add and mult.
	var add: int = 0 ## Added to each stat.
	var mult: float = 1.0 ## Multiplies each stat.
	var turns_left: int = 0 ## Owner's turns still covered. At 0 it ends when the owner's next turn starts.
	var until_round: int = 0 ## Round effects: last round it is active (removed when it ends). 0 = counted in turns.

	func is_round_based() -> bool:
		return until_round > 0

	func duplicate_effect() -> Effect:
		var copy := Effect.new()
		copy.kind = kind
		copy.stats = stats.duplicate()
		copy.add = add
		copy.mult = mult
		copy.turns_left = turns_left
		copy.until_round = until_round
		return copy


var _effects: Array[Effect] = []


## Applies an effect to the owner for `turns` of its turns (at least 1), or refreshes it if the kind
## is already active (see the refresh rule above). Returns false, changing nothing, on bad input
## (programmer errors, reported with push_error). Use apply_defend() for Defend.
func apply(owner: RefCounted, kind: StringName, stat: StringName, add: int, mult: float, turns: int) -> bool:
	if not _check_owner(owner, "apply"):
		return false
	if String(kind).is_empty():
		push_error("StatusEffects.apply: kind is empty")
		return false
	if kind == DEFEND:
		push_error("StatusEffects.apply: use apply_defend() for '%s'" % DEFEND)
		return false
	if not _legal_stats(owner).has(stat):
		push_error("StatusEffects.apply: unknown stat '%s' for kind '%s'" % [stat, kind])
		return false
	if mult < 0.0:
		push_error("StatusEffects.apply: mult must not be negative (got %s for '%s')" % [mult, kind])
		return false
	if turns < 1:
		push_error("StatusEffects.apply: turns must be at least 1 (got %d for '%s')" % [turns, kind])
		return false
	var stats: Array[StringName] = [stat]
	_put(owner, kind, stats, add, mult, turns, 0)
	return true


## Applies an effect to the owner from now until the end of round (current_round + rounds - 1), or
## refreshes it if the kind is already active (same refresh rule; for two round effects the later end
## wins). Turns do not count it down; on_round_end() removes it. Returns false, changing nothing, on
## bad input (programmer errors, reported with push_error).
func apply_for_rounds(owner: RefCounted, kind: StringName, stat: StringName, add: int, mult: float,
		current_round: int, rounds: int) -> bool:
	if not _check_owner(owner, "apply_for_rounds"):
		return false
	if String(kind).is_empty() or kind == DEFEND:
		push_error("StatusEffects.apply_for_rounds: kind must not be empty or '%s' (got '%s')" % [DEFEND, kind])
		return false
	if not _legal_stats(owner).has(stat):
		push_error("StatusEffects.apply_for_rounds: unknown stat '%s' for kind '%s'" % [stat, kind])
		return false
	if mult < 0.0:
		push_error("StatusEffects.apply_for_rounds: mult must not be negative (got %s for '%s')" % [mult, kind])
		return false
	if current_round < 1 or rounds < 1:
		push_error("StatusEffects.apply_for_rounds: current_round and rounds must be at least 1 (got %d, %d for '%s')"
			% [current_round, rounds, kind])
		return false
	var stats: Array[StringName] = [stat]
	_put(owner, kind, stats, add, mult, 0, current_round + rounds - 1)
	return true


## Puts the owner in Defend (DEF, and RES for a UnitState, multiplied by rules.defend_multiplier) until its next turn starts.
## Defending again before then refreshes it (never stacks). Returns false, changing nothing, on bad input.
func apply_defend(owner: RefCounted, rules: RulesConfig) -> bool:
	if not _check_owner(owner, "apply_defend"):
		return false
	if rules == null:
		push_error("StatusEffects.apply_defend: rules is null")
		return false
	if rules.defend_multiplier <= 0.0:
		push_error("StatusEffects.apply_defend: defend_multiplier must be above 0 (got %s)" % rules.defend_multiplier)
		return false
	var stats: Array[StringName] = [Ids.STAT_DEF]
	if _legal_stats(owner).has(Ids.STAT_RES):
		stats.append(Ids.STAT_RES)
	_put(owner, DEFEND, stats, 0, rules.defend_multiplier, 0, 0)
	return true


## Called at the start of the owner's turn: removes turn-counted effects with no turns left, then
## counts this turn against every turn-counted effect still active. Round effects are left alone.
## Returns the kinds removed, in the order they were applied, so CombatState can report them.
func on_owner_turn_start(owner: RefCounted) -> Array[StringName]:
	var removed: Array[StringName] = []
	if not _check_owner(owner, "on_owner_turn_start"):
		return removed
	var kept: Array[Effect] = []
	for effect: Effect in _effects:
		if effect.is_round_based():
			kept.append(effect)
		elif effect.turns_left <= 0:
			owner.remove_modifier(effect.kind)
			removed.append(effect.kind)
		else:
			effect.turns_left -= 1
			kept.append(effect)
	_effects = kept
	return removed


## Called when a round ends: removes round effects whose last round is `ended_round` or earlier.
## Turn-counted effects are left alone. Returns the kinds removed, in the order they were applied.
func on_round_end(owner: RefCounted, ended_round: int) -> Array[StringName]:
	var removed: Array[StringName] = []
	if not _check_owner(owner, "on_round_end"):
		return removed
	var kept: Array[Effect] = []
	for effect: Effect in _effects:
		if effect.is_round_based() and effect.until_round <= ended_round:
			owner.remove_modifier(effect.kind)
			removed.append(effect.kind)
		else:
			kept.append(effect)
	_effects = kept
	return removed


## Removes one effect now (for example a cleanse). Returns false if that kind was not active.
func remove(owner: RefCounted, kind: StringName) -> bool:
	if not _check_owner(owner, "remove"):
		return false
	var index := _index_of(kind)
	if index < 0:
		return false
	owner.remove_modifier(kind)
	_effects.remove_at(index)
	return true


## Removes every effect (end of battle). Modifiers from other sources are left alone.
## Returns the kinds removed, in the order they were applied.
func clear(owner: RefCounted) -> Array[StringName]:
	var removed: Array[StringName] = []
	if not _check_owner(owner, "clear"):
		return removed
	for effect: Effect in _effects:
		owner.remove_modifier(effect.kind)
		removed.append(effect.kind)
	_effects.clear()
	return removed


func has_effect(kind: StringName) -> bool:
	return _index_of(kind) >= 0


## Owner's turns the effect still covers, or -1 when that kind is not active or is a round effect
## (see get_until_round). Defend (and any effect on its last covered turn) shows 0: it ends when the
## owner's next turn starts.
func get_turns_left(kind: StringName) -> int:
	var index := _index_of(kind)
	if index < 0 or _effects[index].is_round_based():
		return -1
	return _effects[index].turns_left


## Round effects: the last round the effect is active. 0 for a turn-counted effect, -1 when not active.
func get_until_round(kind: StringName) -> int:
	var index := _index_of(kind)
	if index < 0:
		return -1
	return _effects[index].until_round


## Active effects in the order they were first applied, for the HUD. Copies: changing them changes nothing.
func get_effects() -> Array[Effect]:
	var copies: Array[Effect] = []
	for effect: Effect in _effects:
		copies.append(effect.duplicate_effect())
	return copies


## The same effects with the same time left, for another unit. Its modifiers must be copied too
## (StackState.split_off does both).
func duplicate_effects() -> StatusEffects:
	var copy := StatusEffects.new()
	copy._effects = get_effects()
	return copy


func is_empty() -> bool:
	return _effects.is_empty()


## Adds the effect, or refreshes the active one of the same kind (new values, longer duration; the new
## timing when one is counted in turns and the other in rounds). A refreshed effect keeps its place in
## the list. until_round 0 = counted in turns.
func _put(owner: RefCounted, kind: StringName, stats: Array[StringName], add: int, mult: float, turns: int,
		until_round: int) -> void:
	var index := _index_of(kind)
	var effect: Effect
	if index >= 0:
		effect = _effects[index]
		if effect.is_round_based() != (until_round > 0):
			effect.turns_left = turns
			effect.until_round = until_round
		else:
			effect.turns_left = maxi(effect.turns_left, turns)
			effect.until_round = maxi(effect.until_round, until_round)
		# Same stats: set_modifier below replaces each entry in place. Removing first would lower
		# current HP for a moment when a max HP buff is refreshed, and that HP would not come back.
		# Different stats: the old ones must go.
		if effect.stats != stats:
			owner.remove_modifier(kind)
	else:
		effect = Effect.new()
		effect.kind = kind
		effect.turns_left = turns
		effect.until_round = until_round
		_effects.append(effect)
	effect.stats = stats.duplicate()
	effect.add = add
	effect.mult = mult
	for stat: StringName in stats:
		owner.set_modifier(kind, stat, add, mult)


## The stats an effect may change on this owner.
static func _legal_stats(owner: RefCounted) -> Array[StringName]:
	return Ids.STACK_MODIFIERS if owner is StackState else Ids.STATS


func _index_of(kind: StringName) -> int:
	for i in _effects.size():
		if _effects[i].kind == kind:
			return i
	return -1


## The owner must be the unit this StatusEffects belongs to, or the modifiers would land on another unit.
func _check_owner(owner: RefCounted, method: String) -> bool:
	if owner == null:
		push_error("StatusEffects.%s: owner is null" % method)
		return false
	if not (owner is UnitState or owner is StackState):
		push_error("StatusEffects.%s: owner must be a UnitState or a StackState (got %s)" % [method, owner])
		return false
	if owner.statuses != self:
		push_error("StatusEffects.%s: unit %d does not own this StatusEffects" % [method, owner.unit_id])
		return false
	return true
