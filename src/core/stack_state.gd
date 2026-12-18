class_name StackState
extends RefCounted
## One stack: a unit type and a count (ROADMAP 4b.4.1), e.g. "24 Swordsmen". Champions and the
## commander are stacks too, with count 1, so the battle, the timeline, damage and the AI handle
## one kind of thing. Replaces UnitState on the v2 battle grid (UnitState stays for v1 until M14-T1).
##
## HP: `total = (count - 1) * hp + top_hp`. Damage comes off the total; then
## `count = ceil(total / hp)` and `top_hp = total - (count - 1) * hp`. Count 0 = dead.
## Healing restores top_hp first, then brings back creatures lost in this battle only: never above
## start_count, the count when the battle copy was made.
## Between battles (inside Army) a stack has full top_hp and start_count == count.

var unit_id: int = -1 ## Unique within a battle, given by BattleState. -1 outside a battle.
var type: UnitTypeData ## Read-only definition.
var side: StringName = Ids.SIDE_HERO ## Ids.SIDE_HERO is the player's side.
var count: int = 0 ## Living creatures, top one included.
var top_hp: int = 0 ## HP of the top creature, 1..type.hp while count > 0.
var start_count: int = 0 ## Count at the start of this battle; healing never goes above it.
var anchor := Vector2i.ZERO ## Top-left tile of the footprint (type.size x type.size). Battle only.
var shots_left: int = 0 ## Ranged shots left this battle (M9-T3). Refilled by copy_for_battle.
var has_retaliated: bool = false ## Struck back since its own last turn (M9-T3).
var ability_uses: Dictionary[StringName, int] = {} ## Ability id -> uses left this battle (M10-T5).
var statuses := StatusEffects.new() ## Buffs and debuffs; durations count this stack's own turns.


## A full stack of `new_count` creatures (count 1 for champions and the commander).
static func from_type(new_unit_id: int, definition: UnitTypeData, new_side: StringName, new_count: int) -> StackState:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: StackState.from_type (done in M9-T2) id %d %s %s x%d" % [new_unit_id, definition, new_side, new_count])
	return null


## A battle copy: same type, side, count and top_hp; start_count = count, shots full, no statuses.
func copy_for_battle() -> StackState:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: StackState.copy_for_battle (done in M9-T2)")
	return null


## (count - 1) * hp + top_hp; 0 when dead.
func get_total_hp() -> int:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: StackState.get_total_hp (done in M9-T2)")
	return 0


func is_dead() -> bool:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: StackState.is_dead (done in M9-T2)")
	return true


## Takes `amount` off the total HP (never below 0). Returns the creatures killed.
func take_damage(amount: int) -> int:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: StackState.take_damage (done in M9-T2) amount %d" % amount)
	return 0


## Restores top_hp first, then revives creatures up to start_count. Does nothing when dead.
## Returns the HP actually restored.
func heal(amount: int) -> int:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: StackState.heal (done in M9-T2) amount %d" % amount)
	return 0


## Stat with modifiers, same rule as UnitState.get_stat: (base + adds) * mults, rounded, min 0.
## `stat` is one of Ids.STACK_STATS.
func get_stat(stat: StringName) -> int:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: StackState.get_stat (done in M9-T2) %s" % stat)
	return 0


## Same contract as UnitState.set_modifier: one modifier per source and stat, never stacks.
func set_modifier(source: StringName, stat: StringName, add: int, mult: float = 1.0) -> void:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: StackState.set_modifier (done in M9-T2) %s %s %d %f" % [source, stat, add, mult])


func remove_modifier(source: StringName) -> void:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: StackState.remove_modifier (done in M9-T2) %s" % source)
