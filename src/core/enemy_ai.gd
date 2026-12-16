class_name EnemyAI
extends RefCounted
## Chooses actions for a unit controlled by the computer. Stateless and read-only: it looks at
## CombatState through its query methods and returns actions; the caller applies them with
## CombatState.apply_action(). It must never return an illegal action.
## Profiles (Ids.AI_PROFILES): melee moves toward the nearest hero and attacks if adjacent;
## ranged attacks from range and steps away when a hero is adjacent.
## Implemented in M2-T3.


## Actions for the active unit's whole turn: an optional MOVE, then one turn-ending action.
## `profile` overrides the unit's EnemyData.ai_profile (used to let AI drive heroes in tests).
static func choose_actions(state: CombatState, unit_id: int, profile: StringName = &"") -> Array[CombatAction]:
	# STUB M1-T1 -> M2-T3
	push_error("STUB M1-T1: EnemyAI.choose_actions (done in M2-T3) got %s %d %s" % [state, unit_id, profile])
	return []
