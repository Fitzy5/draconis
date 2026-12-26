extends "res://tools/simulate_run.gd"
## Fights thousands of battles between mixed armies without a screen, to check the power rating (PowerRating) and the win
## chance shown before auto combat (AutoCombat) against what really happens. Uses the real rules and data and BattleAI on
## both sides, like simulate_run.gd, from which it takes how a player deploys, casts and picks offers. Not part of the game
## or of the tests.
##
##   godot --headless --path . -s tools/measure_power.gd -- [--battles=500] [--first=1] [--commanders=0.25] --out=/tmp/power-0.jsonl
##     one JSON line per battle; split a big batch over processes with --first (the number of the first battle)
##   godot --headless --path . -s tools/measure_power.gd -- --report /tmp/power-*.jsonl
##     prints how often the player really won against the odds of the numbers now in data/
##
## A battle by its number: a commander of level 1 to 14 with offers, gear and passives to match, 1 to 5 creature stacks, up to
## 3 heroes, sometimes allies, on the big or the small field. A third of the enemies are armies of the game, the others are
## 1 to 5 random stacks, a quarter of them with a random enemy commander; both are scaled to be near an even fight.
## --commanders=1.0 gives every random army a commander (and leaves out the armies of the game), to measure those.

const MAX_LEVEL := 14
const ENEMY_SPREAD := Vector2(0.45, 2.0) ## Enemy / own power, drawn evenly on a log scale.
const UNITS_POWER := Vector2(800.0, 3000.0) ## Power of the player's creatures at level 1, before upgrades.
const UNITS_GROWTH := 1.2 ## And times this for each level.
const REAL_SHARE := 0.35 ## Enemies that are armies of the game.
const HEROES: Array[StringName] = [&"knight", &"archer", &"mage", &"cleric", &"rogue", &"shaman"]

var _commander_share := 0.25 ## Random enemies that are led by a commander.
var _dice := Rng.new()
var _armies: Array[Dictionary] = [] ## Every enemy army of the game, {unit id: count}.
var _friends: Array[StackState] = []


func _initialize() -> void:
	_content = Content.load_default()
	var battles := 500
	var first := 1
	var out := ""
	var args := OS.get_cmdline_user_args()
	if args.has("--report"):
		_report_odds(args.slice(args.find("--report") + 1))
		quit()
		return
	for arg in args:
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--battles": battles = int(value)
			"--first": first = int(value)
			"--out": out = value
			"--commanders": _commander_share = float(value)
	_start_game(1)
	_collect_armies()
	var file := FileAccess.open(out, FileAccess.WRITE)
	for number in range(first, first + battles):
		var line := _measure(number)
		if not line.is_empty():
			file.store_line(JSON.stringify(line))
	file.close()
	quit()


func _collect_armies() -> void:
	for id: int in _world.objects:
		_add_army(EnemyArmy.ids_from(_world.objects[id]))
	for encounter: EncounterData in _content.encounters.get_all():
		_add_army(EnemyArmy.ids_from({EnemyArmy.KEY: encounter.army}))
	for file in DirAccess.get_files_at("res://data/dungeons"):
		for encounter: Dictionary in DungeonData.load_file("res://data/dungeons/" + file).encounters:
			_add_army(EnemyArmy.ids_from(encounter))


func _add_army(ids: Array[StringName]) -> void:
	var army := {}
	for id in ids:
		army[id] = army.get(id, 0) + 1
	if not army.is_empty() and not _armies.has(army):
		_armies.append(army)


func _measure(number: int) -> Dictionary:
	_dice.set_seed(hash("power %d" % number))
	_make_player(_dice.roll(1, MAX_LEVEL))
	var in_dungeon := _dice.chance(0.3)
	_friends.clear()
	if not in_dungeon and _dice.chance(0.2):
		var factions: Array[StringName] = Ids.FACTIONS.duplicate()
		_dice.shuffle(factions)
		_friends = FactionAllies.make_stacks(factions.slice(0, _dice.roll(1, 2)), _content)
	var target := _log_between(ENEMY_SPREAD) * _own_power(in_dungeon, true)
	var enemies := _make_enemy(target, in_dungeon)
	if enemies.is_empty():
		return {}
	var setup := _deploy_against(enemies, in_dungeon).make_setup()
	setup.rng.set_seed(hash("battle %d" % number))
	setup.collection = _game.collection
	setup.cards = _content.cards
	setup.enemies = enemies
	var battle := BattleState.new()
	if not battle.setup(setup) or not battle.start().ok:
		return {}
	var line := _describe_battle(battle)
	line["n"] = number
	if not _fight_out(battle):
		return {}
	line["won"] = battle.outcome == Ids.SIDE_HERO
	line["left"] = 0.0 # of the winner's units, as a share of their HP
	var before := 0.0
	for stack: StackState in battle.stacks.values():
		if stack.side == battle.outcome and stack.unit_id != battle.commander_unit_id and stack.split_from == -1:
			var whole := battle.get_whole_stack(stack.unit_id)
			before += whole.start_count * whole.type.hp
			line["left"] += whole.get_total_hp()
	line["left"] = line["left"] / maxf(before, 1.0)
	return line


## A commander of this level with a random army, everything drawn with _dice.
func _make_player(level: int) -> void:
	var rules := _content.rules
	var commander := CommanderState.create(_content.units.get_by_id(rules.starter_commander) as UnitTypeData, rules)
	_game.commander = commander
	_game.army = Army.new()
	_game.collection = CardCollection.new()
	for card_id in rules.starter_cards:
		_game.collection.add_card(card_id)
	for next in range(2, level + 1): # one at a time: an offer depends on the skills learned before
		HeroProgression.add_xp(commander, HeroProgression.xp_for_level(next, rules) - commander.xp, _content.cards, _dice,
			rules, _content.skills, null, _game.collection)
		var offer := commander.get_offer().duplicate()
		if _dice.chance(0.5):
			_dice.shuffle(offer)
		else:
			offer.sort_custom(func(a: StringName, b: StringName) -> bool: return _pick_place(a) < _pick_place(b))
		HeroProgression.choose_offer(commander, offer[0], _game.collection, _content.skills, rules)
	for i in _dice.roll(0, level): # spells found on the way
		_game.collection.add_card((_pick(_content.cards.get_all()) as CardData).id)
	for item: GearData in _content.gear.get_all():
		if item.tier <= 1 + level / 4 and _dice.chance(0.5):
			commander.gear.add_item(item)
	for item: HeroGearData in _content.hero_gear.get_all():
		if item.tier <= 1 + level / 4 and _dice.chance(0.4):
			commander.hero_gear.add_item(item)
	_wear_best_gear()
	for passive: PassiveData in _content.passives.get_all():
		for time in passive.max_times:
			if _dice.chance(level / 30.0):
				commander.passives.add(passive)
	commander.current_hp = commander.get_max_hp(rules)
	if _dice.chance(0.25):
		commander.current_hp = roundi(commander.current_hp * _dice.roll(30, 99) / 100.0)

	var types: Array = _content.units.get_all().filter(func(type: UnitTypeData) -> bool: return Recruiting.is_for_sale(type) and type.tier <= 2 + level / 3)
	_dice.shuffle(types)
	types = types.slice(0, _dice.roll(1, 5))
	for type: UnitTypeData in types:
		for path: UpgradePathData in _content.upgrades.get_all():
			var upgrade := _dice.roll(0, mini(level / 2, UpgradePathData.LEVELS))
			if upgrade > 0:
				commander.upgrades.set_level(type.id, path, upgrade)
	var total := _log_between(UNITS_POWER) * pow(UNITS_GROWTH, level - 1)
	var counts := _split_power(total, types)
	for type: UnitTypeData in counts:
		_game.army.add_creatures(type, counts[type], rules)
	var heroes: Array[StringName] = HEROES.duplicate()
	_dice.shuffle(heroes)
	for id in heroes.slice(0, _dice.roll(0, 6)):
		_game.army.add_champion(_content.units.get_by_id(id) as UnitTypeData)
		commander.hero_ranks.xp[id] = _dice.roll(commander.xp / 4, commander.xp)
	for champion in _game.army.champions:
		champion.top_hp = BaseStats.max_hp(champion.type, commander)


## An army of about this power: one of the game's, or random stacks. Empty when it cannot be made.
func _make_enemy(power: float, in_dungeon: bool) -> Array[StackState]:
	var counts: Dictionary[UnitTypeData, int] = {}
	if _commander_share < 1.0 and _dice.chance(REAL_SHARE):
		var army: Dictionary = _pick(_armies)
		var whole := 0.0
		for id: StringName in army:
			var type := _content.units.get_by_id(id) as UnitTypeData
			if type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER: # always one, whatever the size of its army
				counts[type] = 1
				power = maxf(power - PowerRating.creature_power(type, _content.rules), 1.0)
			else:
				whole += army[id] * PowerRating.creature_power(type, _content.rules)
		for id: StringName in army:
			var type := _content.units.get_by_id(id) as UnitTypeData
			if not counts.has(type):
				counts[type] = maxi(1, roundi(army[id] * power / whole))
	else:
		var types: Array = _content.units.get_all().filter(func(type: UnitTypeData) -> bool:
			return type.kind == Ids.UNIT_KIND_CREATURE)
		_dice.shuffle(types)
		var leader: UnitTypeData = null
		if _dice.chance(_commander_share):
			leader = _pick(_content.units.get_all().filter(func(type: UnitTypeData) -> bool:
				return type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER))
			power = maxf(power - PowerRating.creature_power(leader, _content.rules), 1.0)
		counts = _split_power(power, types.slice(0, _dice.roll(1, 5)))
		if leader != null:
			counts[leader] = 1
	var stacks: Array[StackState] = []
	for type in counts:
		if in_dungeon and type.size > _content.rules.max_dungeon_unit_size:
			continue
		stacks.append(StackState.from_type(-1, type, Ids.SIDE_ENEMY, counts[type]))
	return stacks


## Splits an amount of power over unit types with random shares, at least one creature each.
func _split_power(power: float, types: Array) -> Dictionary[UnitTypeData, int]:
	var shares := types.map(func(_type: UnitTypeData) -> float: return _dice.roll(15, 100) / 100.0)
	var sum: float = shares.reduce(func(total: float, share: float) -> float: return total + share, 0.0)
	var counts: Dictionary[UnitTypeData, int] = {}
	for i in types.size():
		counts[types[i]] = maxi(1, roundi(power * shares[i] / sum / PowerRating.creature_power(types[i], _content.rules)))
	return counts


func _deploy_against(enemies: Array[StackState], in_dungeon: bool) -> Deployment:
	var arena := Ids.ARENA_DUNGEON if in_dungeon else Ids.ARENA_OVERWORLD
	var deployment := Deployment.create(arena, _game.army, _game.commander, enemies, _content.rules, _friends)
	_place_units(deployment, _best_units(_game.army, in_dungeon) + _friends)
	return deployment


func _find_allies() -> Array[StackState]:
	return _friends


func _log_between(limits: Vector2) -> float:
	return limits.x * pow(limits.y / limits.x, _dice.roll(0, 10000) / 10000.0)


func _pick(items: Array) -> Variant:
	return items[_dice.roll(0, items.size() - 1)]


## The odds the numbers in data/ give for the armies in the files, against how often the player won.
## Reads the files of this tool and those of simulate_run.gd --probe. The powers are worked out again with the numbers that
## are in data/ now, so a change of numbers needs no new battles.
func _report_odds(paths: PackedStringArray) -> void:
	var bands: Dictionary[int, Array] = {}
	for path in paths:
		for line in FileAccess.get_file_as_string(path).split("\n", false):
			var entry: Dictionary = JSON.parse_string(line)
			for fight: Dictionary in entry.get("probes", [entry]):
				var odds := _odds_now(fight)
				bands.get_or_add(mini(floori(odds * 10.0), 9), []).append([odds, float(fight["won"])])
	print("| Odds shown | Battles | Odds on average | Really won |")
	print("|---|---|---|---|")
	var keys := bands.keys()
	keys.sort()
	for band: int in keys:
		var fights := bands[band]
		var sums := Vector2.ZERO
		for fight: Array in fights:
			sums += Vector2(fight[0], fight[1])
		print("| %d%% to %d%% | %d | %d%% | %d%% |" % [band * 10, band * 10 + 10, fights.size(),
			roundi(100.0 * sums.x / fights.size()), roundi(100.0 * sums.y / fights.size())])


func _odds_now(fight: Dictionary) -> float:
	var rules := _content.rules
	var powers: Dictionary[String, Array] = {"own_units": [], "enemy_units": []}
	var commander_power := 0.0
	for side in powers:
		for unit: Dictionary in fight[side]:
			var type := _content.units.get_by_id(StringName(unit["id"])) as UnitTypeData
			if type.kind == Ids.UNIT_KIND_COMMANDER:
				commander_power = unit["stats"] * type.power_factor
			else:
				powers[side].append(unit["stats"] * type.power_factor)
	var own: Array[float] = []
	own.assign(powers["own_units"])
	var enemy: Array[float] = []
	enemy.assign(powers["enemy_units"])
	var bonus: float = rules.hero_bonus_sp_kn_weight * (fight["sp"] + fight["kn"]) + rules.hero_bonus_skill_weight * fight["skills"] \
		+ rules.hero_bonus_tier_weight * maxf(0.0, fight["tier"] - 1.0)
	return AutoCombat.win_chance(PowerRating.combine(own, rules) * (1.0 + bonus) + commander_power,
		PowerRating.combine(enemy, rules), rules)
