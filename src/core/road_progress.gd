class_name RoadProgress
extends RefCounted
## What the player has achieved on the road to the red castle (ROADMAP 4c.5.1) that the map does not show by
## itself: dungeons cleared for good, battles won, the game won, friendly factions and story moments shown (4d.3), and
## how many more days the base pays (4g). Owned by GameState (`progress`), saved as
## "progress". Only GameState changes it.
##
## Beaten guards are not kept here: a beaten group leaves OverworldState.objects, which is saved. So "how far along
## the last stretch" and "is the castle open" are read from the map objects and can never disagree with it.
## Days are OverworldState.day; the army left is GameState.army.

# Goals shown on the overworld HUD (M16-T3).
const GOAL_FOLLOW_ROAD := &"follow_road" ## The city has not fallen yet, as far as the player knows: FIRST_GUARD stands.
const GOAL_REACH_CASTLE := &"reach_castle" ## On the way: no last-stretch guard beaten yet.
const GOAL_LAST_STRETCH := &"last_stretch" ## At least one of them beaten, at least one left.
const GOAL_CASTLE := &"castle" ## All beaten: the final battle can start.
const GOAL_WON := &"won"

## `guard` name of the group whose defeat brings the news from the city (4d.3).
const FIRST_GUARD := &"g1"

var cleared_dungeons: Array[StringName] = [] ## Dungeon ids whose boss is beaten, in the order it happened.
var battles_won: int = 0 ## Played or auto-resolved, the final battle included. For the victory screen.
var won: bool = false ## The red castle has fallen. Never goes back to false.
var paid_days_left: int = 0 ## End Days that still bring the daily gold (4g). Every victory fills it up again.
var factions: Array[StringName] = [] ## Friendly factions (Ids.FACTIONS), in the order they were won over.
var seen_beats: Array[StringName] = [] ## Ids of the story moments already shown, in that order.


func is_dungeon_cleared(dungeon_id: StringName) -> bool:
	return cleared_dungeons.has(dungeon_id)


## Records a beaten dungeon boss. True only the first time, so the boss's rewards are given once.
func mark_dungeon_cleared(dungeon_id: StringName) -> bool:
	if dungeon_id == &"" or is_dungeon_cleared(dungeon_id):
		return false
	cleared_dungeons.append(dungeon_id)
	return true


## Records a new friendly faction. False (nothing changes) when it is unknown or already a friend.
func add_faction(faction_id: StringName) -> bool:
	if not Ids.FACTIONS.has(faction_id) or factions.has(faction_id):
		return false
	factions.append(faction_id)
	return true


## Records a story moment as shown. True only the first time.
func mark_beat_seen(beat_id: StringName) -> bool:
	if beat_id == &"" or seen_beats.has(beat_id):
		return false
	seen_beats.append(beat_id)
	return true


## True when no enemy group with a "stretch" field is left on the map: visiting the castle starts the final battle.
static func is_castle_open(overworld: OverworldState) -> bool:
	return _stretch_left(overworld).is_empty()


## The goal for the HUD: {"goal": a GOAL_ id, "step": the lowest "stretch" left, "total": the highest one left}.
## "step" and "total" are 0 unless the goal is GOAL_LAST_STRETCH ("The road to Veyra 2 / 4"). The guards stand in a row, so
## the last one is there until the end and its number is the total.
func get_goal(overworld: OverworldState) -> Dictionary:
	var left := _stretch_left(overworld)
	if won or left.is_empty():
		return {"goal": GOAL_WON if won else GOAL_CASTLE, "step": 0, "total": 0}
	if left.min() == 1:
		var knows := is_guard_beaten(FIRST_GUARD, overworld)
		return {"goal": GOAL_REACH_CASTLE if knows else GOAL_FOLLOW_ROAD, "step": 0, "total": 0}
	return {"goal": GOAL_LAST_STRETCH, "step": left.min(), "total": left.max()}


## True when no enemy group with this `guard` name is left on the map.
static func is_guard_beaten(guard: StringName, overworld: OverworldState) -> bool:
	for entry: Dictionary in overworld.objects.values():
		if entry["type"] == Ids.OBJECT_ENEMY_GROUP and StringName(str(entry.get("guard", ""))) == guard:
			return false
	return true


## The "stretch" number of every last-stretch guard still on the map.
static func _stretch_left(overworld: OverworldState) -> Array[int]:
	var left: Array[int] = []
	for entry: Dictionary in overworld.objects.values():
		if entry["type"] == Ids.OBJECT_ENEMY_GROUP and entry.has("stretch"):
			left.append(entry["stretch"])
	return left
