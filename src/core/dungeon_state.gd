class_name DungeonState
extends RefCounted
## The dungeon the party is in: which one, where the first-person player stands, which
## encounters are defeated, and where to return on the overworld. Part of GameState (saved);
## null in GameState while on the overworld. The layout itself is read-only data (DungeonData,
## data/dungeons/<dungeon_id>.json) and is never saved.
## The dungeon scene writes player_position / player_yaw as the player walks, so a battle (M6-T2) or a
## load (M7) puts the player back where they were.
## Leaving a dungeon drops this state, and entered again its encounters are back, unless its boss was beaten or its chest
## taken: GameState.enter_dungeon asks RoadProgress. The puzzle (switches, doors, shortcut, chest) stays as it was left:
## `place` is the RoadProgress.Place of this dungeon, saved there.

var dungeon_id: StringName = &""
var entrance_tile := Vector2i.ZERO ## Overworld tile to return to on exit.
var player_position := Vector3.ZERO ## First-person position (feet), restored after a battle and on load.
var player_yaw: float = 0.0 ## Facing, in radians (Godot rotation.y; 0 looks north).
var defeated_encounters: Array[StringName] = []
## The layout's boss encounter (DungeonData.get_boss()), empty when it has none. Not saved: read from the layout again.
var boss: Dictionary = {}
var place := RoadProgress.Place.new()


## Enters a dungeon at its start point: sets every field and clears the defeated encounters.
func enter(new_dungeon_id: StringName, from_tile: Vector2i, start_position: Vector3, start_yaw: float,
		boss_encounter: Dictionary = {}, kept: RoadProgress.Place = null) -> void:
	dungeon_id = new_dungeon_id
	entrance_tile = from_tile
	player_position = start_position
	player_yaw = start_yaw
	defeated_encounters.clear()
	boss = boss_encounter
	place = kept if kept != null else RoadProgress.Place.new()


## Records where the player stands and looks.
func set_player_pose(position: Vector3, yaw: float) -> void:
	player_position = position
	player_yaw = wrapf(yaw, -PI, PI)


## Marks an encounter as beaten (once; marking it again changes nothing).
func mark_encounter_defeated(encounter_id: StringName) -> void:
	if encounter_id == &"":
		push_error("DungeonState.mark_encounter_defeated: empty encounter id")
		return
	if not defeated_encounters.has(encounter_id):
		defeated_encounters.append(encounter_id)


func is_encounter_defeated(encounter_id: StringName) -> bool:
	return defeated_encounters.has(encounter_id)


## Turns a switch of the layout on, for good. False when it is unknown or already on.
func press_switch(switch_id: StringName, layout: DungeonData) -> bool:
	if place.switches.has(switch_id) \
			or not layout.switches.any(func(entry: Dictionary) -> bool: return entry["id"] == switch_id):
		return false
	place.switches.append(switch_id)
	return true


## True when every switch of a door (an entry of DungeonData.doors) is on.
func is_door_open(door: Dictionary) -> bool:
	return (door["switches"] as Array).all(func(id: StringName) -> bool: return place.switches.has(id))


## Opens the shortcut for good. Only from the inside: `from` is where the player stands.
func open_shortcut(from: Vector3, layout: DungeonData) -> bool:
	if place.shortcut_open or not layout.is_inside_shortcut(from):
		return false
	place.shortcut_open = true
	return true
