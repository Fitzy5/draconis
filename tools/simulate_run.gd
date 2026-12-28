extends SceneTree
## Plays whole runs of the road to Veyra without a screen (M19-T1, M28-T11), to balance the numbers in data/. Every run
## uses the real rules and the real game data: walking and stamina, groups that notice and chase, days and daily gold,
## recruiting, the town, encounters, the 15 places, the sword in first person, XP and level-up offers, and every battle move by move with BattleAI on both sides. Not part of the game or of
## the tests.
##
##   godot --headless --path . -s tools/simulate_run.gd -- [options]
##     --seeds=200             how many runs
##     --first=1               seed of the first run (split a big batch over several processes with it)
##     --route=random          random (by seed), forest or marsh
##     --places=mix            mix (each place on its way with PLACE_CHANCE, by seed), all (every place, also those on the
##                             other route), or none
##     --class=commander       the commander (unit type id) it plays: commander is the Knight, else commander_wizard and so on
##     --trips=2               trips home it may make from beyond the Green Fields (a normal run has one, ROADMAP 4c.4)
##     --probe                 also fight every battle again on copies, with more or fewer enemies (PROBES), to see how
##                             strong the player really is against the power rating
##     --out=/tmp/runs.jsonl   write one JSON line per run
##   godot --headless --path . -s tools/simulate_run.gd -- --report /tmp/runs-*.jsonl
##     prints tables for the runs in those files (docs/balance.md)
##   godot --headless --path . -s tools/simulate_run.gd -- --new-game [--seeds=20]
##     sets the army of a new game against every group of the Green Fields: how often it wins, and whether it can walk away
##
## The simulated player is careful but not clever:
##   - it spends its first gold, clears the Green Fields, takes its route, and goes to every encounter of a region
##     that looks safe (OPTIONAL_RATIO), to the groups that are safe and near (GROUP_DETOUR), and to the places of its mix
##     with something to spare (PLACE_RATIO); guards when they look fair (GUARD_RATIO);
##   - on the map it walks up to a group and so strikes it first when it is not seen before. Inside a place it sneaks up to
##     each group, waits for it to look away and strikes until the battle starts (_sneak_up);
##   - when a guard or boss looks too strong, or the commander is badly hurt, it walks home if that helps and
##     a trip is left (--trips), buys the creatures and equipment that add the most power for its gold, and walks back. A
##     trip it still has is used before the last stretch;
##   - on the road it buys equipment when that is about as good as recruits (GEAR_WORTH), or when it will not go home;
##   - at the base it builds and improves what it can pay with gold to spare (BUILD_RATIO), then buys CARD_COPIES of each ability
##     it can use and equipment for Jan and the heroes, when it has LUXURY_RATIO times the price;
##   - deploys its strongest units and every friendly faction, wears its best gear, gives its heroes the best equipment they
##     can wear, picks level-up offers by PICK_RANK and lets the game pick the traits of its soldiers.
## It does not choose targets better than BattleAI, or reload a save: one lost battle ends the run. A person should do a
## little better.

const ROUTES: Dictionary[String, StringName] = {"forest": &"old_forest", "marsh": &"river_marsh"}
const REGIONS_ON_THE_WAY: Array[StringName] = [&"green_fields", &"ash_mountains", &"red_lands"]
const ROUTE_GUARDS: Dictionary[String, String] = {"forest": "g2", "marsh": "g3"}
const LAST_STRETCH: Array[String] = ["l1", "l2", "l3", "l4"]
const OPTIONAL_RATIO := 0.7 ## Enemy / own power below which a fight beside the road is taken.
const GUARD_RATIO := 0.8 ## The same for a guard or a dungeon fight; above it (odds below 85%) it looks for more troops first.
const PLACE_RATIO := 0.65 ## The same for the hardest fight of a place on going in: the fights before it cost troops too.
const PLACE_CHANCE := 0.6 ## With --places=mix, how likely each place is one of those the player visits.
const PLACE_AGAIN := 1.25 ## A place it had to leave is tried again once the army is this many times as strong.
const GROUP_DETOUR := 7.5 ## Stamina a walk to a group that need not be fought may cost: half a day. In the Green Fields, any.
const TICK := 0.05 ## Seconds per step of sneaking up to a group in first person.
const WALK_SPEED := 5.0 ## FpController.move_speed.
const SNEAK_FROM := 14.0 ## Metres from a group at which the player begins to sneak.
const WAIT_SECONDS := 12.0 ## How long the player waits in all for a group to look away.
const WORTH_PER_DAY := 0.04 ## A trip home must raise the army's power by this share for each day of walking there and back.
const HURT := 0.35 ## Share of the commander's HP below which it goes home to heal.
const WORTH_AT_LEAST := 0.2 ## And by this share however near home is.
const WAIT_DAYS := 2 ## Days it waits at the base for new creatures when it has gold for them (WAIT_GOLD).
const WAIT_GOLD := 500
const BUILD_RATIO := 1.5 ## It builds something once it has this many times the price.
const LUXURY_RATIO := 3.0
const CARD_COPIES := 2
const GEAR_WORTH := 0.7 ## Away from home equipment must add this share of the power recruits would add for the same gold.
const MAX_DAYS := 120 ## A run this long is stuck.
const MAX_TURNS := 1000 ## A battle this long is stuck.
const PROBES: Array[float] = [0.4, 0.55, 0.7, 0.85, 1.0, 1.2, 1.45, 1.75, 2.1] ## Enemy / own power of the probe battles.
const PROBES_PER_BATTLE := 2
## Level-up abilities from best to worst. The ones not listed come last.
const PICK_RANK: Array[StringName] = [&"first_in_line", &"closed_ranks", &"sharp_edges", &"even_step", &"tough_hides",
	&"side_by_side", &"draconic_tempo", &"wide_swings", &"weak_spot", &"draconic_wall", &"draconic_edge", &"hit_back",
	&"first_blood", &"heavy_hands", &"early_start", &"quick_feet", &"steady_voice", &"louder_drums", &"higher_walls",
	&"one_banner", &"shared_bread", &"draconic_grace", &"warm_hands", &"first_spark", &"deeper_burn", &"burning_field",
	&"dark_sky", &"open_storm", &"long_shadow", &"last_word", &"open_wounds", &"bad_dreams", &"draconic_dusk",
	&"raised_shields", &"heavy_air", &"stopped_clock", &"long_stride"]

const CLASS_SKILL_PLACE := 4 ## A skill of the commander's class is taken before the abilities from this place of PICK_RANK on.

var _content: Content
var _game: GameState
var _world: OverworldState
var _run: Dictionary = {}
var _probe := false
var _max_trips := 1
var _commander_id: StringName = &""
var _long_trips := 0 ## Trips home made from beyond the Green Fields in this run.
var _places: Array[StringName] = [] ## Dungeon ids this run wants to visit.
var _left_places: Dictionary[StringName, float] = {} ## Place it had to leave -> its power then.
var _over := false ## The run has ended: lost, won or stuck.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--report"):
		quit(_report(args.slice(args.find("--report") + 1)))
		return
	var options := {"seeds": "200", "first": "1", "route": "random", "places": "mix", "trips": "2", "out": "", "class": "commander"}
	var is_new_game := args.has("--new-game")
	if is_new_game:
		args.remove_at(args.find("--new-game"))
		options["seeds"] = "20"
	for arg in args:
		var parts := arg.trim_prefix("--").split("=")
		if arg == "--probe":
			_probe = true
		elif parts.size() == 2 and options.has(parts[0]):
			options[parts[0]] = parts[1]
		else:
			printerr("unknown option %s" % arg)
			quit(1)
			return
	_content = Content.load_default()
	if not _content.is_valid():
		printerr("the game data did not load: %s" % [_content.errors])
		quit(1)
		return
	if options["places"] not in ["mix", "all", "none"]:
		printerr("--places is mix, all or none")
		quit(1)
		return
	if is_new_game:
		_try_new_game(int(options["seeds"]))
		quit(0)
		return
	_max_trips = int(options["trips"])
	_commander_id = StringName(options["class"])
	var lines := PackedStringArray()
	var first := int(options["first"])
	for seed_value in range(first, first + int(options["seeds"])):
		var route: String = options["route"]
		if route == "random":
			route = "forest" if hash("route %d" % seed_value) % 2 == 0 else "marsh"
		_play_run(seed_value, route, options["places"])
		lines.append(JSON.stringify(_run))
		print("seed %d %s: %s on day %d, %d battles, %d trips home, level %d" % [seed_value, route,
			_run["end"], _run["day"], _run["battles"].size(), _run["trips"].size(), _run["level"]])
	if options["out"] != "":
		var file := FileAccess.open(options["out"], FileAccess.WRITE)
		if file == null:
			printerr("cannot write %s" % options["out"])
			quit(1)
			return
		file.store_string("\n".join(lines) + "\n")
	quit(0)


# --- One run ----------------------------------------------------------------------------------

func _play_run(seed_value: int, route: String, places: String) -> void:
	_start_game(seed_value)
	var regions := REGIONS_ON_THE_WAY + ([ROUTES[route]] as Array[StringName])
	var dice := Rng.new()
	dice.set_seed(hash("places %d" % seed_value))
	for id: int in _world.objects:
		var place := _game.get_dungeon_entrance(id)
		if place != &"" and (places == "all" or (dice.chance(PLACE_CHANCE) and places == "mix"
				and regions.has(_world.region_at(_world.objects[id]["tile"])))):
			_places.append(place)
	_run = {"seed": seed_value, "route": route, "places": places, "end": "stuck", "day": 0, "trips": [], "wanted": _places.size(),
		"castle_day": 0, "level": 1, "castle_level": 0, "battles": [], "probes": [], "strikes": [], "cleared": [], "chased": 0,
		"earned": 0, "spent_recruits": 0, "spent_cards": 0,
		"spent_gear": 0, "spent_buildings": 0}
	_visit_base()
	_clear_region(&"green_fields")
	_visit_base()
	_clear_region(&"green_fields")
	_beat_guard("g1")
	_clear_region(&"green_fields")
	_clear_region(ROUTES[route])
	if places == "all": # the places of the other way too, and back over the mountains
		_clear_region(ROUTES["marsh" if route == "forest" else "forest"])
	_beat_guard(ROUTE_GUARDS[route])
	_clear_region(&"ash_mountains")
	if _is_home_worth_it():
		_go_home("last stretch: restock")
	for region: StringName in REGIONS_ON_THE_WAY.slice(0, 2) + [ROUTES[route]]: # with fresh troops, what was too strong
		_clear_region(region)
	for guard in LAST_STRETCH:
		_beat_guard(guard)
		_clear_region(&"red_lands")
	_beat_castle()
	_run["day"] = _world.day
	_run["level"] = _game.commander.level
	_run["power"] = roundi(_own_power())
	_run["gold_left"] = _world.get_resource(Ids.RESOURCE_GOLD)
	_run["army"] = {}
	_run["unit_levels"] = {}
	for stack in _game.army.stacks:
		_run["army"][stack.type.id] = stack.count
		_run["unit_levels"][stack.type.id] = stack.get_level(_content.rules)
	_run["town"] = _game.settlement.levels.duplicate()
	_run["cleared"] = _places.filter(func(place: StringName) -> bool: return _game.progress.is_dungeon_cleared(place))
	_run["friends"] = _game.progress.factions.size()
	_run["champions"] = _game.army.champions.size()


func _start_game(seed_value: int) -> void:
	_over = false
	_long_trips = 0
	_places.clear()
	_left_places.clear()
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), seed_value, null, _commander_id)
	_world = _game.overworld


func _finish(end: String) -> void:
	if not _over:
		_over = true
		_run["end"] = end


## Goes to everything in a region that is worth it and looks safe, nearest first.
func _clear_region(region: StringName) -> void:
	while not _over:
		var next := _nearest(func(id: int) -> bool: return _is_wanted(id) and _world.region_at(_world.objects[id]["tile"]) == region)
		if next == -1:
			return
		if _world.objects[next]["type"] == Ids.OBJECT_DUNGEON_ENTRANCE:
			_clear_place(next)
			continue
		_fight_group(next)


func _is_wanted(id: int) -> bool:
	match _world.objects[id]["type"]:
		Ids.OBJECT_ENCOUNTER:
			return _enemy_power(_game.get_enemy_army(id, _content)) < OPTIONAL_RATIO * _own_power()
		Ids.OBJECT_ENEMY_GROUP:
			return not _world.marches[id].is_guard and _straight_cost(id) <= _detour_to(id) \
				and _enemy_power(_game.get_enemy_army(id)) < OPTIONAL_RATIO * _own_power()
		Ids.OBJECT_DUNGEON_ENTRANCE:
			var place := _game.get_dungeon_entrance(id)
			var own := _own_power(true)
			return _places.has(place) and not _game.progress.is_dungeon_cleared(place) \
				and own >= PLACE_AGAIN * _left_places.get(place, 0.0) and _hardest_fight(place) < PLACE_RATIO * own
	return false


## Power of the strongest group in a place.
func _hardest_fight(place: StringName) -> float:
	var hardest := 0.0
	for encounter in DungeonData.load_file(DungeonData.path_for(place)).encounters:
		hardest = maxf(hardest, _enemy_power(EnemyArmy.ids_from(encounter)))
	return hardest


## The wanted object with the cheapest walk, or -1.
func _nearest(wanted: Callable) -> int:
	var best := -1
	var best_cost := INF
	var ids := _world.objects.keys().filter(wanted)
	ids.sort_custom(func(a: int, b: int) -> bool: return _straight_cost(a) < _straight_cost(b))
	for id: int in ids:
		if _straight_cost(id) >= best_cost: # nor can any after it be nearer
			break
		var preview := _world.preview_path_to(_world.get_object_pos(id))
		var in_the_way: int = preview["zone_object_id"]
		var blocked := in_the_way not in [-1, id] and (_world.marches[in_the_way].is_guard \
			or _enemy_power(_game.get_enemy_army(in_the_way)) >= OPTIONAL_RATIO * _own_power())
		var is_far: bool = _world.objects[id]["type"] == Ids.OBJECT_ENEMY_GROUP and preview["cost"] > _detour_to(id)
		if not (preview["path"] as PackedVector2Array).is_empty() and not blocked and not is_far and preview["cost"] < best_cost:
			best = id
			best_cost = preview["cost"]
	return best


## The stamina a walk to a group may cost. The Green Fields are small and their groups are the first gold, so all are near.
func _detour_to(id: int) -> float:
	return INF if _world.region_at(_world.objects[id]["tile"]) == &"green_fields" else GROUP_DETOUR


## The least a walk to an object can cost: a straight road.
func _straight_cost(id: int) -> float:
	return _world.party_pos.distance_to(_world.get_object_pos(id)) * _content.rules.move_costs[Ids.TERRAIN_ROAD]


func _find_guard(guard: String) -> int:
	for id: int in _world.objects:
		if _world.objects[id].get("guard", "") == guard:
			return id
	return -1


func _find_type(type: StringName) -> int:
	for id: int in _world.objects:
		if _world.objects[id]["type"] == type:
			return id
	return -1


func _beat_guard(guard: String) -> void:
	if _over:
		return
	var id := _find_guard(guard)
	if id == -1: # already beaten on a way home
		return
	_get_ready_for(guard, EnemyArmy.ids_from(_world.objects[id]))
	_fight_group(id)


func _beat_castle() -> void:
	if _over:
		return
	var id := _find_type(Ids.OBJECT_RED_CASTLE)
	_get_ready_for("castle", EnemyArmy.ids_from(_world.objects[id]), true)
	_walk_to(id)
	if _over:
		return
	_run["castle_day"] = _world.day
	_run["castle_level"] = _game.commander.level
	if _battle("castle", id, _game.get_enemy_army(id)):
		_finish("won")


## Goes into a place and fights its way to the chest.
func _clear_place(entrance: int) -> void:
	var place := _game.get_dungeon_entrance(entrance)
	var layout := DungeonData.load_file(DungeonData.path_for(place))
	_walk_to(entrance)
	if _over:
		return
	if _hardest_fight(place) >= PLACE_RATIO * _own_power(true): # a battle on the way there
		_left_places[place] = _own_power(true)
		return
	if not _game.enter_dungeon(entrance, layout):
		_finish("stuck")
		return
	var from := layout.start_cell
	for encounter in layout.encounters:
		# Too weak for what is left: out again, without the chest.
		if _enemy_power(EnemyArmy.ids_from(encounter)) > GUARD_RATIO * _own_power(true):
			_left_places[place] = _own_power(true)
			break
		_sneak_up(encounter, from, layout)
		from = encounter["cell"]
		if not _game.dungeon.is_encounter_defeated(encounter["id"]) \
				and not _battle("%s/%s" % [place, encounter["id"]], encounter["id"], _game.dungeon.get_army(encounter)):
			return
	if not _left_places.has(place) or layout.encounters.all(func(encounter: Dictionary) -> bool:
			return _game.dungeon.is_encounter_defeated(encounter["id"])):
		_game.open_chest(layout, _content)
	_game.leave_dungeon()
	_wear_best_gear()


## Sneaks up to a group of a place from a cell and strikes it until its meter is full or it has reached the player
## (DungeonView does the same with a real player). Doors count as open, other groups as not there.
func _sneak_up(encounter: Dictionary, from: Vector2i, layout: DungeonData) -> void:
	var rules := _content.rules
	var open: Array[Vector2i] = []
	var watch := EnemyWatch.create(encounter, layout)
	var player := layout.cell_to_world(from)
	var stealth := _game.army.get_stealth(_game.commander, Ids.ARENA_DUNGEON, rules)
	var dice := Rng.new()
	dice.set_seed(hash("%d %s" % [_run["seed"], encounter["id"]]))
	for i in dice.roll(0, 400): # it has been on its round for up to 20 seconds
		watch.advance(TICK, Vector3.INF, stealth, false, open, rules)
	var whole := _enemy_power(EnemyArmy.ids_from(encounter))
	var hits := 0
	var next_swing := 0.0
	var waited := 0.0
	var time := 0.0
	while not watch.meter.is_full() and player.distance_to(watch.pos) > encounter["radius"] and time < 120.0:
		time += TICK
		var yaw := EnemyWatch._yaw_to(watch.pos - player)
		if watch.is_in_reach(player, yaw, open, rules):
			if time >= next_swing:
				next_swing = time + rules.strike_interval
				hits += 1
				if _game.strike_dungeon_group(encounter["id"], layout, _content).events[-1]["type"] == OverworldState.EVENT_GROUP_DESTROYED:
					break
				watch.take_hit(player, rules)
		else:
			var is_near := player.distance_to(watch.pos) < SNEAK_FROM
			var cells := layout.find_path(layout.world_to_cell(player), layout.world_to_cell(watch.pos), open)
			var goal := watch.pos if cells.size() < 3 or layout.is_line_clear(player, watch.pos, open, 1.0) else layout.cell_to_world(cells[1])
			var step := (goal - player).limit_length(WALK_SPEED * TICK * (rules.sneak_speed_factor if is_near else 1.0))
			if watch.sees(player + step, open, rules) and not watch.sees(player, open, rules) and waited < WAIT_SECONDS:
				waited += TICK
			else:
				player += step
		watch.advance(TICK, player, stealth, player.distance_to(watch.pos) < SNEAK_FROM, open, rules)
	var is_destroyed := _game.dungeon.is_encounter_defeated(encounter["id"])
	var left := 0.0 if is_destroyed else _enemy_power(_game.dungeon.get_army(encounter))
	_note_strike("%s/%s" % [layout.id, encounter["id"]], whole, left, hits)
	if is_destroyed:
		_after_victory()


## Writes down what striking first did to a group: `hits` 0 = it saw the player too soon.
func _note_strike(name: String, whole: float, left: float, hits: int) -> void:
	(_run["strikes"] as Array).append({"name": name, "in_place": _game.location == GameState.Location.DUNGEON, "hits": hits,
		"killed": snappedf(1.0 - left / whole, 0.01), "ratio": snappedf(whole / _own_power(_game.location == GameState.Location.DUNGEON), 0.01)})


# --- Walking ----------------------------------------------------------------------------------

## Walks onto an object, or up to an enemy group's zone, ending days on the way. A group whose zone lies on the way is
## fought first.
func _walk_to(id: int) -> void:
	while not _over and _world.objects.has(id):
		var pos := _world.get_object_pos(id)
		if _world.party_pos.distance_to(pos) < 0.001:
			return
		var group := _world.objects[id].duplicate() # a strike may remove it
		var result := _game.move_party(pos, _content)
		if not result.ok:
			if result.error != ActionResult.ERR_NOT_ENOUGH_STAMINA:
				_finish("stuck")
				return
			_end_day()
			continue
		for event in result.events:
			match event["type"]:
				OverworldState.EVENT_OBJECT_REACHED:
					return
				OverworldState.EVENT_MOVE_STOPPED:
					_end_day()
				OverworldState.EVENT_CHASE_STARTED:
					_run["chased"] += 1
				OverworldState.EVENT_GROUP_STRUCK:
					var killed := _enemy_power(EnemyArmy.ids_from({EnemyArmy.KEY: event["killed"]}))
					var left := _enemy_power(_game.get_enemy_army(event["object_id"])) if event["left"] > 0 else 0.0
					_note_strike(_group_name(event["object_id"], group), killed + left, left, 1)
				OverworldState.EVENT_GROUP_DESTROYED:
					_after_victory()
				OverworldState.EVENT_ENEMY_ZONE_ENTERED:
					if event["object_id"] == id:
						return
					_battle_on_the_way(event["object_id"])


## The name of a fight on the map, for the report.
static func _group_name(id: int, entry: Dictionary) -> String:
	return entry.get("encounter_id", entry.get("guard", "field %d" % id))


func _battle_on_the_way(id: int) -> void:
	_battle(_group_name(id, _world.objects[id]), id, _game.get_enemy_army(id, _content))


func _end_day() -> void:
	var result := _game.end_day(_content)
	if _game.is_out_of_time(_content.rules):
		_finish("out of time: %s" % _game.progress.get_objective(_world, _content.rules)["title"])
		return
	_run["earned"] += _game.on_new_day(_content)
	if result.events[-1]["type"] == OverworldState.EVENT_ENEMY_ZONE_ENTERED:
		_battle_on_the_way(result.events[-1]["object_id"])
	if _world.day > MAX_DAYS:
		_finish("stuck")


func _fight_group(id: int) -> void:
	_walk_to(id)
	if not _over and _world.objects.has(id): # else a strike or a battle on the way has finished it
		_battle(_group_name(id, _world.objects[id]), id, _game.get_enemy_army(id, _content))


# --- Troops -----------------------------------------------------------------------------------

## Goes home first when the enemy looks too strong or the commander is badly hurt, and the trip would help.
func _get_ready_for(name: String, enemy: Array[StringName], with_allies: bool = false) -> void:
	var commander := _game.commander
	var hurt := commander.current_hp < HURT * commander.get_max_hp(_content.rules)
	var too_strong := _enemy_power(enemy) > GUARD_RATIO * _own_power(false, with_allies)
	if (hurt or too_strong) and _is_home_worth_it():
		_go_home("%s: %s" % [name, "hurt" if hurt else "too strong"])


## A trip home to heal and buy troops; `reason` is only for the run's record. The next walk leads back.
func _go_home(reason: String) -> void:
	if _over:
		return
	var is_long := _world.region_at(_world.get_party_tile()) != &"green_fields"
	var before := _own_power()
	var day := _world.day
	var gold := _world.get_resource(Ids.RESOURCE_GOLD)
	_visit_base()
	if is_long: # only now: on the way home the gold is still kept for the base
		_long_trips += 1
	(_run["trips"] as Array).append({"reason": reason, "from_day": day, "gold": gold,
		"gold_left": _world.get_resource(Ids.RESOURCE_GOLD), "bought_day": _world.day,
		"gain": snappedf(_own_power() / before, 0.01)})


func _visit_base() -> void:
	_walk_to(_find_type(Ids.OBJECT_TOWN))
	if _over:
		return
	if not _game.visit_base(_content):
		_finish("stuck")
		return
	_shop(true)
	var growth_day := _game.recruiting.last_growth_day + _content.rules.growth_interval_days
	if growth_day - _world.day <= WAIT_DAYS and _world.get_resource(Ids.RESOURCE_GOLD) >= WAIT_GOLD:
		while _world.day < growth_day and not _over:
			_end_day()
		_shop(true)


func _is_home_worth_it() -> bool:
	if _over or not _can_go_home():
		return false
	var there := _world.preview_path_to(_world.get_object_pos(_find_type(Ids.OBJECT_TOWN)))
	var days := 2.0 * float(there["cost"]) / OverworldNav.daily_stamina(_content.rules, _game.commander)
	return _power_after_shopping() > (1.0 + maxf(WORTH_AT_LEAST, WORTH_PER_DAY * days)) * _own_power()


## What the army's power would be after healing and spending its gold at the base.
func _power_after_shopping() -> float:
	var army := _game.army
	var available := _game.recruiting.available
	var stock := _game.settlement.stock
	var gold := _world.get_resource(Ids.RESOURCE_GOLD)
	var hp := _game.commander.current_hp
	_game.army = _copy_army(army)
	for champion in _game.army.champions:
		champion.top_hp = BaseStats.max_hp(champion.type, _game.commander)
	_game.recruiting.available = available.duplicate()
	_game.settlement.stock = stock.duplicate()
	_game.commander.current_hp = _game.commander.get_max_hp(_content.rules)
	_shop(true, false)
	var power := _own_power()
	_game.army = army
	_game.recruiting.available = available
	_game.settlement.stock = stock
	_game.commander.current_hp = hp
	_world.resources[Ids.RESOURCE_GOLD] = gold
	return power


func _copy_army(army: Army) -> Army:
	var copy := Army.new()
	for stack in army.stacks:
		copy.add_creatures(stack.type, stack.count, _content.rules)
		copy.stacks[-1].xp = stack.xp
		copy.stacks[-1].barracks_tier = stack.barracks_tier
		copy.stacks[-1].traits = stack.traits.duplicate()
		copy.stacks[-1].gear = stack.gear.duplicate()
	for champion in army.champions:
		copy.add_champion(champion.type)
		copy.get_champion(champion.type.id).top_hp = champion.top_hp
	copy.gear_bag = army.gear_bag.duplicate()
	return copy


## Buys, again and again, whatever adds the most power on the field for its price: equipment of the shop or, `at_base`, all it
## can pay of one creature. `counted` = false for a try, which must not be in the run's record.
func _shop(at_base: bool, counted: bool = true) -> void:
	if at_base and counted:
		_improve_town(true)
	_wear_bag()
	while _shop_once(at_base, counted):
		pass
	if at_base and counted:
		_improve_town(false)


## One purchase of _shop; false when there is nothing worth buying.
func _shop_once(at_base: bool, counted: bool) -> bool:
	var gold := _world.get_resource(Ids.RESOURCE_GOLD)
	var before := _units_power(_game.army, false)
	var recruits := _best_recruits(gold, before, at_base)
	var gear := _best_gear(gold, before)
	# On the road, gold is kept for recruits while they are worth more and a trip home is left.
	if not at_base and _can_go_home() and gear["worth"] < GEAR_WORTH * recruits["worth"]:
		return false
	if gear["worth"] <= 0.0 and (not at_base or recruits["worth"] <= 0.0):
		return false
	var done: ActionResult
	var record := "spent_gear"
	if not at_base or gear["worth"] >= recruits["worth"]:
		done = _game.buy_item(gear["item"], _content)
		if done.ok:
			_game.equip_item(gear["type"], _content.gear.get_by_id(gear["item"]) as GearData, _content.rules)
	else:
		record = "spent_recruits"
		done = _game.recruiting.buy(recruits["type"], recruits["amount"], _game.army, _world, _content.units, _content.rules)
	if not done.ok:
		_finish("stuck")
		return false
	if counted:
		_run[record] += gold - _world.get_resource(Ids.RESOURCE_GOLD)
	return true


## Builds, and buys abilities and equipment for Jan and the heroes, with gold to spare. The town hall comes before the
## recruits, since it unlocks them and brings income; the rest is paid with what they leave.
func _improve_town(only_town_hall: bool) -> void:
	var buildings := _content.buildings.get_all().filter(func(building: BuildingData) -> bool:
		return not only_town_hall or building.id == Ids.BUILDING_TOWN_HALL)
	buildings.sort_custom(func(a: BuildingData, b: BuildingData) -> bool: return a.order < b.order)
	for building: BuildingData in buildings:
		var price := _game.settlement.next_price(building)
		if price > 0 and _world.get_resource(Ids.RESOURCE_GOLD) >= BUILD_RATIO * price and _game.build(building.id, _content).ok:
			_run["spent_buildings"] += price
			_run["built_day_%s_%d" % [building.id, _game.settlement.get_level(building.id)]] = _world.day
	for building: BuildingData in buildings:
		for card in _game.get_cards_for_sale(building.id, _content):
			var price := _content.rules.card_prices[card.tier - 1]
			while _game.commander.skills.can_use(card, _content.rules) and _game.collection.count_of(card.id) < CARD_COPIES \
					and _world.get_resource(Ids.RESOURCE_GOLD) >= LUXURY_RATIO * price and _game.buy_card(building.id, card.id, _content).ok:
				_run["spent_cards"] += price
	if only_town_hall:
		return
	var gold := _world.get_resource(Ids.RESOURCE_GOLD)
	for item_id: StringName in _game.settlement.stock.duplicate():
		var item := _content.gear.get_by_id(item_id) as GearData
		if _world.get_resource(Ids.RESOURCE_GOLD) >= LUXURY_RATIO * ItemPool.price(item, _content.rules):
			_game.buy_item(item_id, _content)
	_run["spent_gear"] += gold - _world.get_resource(Ids.RESOURCE_GOLD)
	_wear_best_gear()


## {"type", "amount", "worth": power per gold} of the creatures that add the most. Away from the base it only says what
## recruits would be worth.
func _best_recruits(gold: int, before: float, at_base: bool) -> Dictionary:
	var best := {"type": &"", "amount": 0, "worth": 0.0}
	for type_id: StringName in _game.recruiting.available:
		var type := _content.units.get_by_id(type_id) as UnitTypeData
		var amount := mini(_game.recruiting.available[type_id], floori(float(gold) / Recruiting.price(type, 1, _content.rules, Recruiting.arrival_tier(type_id, _game.army))))
		if amount < 1 or not _game.is_unlocked(type) or (_game.army.find_stack(type_id) == null and _game.army.stacks.size() >= _content.rules.army_max_stacks):
			continue
		var trial := _copy_army(_game.army)
		trial.add_creatures(type, amount, _content.rules)
		var worth := (_units_power(trial, false) - before) / Recruiting.price(type, amount, _content.rules, Recruiting.arrival_tier(type_id, _game.army))
		if worth > best["worth"]:
			best = {"type": type_id, "amount": amount, "worth": worth}
	return best


## {"type", "item", "worth": power per gold} of the equipment that adds the most.
func _best_gear(gold: int, before: float) -> Dictionary:
	var best := {"type": &"", "item": &"", "worth": 0.0}
	for stack in _game.army.stacks:
		for item_id in _game.settlement.stock:
			var item := _content.gear.get_by_id(item_id) as GearData
			if item == null or ItemPool.price(item, _content.rules) > gold or not _game.can_wear(stack.type.id, item, _content.rules):
				continue
			var worn := stack.gear.duplicate()
			stack.gear.append(item)
			var worth := (_units_power(_game.army, false) - before) / ItemPool.price(item, _content.rules)
			stack.gear = worn
			if worth > best["worth"]:
				best = {"type": stack.type.id, "item": item.id, "worth": worth}
	return best


## Puts everything from the bag on somebody, the best items first: Ability Power and special pieces on the commander, the rest
## on the strongest stacks, then on the heroes.
func _wear_bag() -> void:
	var items := _game.army.gear_bag.keys()
	items.sort_custom(func(a: GearData, b: GearData) -> bool: return a.tier > b.tier)
	var commander: Array[StringName] = [_game.commander.type.id]
	var others: Array[StringName] = []
	for unit in _strongest(_game.army.stacks, _game.army.stacks.size(), false) + _game.army.champions:
		others.append(unit.type.id)
	for item: GearData in items:
		for wearer in commander + others if item.is_unique() else others + commander:
			if not _game.equip_item(wearer, item, _content.rules) and not _game.army.gear_bag.has(item):
				break


## True while a trip home from here is allowed. In the Green Fields home is near, so trips from there do not count.
func _can_go_home() -> bool:
	return _world.region_at(_world.get_party_tile()) == &"green_fields" or _long_trips < _max_trips


## Raised copies of these units (BaseStats), strongest first, at most `places`.
func _strongest(units: Array[StackState], places: int, in_dungeon: bool) -> Array[StackState]:
	var able := units.filter(func(unit: StackState) -> bool:
		return not unit.is_dead() and not (in_dungeon and unit.type.size > _content.rules.max_dungeon_unit_size))
	able.sort_custom(func(a: StackState, b: StackState) -> bool: return _unit_power(a) > _unit_power(b))
	return able.slice(0, places)


## The units that would be deployed, without allies: the strongest stacks and heroes that fit in their places.
func _best_units(army: Army, in_dungeon: bool) -> Array[StackState]:
	var arena := Ids.ARENA_DUNGEON if in_dungeon else Ids.ARENA_OVERWORLD
	return _strongest(army.stacks, _game.commander.get_stack_places(arena, _content.rules), in_dungeon) \
		+ _strongest(army.champions, _game.commander.get_hero_places(arena, _content.rules), in_dungeon)


func _unit_power(unit: StackState) -> float:
	var raised := BaseStats.make_unit(unit, _game.commander, _content.rules)
	return PowerRating.stack_power(raised, _content.rules)


func _units_power(army: Army, in_dungeon: bool, allies: Array[StackState] = []) -> float:
	var powers: Array[float] = []
	for unit in _best_units(army, in_dungeon) + allies:
		powers.append(_unit_power(unit))
	return PowerRating.combine(powers, _content.rules)


func _bonus() -> float:
	return 1.0 + PowerRating.hero_bonus(_game.commander, _game.collection.get_average_tier(_content.cards), _content.rules)


## Power of what the player would put on the field, as the game's odds count it (AutoCombat.player_power).
func _own_power(in_dungeon: bool = false, with_allies: bool = false) -> float:
	var allies: Array[StackState] = []
	if with_allies:
		allies = _find_allies()
	return _units_power(_game.army, in_dungeon, allies) * _bonus() + PowerRating.commander_power(_game.commander, _content.rules)


## The friends who would come to the red castle.
func _find_allies() -> Array[StackState]:
	return FactionAllies.make_stacks(_game.progress.factions, _content)


func _enemy_power(ids: Array[StringName]) -> float:
	return PowerRating.group_power(GameState.make_enemy_stacks(ids, _content), _content.rules)


# --- Gear and spells ---------------------------------------------------------------------------

func _wear_best_gear() -> void:
	var hp := _game.commander.current_hp
	for wearer: StringName in _game.commander.gear.worn.keys():
		for item in _game.get_worn(wearer):
			_game.unequip_item(wearer, item, _content.rules)
	_wear_bag()
	_game.commander.current_hp = mini(hp, _game.commander.get_max_hp(_content.rules))


## Picks the level-up offers.
func _pick_offers() -> void:
	while not _game.commander.get_offer().is_empty():
		var offer := _game.commander.get_offer().duplicate()
		offer.sort_custom(func(a: StringName, b: StringName) -> bool: return _pick_place(a) < _pick_place(b))
		if not _game.choose_offer(offer[0], _content):
			_finish("stuck")
			return


func _pick_place(offer_id: StringName) -> int:
	var skill := _content.skills.get_by_id(offer_id) as SkillData
	if skill != null and skill.is_class_skill():
		return CLASS_SKILL_PLACE
	var place := PICK_RANK.find(offer_id)
	return place if place != -1 else PICK_RANK.size()


# --- Battles ----------------------------------------------------------------------------------

## Fights a battle and applies its result. False when it was lost (the run is then over).
func _battle(name: String, source_id: Variant, enemy_ids: Array[StringName]) -> bool:
	if _over:
		return false
	var in_dungeon := _game.location == GameState.Location.DUNGEON
	var deployment := _deploy(source_id, in_dungeon, enemy_ids)
	if _probe:
		_probe_battle(name, deployment, enemy_ids)
	var setup := _game.begin_battle(source_id, enemy_ids, deployment.get_placements(), _content,
		deployment.commander_anchor)
	var battle := BattleState.new()
	if setup == null or not battle.setup(setup) or not battle.start().ok:
		_finish("stuck")
		return false
	var own := AutoCombat.player_power(battle)
	var units_before := _units_power(_game.army, in_dungeon)
	var enemy := AutoCombat.enemy_power(battle)
	if not _fight_out(battle):
		_finish("stuck")
		return false
	var won := battle.outcome == Ids.SIDE_HERO
	_game.apply_battle_result(battle.get_result(), _content)
	for stack in _game.army.stacks:
		_game.auto_pick_traits(stack.type.id, _content)
	(_run["battles"] as Array).append({"name": name, "day": _world.day, "own": roundi(own), "enemy": roundi(enemy),
		"won": won, "left": snappedf(_units_power(_game.army, in_dungeon) / units_before, 0.01),
		"commander": snappedf(float(_game.commander.current_hp) / _game.commander.get_max_hp(_content.rules), 0.01),
		"level": _game.commander.level, "friends": _game.progress.factions.size() if name == "castle" else 0})
	if not won:
		_finish("lost to %s" % name)
		return false
	_after_victory()
	return true


func _after_victory() -> void:
	_choose_loot()
	_wear_best_gear()
	_pick_offers()
	_shop(false)


## Takes equipment and XP, and an ability it has fewer than CARD_COPIES of. Otherwise the gold.
func _choose_loot() -> void:
	var loot := _game.pending_loot
	if loot == null:
		return
	var take_gold := loot.offer_kind == Ids.REWARD_CARD and _game.collection.count_of(loot.offer_item.id) >= CARD_COPIES
	_game.choose_loot(take_gold, _content)
	_run["earned"] += loot.gold


## The strongest units and all allies, fighters in front and shooters behind them, each as close to the middle row as it
## fits.
func _deploy(source_id: Variant, in_dungeon: bool, enemy_ids: Array[StringName]) -> Deployment:
	var arena := Ids.ARENA_DUNGEON if in_dungeon else Ids.ARENA_OVERWORLD
	var allies := _game.get_allies(source_id, _content)
	var deployment := Deployment.create(arena, _game.army, _game.commander, GameState.make_enemy_stacks(enemy_ids, _content),
		_content.rules, allies)
	_place_units(deployment, _best_units(_game.army, in_dungeon) + allies)
	return deployment


func _place_units(deployment: Deployment, units: Array[StackState]) -> void:
	var rows := _content.rules.get_battle_grid_size(deployment.arena).y
	for unit in units:
		var order := range(rows - unit.type.size + 1)
		@warning_ignore("integer_division")
		var middle := (rows - unit.type.size) / 2
		order.sort_custom(func(a: int, b: int) -> bool:
			return absi(a - middle) < absi(b - middle) if absi(a - middle) != absi(b - middle) else a < b)
		var columns := range(_content.rules.deploy_columns - unit.type.size + 1)
		if not unit.type.is_ranged():
			columns.reverse()
		var placed := false
		for x: int in columns:
			for y: int in order:
				if not placed and deployment.place(unit, Vector2i(x, y)).is_empty():
					placed = true


## Plays a started battle to its end, BattleAI on both sides. False when it does not end.
func _fight_out(battle: BattleState) -> bool:
	for turn in MAX_TURNS:
		var card := BattleAI.choose_card(battle)
		if not card.is_empty():
			if not battle.play_card(card["instance_id"], card["target_id"], card["target_tile"]).ok:
				return false
		else:
			for action in BattleAI.choose_actions(battle, battle.active_unit_id):
				if not battle.apply_action(action).ok:
					return false
		if battle.is_battle_over:
			return true
	return false


## The same battle at a few other strengths of the enemy, on copies and with dice of its own: the run is not touched.
func _probe_battle(name: String, deployment: Deployment, enemy_ids: Array[StringName]) -> void:
	var own_power := _own_power(_game.location == GameState.Location.DUNGEON, name == "castle")
	var dice := Rng.new()
	dice.set_seed(hash("%d %s" % [_run["seed"], name]))
	for probe in PROBES_PER_BATTLE:
		var scale := PROBES[dice.roll(0, PROBES.size() - 1)] * own_power / _enemy_power(enemy_ids)
		var setup := deployment.make_setup()
		setup.rng.set_seed(hash("%d %s %s" % [_run["seed"], name, scale]))
		setup.collection = _game.collection
		setup.cards = _content.cards
		setup.enemies = GameState.make_enemy_stacks(enemy_ids, _content)
		for stack in setup.enemies:
			stack.count = maxi(1, roundi(stack.count * scale))
			stack.start_count = stack.count
		var battle := BattleState.new()
		if battle.setup(setup) and battle.start().ok:
			var probe_fight := _describe_battle(battle)
			if _fight_out(battle):
				probe_fight.merge({"name": name, "won": battle.outcome == Ids.SIDE_HERO})
				(_run["probes"] as Array).append(probe_fight)


## A battle before its first turn, for measuring the power rating (measure_power.gd): both powers, what the commander
## brings, and for every unit its strength by its stats alone (PowerRating.stat_power, with its count).
func _describe_battle(battle: BattleState) -> Dictionary:
	var fight := {"arena": battle.arena, "own": AutoCombat.player_power(battle), "enemy": AutoCombat.enemy_power(battle),
		"level": battle.commander.level, "sp": battle.commander.get_spell_power(), "kn": battle.commander.get_knowledge(),
		"commander": PowerRating.commander_power(battle.commander, battle.rules),
		"skills": battle.commander.skills.learned.size(), "tier": AutoCombat._average_card_tier(battle.deck)}
	for side: StringName in Ids.SIDES:
		var units: Array[Dictionary] = []
		for stack in battle.get_stacks_on_side(side):
			var type := stack.type
			units.append({"id": type.id, "kind": type.kind,
				"stats": PowerRating.stat_power(type, battle.rules) * stack.get_total_hp() / type.hp})
		fight["own_units" if side == Ids.SIDE_HERO else "enemy_units"] = units
	return fight


# --- A new game's army ------------------------------------------------------------------------

## For every group of the Green Fields: how often a new game's army wins after spending the first gold, and whether it can
## get away once the group is after it: from 3 and from 4 units away on each of 8 sides, with a full day of stamina, it runs to the
## point it can get away at, if there is one.
func _try_new_game(seeds: int) -> void:
	print("| Group | Army | Enemy / own power | Won | Gets away from 3 units, sides | From 4 units |")
	print("|---|---|---|---|---|---|")
	_start_game(1)
	for id: int in _world.objects.keys(): # of the first game
		_start_game(1)
		var entry := _world.objects[id].duplicate()
		var home := _world.get_object_pos(id)
		if not _world.marches.has(id) or _world.marches[id].is_guard or _world.region_at(entry["tile"]) != &"green_fields":
			continue
		var won := 0
		var ratio := 0.0
		for seed_value in range(1, seeds + 1):
			_start_new_game_run(seed_value)
			ratio = _enemy_power(_game.get_enemy_army(id)) / _own_power()
			won += int(_battle("new game", id, _game.get_enemy_army(id)))
		var escapes := PackedStringArray()
		for distance: float in [3.0, 4.0]:
			var sides := 0
			var away := 0
			for side in 8:
				var start := home + Vector2.from_angle(TAU * side / 8.0) * distance
				if _world.nav.cost_at(start) < 0.0:
					continue
				sides += 1
				away += int(range(16).any(func(way: int) -> bool: return _gets_away(id, start, Vector2.from_angle(TAU * way / 16.0))))
			escapes.append("%d of %d" % [away, sides])
		print("| %d at %s | %s | %.2f | %d of %d | %s |" % [id, entry["tile"], entry[EnemyArmy.KEY], ratio, won, seeds,
			" | ".join(escapes)])


func _start_new_game_run(seed_value: int) -> void:
	_start_game(seed_value)
	_run = {"seed": seed_value, "battles": [], "strikes": [], "chased": 0, "earned": 0, "spent_recruits": 0, "spent_cards": 0,
		"spent_gear": 0, "spent_buildings": 0}
	_visit_base()
	_world.stamina = OverworldNav.daily_stamina(_content.rules, _game.commander)


func _gets_away(id: int, start: Vector2, direction: Vector2) -> bool:
	_start_new_game_run(1)
	var march := _world.marches[id]
	_world.place_party_at(start)
	march.meter.value = _content.rules.notice_chase_at
	march.mode = EnemyMarch.Mode.CHASING
	for distance: float in [14.0, 11.0, 8.0]:
		var result := _game.move_party(start + direction * distance, _content)
		if result.ok:
			return result.events[-1]["type"] != OverworldState.EVENT_ENEMY_ZONE_ENTERED and march.mode != EnemyMarch.Mode.CHASING
	return false


# --- Report -----------------------------------------------------------------------------------

func _report(paths: PackedStringArray) -> int:
	var runs: Array = []
	for path in paths:
		for line in FileAccess.get_file_as_string(path).split("\n", false):
			runs.append(JSON.parse_string(line))
	if runs.is_empty():
		printerr("no runs to report")
		return 1
	print("| Runs | Number | Won | Reached the castle | Day at the castle: average, middle half | Trips home | Level at the castle | Places cleared | Battles |")
	print("|---|---|---|---|---|---|---|---|---|")
	for places: String in ["mix", "all", "none"]:
		for route: String in ["", "forest", "marsh"]:
			var some := runs.filter(func(run: Dictionary) -> bool:
				return run["places"] == places and (route == "" or run["route"] == route))
			if not some.is_empty():
				_report_line("%s, %s" % [{"mix": "a mix of places", "all": "all places", "none": "no places"}[places], route if route != "" else "all"], some)
	print("")
	print("| Battle | Fought | Won | Own power | Enemy power | Enemy / own | Troops left after a win | Commander HP left | Level | Day |")
	print("|---|---|---|---|---|---|---|---|---|---|")
	var by_name: Dictionary[String, Array] = {}
	for run: Dictionary in runs:
		for battle: Dictionary in run["battles"]:
			by_name.get_or_add(battle["name"], []).append(battle)
	for name in by_name:
		var fights := by_name[name]
		var wins := fights.filter(func(fight: Dictionary) -> bool: return fight["won"])
		var own := _mean(fights, "own")
		print("| %s | %d | %d%% | %d | %d | %.2f | %d%% | %d%% | %.1f | %.1f |" % [name, fights.size(),
			roundi(100.0 * wins.size() / fights.size()), own, _mean(fights, "enemy"), _mean(fights, "enemy") / own,
			roundi(100.0 * _mean(wins, "left")), roundi(100.0 * _mean(wins, "commander")), _mean(fights, "level"),
			_mean(fights, "day")])
	var ends: Dictionary[String, int] = {}
	var trips: Dictionary[String, int] = {}
	for run: Dictionary in runs:
		ends[run["end"]] = ends.get(run["end"], 0) + 1
		for trip: Dictionary in run["trips"]:
			trips[trip["reason"]] = trips.get(trip["reason"], 0) + 1
	print("\nHow the runs ended: %s" % ends)
	print("\nWhy the player went home: %s" % trips)
	_report_strikes(runs)
	_report_probes(runs)
	return 0


func _report_strikes(runs: Array) -> void:
	print("\n| Striking first | Groups | Hits | Enemy / own | Killed before the battle | No battle left |")
	print("|---|---|---|---|---|---|")
	for in_place: bool in [false, true]:
		var some: Array = []
		for run: Dictionary in runs:
			some.append_array(run["strikes"].filter(func(strike: Dictionary) -> bool: return strike["in_place"] == in_place))
		if not some.is_empty():
			var gone := some.filter(func(strike: Dictionary) -> bool: return strike["killed"] >= 1.0)
			print("| %s | %d | %.1f | %.2f | %d%% | %d%% |" % ["in a place" if in_place else "on the map", some.size(), _mean(some, "hits"),
				_mean(some, "ratio"), roundi(100.0 * _mean(some, "killed")), roundi(100.0 * gone.size() / some.size())])


func _report_line(label: String, runs: Array) -> void:
	var there := runs.filter(func(run: Dictionary) -> bool: return run["castle_day"] > 0)
	var won := runs.filter(func(run: Dictionary) -> bool: return run["end"] == "won")
	var days := there.map(func(run: Dictionary) -> int: return int(run["castle_day"]))
	days.sort()
	var middle := "-"
	if not days.is_empty():
		@warning_ignore("integer_division")
		middle = "%.1f, %d to %d" % [_mean(there, "castle_day"), days[days.size() / 4], days[days.size() * 3 / 4]]
	print("| %s | %d | %d%% | %d%% | %s | %.1f | %.1f | %.1f | %.0f |" % [label, runs.size(), roundi(100.0 * won.size() / runs.size()),
		roundi(100.0 * there.size() / runs.size()), middle, _mean_size(there, "trips"),
		_mean(there, "castle_level"), _mean_size(there, "cleared"), _mean_size(there, "battles")])


## How often the player really wins against the odds the game shows for the same power.
func _report_probes(runs: Array) -> void:
	var bands: Dictionary[int, Array] = {}
	for run: Dictionary in runs:
		for probe: Dictionary in run["probes"]:
			var own: float = probe["own"]
			bands.get_or_add(clampi(floori(5.0 * probe["enemy"] / own), 0, 15), []).append(probe)
	if bands.is_empty():
		return
	print("\n| Enemy / own power | Fights | Really won | Odds shown |")
	print("|---|---|---|---|")
	var keys := bands.keys()
	keys.sort()
	for band: int in keys:
		var fights := bands[band]
		var shown := 0.0
		for probe: Dictionary in fights:
			shown += AutoCombat.win_chance(probe["own"], probe["enemy"], Content.load_default().rules) / fights.size()
		print("| %.1f to %.1f | %d | %d%% | %d%% |" % [band / 5.0, (band + 1) / 5.0, fights.size(),
			roundi(100.0 * fights.filter(func(probe: Dictionary) -> bool: return probe["won"]).size() / fights.size()),
			roundi(100.0 * shown)])


static func _mean_size(runs: Array, key: String) -> float:
	return _mean(runs.map(func(run: Dictionary) -> Dictionary: return {"size": run[key].size()}), "size")


static func _mean(entries: Array, key: String) -> float:
	if entries.is_empty():
		return 0.0
	var total := 0.0
	for entry: Dictionary in entries:
		total += entry[key]
	return total / entries.size()
