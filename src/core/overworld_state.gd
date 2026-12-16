class_name OverworldState
extends RefCounted
## The overworld: terrain map, map objects, party position, stamina, day and resources.
## Part of GameState (saved). The overworld scene reads it and sends moves; it never edits it.
## Movement: entering a tile costs RulesConfig.terrain_costs[terrain]; terrain without a cost is
## impassable. A move the party cannot fully afford is cut at the last affordable tile.
## End Day: stamina refills, each hero eats food; with no food each hero loses a fraction of max HP.
## Map format (data/maps/overworld_01.*) is defined in M5-T2.
## Implemented in M5-T1.

var grid: Grid ## Size and per-tile costs, built from terrain.
var terrain: Dictionary[Vector2i, StringName] = {} ## Tile -> one of Ids.TERRAINS.
## Map objects by object id. Each: {"type": one of Ids.MAP_OBJECT_TYPES, "tile": Vector2i, ...type fields}.
## resource_pile: "resource", "amount". enemy_group: "enemies" (Array of EnemyData ids).
## dungeon_entrance: "dungeon_id". card_pickup: "card_id".
var objects: Dictionary[int, Dictionary] = {}
var party_tile := Vector2i.ZERO
var stamina: int = 0
var day: int = 1
var resources: Dictionary[StringName, int] = {} ## Ids.RESOURCES -> amount.


## Builds the grid from a terrain map. Every tile of width x height must have a terrain.
func setup_map(map_width: int, map_height: int, tiles: Dictionary[Vector2i, StringName], rules: RulesConfig) -> void:
	# STUB M1-T1 -> M5-T1
	push_error("STUB M1-T1: OverworldState.setup_map (done in M5-T1) got %d %d %d %s" % [map_width, map_height, tiles.size(), rules])


## Path to a tile and what it costs, for the path preview:
## {"path": Array[Vector2i], "cost": int, "affordable_steps": int (tiles reachable with current stamina)}.
func preview_path(to: Vector2i) -> Dictionary:
	# STUB M1-T1 -> M5-T1
	push_error("STUB M1-T1: OverworldState.preview_path (done in M5-T1) got %s" % to)
	return {}


## Moves the party toward a tile, spending stamina, stopping at the last affordable tile or at the
## first tile with an object (walking into an enemy group starts a battle). Events list each step.
func move_party(to: Vector2i) -> ActionResult:
	# STUB M1-T1 -> M5-T1
	push_error("STUB M1-T1: OverworldState.move_party (done in M5-T1) got %s" % to)
	return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)


## Ends the day: refill stamina, eat food, apply starvation to the party.
func end_day(party: Array[UnitState], rules: RulesConfig) -> void:
	# STUB M1-T1 -> M5-T1
	push_error("STUB M1-T1: OverworldState.end_day (done in M5-T1) got %d %s" % [party.size(), rules])


## Collects a resource pile: adds its amount and removes it from the map.
func pick_up(object_id: int) -> ActionResult:
	# STUB M1-T1 -> M5-T1
	push_error("STUB M1-T1: OverworldState.pick_up (done in M5-T1) got %d" % object_id)
	return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)


## Object id on a tile, or -1.
func get_object_at(tile: Vector2i) -> int:
	# STUB M1-T1 -> M5-T1
	push_error("STUB M1-T1: OverworldState.get_object_at (done in M5-T1) got %s" % tile)
	return -1


## Removes an object (defeated enemy group, collected pile). Returns false if it was not there.
func remove_object(object_id: int) -> bool:
	# STUB M1-T1 -> M5-T1
	push_error("STUB M1-T1: OverworldState.remove_object (done in M5-T1) got %d" % object_id)
	return false
