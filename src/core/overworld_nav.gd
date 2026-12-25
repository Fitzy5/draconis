class_name OverworldNav
extends RefCounted
## Walking on the overworld. The map is a grid of hexes like the battle grid (Hex), but squashed so that a row is exactly 1
## unit high: tile (x, y) has its centre at x + 0.5 (x + 1 in odd rows) and y + 0.5 in world units.
## The party walks from hex centre to hex centre. Enemy groups walk the same ways but may be anywhere on them.
##   cost of a step = half the terrain cost of the tile it leaves + half of the one it enters (road 0.75, grass 1, forest 2,
##   swamp 3), and of a part of a step its share of that. So a step costs the same in all 6 directions.
##   terrain without a cost in RulesConfig.move_costs (water, mountain) is impassable
## Paths are the cheapest ones (A*). They go around the tiles map objects stand on (the caller leaves the target out).
## Enemy groups have a zone of `enemy_zone_radius`, the 6 tiles around them: a path that enters it stops there.
## Built and owned by OverworldState (not saved: rebuilt from the map).
## Nothing a caller can see changes after setup.

const EPSILON := 0.000001
## A piece this short inside impassable terrain is a touched corner, not a crossing: points are 32-bit.
const CORNER_SLACK := 0.001

var map_size := Vector2i.ZERO
var object_radius: float = 0.0 ## A click this close to a map object means the object.
var _costs := PackedFloat32Array() ## Per tile (y * width + x): cost per step, -1 impassable.
var _astar: AStar2D ## The bare terrain, ids as in _costs. find_path marks its obstacles in it and clears them again.


## Centre of a tile in world units.
static func tile_centre(tile: Vector2i) -> Vector2:
	return Vector2(Hex.center(tile).x, tile.y + 0.5)


## The tile a point is on. May be off the map.
static func tile_of(point: Vector2) -> Vector2i:
	return Hex.tile_at(_unsquashed(point))


## The same point on regular hexes, for Hex.
static func _unsquashed(point: Vector2) -> Vector2:
	return Vector2(point.x, (point.y - 0.5) * Hex.ROW_STEP + Hex.RADIUS)


## How many steps long a straight line is (1 between the centres of two neighbours).
static func steps_between(a: Vector2, b: Vector2) -> float:
	var away := (b - a).abs()
	return away.y + maxf(0.0, away.x - away.y * 0.5)


## Builds the cost field from the terrain tiles: each tile costs rules.move_costs[terrain], or is impassable
## when its terrain has no cost. False (and an error) on a terrain id that is not in Ids.TERRAINS, a missing
## tile, a size below 1x1 or a bad object_radius.
func setup(new_map_size: Vector2i, terrain: Dictionary[Vector2i, StringName], rules: RulesConfig) -> bool:
	if rules == null or new_map_size.x < 1 or new_map_size.y < 1:
		push_error("OverworldNav.setup: needs rules and a map of at least 1x1 (got %s)" % new_map_size)
		return false
	if rules.object_radius <= 0.0:
		push_error("OverworldNav.setup: object_radius must be above 0")
		return false
	var costs := PackedFloat32Array()
	costs.resize(new_map_size.x * new_map_size.y)
	for y in new_map_size.y:
		for x in new_map_size.x:
			var tile := Vector2i(x, y)
			if not terrain.has(tile) or not Ids.TERRAINS.has(terrain[tile]):
				push_error("OverworldNav.setup: tile %s has no known terrain" % tile)
				return false
			var cost: float = rules.move_costs.get(terrain[tile], -1.0)
			costs[y * new_map_size.x + x] = cost if cost > 0.0 else -1.0
	map_size = new_map_size
	object_radius = rules.object_radius
	_costs = costs
	_astar = _build_astar()
	return true


## Cost of a step on the tile at a point; -1.0 where impassable or off the map.
func cost_at(point: Vector2) -> float:
	return _tile_cost(tile_of(point))


## The cheapest path from `from` to the centre of the tile `to` is on: `from` exactly as given, then the centre of every
## tile it enters. It goes around the tiles of `obstacles`; one on the tile of `from` is ignored, so the party can walk
## away from an object it stands on. Empty when unreachable: an end off the map, on impassable terrain or on an
## obstacle, or no way through. On the tile it stands on: just its centre, after `from` when that is off the centre.
func find_path(from: Vector2, to: Vector2, obstacles: PackedVector2Array) -> PackedVector2Array:
	var start := tile_of(from)
	var end := tile_of(to)
	if _tile_cost(start) < 0.0 or _tile_cost(end) < 0.0:
		return PackedVector2Array()
	var marked: Array[int] = []
	for point in obstacles:
		var tile := tile_of(point)
		if tile == end and tile != start:
			return PackedVector2Array()
		if tile != start and _tile_cost(tile) > 0.0:
			marked.append(_index(tile))
	for index in marked:
		_astar.set_point_disabled(index, true)
	var tiles := _astar.get_id_path(_index(start), _index(end))
	for index in marked:
		_astar.set_point_disabled(index, false)
	if tiles.is_empty():
		return PackedVector2Array()
	var path := PackedVector2Array([from])
	if tiles.size() == 1 and from.distance_to(tile_centre(start)) > EPSILON:
		path.append(tile_centre(start))
	for i in range(1, tiles.size()):
		path.append(tile_centre(Vector2i(tiles[i] % map_size.x, tiles[i] / map_size.x)))
	return path


## Stamina a path costs. -1.0 when a segment crosses impassable terrain or leaves the map. 0 for fewer than two points.
func path_cost(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		var cost := segment_cost(path[i - 1], path[i])
		if cost < 0.0:
			return -1.0
		total += cost
	return total


## Stamina one straight segment costs: the steps inside each tile it crosses times that tile's cost.
## -1.0 when it crosses impassable terrain or leaves the map (touching a corner, CORNER_SLACK, costs nothing).
func segment_cost(a: Vector2, b: Vector2) -> float:
	var total := 0.0
	for piece in _pieces(a, b):
		if piece.y >= 0.0:
			total += piece.x * piece.y
		elif piece.x >= CORNER_SLACK:
			return -1.0
	return total


## The path cut at the last tile centre `budget` stamina reaches. The whole path when the budget pays for it; just the
## first point when it pays for no step or the path is impassable.
func whole_steps(path: PackedVector2Array, budget: float) -> PackedVector2Array:
	var spent := 0.0
	for i in range(1, path.size()):
		var cost := segment_cost(path[i - 1], path[i])
		spent += cost
		if cost < 0.0 or spent > budget + EPSILON:
			return path.slice(0, i)
	return path


## The path cut exactly where `budget` stamina is used up, also between two tiles (an enemy group on its way).
func cut_path(path: PackedVector2Array, budget: float) -> PackedVector2Array:
	var result := whole_steps(path, budget)
	if result.is_empty() or result.size() == path.size():
		return result
	var a := path[result.size() - 1]
	var b := path[result.size()]
	var left := budget - path_cost(result)
	var length := steps_between(a, b)
	if segment_cost(a, b) < 0.0 or length < EPSILON:
		return result
	var walked := 0.0
	for piece in _pieces(a, b):
		var cost := piece.x * maxf(piece.y, 0.0)
		if cost > left:
			walked += left / piece.y
			break
		left -= cost
		walked += piece.x
	if walked > EPSILON:
		result.append(a.lerp(b, minf(walked / length, 1.0)))
	return result


## Where a path first has a point (after its first one) in an enemy zone (a circle of rules.enemy_zone_radius around each
## centre): {"index": index into zone_centres or -1, "path": the path up to and including that point (the whole
## path when no zone is entered)}. A zone that already holds the path's first point is ignored, so the party
## can walk out of one. When two zones hold the same point the nearer one counts.
func stop_at_zone(path: PackedVector2Array, zone_centres: PackedVector2Array, rules: RulesConfig) -> Dictionary:
	for i in range(1, path.size()):
		var nearest := -1
		for z in zone_centres.size():
			var distance := path[i].distance_to(zone_centres[z])
			if distance <= rules.enemy_zone_radius and path[0].distance_to(zone_centres[z]) > rules.enemy_zone_radius \
					and (nearest == -1 or distance < path[i].distance_to(zone_centres[nearest])):
				nearest = z
		if nearest != -1:
			return {"index": nearest, "path": path.slice(0, i + 1)}
	return {"index": -1, "path": path}


## The path cut exactly where it first comes within `radius` of `centre` (an enemy group walking up to the party).
func cut_at_circle(path: PackedVector2Array, centre: Vector2, radius: float) -> PackedVector2Array:
	for i in path.size():
		var t := 0.0 if i == 0 and path[0].distance_to(centre) <= radius else -1.0
		if i > 0:
			t = _circle_entry(path[i - 1], path[i], centre, radius)
		if t >= 0.0:
			var result := path.slice(0, i)
			result.append(path[0] if i == 0 else path[i - 1].lerp(path[i], t))
			return result
	return path


## Stamina for a new day: base + horse + per_mov * clamp(slowest MOV - pivot, -clamp, clamp)
## (10 + 5 + 1 * clamp(MOV - 4, -2, 2)). The slowest MOV is the lowest base MOV among the army's creature
## stacks (champions and army upgrades do not count); with no creature stacks the MOV term is 0. The commander's passives
## (Long March) come on top.
static func daily_stamina(army: Army, rules: RulesConfig, commander: CommanderState = null) -> int:
	return stamina_for_slowest_mov(army.get_slowest_mov() if army != null else -1, rules) \
		+ (commander.get_passive_bonus(Ids.PASSIVE_STAMINA) if commander != null else 0)


## The daily stamina formula for a known slowest MOV (-1 = no creature stacks, MOV term 0).
static func stamina_for_slowest_mov(slowest_mov: int, rules: RulesConfig) -> int:
	var mov_term := 0
	if slowest_mov >= 0:
		mov_term = clampi(slowest_mov - rules.stamina_mov_pivot, -rules.stamina_mov_clamp, rules.stamina_mov_clamp)
	return rules.stamina_base + rules.stamina_horse + rules.stamina_per_mov * mov_term


func _index(tile: Vector2i) -> int:
	return tile.y * map_size.x + tile.x


func _tile_cost(tile: Vector2i) -> float:
	if tile.x < 0 or tile.y < 0 or tile.x >= map_size.x or tile.y >= map_size.y:
		return -1.0
	return _costs[_index(tile)]


## The segment split at tile edges, in order: one Vector2(steps, cost per step; -1 impassable) per tile it passes through.
## Meant for the ways of find_path; of a tile that a longer line only clips at a corner nothing may be seen.
func _pieces(a: Vector2, b: Vector2) -> Array[Vector2]:
	var length := steps_between(a, b)
	if length < EPSILON:
		return []
	var from := tile_of(a)
	var to := tile_of(b)
	if from == to:
		return [Vector2(length, _tile_cost(from))]
	if Hex.distance(from, to) > 1:
		var middle := (a + b) * 0.5
		var pieces := _pieces(a, middle)
		pieces.append_array(_pieces(middle, b))
		return pieces
	# Two neighbours: the edge between them is as far from one centre as from the other.
	var start := _unsquashed(a)
	var between := (Hex.center(from) + Hex.center(to)) * 0.5
	var across := Hex.center(to) - Hex.center(from)
	var t := clampf((between - start).dot(across) / (_unsquashed(b) - start).dot(across), 0.0, 1.0)
	return [Vector2(length * t, _tile_cost(from)), Vector2(length * (1.0 - t), _tile_cost(to))]


## The first point of a path that is within `radius` of `centre`; Vector2.INF when it never comes that close or starts there.
func entry_point(path: PackedVector2Array, centre: Vector2, radius: float) -> Vector2:
	if path.is_empty() or path[0].distance_to(centre) <= radius:
		return Vector2.INF
	for i in range(1, path.size()):
		var t := _circle_entry(path[i - 1], path[i], centre, radius)
		if t >= 0.0:
			return path[i - 1].lerp(path[i], t)
	return Vector2.INF


## Parameter t in 0..1 where segment a-b first comes within `radius` of `centre`, or -1.
func _circle_entry(a: Vector2, b: Vector2, centre: Vector2, radius: float) -> float:
	if a.distance_to(centre) <= radius:
		return 0.0
	var d := b - a
	var f := a - centre
	var qa := d.dot(d)
	if qa < EPSILON * EPSILON:
		return -1.0
	var qb := 2.0 * f.dot(d)
	var qc := f.dot(f) - radius * radius
	var disc := qb * qb - 4.0 * qa * qc
	if disc < 0.0:
		return -1.0
	var t := (-qb - sqrt(disc)) / (2.0 * qa)
	return t if t >= 0.0 and t <= 1.0 else -1.0


## One point per passable tile, joined to its neighbours. The points lie on regular hexes, where all neighbours are 1 apart, and
## a step is weighted with the tile it enters: over a whole path that is cheapest exactly when the halves of path_cost are.
func _build_astar() -> AStar2D:
	var cheapest := INF # weights of at least 1 keep the straight distance a lower bound
	for cost in _costs:
		if cost > 0.0:
			cheapest = minf(cheapest, cost)
	var astar := AStar2D.new()
	astar.reserve_space(maxi(_costs.size(), 1))
	for index in _costs.size():
		if _costs[index] > 0.0:
			astar.add_point(index, Hex.center(Vector2i(index % map_size.x, index / map_size.x)), _costs[index] / cheapest)
	for index in astar.get_point_ids():
		var tile := Vector2i(index % map_size.x, index / map_size.x)
		for step: Vector2i in (Hex.STEPS[tile.y & 1] as Array).slice(0, 3): # the other three come from the other side
			if _tile_cost(tile + step) > 0.0:
				astar.connect_points(index, _index(tile + step))
	return astar
