class_name OverworldNav
extends RefCounted
## Free movement on the overworld (ROADMAP 4b.4.10). Positions are floats in world units (1 unit = one
## old tile); terrain stays a grid underneath and works as a cost field.
##   move cost = sum over the path of (segment length * terrain cost)   (road 0.5, grass 1, forest 2, swamp 3)
##   water and mountain are impassable
## Paths: any-angle search on a nav grid of `nav_cells_per_unit` cells per unit (2 [PLACEHOLDER]), then
## smoothed. Map objects are circles of `object_radius` that paths go around, except the target one.
## Enemy groups have a zone of `enemy_zone_radius`: a path that enters it stops there.
## Built and owned by OverworldState from M13-T1 (not saved: rebuilt from the map). Replaces the 4-direction
## tile path (OverworldState.move_party + Pathfinding on the terrain Grid), which stays until M14-T1.


## Builds the cost field from the terrain tiles. False (and an error) on unknown terrain.
func setup(map_size: Vector2i, terrain: Dictionary[Vector2i, StringName], rules: RulesConfig) -> bool:
	# STUB M9-T1 -> M13-T1
	push_error("STUB M9-T1: OverworldNav.setup (done in M13-T1) %s %d tiles %s" % [map_size, terrain.size(), rules])
	return false


## Cost per unit of distance at a point; -1.0 where impassable or off the map.
func cost_at(point: Vector2) -> float:
	# STUB M9-T1 -> M13-T1
	push_error("STUB M9-T1: OverworldNav.cost_at (done in M13-T1) %s" % point)
	return -1.0


## Smoothed any-angle path from `from` to `to` (both included), around `obstacles` (circle centres).
## Empty when unreachable.
func find_path(from: Vector2, to: Vector2, obstacles: PackedVector2Array) -> PackedVector2Array:
	# STUB M9-T1 -> M13-T1
	push_error("STUB M9-T1: OverworldNav.find_path (done in M13-T1) %s %s %d obstacles" % [from, to, obstacles.size()])
	return PackedVector2Array()


## Stamina a path costs: each segment's length times the terrain cost along it.
func path_cost(path: PackedVector2Array) -> float:
	# STUB M9-T1 -> M13-T1
	push_error("STUB M9-T1: OverworldNav.path_cost (done in M13-T1) %d points" % path.size())
	return 0.0


## The path cut at the last point `budget` stamina reaches (a point inside a segment if needed).
func cut_path(path: PackedVector2Array, budget: float) -> PackedVector2Array:
	# STUB M9-T1 -> M13-T1
	push_error("STUB M9-T1: OverworldNav.cut_path (done in M13-T1) %d points %f" % [path.size(), budget])
	return PackedVector2Array()


## Where a path first enters an enemy zone: {"index": zone index or -1, "path": the path up to that point}.
func stop_at_zone(path: PackedVector2Array, zone_centres: PackedVector2Array, rules: RulesConfig) -> Dictionary:
	# STUB M9-T1 -> M13-T1
	push_error("STUB M9-T1: OverworldNav.stop_at_zone (done in M13-T1) %d points %d zones %s" % [path.size(), zone_centres.size(), rules])
	return {}


## base + horse + per_mov * clamp(slowest MOV - mov_pivot, -clamp, clamp)   (20 + 10 + 2 * clamp(MOV - 4, -2, 2)).
static func daily_stamina(army: Army, rules: RulesConfig) -> int:
	# STUB M9-T1 -> M13-T1
	push_error("STUB M9-T1: OverworldNav.daily_stamina (done in M13-T1) %s %s" % [army, rules])
	return 0
