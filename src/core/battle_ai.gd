class_name BattleAI
extends RefCounted
## Enemy (and simulated player) decisions in a v2 battle. Stateless, read-only, no dice. Replaces
## EnemyAI for BattleState; EnemyAI keeps driving the v1 CombatState until M14-T1.
## Handles footprints, flying, ranged stacks (shoot when it can, no wasted moves), abilities, and for
## battle simulations the commander's cards. Never returns an illegal action.


## The actions for the active unit's turn: optional MOVE, then one finishing action. [] when over.
static func choose_actions(battle: BattleState, unit_id: int) -> Array[CombatAction]:
	# STUB M9-T1 -> M10-T6
	push_error("STUB M9-T1: BattleAI.choose_actions (done in M10-T6) %s %d" % [battle, unit_id])
	return []


## Cards the commander plays this turn, in order: [{"instance_id": int, "target_id": int, "target_tile": Vector2i}].
static func choose_cards(battle: BattleState) -> Array[Dictionary]:
	# STUB M9-T1 -> M10-T6
	push_error("STUB M9-T1: BattleAI.choose_cards (done in M10-T6) %s" % battle)
	return []
