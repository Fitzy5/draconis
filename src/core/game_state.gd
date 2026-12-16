class_name GameState
extends RefCounted
## Everything a save file needs, and nothing else: party, cards, overworld, dungeon, location
## and the Rng. Read-only game data (Content) is passed in, never stored, and never saved.
## GameManager (autoload) holds exactly one GameState. Scenes read it and call its methods;
## SceneRouter swaps scenes. The battle handoff goes through begin_encounter/apply_combat_result
## so HP, loot and removed enemies are written back in one place.
## Implemented in M5-T4 (extended by M6 and M7-T1).

enum Location { OVERWORLD, DUNGEON }

var party: Array[UnitState] = [] ## Heroes, by ascending unit id (1..max_party_size).
var collection := CardCollection.new()
var overworld := OverworldState.new()
var dungeon: DungeonState ## null while on the overworld.
var location: Location = Location.OVERWORLD
var rng := Rng.new()
## What the current battle is about, so its result can be applied:
## {"source": "overworld" or "dungeon", "id": object id (int) or encounter id (StringName)}. Empty when none.
var pending_encounter: Dictionary = {}


## A fresh game: the party from `hero_ids` (in order), the starter cards, resources and the map.
static func new_game(content: Content, hero_ids: Array[StringName], starter_card_ids: Array[StringName],
		seed_value: int) -> GameState:
	# STUB M1-T1 -> M5-T4
	push_error("STUB M1-T1: GameState.new_game (done in M5-T4) got %s %d %d %d" % [content, hero_ids.size(), starter_card_ids.size(), seed_value])
	return null


## Builds the battle for an enemy group (overworld object) or a dungeon encounter, and records
## it in pending_encounter. The arena follows `location`.
func begin_encounter(source_id: Variant, enemy_ids: Array[StringName], content: Content) -> CombatState.Setup:
	# STUB M1-T1 -> M5-T4
	push_error("STUB M1-T1: GameState.begin_encounter (done in M5-T4) got %s %d %s" % [source_id, enemy_ids.size(), content])
	return null


## Writes a finished battle back: hero HP, gold, loot cards (RulesConfig.loot_cards_min..max),
## removes the defeated enemy group or marks the dungeon encounter. Clears pending_encounter.
func apply_combat_result(result: CombatState.Result, content: Content) -> void:
	# STUB M1-T1 -> M5-T4
	push_error("STUB M1-T1: GameState.apply_combat_result (done in M5-T4) got %s %s" % [result, content])


## True when every hero is down (game over: reload from a save).
func is_party_wiped() -> bool:
	# STUB M1-T1 -> M5-T4
	push_error("STUB M1-T1: GameState.is_party_wiped (done in M5-T4)")
	return false
