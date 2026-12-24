class_name RoadProgress
extends RefCounted
## What the player has achieved on the road to the red castle (ROADMAP 4c.5.1) that the map does not show by
## itself: dungeons cleared for good, battles won and the game won. Owned by GameState (`progress`), saved as
## "progress". Only GameState changes it (apply_battle_result, M17-T1).
##
## Beaten guards are not kept here: a beaten group leaves OverworldState.objects, which is saved. So "how far along
## the last stretch" and "is the castle open" are read from the map objects and can never disagree with it.
## Days are OverworldState.day; the army left is GameState.army.

# Goals shown on the overworld HUD (M16-T3).
const GOAL_REACH_CASTLE := &"reach_castle" ## On the way: no last-stretch guard beaten yet.
const GOAL_LAST_STRETCH := &"last_stretch" ## At least one of them beaten, at least one left.
const GOAL_CASTLE := &"castle" ## All beaten: the final battle can start.
const GOAL_WON := &"won"

var cleared_dungeons: Array[StringName] = [] ## Dungeon ids whose boss is beaten, in the order it happened.
var battles_won: int = 0 ## Played or auto-resolved, the final battle included. For the victory screen.
var won: bool = false ## The red castle has fallen. Never goes back to false.


func is_dungeon_cleared(dungeon_id: StringName) -> bool:
	return cleared_dungeons.has(dungeon_id)


## Records a beaten dungeon boss. True only the first time, so the boss's rewards are given once.
func mark_dungeon_cleared(dungeon_id: StringName) -> bool:
	if dungeon_id == &"" or is_dungeon_cleared(dungeon_id):
		return false
	cleared_dungeons.append(dungeon_id)
	return true


## True when no enemy group with a "stretch" field is left on the map: visiting the castle starts the final battle.
static func is_castle_open(_overworld: OverworldState) -> bool:
	# STUB M15-T1 -> M17-T1
	push_error("STUB M15-T1: RoadProgress.is_castle_open")
	return false


## The goal for the HUD: {"goal": a GOAL_ id, "step": the lowest "stretch" left, "total": the highest one left}.
## "step" and "total" are 0 unless the goal is GOAL_LAST_STRETCH ("Last stretch 2 / 4"). The guards stand in a row, so
## the last one is there until the end and its number is the total.
func get_goal(_overworld: OverworldState) -> Dictionary:
	# STUB M15-T1 -> M17-T1
	push_error("STUB M15-T1: RoadProgress.get_goal")
	return {}
