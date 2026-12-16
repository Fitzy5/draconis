class_name UnitState
extends RefCounted
## One unit at runtime: a hero in the party, or any unit in a battle.
## Points at its read-only definition (UnitData / EnemyData) and holds everything that changes:
## current HP, down flag, grid position, stat modifiers and status effects.
## Owners: GameState.party holds the heroes between battles. CombatState holds its own copies
## for a battle (see CombatState.Setup) and reports HP back through CombatState.Result.
## Implemented in M1-T3.

var unit_id: int = -1 ## Unique within a battle. Heroes keep their party id; lower id wins the last tie.
var data: UnitData ## Read-only definition.
var side: StringName = Ids.SIDE_HERO ## One of Ids.SIDES.
var current_hp: int = 0
var is_down: bool = false ## True once HP reaches 0. A down unit takes no turns.
var grid_pos := Vector2i.ZERO ## Tile on the battle grid (only meaningful inside a battle).
var statuses := StatusEffects.new() ## Buffs and debuffs with durations (M1-T6).
## Stat modifiers by source id (for example a status effect kind). Each entry:
## {"stat": StringName, "add": int, "mult": float}. A source may hold several stats.
var _modifiers: Dictionary[StringName, Array] = {}


## A new unit at full HP from its definition.
static func from_data(new_unit_id: int, definition: UnitData, new_side: StringName) -> UnitState:
	# STUB M1-T1 -> M1-T3
	push_error("STUB M1-T1: UnitState.from_data (done in M1-T3) got %d %s %s" % [new_unit_id, definition, new_side])
	return null


## A separate copy (same id, data, side, HP; no modifiers or statuses) for use in a battle.
func copy_for_battle() -> UnitState:
	# STUB M1-T1 -> M1-T3
	push_error("STUB M1-T1: UnitState.copy_for_battle (done in M1-T3)")
	return null


## Current value of a stat: base stat with every modifier applied
## (sum of adds, then product of mults, rounded, never below 0).
func get_stat(stat: StringName) -> int:
	# STUB M1-T1 -> M1-T3
	push_error("STUB M1-T1: UnitState.get_stat (done in M1-T3) got %s" % stat)
	return 0


func get_max_hp() -> int:
	# STUB M1-T1 -> M1-T3
	push_error("STUB M1-T1: UnitState.get_max_hp (done in M1-T3)")
	return 0


## Lowers HP, never below 0; at 0 sets is_down. Returns the HP actually lost.
func take_damage(amount: int) -> int:
	# STUB M1-T1 -> M1-T3
	push_error("STUB M1-T1: UnitState.take_damage (done in M1-T3) got %d" % amount)
	return 0


## Raises HP, never above max HP. A down unit is not healed [PLACEHOLDER]. Returns HP actually gained.
func heal(amount: int) -> int:
	# STUB M1-T1 -> M1-T3
	push_error("STUB M1-T1: UnitState.heal (done in M1-T3) got %d" % amount)
	return 0


## Adds (or replaces) the modifiers of one source. `add` is added to the stat, `mult` multiplies it.
func set_modifier(source: StringName, stat: StringName, add: int, mult: float = 1.0) -> void:
	# STUB M1-T1 -> M1-T3
	push_error("STUB M1-T1: UnitState.set_modifier (done in M1-T3) got %s %s %d %s" % [source, stat, add, mult])


## Removes every modifier of a source. Stats return exactly to what they were without it.
func remove_modifier(source: StringName) -> void:
	# STUB M1-T1 -> M1-T3
	push_error("STUB M1-T1: UnitState.remove_modifier (done in M1-T3) got %s" % source)


func has_modifier(source: StringName) -> bool:
	# STUB M1-T1 -> M1-T3
	push_error("STUB M1-T1: UnitState.has_modifier (done in M1-T3) got %s" % source)
	return false


func is_hero() -> bool:
	return side == Ids.SIDE_HERO
