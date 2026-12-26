class_name RoadProgress
extends RefCounted
## What the player has achieved on the road to the red castle (ROADMAP 4c.5.1) that the map does not show by
## itself: dungeons cleared for good, battles won, the game won, friendly factions and story moments shown (4d.3), and
## the extra days for the main objectives. Owned by GameState (`progress`), saved as
## "progress". Only GameState changes it.
##
## Places with a puzzle (ROADMAP 4j.4) keep what was done in them for good: a Place each, saved as "progress.places".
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
const NO_DEADLINE := 1 << 30 ## Days left when nothing has to be done by a certain day.

## `guard` name of the group whose defeat brings the news from the city (4d.3).
const FIRST_GUARD := &"g1"


## What stays done in a dungeon, town or other place that is entered on foot.
class Place:
	extends RefCounted
	var switches: Array[StringName] = [] ## Ids of the switches that are on. Open doors follow from them.
	var shortcut_open := false
	var chest_taken := false
	var beaten: Array[StringName] = [] ## Encounters that stay away, once the chest is taken.


	## True when nothing was done here yet, so there is nothing to save.
	func is_untouched() -> bool:
		return switches.is_empty() and not shortcut_open and not chest_taken


var places: Dictionary[StringName, Place] = {} ## By dungeon id. Use get_place().
## Dungeon ids whose boss is beaten, or whose chest is taken where there is one, in the order it happened.
var cleared_dungeons: Array[StringName] = []
var battles_won: int = 0 ## Played or auto-resolved, the final battle included. For the victory screen.
var won: bool = false ## The red castle has fallen. Never goes back to false.
var extra_days: int = 0 ## Added to the last day of every main objective: only for games saved before there were any.
var factions: Array[StringName] = [] ## Friendly factions (Ids.FACTIONS), in the order they were won over.
var seen_beats: Array[StringName] = [] ## Ids of the story moments already shown, in that order.


func is_dungeon_cleared(dungeon_id: StringName) -> bool:
	return cleared_dungeons.has(dungeon_id)


## What was done in a place so far. The same object every time, so a change to it is kept.
func get_place(dungeon_id: StringName) -> Place:
	if not places.has(dungeon_id):
		places[dungeon_id] = Place.new()
	return places[dungeon_id]


## A dungeon cleared before it had a chest (a save from before M28-T8, when its boss gave the spell) counts as done: the
## chest is empty and nobody stands there.
func settle_cleared_place(layout: DungeonData) -> void:
	var place := get_place(layout.id)
	if layout.chest.is_empty() or place.chest_taken or not is_dungeon_cleared(layout.id):
		return
	place.chest_taken = true
	place.beaten.clear()
	for encounter in layout.encounters:
		place.beaten.append(encounter["id"])


## Records a beaten dungeon boss or a taken chest. True only the first time, so the boss's rewards are given once.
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


## The first main objective (RulesConfig.main_objectives) that is not done, or an empty Dictionary when all are, and on a
## map without a castle to take.
func get_objective(overworld: OverworldState, rules: RulesConfig) -> Dictionary:
	if won or not overworld.objects.values().any(
			func(entry: Dictionary) -> bool: return entry["type"] == Ids.OBJECT_RED_CASTLE):
		return {}
	for objective in rules.main_objectives:
		var guards: Array = objective["guards"]
		if guards.is_empty() or not guards.any(func(guard: StringName) -> bool: return is_guard_beaten(guard, overworld)):
			return objective
	return {}


## Days left after today for the current main objective: 0 on its last day, below 0 when it was missed and the game is lost.
## NO_DEADLINE when there is no objective.
func get_days_left(overworld: OverworldState, rules: RulesConfig) -> int:
	var objective := get_objective(overworld, rules)
	return NO_DEADLINE if objective.is_empty() else int(objective["last_day"]) + extra_days - overworld.day


## For a game saved before there were deadlines: moves them all back, so that the current objective has at least as many days
## left as there are between the one before it and itself.
func give_time(overworld: OverworldState, rules: RulesConfig) -> void:
	var objective := get_objective(overworld, rules)
	if objective.is_empty():
		return
	var place := rules.main_objectives.find(objective)
	var before: int = rules.main_objectives[place - 1]["last_day"] if place > 0 else 1
	extra_days = maxi(0, overworld.day - before)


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
