class_name EnemyAI
extends RefCounted
## Chooses actions for a unit controlled by the computer. Stateless and read-only: it looks at
## CombatState through its query methods and returns actions; the caller applies them with
## CombatState.apply_action(), in order. It never returns an illegal action: moves come from
## CombatState.get_reachable_tiles() and attacks use the same range rule as get_attack_targets(),
## measured from the tile the unit will stand on after its move. No dice: the same state always
## gives the same actions.
##
## A turn [PLACEHOLDER] is at most one MOVE, then one turn-ending action (ATTACK, else DEFEND).
## The AI looks at every tile it could end on this turn (the reachable tiles plus staying put) and
## takes the best one by its profile (Ids.AI_PROFILES):
##   melee:  a tile it can attack from, else the tile with the shortest walk to such a tile
##           ("toward the nearest hero", walls and units counted). Among tiles it can attack from it
##           takes the cheapest, so an adjacent unit attacks without moving.
##   ranged: never adjacent to a foe when it can help it ("steps away if adjacent"). First a tile no
##           foe is adjacent to that it can shoot from (staying put when it already stands on one,
##           else the cheapest step), then any tile no foe is adjacent to, closest by walk to a safe
##           shooting tile; only when no such tile is reachable does it stay next to a foe, shooting it
##           at the adjacent penalty.
## Remaining ties: shorter walk to the goal tiles (when no goal can be walked to at all: closer by
## grid distance to the nearest foe), cheaper move, then lower row (y), then lower column (x).
## Target: for ranged, foes not adjacent first (full damage); then lowest current HP, then lower id.
## Nothing to attack: DEFEND.
## The same code drives heroes in tests (M2-T4): "foes" are always the other side.

## Walk distance for tiles that cannot reach a goal tile at all.
const UNREACHABLE := 1 << 30


## Actions for the active unit's whole turn: an optional MOVE, then one turn-ending action.
## `profile` overrides the unit's EnemyData.ai_profile (used to let AI drive heroes in tests). With
## no override, a unit without an ai_profile (a hero) plays ranged when its base RNG is above 1,
## else melee. Called after the unit already moved this turn, it returns only the action.
## Returns no actions once the battle is over. Returns no actions and reports an error when
## `unit_id` is not the active unit or the profile is unknown (a programmer error).
static func choose_actions(state: CombatState, unit_id: int, profile: StringName = &"") -> Array[CombatAction]:
	var actions: Array[CombatAction] = []
	if state == null:
		push_error("EnemyAI.choose_actions: state is null")
		return actions
	if state.is_over():
		return actions
	var unit := state.get_active_unit()
	if unit == null or unit.unit_id != unit_id:
		push_error("EnemyAI.choose_actions: unit %d is not the active unit (active: %d)" % [unit_id, state.active_unit_id])
		return actions
	var chosen := resolve_profile(unit, profile)
	if chosen.is_empty():
		return actions

	var foes := state.get_units_on_side(Ids.SIDE_ENEMY if unit.side == Ids.SIDE_HERO else Ids.SIDE_HERO)
	var reach := unit.get_stat(Ids.STAT_ATTACK_RANGE)
	var ranged := chosen == Ids.AI_RANGED
	var walk := _walk_to_goals(state, unit, foes, reach, ranged)

	var candidates: Dictionary[Vector2i, int] = {unit.grid_pos: 0}
	candidates.merge(state.get_reachable_tiles(unit_id))
	var best_tile := unit.grid_pos
	var best_key: Array = []
	for tile: Vector2i in candidates:
		var can_attack := not _targets_from(state.grid, tile, foes, reach).is_empty()
		var key: Array = []
		if ranged:
			key.append(0 if _is_safe(state.grid, tile, foes) else 1)
		var walk_cost: int = walk.get(tile, UNREACHABLE)
		# Grid distance to the nearest foe only matters when no goal can be walked to (walled off).
		var fallback := _nearest_foe_distance(state.grid, tile, foes) if walk_cost == UNREACHABLE else 0
		key.append_array([0 if can_attack else 1, walk_cost, fallback, candidates[tile], tile.y, tile.x])
		if best_key.is_empty() or key < best_key:
			best_key = key
			best_tile = tile

	if best_tile != unit.grid_pos:
		actions.append(CombatAction.move(unit_id, best_tile))
	var target := _pick_target(state.grid, best_tile, _targets_from(state.grid, best_tile, foes, reach), ranged)
	if target != null:
		actions.append(CombatAction.attack(unit_id, target.unit_id))
	else:
		actions.append(CombatAction.defend(unit_id))
	return actions


## The profile the AI plays for this unit: the override if given (must be one of Ids.AI_PROFILES),
## else the unit's EnemyData.ai_profile, else ranged when its base RNG is above 1 and melee otherwise.
## Returns &"" and reports an error for an unknown override.
static func resolve_profile(unit: UnitState, profile: StringName = &"") -> StringName:
	if not profile.is_empty():
		if not Ids.AI_PROFILES.has(profile):
			push_error("EnemyAI: unknown ai profile '%s' (expected one of %s)" % [profile, Ids.AI_PROFILES])
			return &""
		return profile
	var enemy_data := unit.data as EnemyData
	if enemy_data != null and Ids.AI_PROFILES.has(enemy_data.ai_profile):
		return enemy_data.ai_profile
	return Ids.AI_RANGED if unit.data.is_ranged() else Ids.AI_MELEE


# --- Helpers --------------------------------------------------------------------------------

## Foes in attack range of `tile`: 1..reach steps, walls ignored (the rule of get_attack_targets).
static func _targets_from(grid: Grid, tile: Vector2i, foes: Array[UnitState], reach: int) -> Array[UnitState]:
	var result: Array[UnitState] = []
	for foe: UnitState in foes:
		if grid.is_in_range(tile, foe.grid_pos, reach):
			result.append(foe)
	return result


## True when no foe stands next to the tile (an attack from here is not "adjacent").
static func _is_safe(grid: Grid, tile: Vector2i, foes: Array[UnitState]) -> bool:
	for foe: UnitState in foes:
		if grid.distance(tile, foe.grid_pos) <= 1:
			return false
	return true


static func _nearest_foe_distance(grid: Grid, tile: Vector2i, foes: Array[UnitState]) -> int:
	var nearest := UNREACHABLE
	for foe: UnitState in foes:
		nearest = mini(nearest, grid.distance(tile, foe.grid_pos))
	return nearest


## For ranged: foes not adjacent first. Then lowest current HP, then lowest unit id. Null if none.
static func _pick_target(grid: Grid, tile: Vector2i, targets: Array[UnitState], ranged: bool) -> UnitState:
	var best: UnitState = null
	var best_key: Array = []
	for target: UnitState in targets:
		var adjacent := grid.distance(tile, target.grid_pos) <= 1
		var key: Array = [1 if ranged and adjacent else 0, target.current_hp, target.unit_id]
		if best_key.is_empty() or key < best_key:
			best_key = key
			best = target
	return best


## Cost of walking from each tile to the nearest goal tile, following CombatState's movement rules
## (walls and foes block, allies can be passed) but with no MOV limit. Goal tiles are the tiles the
## unit could end on and attack a foe from; for ranged, only those no foe is adjacent to.
## Tiles that cannot reach a goal are left out. Dijkstra run backwards from the goals: stepping
## from A into B costs grid.get_cost(B), so a tile's value is what the unit would pay from there.
static func _walk_to_goals(state: CombatState, unit: UnitState, foes: Array[UnitState], reach: int,
		ranged: bool) -> Dictionary[Vector2i, int]:
	var grid := state.grid
	var foe_tiles: Dictionary[Vector2i, bool] = {}
	for foe: UnitState in foes:
		foe_tiles[foe.grid_pos] = true
	var ally_tiles: Dictionary[Vector2i, bool] = {}
	for other: UnitState in state.get_units_on_side(unit.side):
		if other != unit:
			ally_tiles[other.grid_pos] = true

	var cost: Dictionary[Vector2i, int] = {}
	var buckets: Array[Array] = [[]]
	for y in grid.height:
		for x in grid.width:
			var tile := Vector2i(x, y)
			if grid.is_blocked(tile) or foe_tiles.has(tile) or ally_tiles.has(tile):
				continue
			if _targets_from(grid, tile, foes, reach).is_empty():
				continue
			if ranged and not _is_safe(grid, tile, foes):
				continue
			cost[tile] = 0
			buckets[0].append(tile)

	# Bucketed Dijkstra (tile costs are small whole numbers of at least 1).
	var current := 0
	while current < buckets.size():
		for tile: Vector2i in buckets[current]:
			if cost[tile] != current:
				continue # Reached more cheaply after it was queued.
			var step := grid.get_cost(tile)
			for previous: Vector2i in grid.neighbors(tile):
				if grid.is_blocked(previous) or foe_tiles.has(previous):
					continue
				var total := current + step
				if cost.has(previous) and cost[previous] <= total:
					continue
				cost[previous] = total
				while buckets.size() <= total:
					buckets.append([])
				buckets[total].append(previous)
		current += 1
	return cost
