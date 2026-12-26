class_name EnemyMarch
extends RefCounted
## One enemy group on the map that notices the party, chases it and goes home again (ROADMAP 4j.2). OverworldState keeps
## one for each enemy_group and moves it on while the party walks and on End Day.
##   AT_HOME    it stands on its home point; its meter fills and falls (NoticeMeter). At notice_chase_at it starts to chase.
##   CHASING    it walks to the party by the cheapest way and pays movement points for the terrain like the party pays
##              stamina. For each stamina point the party spends it walks up to its slowest Speed / march_mov_pivot, less the faster
##              the commander is (stamina_normal_speed / the commander's Speed).
##              While the party walks away from it its meter fills slowly (notice_fleeing_factor): it has to catch them.
##   GOING_HOME it gave up: the party is march_lose_distance away, it is march_home_distance from home, its points are used
##              up or there is no way. It notices nothing, its meter empties and the way home costs no points.
## Guards of passes ("guard" on the map object) notice the party but never leave their place.
## When a battle starts is up to OverworldState. Numbers come from RulesConfig.

enum Mode { AT_HOME, CHASING, GOING_HOME }

const MAP := Ids.ARENA_OVERWORLD
const FULL_POINTS := -1.0 ## `points` of a group that has not walked today.
const _EPSILON := 0.0001
const _REPATH_DISTANCE := 1.0 ## A new way is looked for once the party is this far from where the last one led.
const _NIGHT_STEP := 0.5 ## Movement points per step of a chase on End Day.


## What the groups react to: the player's army on the walk. GameState.get_march_party makes it.
class Party:
	extends RefCounted
	var stealth: float = 0.0 ## Army.get_stealth on the map.
	var speed: int = 0 ## The commander's; CommanderState.get_speed.
	var units: DataCatalog ## Unit types, for the speed of the groups.
	var rules: RulesConfig


var home := Vector2.ZERO ## Where the group stands in the map file.
var pos := Vector2.ZERO ## Where it is now.
var is_guard := false
var mode := Mode.AT_HOME
var meter := NoticeMeter.new()
var points: float = FULL_POINTS ## Movement points left today. Read it with get_points.
var killed: Dictionary[StringName, int] = {} ## Creatures the player's strikes have killed so far, by unit id.
var _gap := INF ## Distance to the party after the last step. Not saved.
var _path := PackedVector2Array() ## The way it is on, from `pos`. Not saved: it is found again.


static func create(home_pos: Vector2, guard: bool) -> EnemyMarch:
	var march := EnemyMarch.new()
	march.home = home_pos
	march.pos = home_pos
	march.is_guard = guard
	return march


## Lowest base Speed among the creatures of a group.
static func slowest_mov(enemy_ids: Array[StringName], units: DataCatalog) -> int:
	var slowest := -1
	for enemy_id in enemy_ids:
		var mov := (units.get_by_id(enemy_id) as UnitTypeData).mov
		if slowest < 0 or mov < slowest:
			slowest = mov
	return slowest


## Movement points of a group for a full day: base + per_mov * clamp(slowest Speed - pivot, -clamp, clamp).
static func full_points(group_mov: int, rules: RulesConfig) -> float:
	return rules.march_points_base + rules.march_points_per_mov * clampi(group_mov - rules.march_mov_pivot,
		-rules.march_mov_clamp, rules.march_mov_clamp)


func get_points(group_mov: int, rules: RulesConfig) -> float:
	return full_points(group_mov, rules) if points == FULL_POINTS else points


## True when anything differs from a group nobody has met yet, so a save has to keep it.
func has_changed() -> bool:
	return pos != home or mode != Mode.AT_HOME or meter.value > 0.0 or points != FULL_POINTS or not killed.is_empty()


## Moves the group on while the party walks `walked` units to `party_pos` and spends `spent` stamina.
## `obstacles`: centres of the map objects to walk around.
func advance(walked: float, spent: float, party_pos: Vector2, is_sneaking: bool, group_mov: int, party: Party,
		nav: OverworldNav, obstacles: PackedVector2Array) -> void:
	var is_fleeing := mode == Mode.CHASING and pos.distance_to(party_pos) > _gap
	meter.advance(walked * (party.rules.notice_fleeing_factor if is_fleeing else 1.0), pos.distance_to(party_pos), party.stealth,
		is_sneaking, MAP, party.rules, mode != Mode.GOING_HOME)
	if mode == Mode.AT_HOME and _wants_to_chase(party_pos, group_mov, party.rules):
		mode = Mode.CHASING
		_path.clear()
	var pace := float(group_mov) / party.rules.march_mov_pivot * party.rules.stamina_normal_speed / maxi(1, party.speed)
	var budget := spent * pace
	if mode == Mode.CHASING:
		_chase(budget, party_pos, group_mov, party.rules, nav, obstacles)
	elif mode == Mode.GOING_HOME:
		_go_home(budget, nav, obstacles)
	_gap = pos.distance_to(party_pos)


## End Day, before the new day: a chasing group walks on with the points it has left, until it reaches the party or gives up.
func chase_at_night(party_pos: Vector2, group_mov: int, party: Party, nav: OverworldNav, obstacles: PackedVector2Array) -> void:
	while mode == Mode.CHASING and not is_touching(party_pos, party.rules):
		_chase(_NIGHT_STEP, party_pos, group_mov, party.rules, nav, obstacles)


## The new day: full points, and a group on its way home is there.
func start_day() -> void:
	points = FULL_POINTS
	if mode == Mode.GOING_HOME:
		meter.value = 0.0
		_arrive_home()


## The party is inside the group's zone.
func is_touching(party_pos: Vector2, rules: RulesConfig) -> bool:
	return pos.distance_to(party_pos) <= rules.enemy_zone_radius + 0.001


func _wants_to_chase(party_pos: Vector2, group_mov: int, rules: RulesConfig) -> bool:
	return not is_guard and meter.is_alarmed(rules) and get_points(group_mov, rules) > _EPSILON \
		and pos.distance_to(party_pos) < rules.march_lose_distance


func _chase(budget: float, party_pos: Vector2, group_mov: int, rules: RulesConfig, nav: OverworldNav,
		obstacles: PackedVector2Array) -> void:
	if is_touching(party_pos, rules):
		return
	points = get_points(group_mov, rules)
	if pos.distance_to(party_pos) >= rules.march_lose_distance:
		_give_up()
		return
	if _path.size() < 2 or _path[-1].distance_to(party_pos) >= _REPATH_DISTANCE:
		_path = _find_way(party_pos, nav, obstacles)
	var route := nav.cut_at_circle(_path, party_pos, rules.enemy_zone_radius)
	var cost := _walk(nav.cut_path(route, minf(budget, points)), nav)
	points = maxf(0.0, points - cost)
	if is_touching(party_pos, rules):
		return
	if points <= _EPSILON or pos.distance_to(home) >= rules.march_home_distance or (cost <= 0.0 and budget > 0.0):
		_give_up()


func _go_home(budget: float, nav: OverworldNav, obstacles: PackedVector2Array) -> void:
	if _path.size() < 2:
		_path = _find_way(home, nav, obstacles)
	var cost := _walk(nav.cut_path(_path, budget), nav)
	if pos.distance_to(home) <= _EPSILON or (cost <= 0.0 and budget > 0.0): # there, or nothing leads there
		_arrive_home()


func _give_up() -> void:
	mode = Mode.GOING_HOME
	_path.clear()


func _arrive_home() -> void:
	mode = Mode.AT_HOME
	pos = home
	_path.clear()


## Walks a part of `_path` that starts at its first point. Returns what it cost.
func _walk(part: PackedVector2Array, nav: OverworldNav) -> float:
	if part.size() < 2:
		return 0.0
	pos = part[-1]
	var rest := PackedVector2Array([pos])
	for i in range(part.size() - 1, _path.size()):
		if _path[i].distance_to(rest[-1]) > _EPSILON:
			rest.append(_path[i])
	_path = rest
	return maxf(0.0, nav.path_cost(part))


## The cheapest way to a point. An object that stands there (the party on a base) is no obstacle.
func _find_way(target: Vector2, nav: OverworldNav, obstacles: PackedVector2Array) -> PackedVector2Array:
	var around := PackedVector2Array()
	for centre in obstacles:
		if OverworldNav.tile_of(centre) != OverworldNav.tile_of(target):
			around.append(centre)
	return nav.find_path(pos, target, around)
