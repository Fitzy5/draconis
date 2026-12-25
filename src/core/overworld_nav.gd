class_name OverworldNav
extends RefCounted
## Free movement on the overworld (ROADMAP 4b.4.10). Positions are floats in world units (1 unit = one
## old tile; tile (x, y) covers x..x+1, y..y+1); terrain stays a grid underneath and works as a cost field.
##   move cost = sum over the path of (segment length * terrain cost)   (road 0.75, grass 1, forest 2, swamp 3)
##   terrain without a cost in RulesConfig.move_costs (water, mountain) is impassable
## Paths: A* in 8 directions on a nav grid of `nav_cells_per_unit` cells per unit (2 [PLACEHOLDER]), then
## smoothed by string pulling: a run of points is replaced by one straight segment whenever that segment
## crosses no impassable terrain or obstacle and costs no more than the run it replaces. So a path over open
## grass is one straight line in any direction, and a path never gets dearer by being smoothed.
## Map objects are circles of `object_radius` that paths go around (the caller leaves the target out).
## Enemy groups have a zone of `enemy_zone_radius`: a path that enters it stops there.
## Built and owned by OverworldState (not saved: rebuilt from the map).
## Nothing a caller can see changes after setup.

const EPSILON := 0.000001
## A segment this short inside impassable terrain is a touched corner, not a crossing. Paths often run exactly through
## tile corners, and points are 32-bit: cutting such a path moves its line by up to about 0.00001.
const CORNER_SLACK := 0.001

## Smoothing looks this many units ahead along a path for a straight line, and at the very end of it. Trying every point up
## to the end made long paths slow, and lines this long are rare: something always stands in the way.
const MAX_STRAIGHT := 40

const PROBES: Array[float] = [0.5, 0.25, 0.75] ## Where a line is tried first, as shares of its length.

var map_size := Vector2i.ZERO
var cells_per_unit: int = 0
var object_radius: float = 0.0
var _costs := PackedFloat32Array() ## Per tile (y * width + x): cost per unit of distance, -1 impassable.
var _astar: AStarGrid2D ## The search grid of the bare terrain. find_path marks its obstacles in it and clears them again.
var _min_cost: float = 1.0 ## Cheapest passable terrain, so the A* weights are >= 1 (admissible heuristic).


## Builds the cost field from the terrain tiles: each tile costs rules.move_costs[terrain], or is impassable
## when its terrain has no cost. False (and an error) on a terrain id that is not in Ids.TERRAINS, a missing
## tile, a size below 1x1 or bad nav numbers.
func setup(new_map_size: Vector2i, terrain: Dictionary[Vector2i, StringName], rules: RulesConfig) -> bool:
	if rules == null or new_map_size.x < 1 or new_map_size.y < 1:
		push_error("OverworldNav.setup: needs rules and a map of at least 1x1 (got %s)" % new_map_size)
		return false
	if rules.nav_cells_per_unit < 1 or rules.object_radius <= 0.0:
		push_error("OverworldNav.setup: nav_cells_per_unit must be at least 1 and object_radius above 0")
		return false
	var costs := PackedFloat32Array()
	costs.resize(new_map_size.x * new_map_size.y)
	var min_cost := INF
	for y in new_map_size.y:
		for x in new_map_size.x:
			var tile := Vector2i(x, y)
			if not terrain.has(tile) or not Ids.TERRAINS.has(terrain[tile]):
				push_error("OverworldNav.setup: tile %s has no known terrain" % tile)
				return false
			var cost: float = rules.move_costs.get(terrain[tile], -1.0)
			costs[y * new_map_size.x + x] = cost if cost > 0.0 else -1.0
			if cost > 0.0:
				min_cost = minf(min_cost, cost)
	map_size = new_map_size
	cells_per_unit = rules.nav_cells_per_unit
	object_radius = rules.object_radius
	_costs = costs
	_min_cost = min_cost if min_cost < INF else 1.0
	_astar = _build_astar()
	return true


## Cost per unit of distance at a point; -1.0 where impassable or off the map.
func cost_at(point: Vector2) -> float:
	return _tile_cost(Vector2i(floori(point.x), floori(point.y)))


## Smoothed any-angle path from `from` to `to` (both included, exactly as given), around `obstacles` (circle
## centres of radius object_radius). An obstacle whose circle holds `from` is ignored, so the party can walk
## away from an object it stands on. Empty when unreachable: an end off the map, on impassable terrain or
## inside an obstacle, or no way through. The path from a point to itself is just that point.
func find_path(from: Vector2, to: Vector2, obstacles: PackedVector2Array) -> PackedVector2Array:
	if cost_at(from) < 0.0 or cost_at(to) < 0.0:
		return PackedVector2Array()
	var circles := PackedVector2Array()
	for centre in obstacles:
		if centre.distance_to(from) >= object_radius:
			circles.append(centre)
	for centre in circles:
		if centre.distance_to(to) < object_radius:
			return PackedVector2Array()
	if from.distance_to(to) < EPSILON:
		return PackedVector2Array([from])
	var start_cell := _cell_of(from)
	var end_cell := _cell_of(to)
	var marked := _cells_near(circles)
	for cell in marked:
		_astar.set_point_solid(cell, true)
	for cell in [start_cell, end_cell]: # free of terrain (checked above); may be near an obstacle
		_astar.set_point_solid(cell, false)
	for cell in marked: # an end in the corner of an obstacle's cells: open the ones beside it that it can walk to
		for point: Vector2 in [from, to]:
			var step := (cell - _cell_of(point)).abs()
			if step.x + step.y == 1 and _circles_clear(point, _cell_centre(cell), circles):
				_astar.set_point_solid(cell, false)
	var cells := _astar.get_id_path(start_cell, end_cell)
	for cell in marked:
		_astar.set_point_solid(cell, false)
	if cells.is_empty():
		return PackedVector2Array()
	var raw := PackedVector2Array([from])
	for cell in cells:
		raw.append(_cell_centre(cell))
	raw.append(to)
	return _smooth(raw, circles)


## Stamina a path costs: each segment's length times the terrain cost along it (split at tile edges).
## -1.0 when a segment crosses impassable terrain or leaves the map. 0 for fewer than two points.
func path_cost(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		var cost := segment_cost(path[i - 1], path[i])
		if cost < 0.0:
			return -1.0
		total += cost
	return total


## Stamina one straight segment costs: the length inside each tile it crosses times that tile's cost.
## -1.0 when it crosses impassable terrain or leaves the map (touching a corner, CORNER_SLACK, costs nothing).
func segment_cost(a: Vector2, b: Vector2) -> float:
	# The same pieces as _pieces(), without building the list: path smoothing asks for thousands of segments.
	var length := a.distance_to(b)
	if length < EPSILON:
		return 0.0
	var delta := b - a
	var step_x := signf(delta.x) if absf(delta.x) >= EPSILON else 0.0
	var step_y := signf(delta.y) if absf(delta.y) >= EPSILON else 0.0
	var line_x := floorf(a.x) + 1.0 if step_x > 0.0 else ceilf(a.x) - 1.0 # the next tile edges ahead
	var line_y := floorf(a.y) + 1.0 if step_y > 0.0 else ceilf(a.y) - 1.0
	var total := 0.0
	var t := 0.0
	while t < 1.0:
		var t_x := (line_x - a.x) / delta.x if step_x != 0.0 else INF
		var t_y := (line_y - a.y) / delta.y if step_y != 0.0 else INF
		var t_next := minf(minf(t_x, t_y), 1.0)
		if (t_next - t) * length >= EPSILON:
			var cost := cost_at(a.lerp(b, (t_next + t) * 0.5))
			if cost >= 0.0:
				total += (t_next - t) * length * cost
			elif (t_next - t) * length >= CORNER_SLACK:
				return -1.0
		if t_x <= t_next:
			line_x += step_x
		if t_y <= t_next:
			line_y += step_y
		t = t_next
	return total


## True when a segment crosses nothing impassable and segment_cost() is at most `limit`. Gives up as soon as the rest of the
## way could not bring it under the limit even on the cheapest ground: smoothing tries far more segments than it keeps.
func _costs_at_most(a: Vector2, b: Vector2, limit: float) -> bool:
	var length := a.distance_to(b)
	if length < EPSILON:
		return limit >= 0.0
	# What may be spent over the cheapest price of the whole segment. Dearer ground uses it up.
	var spare := limit - length * _min_cost
	if spare < 0.0:
		return false
	for t: float in PROBES:
		var probe := a.lerp(b, t)
		var inside := (probe - probe.floor() - Vector2(0.5, 0.5)).abs()
		if maxf(inside.x, inside.y) < 0.5 - CORNER_SLACK and _costs[int(probe.y) * map_size.x + int(probe.x)] < 0.0:
			return false # through a mountain or water (not only its corner), found without walking there
	# The same walk from tile to tile as in segment_cost(), with the tile's index kept in step instead of looked up.
	var delta := b - a
	var step_x := signf(delta.x) if absf(delta.x) >= EPSILON else 0.0
	var step_y := signf(delta.y) if absf(delta.y) >= EPSILON else 0.0
	var gap_x := absf(length / delta.x) if step_x != 0.0 else INF # length walked from one tile edge to the next
	var gap_y := absf(length / delta.y) if step_y != 0.0 else INF
	var next_x := INF
	var next_y := INF
	if step_x != 0.0:
		next_x = ((floorf(a.x) + 1.0 if step_x > 0.0 else ceilf(a.x) - 1.0) - a.x) / delta.x * length
	if step_y != 0.0:
		next_y = ((floorf(a.y) + 1.0 if step_y > 0.0 else ceilf(a.y) - 1.0) - a.y) / delta.y * length
	var first := a + delta * (minf(minf(next_x, next_y), length) * 0.5 / length) # inside the first tile
	var index := floori(first.y) * map_size.x + floori(first.x)
	var index_step_y := int(step_y) * map_size.x
	var walked := 0.0
	while walked < length:
		var next := minf(minf(next_x, next_y), length)
		var piece := next - walked
		if piece >= EPSILON:
			var cost := _costs[index]
			if cost >= 0.0:
				spare -= piece * (cost - _min_cost)
				if spare < 0.0:
					return false
			elif piece >= CORNER_SLACK:
				return false
			else:
				spare += piece * _min_cost # a touched corner costs nothing
		if next_x <= next:
			next_x += gap_x
			index += int(step_x)
		if next_y <= next:
			next_y += gap_y
			index += index_step_y
		walked = next
	return true


## The path cut at the last point `budget` stamina reaches (a point inside a segment if needed). The whole
## path when the budget pays for it; just the first point when the budget is 0 or the path is impassable.
func cut_path(path: PackedVector2Array, budget: float) -> PackedVector2Array:
	if path.is_empty():
		return PackedVector2Array()
	var result := PackedVector2Array([path[0]])
	var left := budget
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var cost := segment_cost(a, b)
		if cost < 0.0:
			return result
		if cost <= left + EPSILON:
			result.append(b)
			left -= cost
			continue
		# Walk the segment tile by tile until the budget runs out inside one tile.
		var length := a.distance_to(b)
		var walked := 0.0
		for piece in _pieces(a, b):
			var piece_cost := piece.x * piece.y
			if piece_cost <= left:
				left -= piece_cost
				walked += piece.x
			else: # so piece.y is above 0
				walked += left / piece.y
				break
		if walked > EPSILON:
			result.append(a.lerp(b, minf(walked / length, 1.0)))
		return result
	return result


## Where a path first enters an enemy zone (a circle of rules.enemy_zone_radius around each centre):
## {"index": index into zone_centres or -1, "path": the path up to and including the entry point (the whole
## path when no zone is entered)}. A zone that already holds the path's first point is ignored, so the party
## can walk out of one. When two zones are entered at the same point the lower index wins.
func stop_at_zone(path: PackedVector2Array, zone_centres: PackedVector2Array, rules: RulesConfig) -> Dictionary:
	var radius := rules.enemy_zone_radius
	if path.is_empty():
		return {"index": -1, "path": PackedVector2Array()}
	var active: Array[int] = []
	for z in zone_centres.size():
		if path[0].distance_to(zone_centres[z]) > radius:
			active.append(z)
	var result := PackedVector2Array([path[0]])
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var best_t := INF
		var best_zone := -1
		for z in active:
			var t := _circle_entry(a, b, zone_centres[z], radius)
			if t >= 0.0 and t < best_t - EPSILON:
				best_t = t
				best_zone = z
		if best_zone != -1:
			result.append(a.lerp(b, best_t))
			return {"index": best_zone, "path": result}
		result.append(b)
	return {"index": -1, "path": result}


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


func _tile_cost(tile: Vector2i) -> float:
	if tile.x < 0 or tile.y < 0 or tile.x >= map_size.x or tile.y >= map_size.y:
		return -1.0
	return _costs[tile.y * map_size.x + tile.x]


## The segment split at tile edges: one Vector2(length, cost per unit) per tile it passes through, in order.
func _pieces(a: Vector2, b: Vector2) -> Array[Vector2]:
	var pieces: Array[Vector2] = []
	var length := a.distance_to(b)
	if length < EPSILON:
		return pieces
	var ts: Array[float] = [0.0, 1.0]
	var delta := b - a
	for axis in 2:
		var lo := minf(a[axis], b[axis])
		var hi := maxf(a[axis], b[axis])
		if absf(delta[axis]) < EPSILON:
			continue
		for line in range(ceili(lo), floori(hi) + 1):
			var t := (float(line) - a[axis]) / delta[axis]
			if t > 0.0 and t < 1.0:
				ts.append(t)
	ts.sort()
	for i in range(1, ts.size()):
		var span := ts[i] - ts[i - 1]
		if span * length < EPSILON:
			continue
		var mid := a.lerp(b, (ts[i] + ts[i - 1]) * 0.5)
		pieces.append(Vector2(span * length, maxf(cost_at(mid), 0.0))) # below 0 only for a touched corner
	return pieces


func _circles_clear(a: Vector2, b: Vector2, circles: PackedVector2Array) -> bool:
	for centre in circles:
		if Geometry2D.get_closest_point_to_segment(centre, a, b).distance_to(centre) < object_radius:
			return false
	return true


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


## A* grid: one cell per 1 / cells_per_unit, weight = tile cost / cheapest cost (so >= 1 and the Euclidean
## heuristic stays admissible). Solid: impassable tiles.
func _build_astar() -> AStarGrid2D:
	var astar := AStarGrid2D.new()
	astar.region = Rect2i(0, 0, map_size.x * cells_per_unit, map_size.y * cells_per_unit)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	astar.update()
	for cy in astar.region.size.y:
		for cx in astar.region.size.x:
			var cell := Vector2i(cx, cy)
			var cost := _tile_cost(Vector2i(cx / cells_per_unit, cy / cells_per_unit))
			if cost < 0.0:
				astar.set_point_solid(cell, true)
			else:
				astar.set_point_weight_scale(cell, cost / _min_cost)
	return astar


## The free cells whose centre is within object_radius plus half a cell of an obstacle, so that a step between two other
## cell centres never touches an obstacle circle.
func _cells_near(circles: PackedVector2Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var clearance := object_radius + 0.5 / cells_per_unit
	for circle in circles:
		var first := _cell_of(circle - Vector2.ONE * clearance)
		var last := _cell_of(circle + Vector2.ONE * clearance)
		for cy in range(first.y, last.y + 1):
			for cx in range(first.x, last.x + 1):
				var cell := Vector2i(cx, cy)
				if _cell_centre(cell).distance_to(circle) < clearance and not _astar.is_point_solid(cell):
					cells.append(cell)
	return cells


func _cell_of(point: Vector2) -> Vector2i:
	var last := map_size * cells_per_unit - Vector2i.ONE
	return Vector2i(clampi(floori(point.x * cells_per_unit), 0, last.x),
		clampi(floori(point.y * cells_per_unit), 0, last.y))


func _cell_centre(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) / cells_per_unit


## String pulling: from each kept point, jump to the furthest later point whose straight segment is clear and
## costs no more than the raw points between them. Neighbouring raw points are always kept as a fallback.
func _smooth(raw: PackedVector2Array, circles: PackedVector2Array) -> PackedVector2Array:
	var run_cost := PackedFloat64Array([0.0]) # cost of the raw path from raw[0] to raw[i]
	for i in range(1, raw.size()):
		run_cost.append(run_cost[i - 1] + maxf(segment_cost(raw[i - 1], raw[i]), 0.0))
	var result := PackedVector2Array([raw[0]])
	var i := 0
	var last := raw.size() - 1
	var reach := MAX_STRAIGHT * cells_per_unit
	while i < last:
		var next := i + 1
		var ahead := range(mini(last, i + reach), i + 1, -1)
		if i + reach < last:
			ahead.push_front(last) # straight to the end, however far: open ground stays one line
		for j: int in ahead:
			var limit := run_cost[j] - run_cost[i] + EPSILON
			if _costs_at_most(raw[i], raw[j], limit) and _circles_clear(raw[i], raw[j], circles):
				next = j
				break
		if raw[next].distance_to(result[result.size() - 1]) > EPSILON:
			result.append(raw[next])
		i = next
	return result
