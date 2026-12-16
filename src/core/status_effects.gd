class_name StatusEffects
extends RefCounted
## Buffs and debuffs on one unit, each with a duration counted in that unit's own turns.
## Each UnitState owns one StatusEffects (UnitState.statuses). The owner is passed in as a
## parameter instead of stored, so there is no reference cycle.
## An active effect is applied as a stat modifier on the owner (UnitState.set_modifier with
## source = effect kind), so removing the effect restores the stat exactly.
## Placeholder rule: applying a kind that is already active refreshes its duration instead of stacking.
## Defend is the effect kind DEFEND: DEF and RES times RulesConfig.defend_multiplier until the next turn.
## CombatState calls on_owner_turn_start() at the start of the owner's turn.
## Implemented in M1-T6.

const DEFEND := &"defend"


## One active effect.
class Effect:
	extends RefCounted
	var kind: StringName ## Identity for the refresh rule, e.g. &"atk_up" or DEFEND.
	var stat: StringName ## Stat changed (one of Ids.STATS).
	var add: int = 0 ## Added to the stat.
	var mult: float = 1.0 ## Multiplies the stat.
	var turns_left: int = 0 ## Owner's turns before it ends.


var _effects: Array[Effect] = []


## Applies an effect to the owner, or refreshes the duration if the kind is already active.
func apply(owner: UnitState, kind: StringName, stat: StringName, add: int, mult: float, turns: int) -> void:
	# STUB M1-T1 -> M1-T6
	push_error("STUB M1-T1: StatusEffects.apply (done in M1-T6) got %s %s %s %d %s %d" % [owner, kind, stat, add, mult, turns])


## Puts the owner in Defend (DEF and RES multiplied) until its next turn starts.
func apply_defend(owner: UnitState, rules: RulesConfig) -> void:
	# STUB M1-T1 -> M1-T6
	push_error("STUB M1-T1: StatusEffects.apply_defend (done in M1-T6) got %s %s" % [owner, rules])


## Called at the start of the owner's turn: counts durations down and removes expired effects.
func on_owner_turn_start(owner: UnitState) -> void:
	# STUB M1-T1 -> M1-T6
	push_error("STUB M1-T1: StatusEffects.on_owner_turn_start (done in M1-T6) got %s" % owner)


## Removes every effect (end of battle).
func clear(owner: UnitState) -> void:
	# STUB M1-T1 -> M1-T6
	push_error("STUB M1-T1: StatusEffects.clear (done in M1-T6) got %s" % owner)


func has_effect(kind: StringName) -> bool:
	# STUB M1-T1 -> M1-T6
	push_error("STUB M1-T1: StatusEffects.has_effect (done in M1-T6) got %s" % kind)
	return false


## Active effects, for the HUD. Read-only.
func get_effects() -> Array[Effect]:
	return _effects.duplicate()
