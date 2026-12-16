class_name SaveSystem
extends RefCounted
## Turns a GameState into JSON and back. The only place that knows the save format.
## Files: user://saves/slot_N.json with a top-level "version" field (SAVE_VERSION).
## Definitions are saved by id (hero id, card id, enemy id) and resolved through Content on load.
## A missing field loads with its default; a corrupt file returns an error, never a crash.
## Implemented in M7-T1.

const SAVE_VERSION := 1
const SAVE_DIR := "user://saves"


## Result of loading a save.
class LoadResult:
	extends RefCounted
	var ok: bool = false
	var error: String = "" ## Why loading failed, for the UI.
	var state: GameState ## null unless ok.


static func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, slot]


## Plain dictionary of everything in the state (JSON-safe values only).
static func to_dict(state: GameState) -> Dictionary:
	# STUB M1-T1 -> M7-T1
	push_error("STUB M1-T1: SaveSystem.to_dict (done in M7-T1) got %s" % state)
	return {}


## Rebuilds a GameState from to_dict() output, using defaults for missing fields.
static func from_dict(data: Dictionary, content: Content) -> LoadResult:
	# STUB M1-T1 -> M7-T1
	push_error("STUB M1-T1: SaveSystem.from_dict (done in M7-T1) got %d keys %s" % [data.size(), content])
	return LoadResult.new()


static func save_to_slot(state: GameState, slot: int) -> Error:
	# STUB M1-T1 -> M7-T1
	push_error("STUB M1-T1: SaveSystem.save_to_slot (done in M7-T1) got %s %d" % [state, slot])
	return ERR_UNAVAILABLE


static func load_from_slot(slot: int, content: Content) -> LoadResult:
	# STUB M1-T1 -> M7-T1
	push_error("STUB M1-T1: SaveSystem.load_from_slot (done in M7-T1) got %d %s" % [slot, content])
	return LoadResult.new()
