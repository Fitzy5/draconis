class_name EnemyWatch
extends RefCounted
## One group of enemies in a dungeon that looks out for the player, chases them and goes back (ROADMAP 4j.1). It runs in
## real time: DungeonView moves every group on with advance() while the player can walk. EnemyMarch is the same for the map.
##   ON_ROUND   it walks its round ("round" in the layout), or stands and looks another way every few seconds. Once it
##              sees the player it stops and looks at them.
##   CHASING    from notice_chase_at on it walks to where it last saw the player. After watch_lose_seconds without
##              seeing them it goes back.
##   GOING_BACK it walks home, and still notices the player on the way.
## A boss notices the player but never leaves its place, like the guards of passes on the map.
## It sees what is within notice_range, inside watch_view_angle in front of it, and not behind a wall or a closed door.
## A full meter, or the player inside the group's radius, starts the battle; that is up to DungeonView.
## Positions are on the floor, in metres; yaw is as in DungeonData (0 looks north). Numbers come from RulesConfig.
## Not saved: after a load and after a battle every group is back at home and has noticed nothing. Its losses are kept
## (DungeonState.killed).

enum Mode { ON_ROUND, CHASING, GOING_BACK }

const ARENA := Ids.ARENA_DUNGEON
const BODY_WIDTH := 1.0 ## Room the group needs to walk straight, so that it does not cut corners.
const _NEAR := 0.05

var home := Vector3.ZERO
var pos := Vector3.ZERO
var yaw := 0.0
var mode := Mode.ON_ROUND
var meter := NoticeMeter.new()
var is_guard := false ## A boss: it stays where it is.
var is_walking := false ## In the last advance(), for its figures.
var spread := 0.0 ## Metres from the middle of the group to its figures.
var _layout: DungeonData
var _round: Array[Vector3] = [] ## Home first. Only home = it stands.
var _next := 0
var _looks: Array[float] = [] ## The yaws a standing group turns to in order: the sides that are open.
var _look_for := 0.0 ## Seconds it has looked this way.
var _last_seen := Vector3.ZERO
var _unseen_for := 0.0
var _staggered := 0.0 ## Seconds left in which a hit keeps it on the spot.
var _path: Array[Vector2i] = []


static func create(encounter: Dictionary, layout: DungeonData) -> EnemyWatch:
	var watch := EnemyWatch.new()
	watch._layout = layout
	watch.home = layout.cell_to_world(encounter["cell"])
	watch.pos = watch.home
	watch.is_guard = encounter.has("boss")
	watch.spread = figure_spread((encounter["enemies"] as Array).size(), encounter["radius"])
	watch._round.append(watch.home)
	for cell: Vector2i in encounter.get("round", []):
		watch._round.append(layout.cell_to_world(cell))
	for side: String in DungeonData.FACING_STEP:
		if not layout.is_wall(encounter["cell"] + DungeonData.FACING_STEP[side]):
			watch._looks.append(DungeonData.FACING_YAW[side])
	watch.yaw = _yaw_to(watch._round[1] - watch.home) if watch._round.size() > 1 else watch._looks[0]
	return watch


## How far from its middle the figures of a group stand.
static func figure_spread(figures: int, radius: float) -> float:
	return minf(radius * 0.6, 0.45 * figures) if figures > 1 else 0.0


## Moves the group on by `delta` seconds. `closed`: the cells of doors that are shut (DungeonState.get_closed_cells).
func advance(delta: float, player: Vector3, stealth: float, is_sneaking: bool, closed: Array[Vector2i], rules: RulesConfig) -> void:
	is_walking = false
	var is_seen := sees(player, closed, rules)
	meter.advance(delta, _flat(player - pos).length(), stealth, is_sneaking, ARENA, rules, is_seen)
	_staggered = maxf(0.0, _staggered - delta)
	_unseen_for = 0.0 if is_seen else _unseen_for + delta
	if is_seen:
		_last_seen = _flat(player)
		if meter.is_alarmed(rules) and not is_guard:
			mode = Mode.CHASING
	if mode == Mode.CHASING and _unseen_for >= rules.watch_lose_seconds:
		mode = Mode.GOING_BACK
	if _staggered > 0.0 or (is_seen and mode == Mode.ON_ROUND):
		_turn_to(_yaw_to(_last_seen - pos), delta, rules)
	elif mode == Mode.CHASING:
		_walk_to(_last_seen, rules.watch_chase_speed * delta, delta, closed, rules)
	elif mode == Mode.GOING_BACK:
		if _walk_to(home, rules.watch_walk_speed * delta, delta, closed, rules):
			mode = Mode.ON_ROUND
			_next = 0
	else:
		_do_round(delta, closed, rules)


## True when the group can see somebody standing there.
func sees(player: Vector3, closed: Array[Vector2i], rules: RulesConfig) -> bool:
	return _flat(player - pos).length() <= rules.notice_range[ARENA] \
		and _is_in_front(yaw, player - pos, rules.watch_view_angle) and _layout.is_line_clear(pos, player, closed)


## True when a sword swung by a player who stands there and looks along `player_yaw` hits somebody of the group.
func is_in_reach(player: Vector3, player_yaw: float, closed: Array[Vector2i], rules: RulesConfig) -> bool:
	return _flat(player - pos).length() - spread <= rules.strike_reach \
		and _is_in_front(player_yaw, pos - player, rules.strike_angle) and _layout.is_line_clear(player, pos, closed)


## The group was hit: it hears it, turns to the player and stays on the spot for a moment.
func take_hit(player: Vector3, rules: RulesConfig) -> void:
	meter.add_hit(rules)
	_last_seen = _flat(player)
	_unseen_for = 0.0
	_staggered = rules.strike_stagger


func _do_round(delta: float, closed: Array[Vector2i], rules: RulesConfig) -> void:
	if _round.size() > 1:
		if _walk_to(_round[_next], rules.watch_walk_speed * delta, delta, closed, rules):
			_next = (_next + 1) % _round.size()
		return
	_look_for += delta
	if _look_for >= rules.watch_look_seconds:
		_look_for = 0.0
		_next = (_next + 1) % _looks.size()
	_turn_to(_looks[_next], delta, rules)


## One step towards a point: straight when there is room, else from cell to cell. True once it is there.
func _walk_to(target: Vector3, step: float, delta: float, closed: Array[Vector2i], rules: RulesConfig) -> bool:
	var to := _find_waypoint(target, closed) - pos
	if to.length() > _NEAR:
		_turn_to(_yaw_to(to), delta, rules)
		pos += to.limit_length(step)
		is_walking = true
	return _flat(target - pos).length() <= _NEAR


func _find_waypoint(target: Vector3, closed: Array[Vector2i]) -> Vector3:
	var from := _layout.world_to_cell(pos)
	var goal := _layout.world_to_cell(target)
	var blocked := closed.duplicate()
	if not _layout.chest.is_empty():
		blocked.append(_layout.chest["cell"])
	if from == goal or _layout.is_line_clear(pos, target, blocked, BODY_WIDTH):
		return target
	if _path.is_empty() or _path[0] != from or _path[-1] != goal or _path.any(func(cell: Vector2i) -> bool: return blocked.has(cell)):
		_path = _layout.find_path(from, goal, blocked)
	if _path.is_empty():
		return pos # nothing leads there now
	for i in range(_path.size() - 1, 0, -1):
		if _layout.is_line_clear(pos, _layout.cell_to_world(_path[i]), blocked, BODY_WIDTH):
			return _layout.cell_to_world(_path[i])
	return _layout.cell_to_world(from) # too close to a corner: to the middle of its cell first


func _turn_to(new_yaw: float, delta: float, rules: RulesConfig) -> void:
	yaw = rotate_toward(yaw, new_yaw, deg_to_rad(rules.watch_turn_speed) * delta)


static func _is_in_front(look_yaw: float, to: Vector3, angle: float) -> bool:
	return _flat(to).is_zero_approx() or absf(angle_difference(look_yaw, _yaw_to(to))) <= deg_to_rad(angle) / 2.0


static func _yaw_to(to: Vector3) -> float:
	return atan2(-to.x, -to.z)


static func _flat(point: Vector3) -> Vector3:
	return Vector3(point.x, 0.0, point.z)
