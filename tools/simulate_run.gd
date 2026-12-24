extends SceneTree
## NOTE (2026-12-24): written for the rules before camilo's new combat notes (one card per turn, one action per unit, all
## six champions from the start, gold and chests on the map). Update the player below when the new rules are in, before
## trusting its numbers. What it found so far: docs/balance.md.
##
## Plays whole runs of the road to the red castle without a screen (M19-T1), to balance the numbers in data/. Every run
## uses the real rules and the real game data: walking and stamina, days, recruiting, chests, dungeons, XP and card
## offers, and every battle move by move with BattleAI on both sides. Not part of the game or of the tests.
##
##   godot --headless --path . -s tools/simulate_run.gd -- [options]
##     --seeds=200             how many runs
##     --first=1               seed of the first run (split a big batch over several processes with it)
##     --route=random          random (by seed), forest or marsh
##     --dungeons=both         both or none
##     --trips=1               trips home it may make after the first guard (a normal run has one, ROADMAP 4c.4)
##     --probe                 also fight every guard and boss again with 0.5 to 2 times its army, on copies, to see how
##                             strong the player really is against the power rating
##     --out=/tmp/runs.jsonl   write one JSON line per run
##   godot --headless --path . -s tools/simulate_run.gd -- --report /tmp/runs-*.jsonl
##     prints tables for the runs in those files (docs/balance.md)
##
## The simulated player is careful but not clever:
##   - it clears the Green Fields, takes its route, and picks up the gold, chests and cards of every region it crosses;
##   - fights beside the road only when they look safe (OPTIONAL_RATIO), guards when they look fair (GUARD_RATIO) and
##     dungeons with something to spare (DUNGEON_RATIO);
##   - when a guard or boss looks too strong, or the commander is badly hurt, it walks home if that helps and
##     a trip is left (--trips), buys what adds
##     the most power for its gold, and walks back. A trip it still has is used before the last stretch;
##   - deploys its strongest units, wears its best gear, and plays the DECK_SIZE best cards it owns (CARD_RANK).
## It does not use champion card slots, choose targets better than BattleAI, or reload a save: one lost battle ends the
## run. A person should do a little better.

const ROUTES: Dictionary[String, StringName] = {"forest": &"old_forest", "marsh": &"river_marsh"}
const ROUTE_GUARDS: Dictionary[String, String] = {"forest": "g2", "marsh": "g3"}
const LAST_STRETCH: Array[String] = ["l1", "l2", "l3", "l4"]
const OPTIONAL_RATIO := 0.6 ## Enemy / own power below which a fight beside the road is taken.
const GUARD_RATIO := 1.0 ## The same for a guard or a dungeon fight; above it (odds below half) it looks for more troops first.
const DUNGEON_RATIO := 0.65 ## The same for a dungeon's boss on going in: the fights before it cost troops too.
const WORTH_PER_DAY := 0.04 ## A trip home must raise the army's power by this share for each day of walking there and back.
const HURT := 0.35 ## Share of the commander's HP below which it goes home to heal.
const WORTH_AT_LEAST := 0.2 ## And by this share however near home is.
const WAIT_DAYS := 2 ## Days it waits at the base for new creatures when it has gold for them (WAIT_GOLD).
const WAIT_GOLD := 500
const DECK_SIZE := 10
const MAX_DAYS := 90 ## A run this long is stuck.
const MAX_TURNS := 400 ## A battle this long is stuck.
const PROBES: Array[float] = [0.5, 0.7, 0.85, 1.0, 1.2, 1.5, 2.0]
## Cards from best to worst for one play per turn.
const CARD_RANK: Array[StringName] = [&"firestorm", &"rain_of_arrows", &"chain_lightning", &"battle_hymn", &"fire_bolt",
	&"dread", &"stall", &"forced_march", &"mend", &"haste", &"battle_cry", &"slow", &"sunder", &"ambush_orders",
	&"weaken", &"iron_hide", &"quick_draw", &"rally"]

var _content: Content
var _game: GameState
var _world: OverworldState
var _run: Dictionary = {}
var _probe := false
var _max_trips := 1
var _over := false ## The run has ended: lost, won or stuck.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--report"):
		quit(_report(args.slice(args.find("--report") + 1)))
		return
	var options := {"seeds": "200", "first": "1", "route": "random", "dungeons": "both", "trips": "1", "out": ""}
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
	_max_trips = int(options["trips"])
	var lines := PackedStringArray()
	var first := int(options["first"])
	for seed_value in range(first, first + int(options["seeds"])):
		var route: String = options["route"]
		if route == "random":
			route = "forest" if hash("route %d" % seed_value) % 2 == 0 else "marsh"
		_play_run(seed_value, route, options["dungeons"] == "both")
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

func _play_run(seed_value: int, route: String, dungeons: bool) -> void:
	_over = false
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), seed_value)
	_world = _game.overworld
	_run = {"seed": seed_value, "route": route, "dungeons": dungeons, "end": "stuck", "day": 0, "trips": [],
		"castle_day": 0, "level": 1, "castle_level": 0, "battles": [], "probes": []}
	_clear_region(&"green_fields")
	_visit_base()
	_beat_guard("g1")
	if dungeons:
		_clear_dungeon(&"dungeon_01")
	_clear_region(ROUTES[route])
	_beat_guard(ROUTE_GUARDS[route])
	_clear_region(&"ash_mountains")
	if dungeons:
		_clear_dungeon(&"dungeon_02")
	_clear_region(&"ash_mountains") # what looked too strong before the mine
	if _is_home_worth_it():
		_go_home("last stretch: restock")
		if dungeons: # with fresh troops, the boss that was too strong
			for dungeon_id: StringName in [&"dungeon_01", &"dungeon_02"]:
				if not _game.progress.is_dungeon_cleared(dungeon_id):
					_clear_dungeon(dungeon_id)
	for guard in LAST_STRETCH:
		_beat_guard(guard)
	if (_run["trips"] as Array).size() < _max_trips: # gold is no use to a player who will not go home again
		_clear_region(&"red_lands")
	_beat_castle()
	_run["day"] = _world.day
	_run["level"] = _game.commander.level
	_run["power"] = roundi(_own_power())


func _finish(end: String) -> void:
	if not _over:
		_over = true
		_run["end"] = end


## Picks up everything useful in a region, nearest first, and fights what looks safe there.
func _clear_region(region: StringName) -> void:
	while not _over:
		var next := _nearest(func(id: int) -> bool: return _is_wanted(id) and _world.region_at(_world.objects[id]["tile"]) == region)
		if next == -1:
			return
		if _world.objects[next]["type"] == Ids.OBJECT_ENEMY_GROUP:
			_fight_group(next)
		else:
			_walk_to(next)
			_take(next)


func _is_wanted(id: int) -> bool:
	var entry := _world.objects[id]
	match entry["type"]:
		Ids.OBJECT_GEAR_CHEST, Ids.OBJECT_CARD_PICKUP:
			return true
		Ids.OBJECT_RESOURCE_PILE:
			return entry["resource"] == Ids.RESOURCE_GOLD
		Ids.OBJECT_ENEMY_GROUP:
			return not entry.has("guard") and _enemy_power(EnemyArmy.ids_from(entry)) < OPTIONAL_RATIO * _own_power()
	return false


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
		var blocked: bool = preview["zone_object_id"] not in [-1, id]
		if not (preview["path"] as PackedVector2Array).is_empty() and not blocked and preview["cost"] < best_cost:
			best = id
			best_cost = preview["cost"]
	return best


## The least a walk to an object can cost: a straight road.
func _straight_cost(id: int) -> float:
	return _world.party_pos.distance_to(_world.get_object_pos(id)) * _content.rules.move_costs[Ids.TERRAIN_ROAD]


func _take(id: int) -> void:
	if _over or not _world.objects.has(id): # a pile is picked up by walking onto it
		return
	if _world.objects[id]["type"] == Ids.OBJECT_GEAR_CHEST:
		if _game.open_chest(id, _content) == null:
			_finish("stuck")
		_wear_best_gear()
	elif _game.collect_card(id, _content) == null:
		_finish("stuck")


func _find_guard(guard: String) -> int:
	for id: int in _world.objects:
		if _world.objects[id].get("guard", "") == guard:
			return id
	return -1


func _find_type(type: StringName, dungeon_id: StringName = &"") -> int:
	for id: int in _world.objects:
		if _world.objects[id]["type"] == type and (dungeon_id == &"" or _game.get_dungeon_entrance(id) == dungeon_id):
			return id
	return -1


func _beat_guard(guard: String) -> void:
	if _over:
		return
	var id := _find_guard(guard)
	if id == -1: # already beaten on a way home
		return
	_get_ready_for(guard, EnemyArmy.ids_from(_world.objects[id]), false)
	_fight_group(id)


func _beat_castle() -> void:
	if _over:
		return
	var id := _find_type(Ids.OBJECT_RED_CASTLE)
	_get_ready_for("castle", EnemyArmy.ids_from(_world.objects[id]), false)
	_walk_to(id)
	if _over:
		return
	_run["castle_day"] = _world.day
	_run["castle_level"] = _game.commander.level
	if _battle("castle", id, _game.get_enemy_army(id)):
		_finish("won")


func _clear_dungeon(dungeon_id: StringName) -> void:
	if _over:
		return
	var layout := DungeonData.load_file(DungeonData.path_for(dungeon_id))
	var hardest: Array[StringName] = []
	for encounter in layout.encounters:
		var ids := EnemyArmy.ids_from(encounter)
		if _enemy_power(ids) > _enemy_power(hardest):
			hardest = ids
	_get_ready_for(dungeon_id, hardest, true)
	var entrance := _find_type(Ids.OBJECT_DUNGEON_ENTRANCE, dungeon_id)
	_walk_to(entrance)
	if _over:
		return
	if not _game.enter_dungeon(entrance, layout):
		_finish("stuck")
		return
	for encounter in layout.encounters:
		var ids := EnemyArmy.ids_from(encounter)
		# Too weak for what is left: out again, without the boss's reward.
		if _enemy_power(ids) > GUARD_RATIO * _own_power(true):
			_run["left_" + dungeon_id] = true
			break
		if not _battle(encounter["id"], encounter["id"], ids):
			return
	_game.leave_dungeon()
	_wear_best_gear()


# --- Walking ----------------------------------------------------------------------------------

## Walks onto an object, or up to an enemy group's zone, ending days on the way. A group whose zone lies on the way is
## fought first.
func _walk_to(id: int) -> void:
	while not _over:
		var pos := _world.get_object_pos(id)
		if _world.party_pos.distance_to(pos) < 0.001:
			return
		var result := _world.move_party_to(pos)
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
				OverworldState.EVENT_ENEMY_ZONE_ENTERED:
					if event["object_id"] == id:
						return
					var other: int = event["object_id"]
					_battle(_world.objects[other].get("guard", "road"), other, _game.get_enemy_army(other))


func _end_day() -> void:
	_world.end_day(_game.army, _content.rules)
	_game.recruiting.on_new_day(_world.day, _content.units, _content.rules)
	if _world.day > MAX_DAYS:
		_finish("stuck")


func _fight_group(id: int) -> void:
	_walk_to(id)
	if not _over:
		_battle(_world.objects[id].get("guard", "field %d" % id), id, _game.get_enemy_army(id))


# --- Troops -----------------------------------------------------------------------------------

## Goes home first when the enemy looks too strong or the commander is badly hurt, and the trip would help.
func _get_ready_for(name: String, enemy: Array[StringName], in_dungeon: bool) -> void:
	var commander := _game.commander
	var hurt := commander.current_hp < HURT * commander.get_max_hp(_content.rules)
	var limit := DUNGEON_RATIO if in_dungeon else GUARD_RATIO
	var too_strong := _enemy_power(enemy) > limit * _own_power(in_dungeon)
	if (hurt or too_strong) and _is_home_worth_it():
		_go_home("%s: %s" % [name, "hurt" if hurt else "too strong"])


## A trip home to heal and buy troops; `reason` is only for the run's record. The next walk leads back.
func _go_home(reason: String) -> void:
	if _over:
		return
	var before := _own_power()
	var day := _world.day
	var gold := _world.get_resource(Ids.RESOURCE_GOLD)
	_visit_base()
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
	_shop(_game.army, _world.resources, _game.recruiting.available, true)
	var growth_day := _game.recruiting.last_growth_day + _content.rules.growth_interval_days
	if growth_day - _world.day <= WAIT_DAYS and _world.get_resource(Ids.RESOURCE_GOLD) >= WAIT_GOLD:
		while _world.day < growth_day and not _over:
			_end_day()
		_shop(_game.army, _world.resources, _game.recruiting.available, true)


func _is_home_worth_it() -> bool:
	if _over or (_run["trips"] as Array).size() >= _max_trips:
		return false
	var there := _world.preview_path_to(_world.get_object_pos(_find_type(Ids.OBJECT_TOWN)))
	var days := 2.0 * float(there["cost"]) / OverworldNav.daily_stamina(_game.army, _content.rules)
	return _power_after_shopping() > (1.0 + maxf(WORTH_AT_LEAST, WORTH_PER_DAY * days)) * _own_power()


## What the army's power would be after healing and spending its gold at the base.
func _power_after_shopping() -> float:
	var army := Army.new()
	for stack in _game.army.stacks:
		army.add_creatures(stack.type, stack.count, _content.rules)
	for champion in _game.army.champions:
		army.add_champion(champion.type)
	_shop(army, _world.resources.duplicate(), _game.recruiting.available.duplicate(), false)
	return _units_power(army, false) * _bonus() \
		+ PowerRating.creature_power(_game.commander.type, _content.rules)


## Buys, again and again, whatever adds the most power on the field for its price. `real` buys through Recruiting;
## otherwise only the copies handed in change.
func _shop(army: Army, resources: Dictionary, available: Dictionary, real: bool) -> void:
	while true:
		var gold: int = resources[Ids.RESOURCE_GOLD]
		var before := _units_power(army, false)
		var best: UnitTypeData = null
		var best_amount := 0
		var best_worth := 0.0
		for type_id: StringName in available:
			var type := _content.units.get_by_id(type_id) as UnitTypeData
			var amount := mini(available[type_id], floori(float(gold) / type.gold_cost))
			if amount < 1 or (army.find_stack(type_id) == null and army.stacks.size() >= _content.rules.army_max_stacks):
				continue
			var trial := Army.new()
			for stack in army.stacks:
				trial.add_creatures(stack.type, stack.count, _content.rules)
			trial.champions = army.champions
			trial.add_creatures(type, amount, _content.rules)
			var worth := (_units_power(trial, false) - before) / Recruiting.price(type, amount)
			if worth > best_worth:
				best = type
				best_amount = amount
				best_worth = worth
		if best == null:
			return
		if real:
			_game.recruiting.buy(best.id, best_amount, army, _world, _content.units, _content.rules)
		else:
			army.add_creatures(best, best_amount, _content.rules)
			resources[Ids.RESOURCE_GOLD] = gold - Recruiting.price(best, best_amount)
			available[best.id] -= best_amount


## The units that would be deployed: the strongest ones that fit in the slots.
func _best_units(army: Army, in_dungeon: bool) -> Array[StackState]:
	var units: Array[StackState] = []
	units.append_array(army.stacks)
	units.append_array(army.champions)
	units = units.filter(func(unit: StackState) -> bool:
		return not unit.is_dead() and not (in_dungeon and unit.type.size > _content.rules.max_dungeon_unit_size))
	units.sort_custom(func(a: StackState, b: StackState) -> bool:
		return PowerRating.stack_power(a, _content.rules) > PowerRating.stack_power(b, _content.rules))
	return units.slice(0, _content.rules.get_deploy_slots(Ids.ARENA_DUNGEON if in_dungeon else Ids.ARENA_OVERWORLD))


func _units_power(army: Army, in_dungeon: bool) -> float:
	return PowerRating.stacks_power(_best_units(army, in_dungeon), _content.rules, _game.commander.gear)


func _bonus() -> float:
	var tiers := 0.0
	var deck := _game.collection.get_equipped_ids()
	for instance_id in deck:
		tiers += (_content.cards.get_by_id(_game.collection.get_card_id(instance_id)) as CardData).tier
	return 1.0 + PowerRating.hero_bonus(_game.commander, tiers / maxi(deck.size(), 1), _content.rules)


## Power of what the player would put on the field, as the game's odds count it (AutoCombat.player_power).
func _own_power(in_dungeon: bool = false) -> float:
	return _units_power(_game.army, in_dungeon) * _bonus() + PowerRating.commander_power(_game.commander, _content.rules)


func _enemy_power(ids: Array[StringName]) -> float:
	return PowerRating.stacks_power(GameState.make_enemy_stacks(ids, _content), _content.rules)


# --- Gear and cards ---------------------------------------------------------------------------

func _wear_best_gear() -> void:
	for item in _game.commander.gear.owned:
		var worn := _game.commander.gear.get_equipped(item.slot)
		if worn == null or worn.tier < item.tier:
			_game.commander.equip_gear(item.id, _content.rules)


func _pick_cards() -> void:
	while not _game.commander.get_offer().is_empty():
		var offer := _game.commander.get_offer()
		var best := offer[0]
		for card_id in offer:
			if CARD_RANK.find(card_id) < CARD_RANK.find(best):
				best = card_id
		_game.choose_offer(best)
	var ranked := _game.collection.get_instance_ids()
	ranked.sort_custom(func(a: int, b: int) -> bool:
		var rank_a := CARD_RANK.find(_game.collection.get_card_id(a))
		var rank_b := CARD_RANK.find(_game.collection.get_card_id(b))
		return rank_a < rank_b if rank_a != rank_b else a < b)
	for i in ranked.size():
		if i < DECK_SIZE:
			_game.collection.equip(ranked[i])
		else:
			_game.collection.unequip(ranked[i])


# --- Battles ----------------------------------------------------------------------------------

## Fights a battle and applies its result. False when it was lost (the run is then over).
func _battle(name: String, source_id: Variant, enemy_ids: Array[StringName]) -> bool:
	if _over:
		return false
	var in_dungeon := _game.location == GameState.Location.DUNGEON
	var deployment := _deploy(in_dungeon, enemy_ids)
	if _probe and (name in LAST_STRETCH or name.begins_with("g") or name == "castle" or in_dungeon):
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
	(_run["battles"] as Array).append({"name": name, "day": _world.day, "own": roundi(own), "enemy": roundi(enemy),
		"won": won, "left": snappedf(_units_power(_game.army, in_dungeon) / units_before, 0.01),
		"commander": snappedf(float(_game.commander.current_hp) / _game.commander.get_max_hp(_content.rules), 0.01),
		"level": _game.commander.level})
	if not won:
		_finish("lost to %s" % name)
		return false
	_wear_best_gear()
	_pick_cards()
	return true


## The strongest units, fighters in front and shooters behind them, each as close to the middle row as it fits.
func _deploy(in_dungeon: bool, enemy_ids: Array[StringName]) -> Deployment:
	var arena := Ids.ARENA_DUNGEON if in_dungeon else Ids.ARENA_OVERWORLD
	var deployment := Deployment.create(arena, _game.army, _game.commander, GameState.make_enemy_stacks(enemy_ids, _content),
		_content.rules)
	var rows := _content.rules.get_battle_grid_size(arena).y
	for unit in _best_units(_game.army, in_dungeon):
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
	return deployment


## Plays a started battle to its end, BattleAI on both sides. False when it does not end.
func _fight_out(battle: BattleState) -> bool:
	for turn in MAX_TURNS:
		var card := BattleAI.choose_card(battle)
		while not card.is_empty():
			if not battle.play_card(card["instance_id"], card["target_id"], card["target_tile"]).ok:
				return false
			card = BattleAI.choose_card(battle)
		if battle.is_battle_over:
			return true
		for action in BattleAI.choose_actions(battle, battle.active_unit_id):
			if not battle.apply_action(action).ok:
				return false
		if battle.is_battle_over:
			return true
	return false


## The same battle against 0.5 to 2 times the enemy, on copies and with dice of its own: the run is not touched.
func _probe_battle(name: String, deployment: Deployment, enemy_ids: Array[StringName]) -> void:
	for scale in PROBES:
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
			var own := AutoCombat.player_power(battle)
			var units := own - PowerRating.commander_power(_game.commander, _content.rules)
			var enemy := AutoCombat.enemy_power(battle)
			if _fight_out(battle):
				(_run["probes"] as Array).append({"name": name, "own": roundi(own), "units": roundi(units / _bonus()),
					"enemy": roundi(enemy), "won": battle.outcome == Ids.SIDE_HERO, "level": _game.commander.level,
					"sp": _game.commander.get_spell_power(), "kn": _game.commander.get_knowledge()})


# --- Report -----------------------------------------------------------------------------------

func _report(paths: PackedStringArray) -> int:
	var runs: Array = []
	for path in paths:
		for line in FileAccess.get_file_as_string(path).split("\n", false):
			runs.append(JSON.parse_string(line))
	if runs.is_empty():
		printerr("no runs to report")
		return 1
	print("| Runs | Number | Won | Reached the castle | Day at the castle: average, middle half | Trips home | Level at the castle |")
	print("|---|---|---|---|---|---|---|")
	for dungeons: bool in [true, false]:
		for route: String in ["", "forest", "marsh"]:
			var some := runs.filter(func(run: Dictionary) -> bool:
				return run["dungeons"] == dungeons and (route == "" or run["route"] == route))
			if not some.is_empty():
				_report_line("%s, %s" % ["both dungeons" if dungeons else "no dungeons", route if route != "" else "all"], some)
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
	_report_probes(runs)
	return 0


func _report_line(label: String, runs: Array) -> void:
	var there := runs.filter(func(run: Dictionary) -> bool: return run["castle_day"] > 0)
	var won := runs.filter(func(run: Dictionary) -> bool: return run["end"] == "won")
	var days := there.map(func(run: Dictionary) -> int: return int(run["castle_day"]))
	days.sort()
	var middle := "-"
	if not days.is_empty():
		@warning_ignore("integer_division")
		middle = "%.1f, %d to %d" % [_mean(there, "castle_day"), days[days.size() / 4], days[days.size() * 3 / 4]]
	print("| %s | %d | %d%% | %d%% | %s | %.1f | %.1f |" % [label, runs.size(), roundi(100.0 * won.size() / runs.size()),
		roundi(100.0 * there.size() / runs.size()), middle, _mean(there.map(func(run: Dictionary) -> Dictionary: return {"trips": run["trips"].size()}), "trips"),
		_mean(there, "castle_level")])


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


static func _mean(entries: Array, key: String) -> float:
	if entries.is_empty():
		return 0.0
	var total := 0.0
	for entry: Dictionary in entries:
		total += entry[key]
	return total / entries.size()
