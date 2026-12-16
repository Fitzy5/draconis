class_name DungeonState
extends RefCounted
## The dungeon the party is in: which one, where the first-person player stands, which
## encounters are defeated, and where to return on the overworld. Part of GameState (saved);
## null in GameState while on the overworld. Dungeon layout format (data/dungeons/) is defined in M6-T1.
## Implemented in M6-T1.

var dungeon_id: StringName = &""
var entrance_tile := Vector2i.ZERO ## Overworld tile to return to on exit.
var player_position := Vector3.ZERO ## First-person position, restored after a battle and on load.
var player_yaw: float = 0.0 ## Facing, in radians.
var defeated_encounters: Array[StringName] = []


## Enters a dungeon at its start point.
func enter(new_dungeon_id: StringName, from_tile: Vector2i, start_position: Vector3, start_yaw: float) -> void:
	# STUB M1-T1 -> M6-T1
	push_error("STUB M1-T1: DungeonState.enter (done in M6-T1) got %s %s %s %s" % [new_dungeon_id, from_tile, start_position, start_yaw])


func mark_encounter_defeated(encounter_id: StringName) -> void:
	# STUB M1-T1 -> M6-T1
	push_error("STUB M1-T1: DungeonState.mark_encounter_defeated (done in M6-T1) got %s" % encounter_id)


func is_encounter_defeated(encounter_id: StringName) -> bool:
	# STUB M1-T1 -> M6-T1
	push_error("STUB M1-T1: DungeonState.is_encounter_defeated (done in M6-T1) got %s" % encounter_id)
	return false
