class_name StatusEffects
extends RefCounted
## Buffs and debuffs on one stack. Each effect's duration is counted in that stack's own turns.
## Each StackState owns one StatusEffects (`statuses`). The owner is passed in as a parameter instead of stored,
## so there is no reference cycle. Legal stats are Ids.STACK_MODIFIERS.
## An active effect is applied as a stat modifier on the owner (StackState.set_modifier with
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
## Placeholder rule: applying a kind that is already active refreshes it instead of stacking.
## The new values replace the old ones, and the duration becomes the longer of the two, so a
## refresh never shortens an effect [PLACEHOLDER].
## Defend is the effect kind DEFEND: RulesConfig.defend_resist more physical resistance until the next turn.
## BattleState calls on_owner_turn_start() at the start of the owner's turn.

## A trait from a card or an ability (WHOLE_BATTLE turns) never runs out. A weaker one of the same kind does not replace it
## (is_outdone): the callers ask first.

const DEFEND := &"defend"
const WHOLE_BATTLE := 1000000 ## Turns of an effect that lasts until the battle ends.


## One active effect.
class Effect:
	extends RefCounted
	var kind: StringName ## Identity for the refresh rule, e.g. &"atk_up" or DEFEND.
	var stats: Array[StringName] = [] ## Stats changed (Ids.STACK_MODIFIERS), all by the same add and mult.
	var add: int = 0 ## Added to each stat.
	var mult: float = 1.0 ## Multiplies each stat.
	var turns_left: int = 0 ## Owner's turns still covered. At 0 it ends when the owner's next turn starts.

	func duplicate_effect() -> Effect:
		var copy := Effect.new()
		copy.kind = kind
		copy.stats = stats.duplicate()
		copy.add = add
		copy.mult = mult
		copy.turns_left = turns_left
		return copy


var _effects: Array[Effect] = []


## Applies an effect to the owner for `turns` of its turns (at least 1), or refreshes it if the kind
## is already active (see the refresh rule above). Returns false, changing nothing, on bad input
## (programmer errors, reported with push_error). Use apply_defend() for Defend.
func apply(owner: StackState, kind: StringName, stat: StringName, add: int, mult: float, turns: int) -> bool:
	if not _check_owner(owner, "apply"):
		return false
	if String(kind).is_empty():
		push_error("StatusEffects.apply: kind is empty")
		return false
	if kind == DEFEND:
		push_error("StatusEffects.apply: use apply_defend() for '%s'" % DEFEND)
		return false
	if not Ids.STACK_MODIFIERS.has(stat):
		push_error("StatusEffects.apply: unknown stat '%s' for kind '%s'" % [stat, kind])
		return false
	if mult < 0.0:
		push_error("StatusEffects.apply: mult must not be negative (got %s for '%s')" % [mult, kind])
		return false
	if turns < 1:
		push_error("StatusEffects.apply: turns must be at least 1 (got %d for '%s')" % [turns, kind])
		return false
	var stats: Array[StringName] = [stat]
	_put(owner, kind, stats, add, mult, turns)
	return true


## Puts the owner in Defend (rules.defend_resist more physical resistance) until its next turn starts.
## Defending again before then refreshes it (never stacks). Returns false, changing nothing, on bad input.
func apply_defend(owner: StackState, rules: RulesConfig) -> bool:
	if not _check_owner(owner, "apply_defend"):
		return false
	if rules == null:
		push_error("StatusEffects.apply_defend: rules is null")
		return false
	if rules.defend_resist < 1:
		push_error("StatusEffects.apply_defend: defend_resist must be above 0 (got %d)" % rules.defend_resist)
		return false
	var stats: Array[StringName] = [Ids.STAT_RESIST]
	_put(owner, DEFEND, stats, rules.defend_resist, 1.0, 0)
	return true


## Called at the start of the owner's turn: removes effects with no turns left, then counts this turn
## against every effect still active.
## Returns the kinds removed, in the order they were applied, so BattleState can report them.
func on_owner_turn_start(owner: StackState) -> Array[StringName]:
	var removed: Array[StringName] = []
	if not _check_owner(owner, "on_owner_turn_start"):
		return removed
	var kept: Array[Effect] = []
	for effect: Effect in _effects:
		if effect.turns_left <= 0:
			owner.remove_modifier(effect.kind)
			removed.append(effect.kind)
		else:
			if effect.turns_left < WHOLE_BATTLE:
				effect.turns_left -= 1
			kept.append(effect)
	_effects = kept
	return removed


## Removes one effect now (for example a cleanse). Returns false if that kind was not active.
func remove(owner: StackState, kind: StringName) -> bool:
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
func clear(owner: StackState) -> Array[StringName]:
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


## What the active effect of this kind multiplies its stats by, 1.0 without one.
func get_mult(kind: StringName) -> float:
	var index := _index_of(kind)
	return 1.0 if index < 0 else _effects[index].mult


## True when the unit has a stronger effect of this kind for the whole battle, so that this one would change nothing.
func is_outdone(kind: StringName, add: int, mult: float) -> bool:
	var index := _index_of(kind)
	return index >= 0 and _effects[index].turns_left >= WHOLE_BATTLE \
		and (absi(_effects[index].add) > absi(add) or absf(_effects[index].mult - 1.0) > absf(mult - 1.0))


## True while an effect lowers a stat of the unit, whoever put it there.
func is_hexed() -> bool:
	return get_first_hex() != &""


## The oldest effect that lowers a stat, or empty.
func get_first_hex() -> StringName:
	for effect: Effect in _effects:
		if effect.add < 0 or effect.mult < 1.0:
			return effect.kind
	return &""


## Owner's turns the effect still covers, or -1 when that kind is not active. Defend (and any effect on its
## last covered turn) shows 0: it ends when the owner's next turn starts.
func get_turns_left(kind: StringName) -> int:
	var index := _index_of(kind)
	if index < 0:
		return -1
	return _effects[index].turns_left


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


## Adds the effect, or refreshes the active one of the same kind (new values, longer duration). A refreshed
## effect keeps its place in the list.
func _put(owner: StackState, kind: StringName, stats: Array[StringName], add: int, mult: float, turns: int) -> void:
	var index := _index_of(kind)
	var effect: Effect
	if index >= 0:
		effect = _effects[index]
		effect.turns_left = maxi(effect.turns_left, turns)
		# Same stats: set_modifier below replaces each entry in place. Different stats: the old ones must go.
		if effect.stats != stats:
			owner.remove_modifier(kind)
	else:
		effect = Effect.new()
		effect.kind = kind
		effect.turns_left = turns
		_effects.append(effect)
	effect.stats = stats.duplicate()
	effect.add = add
	effect.mult = mult
	for stat: StringName in stats:
		owner.set_modifier(kind, stat, add, mult)


func _index_of(kind: StringName) -> int:
	for i in _effects.size():
		if _effects[i].kind == kind:
			return i
	return -1


## The owner must be the unit this StatusEffects belongs to, or the modifiers would land on another unit.
func _check_owner(owner: StackState, method: String) -> bool:
	if owner == null:
		push_error("StatusEffects.%s: owner is null" % method)
		return false
	if owner.statuses != self:
		push_error("StatusEffects.%s: unit %d does not own this StatusEffects" % [method, owner.unit_id])
		return false
	return true
