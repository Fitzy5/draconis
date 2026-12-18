class_name Army
extends RefCounted
## The player's army between battles (ROADMAP 4b.2): up to `army_max_stacks` creature stacks
## (7 [PLACEHOLDER]) plus the champions, kept apart (4b.4.13). Owned by GameState from M10-T3 and
## saved. Battles never change it directly: BattleState copies the deployed stacks and
## GameState.apply_battle_result writes the counts back. Replaces GameState.party for v2.
## Same-type creatures always merge into one stack, so a type id identifies a stack.

var stacks: Array[StackState] = [] ## Creature stacks in the order they joined, each full (top_hp = hp).
var champions: Array[StackState] = [] ## One per champion type, count 1. A champion is never removed for good.


## Adds `amount` creatures of `definition` (a creature type): merges into the stack of that type, or
## starts a new stack. Refuses (false, nothing changes) a new stack past the cap, a champion or
## commander type, or amount below 1.
func add_creatures(definition: UnitTypeData, amount: int, rules: RulesConfig) -> bool:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: Army.add_creatures (done in M9-T2) %s x%d %s" % [definition, amount, rules])
	return false


## Removes the stack of that type. False when there is none.
func remove_stack(type_id: StringName) -> bool:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: Army.remove_stack (done in M9-T2) %s" % type_id)
	return false


## The stack of that type, or null.
func get_stack(type_id: StringName) -> StackState:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: Army.get_stack (done in M9-T2) %s" % type_id)
	return null


## Adds a champion (count 1). Refuses a non-champion type or one already in the army.
func add_champion(definition: UnitTypeData) -> bool:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: Army.add_champion (done in M9-T2) %s" % definition)
	return false


func get_champion(type_id: StringName) -> StackState:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: Army.get_champion (done in M9-T2) %s" % type_id)
	return null


## Lowest base MOV among creature stacks (for daily stamina, 4b.4.10). -1 when there are none.
func get_slowest_mov() -> int:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: Army.get_slowest_mov (done in M9-T2)")
	return -1
