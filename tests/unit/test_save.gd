extends GutTest
## M7-T1, version 3 in M22-T9: the save format. A played game (moved, battles won on the overworld and in a dungeon,
## an encounter reached, cards looted, removed and unequipped, a day ended, dice rolled) is saved and loaded, and
## every field is compared one by one. Then: missing fields load with the new-game defaults, and corrupt
## files return an error (never a crash, never a push_error). Files go to a test folder under user://,
## except one test that checks the real user://saves/slot_N.json path and removes its file afterwards.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const BigArmy := preload("res://tests/fixtures/big_army.gd")
const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const TEST_DIR := "user://test_saves_m7"
## A real save written by the last version 1 build (new game, one day ended, a hurt hero).
const V1_SAVE := "res://tests/fixtures/saves/old_save_v1.json"
const SEED := 7007
## A seed above 2^53, so a JSON number (a double) could not hold it exactly.
const BIG_SEED := 9007199254740993

var _content: Content
var _layout: DungeonData


func before_all() -> void:
	_content = Content.load_default()
	_layout = DungeonData.load_file(DungeonData.path_for(&"dungeon_01"))


func after_each() -> void:
	_remove_dir(TEST_DIR)


func _remove_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file_name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute("%s/%s" % [dir, file_name])
	DirAccess.remove_absolute(dir)


func _new_game(seed_value: int = SEED) -> GameState:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), seed_value)
	assert_not_null(game, "new game builds")
	AllChampions.add_to(game, _content)
	BigArmy.add_to(game, _content)
	return game


func _object_of_type(game: GameState, object_type: StringName) -> int:
	var ids := game.overworld.objects.keys()
	ids.sort()
	for object_id: int in ids:
		if game.overworld.objects[object_id]["type"] == object_type:
			return object_id
	return -1


## Plays the battle against `source_id` through GameState with the first units that fit, and wins it with
## `damage` HP lost by the first deployed stack.
func _win_battle(game: GameState, source_id: Variant, enemy_ids: Array[StringName], damage: int) -> void:
	var placements: Array[BattleState.Placement] = []
	for unit: StackState in [game.army.stacks[0], game.army.get_champion(&"rogue")]:
		var placement := BattleState.Placement.new()
		placement.source = unit
		placement.anchor = Vector2i(1, placements.size())
		placements.append(placement)
	var setup := game.begin_battle(source_id, enemy_ids, placements, _content)
	assert_not_null(setup)
	var battle := BattleState.new()
	assert_true(battle.setup(setup))
	battle.start()
	battle.stacks[2].take_damage(damage)
	ForceBattle.win(battle)
	assert_not_null(game.apply_battle_result(battle.get_result(), _content))
	assert_true(game.choose_loot(true, _content))


func _win_overworld_battle(game: GameState) -> void:
	var group := _object_of_type(game, Ids.OBJECT_ENEMY_GROUP)
	game.overworld.place_party(game.overworld.objects[group]["tile"])
	_win_battle(game, group, [&"goblin", &"wolf"] as Array[StringName], 200)


## A game with as many fields away from their defaults as the rules allow, ending on the overworld.
func _played_game(seed_value: int = SEED) -> GameState:
	var game := _new_game(seed_value)
	var world := game.overworld
	# Walk onto an encounter; it stays on the map.
	var encounter := _object_of_type(game, Ids.OBJECT_ENCOUNTER)
	world.place_party(world.objects[encounter]["tile"] + Vector2i(1, 0) if world.is_passable(
		world.objects[encounter]["tile"] + Vector2i(1, 0)) else world.objects[encounter]["tile"] + Vector2i(-1, 0))
	world.stamina = 50
	assert_true(world.move_party_to(world.get_object_pos(encounter)).ok, "walked onto the encounter")
	_win_overworld_battle(game)
	assert_lt(game.army.find_stack(&"swordsman").count, 30, "the battle cost creatures")
	# Cards: remove one (its id is never reused) and unequip another.
	game.collection.remove_card(3)
	game.collection.unequip(5)
	game.collection.equip(5) # equip order now differs from instance order
	game.collection.unequip(1)
	# Army and commander (M10-T3): losses, a new stack, a hurt champion, a level-3 commander.
	game.army.set_creature_count(&"swordsman", 17)
	game.army.remove_stack(&"bowman")
	game.army.add_creatures(_content.units.get_by_id(&"griffin") as UnitTypeData, 3, _content.rules)
	game.army.get_champion(&"mage").top_hp = 1
	game.commander.level = 3
	game.commander.xp = 345
	game.commander.spell_power = 4
	game.commander.knowledge = 3
	game.commander.current_hp = 271
	# Two level-up offers not picked yet (M12-T1).
	game.commander.pending_offers = [[&"mend", &"haste", &"sunder"] as Array[StringName],
		[&"dread", &"mend", &"slow"] as Array[StringName]]
	# Gear and progress on the road (M15-T1): three items found, one worn; the other dungeon cleared, the game won.
	for item_id: StringName in [&"old_tome", &"chain_mail", &"banner_of_war"]:
		game.army.add_gear(_content.gear.get_by_id(item_id) as GearData)
	var hp := game.commander.current_hp # above the maximum, to see it saved
	assert_true(game.equip_item(&"commander", _content.gear.get_by_id(&"chain_mail") as GearData, _content.rules))
	game.commander.current_hp = hp
	assert_true(game.progress.mark_dungeon_cleared(&"dungeon_02"))
	# The town and equipment for the stacks: one worn, two of the same in the bag. Three extra days for the objectives.
	world.add_resource(Ids.RESOURCE_GOLD, 3000)
	for building_id: StringName in [Ids.BUILDING_TOWN_HALL, Ids.BUILDING_ARCANE_TOWER, Ids.BUILDING_EQUIPMENT_SHOP]:
		assert_true(game.build(building_id, _content).ok)
	assert_eq(game.settlement.stock.size(), _content.rules.shop_size)
	var boots := _content.gear.get_by_id(&"marching_boots") as GearData
	for i in 3:
		game.army.add_gear(boots)
	assert_true(game.equip_item(&"swordsman", boots, _content.rules))
	# Unit levels: XP that is not whole, traits picked and one more on offer.
	game.army.find_stack(&"swordsman").xp = 27.375
	for i in 2:
		game.roll_trait_offers(_content)
		var swords := game.army.find_stack(&"swordsman")
		assert_true(game.pick_trait(&"swordsman", swords.trait_offer[i].id, _content))
	game.progress.extra_days = 3
	# Act 1 (M22-T1): passives, a friendly faction, story moments shown.
	for passive_id: StringName in [&"wide_front", &"war_band", &"war_band"]:
		assert_true(game.commander.passives.add(_content.passives.get_by_id(passive_id) as PassiveData))
	assert_true(game.progress.add_faction(Ids.FACTION_MINERS))
	for beat_id: StringName in [&"the_company", &"night_of_red_banners"]:
		assert_true(game.progress.mark_beat_seen(beat_id))
	game.progress.battles_won = 9
	game.progress.won = true
	# Recruiting (M12-T3): creatures bought, paid with gold added for it.
	world.add_resource(Ids.RESOURCE_GOLD, 180)
	assert_true(game.recruiting.buy(&"skirmisher", 4, game.army, world, _content.units, _content.rules).ok)
	# A day passes, then some stamina is spent and dice are rolled.
	assert_true(world.end_day(_content.rules, game.commander).ok)
	world.add_resource(Ids.RESOURCE_GOLD, 9)
	assert_true(world.move_party_to(world.party_pos + Vector2(1.0, 0.0)).ok, "a step")
	world.stamina = 13.25
	for i in 17:
		game.rng.d20()
	return game


## The played game, gone into dungeon_01 with one encounter beaten and the player turned somewhere else.
func _played_game_in_dungeon(seed_value: int = SEED) -> GameState:
	var game := _played_game(seed_value)
	var entrance := _object_of_type(game, Ids.OBJECT_DUNGEON_ENTRANCE)
	game.overworld.place_party(game.overworld.objects[entrance]["tile"])
	assert_true(game.enter_dungeon(entrance, _layout), "entered the dungeon")
	var encounter_id: StringName = _layout.encounters[0]["id"]
	_win_battle(game, encounter_id, _layout.encounters[0]["enemies"], 5)
	game.dungeon.set_player_pose(_layout.encounter_position(encounter_id) + Vector3(0.123456789, 0.0, -0.3333333),
		1.2345678901234)
	return game


func _round_trip(game: GameState) -> GameState:
	var result := SaveSystem.from_json(SaveSystem.to_json(game), _content)
	assert_true(result.ok, "loads: %s" % result.error)
	return result.state


## Every saved field of `loaded` equals `original`, one by one.
func _assert_same_game(loaded: GameState, original: GameState) -> void:
	assert_not_null(loaded)
	if loaded == null:
		return
	assert_ne(loaded, original, "a new object")
	# Army and commander (M10-T3).
	for pair: Array in [[loaded.army.stacks, original.army.stacks], [loaded.army.champions, original.army.champions]]:
		assert_eq(pair[0].size(), pair[1].size(), "army size")
		for i in mini(pair[0].size(), pair[1].size()):
			var a: StackState = pair[0][i]
			var b: StackState = pair[1][i]
			assert_eq(a.type, b.type, "unit %d type" % i)
			assert_eq([a.count, a.start_count, a.top_hp, a.side], [b.count, b.start_count, b.top_hp, b.side], "unit %d" % i)
			assert_eq([a.xp, a.traits, a.trait_offer, a.gear], [b.xp, b.traits, b.trait_offer, b.gear], "unit %d training" % i)
	assert_eq(loaded.commander.type, original.commander.type, "commander type")
	assert_eq([loaded.commander.level, loaded.commander.xp, loaded.commander.spell_power, loaded.commander.knowledge,
		loaded.commander.current_hp], [original.commander.level, original.commander.xp, original.commander.spell_power,
		original.commander.knowledge, original.commander.current_hp], "commander")
	assert_eq(loaded.commander.pending_offers, original.commander.pending_offers, "level-up offers, in order")
	assert_eq(loaded.commander.gear.worn, original.commander.gear.worn, "gear worn")
	assert_eq(loaded.progress.extra_days, original.progress.extra_days, "extra days")
	assert_eq(SaveSystem.to_dict(loaded)["commander"]["passives"], SaveSystem.to_dict(original)["commander"]["passives"],
		"passives and times found")
	assert_eq(loaded.progress.factions, original.progress.factions, "friendly factions")
	assert_eq(loaded.progress.seen_beats, original.progress.seen_beats, "story moments shown")
	assert_eq(loaded.overworld.visited_regions, original.overworld.visited_regions, "regions entered")
	assert_eq([loaded.progress.cleared_dungeons, loaded.progress.battles_won, loaded.progress.won],
		[original.progress.cleared_dungeons, original.progress.battles_won, original.progress.won], "road progress")
	assert_eq([loaded.settlement.levels, loaded.settlement.stock, loaded.settlement.stock_day, loaded.army.gear_bag],
		[original.settlement.levels, original.settlement.stock, original.settlement.stock_day, original.army.gear_bag], "base and bag")
	assert_eq([loaded.tactics.chosen, loaded.tactics.own], [original.tactics.chosen, original.tactics.own], "formations")
	# Recruiting (M12-T3).
	assert_eq(loaded.recruiting.available, original.recruiting.available, "creatures for sale")
	assert_eq(loaded.recruiting.last_growth_day, original.recruiting.last_growth_day, "last growth day")
	# Cards.
	assert_eq(loaded.collection.get_instance_ids(), original.collection.get_instance_ids(), "owned instance ids")
	for instance_id in original.collection.get_instance_ids():
		assert_eq(loaded.collection.get_card_id(instance_id), original.collection.get_card_id(instance_id),
			"card of instance %d" % instance_id)
	assert_eq(loaded.collection.equipped, original.collection.equipped, "equipped list, in equip order")
	assert_eq(loaded.collection.get_next_instance_id(), original.collection.get_next_instance_id(), "next id")
	# Overworld.
	var w1 := loaded.overworld
	var w2 := original.overworld
	assert_eq(w1.map_id, w2.map_id, "map id")
	assert_eq(w1.terrain, w2.terrain, "terrain rebuilt from the map")
	assert_eq(w1.grid.width, w2.grid.width)
	assert_eq(w1.grid.height, w2.grid.height)
	assert_eq(w1.party_pos, w2.party_pos, "exact position")
	assert_eq(w1.object_positions, w2.object_positions, "object positions")
	assert_eq(w1.stamina, w2.stamina, "stamina")
	assert_eq(w1.day, w2.day, "day")
	assert_eq(w1.resources, w2.resources, "resources")
	assert_eq(w1.objects.keys().size(), w2.objects.keys().size(), "object count")
	for object_id: int in w2.objects:
		assert_true(w1.objects.has(object_id), "object %d still there" % object_id)
		var a: Dictionary = w1.objects.get(object_id, {})
		var b: Dictionary = w2.objects[object_id]
		assert_eq(a.keys().size(), b.keys().size(), "object %d fields" % object_id)
		for key: String in b:
			assert_eq(typeof(a.get(key)), typeof(b[key]), "object %d '%s' type" % [object_id, key])
			assert_eq(str(a.get(key)), str(b[key]), "object %d '%s'" % [object_id, key])
	# Location and dungeon.
	assert_eq(loaded.location, original.location, "location")
	assert_eq(loaded.dungeon == null, original.dungeon == null, "dungeon present")
	if original.dungeon != null and loaded.dungeon != null:
		assert_eq(loaded.dungeon.dungeon_id, original.dungeon.dungeon_id, "dungeon id")
		assert_eq(loaded.dungeon.entrance_tile, original.dungeon.entrance_tile, "entrance tile")
		assert_eq(loaded.dungeon.player_position, original.dungeon.player_position, "exact position")
		assert_eq(loaded.dungeon.player_yaw, original.dungeon.player_yaw, "exact yaw")
		assert_eq(loaded.dungeon.defeated_encounters, original.dungeon.defeated_encounters, "defeated")
	# Rng: same seed, same state, and so the same next rolls.
	assert_eq(loaded.rng.get_seed(), original.rng.get_seed(), "rng seed")
	assert_eq(loaded.rng.get_state(), original.rng.get_state(), "rng state")
	var states := [loaded.rng.get_state(), original.rng.get_state()]
	var rolls_a: Array[int] = []
	var rolls_b: Array[int] = []
	for i in 20:
		rolls_a.append(loaded.rng.roll(1, 1000))
		rolls_b.append(original.rng.roll(1, 1000))
	assert_eq(rolls_a, rolls_b, "the dice carry on identically")
	loaded.rng.set_state(states[0]) # leave both games as they were
	original.rng.set_state(states[1])
	assert_true(loaded.pending_encounter.is_empty(), "no battle pending after a load")


# --- format ---

func test_slot_path_is_user_saves_slot_n_json() -> void:
	assert_eq(SaveSystem.slot_path(1), "user://saves/slot_1.json")
	assert_eq(SaveSystem.slot_path(3), "user://saves/slot_3.json")
	assert_eq(SaveSystem.SAVE_DIR, "user://saves")


func test_dict_has_version_and_every_section() -> void:
	var game := _played_game_in_dungeon()
	var data := SaveSystem.to_dict(game)
	assert_eq(data["version"], SaveSystem.SAVE_VERSION)
	for key in ["location", "army", "commander", "recruiting", "collection", "overworld", "progress", "dungeon", "rng"]:
		assert_true(data.has(key), "has '%s'" % key)
	assert_eq(data["overworld"]["map"], "overworld_03", "the map is saved by id, not tile by tile")
	assert_false(data["overworld"].has("terrain"))
	assert_eq(data["army"]["stacks"][0]["type"], String(game.army.stacks[0].type.id), "units are saved by id")
	assert_false(data.has("party"), "the version 1 party is gone")
	assert_false(data["overworld"].has("party_tile"), "one party position, not two")
	assert_eq(typeof(data["rng"]["seed"]), TYPE_STRING, "64-bit numbers are strings")
	assert_eq(typeof(data["rng"]["state"]), TYPE_STRING)
	assert_eq(data["dungeon"]["id"], "dungeon_01")


func test_to_dict_does_not_change_the_state() -> void:
	var game := _played_game()
	var before := SaveSystem.to_json(game)
	var rng_state := game.rng.get_state()
	SaveSystem.to_dict(game)
	assert_eq(SaveSystem.to_json(game), before)
	assert_eq(game.rng.get_state(), rng_state, "saving rolls no dice")


# --- round trip ---

func test_round_trip_overworld_every_field_equal() -> void:
	var game := _played_game()
	assert_eq(game.location, GameState.Location.OVERWORLD)
	_assert_same_game(_round_trip(game), game)


func test_round_trip_dungeon_every_field_equal() -> void:
	var game := _played_game_in_dungeon()
	assert_eq(game.location, GameState.Location.DUNGEON)
	assert_eq(game.dungeon.defeated_encounters.size(), 1)
	_assert_same_game(_round_trip(game), game)


func test_round_trip_yaw_of_pi_is_not_wrapped() -> void:
	var game := _played_game_in_dungeon()
	game.dungeon.player_yaw = PI
	assert_eq(_round_trip(game).dungeon.player_yaw, PI, "PI stays PI (not -PI)")


func test_round_trip_64_bit_seed_and_state() -> void:
	var game := _played_game(BIG_SEED)
	assert_eq(game.rng.get_seed(), BIG_SEED)
	_assert_same_game(_round_trip(game), game)


func test_round_trip_through_a_slot_file() -> void:
	var game := _played_game_in_dungeon()
	assert_eq(SaveSystem.save_to_slot(game, 2, TEST_DIR), OK)
	assert_true(FileAccess.file_exists(TEST_DIR + "/slot_2.json"), "file written")
	assert_false(FileAccess.file_exists(TEST_DIR + "/slot_2.json.tmp"), "no temp file left")
	var result := SaveSystem.load_from_slot(2, _content, TEST_DIR)
	assert_true(result.ok, result.error)
	_assert_same_game(result.state, game)
	assert_almost_eq(float(result.saved_at), Time.get_unix_time_from_system(), 60.0, "saved_at is now")


func test_loaded_game_is_independent_and_playable() -> void:
	var game := _played_game()
	var loaded := _round_trip(game)
	loaded.overworld.add_resource(Ids.RESOURCE_GOLD, 1000)
	loaded.army.get_champion(&"knight").take_damage(1)
	loaded.collection.add_card(&"mend")
	assert_ne(game.overworld.get_resource(Ids.RESOURCE_GOLD), loaded.overworld.get_resource(Ids.RESOURCE_GOLD))
	assert_ne(game.army.get_champion(&"knight").top_hp, loaded.army.get_champion(&"knight").top_hp)
	assert_ne(game.collection.size(), loaded.collection.size())
	# The loaded game can fight its next enemy group.
	var group := _object_of_type(loaded, Ids.OBJECT_ENEMY_GROUP)
	loaded.overworld.place_party(loaded.overworld.objects[group]["tile"])
	assert_not_null(loaded.begin_battle(group, loaded.get_enemy_army(group), [], _content), "battle builds")


func test_new_card_after_load_gets_a_new_id() -> void:
	var game := _played_game()
	var loaded := _round_trip(game)
	assert_eq(loaded.collection.add_card(&"rally"), game.collection.add_card(&"rally"), "same next id")
	assert_false(loaded.collection.owns(3), "the removed card stays removed")


func test_saving_again_overwrites_the_slot() -> void:
	var game := _played_game()
	assert_eq(SaveSystem.save_to_slot(game, 1, TEST_DIR), OK)
	game.overworld.day = 42
	assert_eq(SaveSystem.save_to_slot(game, 1, TEST_DIR), OK)
	assert_eq(SaveSystem.load_from_slot(1, _content, TEST_DIR).state.overworld.day, 42)


func test_saves_to_the_real_user_saves_folder() -> void:
	var slot := 97
	var path := SaveSystem.slot_path(slot)
	var existed := FileAccess.file_exists(path)
	assert_false(existed, "slot %d is free for the test" % slot)
	if existed:
		return
	var game := _played_game()
	assert_eq(SaveSystem.save_to_slot(game, slot), OK)
	assert_true(FileAccess.file_exists("user://saves/slot_97.json"))
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_eq(typeof(data), TYPE_DICTIONARY)
	assert_eq(data.get("version"), float(SaveSystem.SAVE_VERSION), "top-level version field")
	var result := SaveSystem.load_from_slot(slot, _content)
	assert_true(result.ok, result.error)
	_assert_same_game(result.state, game)
	DirAccess.remove_absolute(path)


# --- version 3 (M14-T1, M22-T9) ---

## The M14-T1 acceptance round trip: army, commander, level, pending offer, recruit availability and float position,
## through a slot file.
func test_version_3_round_trip_keeps_army_commander_level_offer_recruits_and_position() -> void:
	var game := _new_game()
	var army := game.army
	army.set_creature_count(&"bowman", 7)
	army.add_creatures(_content.units.get_by_id(&"wolf") as UnitTypeData, 5, _content.rules)
	army.get_champion(&"cleric").top_hp = 13
	game.commander.level = 4
	game.commander.xp = 620
	game.commander.spell_power = 3
	game.commander.knowledge = 5
	game.commander.current_hp = 201
	game.commander.pending_offers = [[&"mend", &"haste", &"sunder"] as Array[StringName]]
	game.recruiting.available[&"griffin"] = 2
	game.recruiting.available[&"swordsman"] = 0
	game.overworld.stamina = 30.0
	assert_true(game.overworld.move_party_to(game.overworld.party_pos + Vector2(1.5, -1.0)).ok)
	var walked_to := game.overworld.party_pos
	assert_eq(SaveSystem.save_to_slot(game, 1, TEST_DIR), OK)

	var text := FileAccess.get_file_as_string(SaveSystem.slot_path(1, TEST_DIR))
	assert_eq((JSON.parse_string(text) as Dictionary)["version"], 3.0, "SAVE_VERSION is 3")
	var result := SaveSystem.load_from_slot(1, _content, TEST_DIR)
	assert_true(result.ok, result.error)
	assert_false(result.is_old_save)
	var loaded := result.state
	assert_eq(loaded.army.stacks.map(func(stack: StackState) -> Array: return [stack.type.id, stack.count]),
		[[&"swordsman", 30], [&"bowman", 7], [&"acolyte", 10], [&"wolf", 5]], "creature stacks")
	assert_eq(loaded.army.champions.size(), 6)
	assert_eq(loaded.army.get_champion(&"cleric").top_hp, 13, "champion HP")
	assert_eq([loaded.commander.level, loaded.commander.xp, loaded.commander.spell_power, loaded.commander.knowledge,
		loaded.commander.current_hp], [4, 620, 3, 5, 201], "commander and level")
	assert_eq(loaded.commander.pending_offers, [[&"mend", &"haste", &"sunder"]] as Array[Array], "pending offer")
	assert_eq(loaded.recruiting.available[&"griffin"], 2, "recruits left")
	assert_eq(loaded.recruiting.available[&"swordsman"], 0, "sold out stays sold out")
	assert_eq(loaded.overworld.party_pos, walked_to, "exact position")
	_assert_same_game(loaded, game)
	assert_eq(SaveSystem.to_json(loaded), SaveSystem.to_json(game), "saving the loaded game gives the same file")


## A save the old game really wrote: refused with a clear message, no crash and no error in the log.
func test_a_version_1_save_says_it_is_from_an_older_version() -> void:
	var text := FileAccess.get_file_as_string(V1_SAVE)
	assert_eq((JSON.parse_string(text) as Dictionary)["version"], 1.0)
	assert_eq(DirAccess.make_dir_recursive_absolute(TEST_DIR), OK)
	var file := FileAccess.open(SaveSystem.slot_path(2, TEST_DIR), FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var result := SaveSystem.load_from_slot(2, _content, TEST_DIR)
	assert_false(result.ok)
	assert_null(result.state)
	assert_true(result.is_old_save)
	assert_eq(result.error, "slot 2: " + SaveSystem.OLD_SAVE_ERROR)
	assert_string_contains(result.error, "from an older version of the game")
	assert_true(FileAccess.file_exists(SaveSystem.slot_path(2, TEST_DIR)), "the file is left alone")
	# The version is checked before anything else, so a broken old save says the same.
	result = SaveSystem.from_json("{\"version\": 1, \"army\": 5}", _content)
	assert_true(result.is_old_save)
	assert_eq(result.error, SaveSystem.OLD_SAVE_ERROR)


## Version 2 is the road before the story: its map objects no longer exist (4d.2).
func test_a_version_2_save_says_it_is_from_an_older_version() -> void:
	var data := SaveSystem.to_dict(_new_game())
	data["version"] = 2
	data["overworld"]["resources"] = {"gold": 5, "food": 18, "wood": 0}
	data["overworld"]["objects"] = [{"id": 1, "type": "gear_chest", "tile": [6, 36], "gear_id": "fire_orb"}]
	var result := SaveSystem.from_dict(data, _content)
	assert_false(result.ok)
	assert_true(result.is_old_save)
	assert_eq(result.error, SaveSystem.OLD_SAVE_ERROR)


func test_other_refused_saves_are_not_old_saves() -> void:
	for data: Dictionary in [{"version": SaveSystem.SAVE_VERSION + 1}, {"version": 0}, {"army": 5}]:
		var result := SaveSystem.from_dict(data, _content)
		assert_false(result.ok)
		assert_false(result.is_old_save, "%s" % [data])


## Every field the game state keeps is either in the save or listed here with the reason it is not. A new field
## fails this test until it is saved (and added to to_dict, the reader and _assert_same_game) or listed.
func test_every_field_of_the_game_state_is_saved_or_known_not_to_be() -> void:
	var saved := {
		"GameState": ["army", "commander", "recruiting", "collection", "overworld", "progress", "dungeon", "location", "rng",
			"settlement", "tactics"],
		"ArmyTactics": ["chosen", "own"],
		"Settlement": ["levels", "stock", "stock_day"],
		"Army": ["stacks", "champions", "gear_bag"],
		"StackState": ["type", "count", "top_hp", "xp", "barracks_tier", "traits", "trait_offer", "gear", "army_id"], # creature stacks are full between battles: top_hp only for champions
		"CommanderState": ["type", "level", "xp", "spell_power", "knowledge", "current_hp", "pending_offers", "gear",
			"passives", "skills", "hero_ranks"],
		"HeroRanks": ["xp"],
		"GearState": ["worn"],
		"PassiveState": ["found"],
		"SkillState": ["learned"],
		"RoadProgress": ["cleared_dungeons", "battles_won", "won", "extra_days", "factions", "seen_beats", "places"],
		"Recruiting": ["available", "last_growth_day"],
		"CardCollection": ["_cards", "equipped", "_next_instance_id"],
		"OverworldState": ["map_id", "objects", "object_positions", "party_pos", "stamina", "day", "resources",
			"visited_regions", "marches", "is_sneaking"],
		"DungeonState": ["dungeon_id", "entrance_tile", "player_position", "player_yaw", "defeated_encounters",
			"killed"],
		"Rng": ["_rng"],
	}
	var not_saved := {
		"GameState": ["pending_encounter", "pending_loot"], # saving is refused while a battle or its loot is pending
		"StackState": ["unit_id", "side", "start_count", "anchor", "has_retaliated", "ability_uses",
			"has_split", "split_from", "whole_start_count", "turns_taken", "born", "auras", "unraised_type", "perks", "temp_hp", "attacks_made", "hits_taken", # traits and raised stats: battle only
			"faction", # only allies have one, and they never join the army
			"statuses", "_modifiers"], # battle only, or fixed for the player's army
		"OverworldState": ["terrain", "grid", "nav", "_nav_rules", "regions", "region_names"], # rebuilt from the map file and the rules
		"DungeonState": ["boss", "place", "strike_leftover"], # read from the layout again; saved in RoadProgress.places; less than one creature
	}
	var game := _played_game_in_dungeon()
	var objects := {"GameState": game, "Army": game.army, "ArmyTactics": game.tactics, "StackState": game.army.stacks[0],
		"CommanderState": game.commander, "GearState": game.commander.gear,
		"PassiveState": game.commander.passives, "HeroRanks": game.commander.hero_ranks, "SkillState": game.commander.skills, "RoadProgress": game.progress, "Recruiting": game.recruiting, "CardCollection": game.collection,
		"OverworldState": game.overworld, "DungeonState": game.dungeon, "Rng": game.rng}
	for name_: String in objects:
		var fields: Array[String] = []
		for property: Dictionary in (objects[name_] as Object).get_script().get_script_property_list():
			if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				fields.append(property["name"])
		var known: Array = saved[name_] + not_saved.get(name_, [])
		for field in fields:
			assert_has(known, field, "%s.%s is neither saved nor listed as not saved" % [name_, field])
		for field: String in known:
			assert_has(fields, field, "%s.%s is listed here but no longer exists" % [name_, field])


# --- saving is refused ---

func test_save_refused_while_a_battle_is_pending() -> void:
	var game := _new_game()
	var group := _object_of_type(game, Ids.OBJECT_ENEMY_GROUP)
	assert_true(SaveSystem.can_save(game))
	assert_not_null(game.begin_battle(group, game.get_enemy_army(group), [], _content))
	assert_true(game.is_battle_pending())
	assert_false(SaveSystem.can_save(game))
	assert_eq(SaveSystem.save_to_slot(game, 1, TEST_DIR), ERR_BUSY)
	assert_push_error("battle is pending")
	assert_false(FileAccess.file_exists(SaveSystem.slot_path(1, TEST_DIR)), "nothing written")


func test_save_refused_without_game_slot_or_map_id() -> void:
	assert_false(SaveSystem.can_save(null))
	assert_eq(SaveSystem.save_to_slot(null, 1, TEST_DIR), ERR_INVALID_PARAMETER)
	assert_eq(SaveSystem.save_to_slot(_new_game(), 0, TEST_DIR), ERR_INVALID_PARAMETER)
	assert_push_error_count(2)
	var game := _new_game()
	game.overworld.map_id = &""
	assert_eq(SaveSystem.save_to_slot(game, 1, TEST_DIR), ERR_UNCONFIGURED)
	assert_push_error("no map id")


# --- missing fields use defaults ---

func test_empty_save_loads_as_a_new_game() -> void:
	var result := SaveSystem.from_dict({}, _content)
	assert_true(result.ok, result.error)
	var fresh := GameState.new_game(_content, GameState.default_starter_cards(_content), SaveSystem.DEFAULT_SEED)
	_assert_same_game(result.state, fresh)
	assert_eq(result.saved_at, 0)


## Removes one field at a time from a full save: that field gets its new-game value, the rest stay as saved.
func test_each_missing_top_level_field_gets_its_default() -> void:
	var game := _played_game_in_dungeon()
	var fresh := _new_game(SaveSystem.DEFAULT_SEED)
	var full := SaveSystem.to_dict(game)
	for key in ["version", "location", "army", "commander", "recruiting", "collection", "overworld", "progress", "rng"]:
		var data := full.duplicate(true)
		data.erase(key)
		var result := SaveSystem.from_dict(data, _content)
		assert_true(result.ok, "loads without '%s': %s" % [key, result.error])
		if not result.ok:
			continue
		var loaded := result.state
		match key:
			"army":
				assert_eq(loaded.army.find_stack(&"bowman").count, 6, "starter army")
				assert_eq(loaded.army.get_champion(&"cleric").get_total_hp(), 90, "the starter champion at full HP")
				assert_eq(loaded.commander.level, 3, "commander kept")
			"commander":
				assert_eq([loaded.commander.level, loaded.commander.current_hp], [1, 250], "a new commander")
				assert_eq(loaded.army.find_stack(&"swordsman").count, 17, "army kept")
			"recruiting":
				assert_eq(loaded.recruiting.available, fresh.recruiting.available, "a new game's stock")
				assert_eq(loaded.army.find_stack(&"skirmisher").count, 4, "army kept")
			"collection":
				assert_eq(loaded.collection.get_instance_ids(), fresh.collection.get_instance_ids(), "starter cards")
				assert_eq(loaded.army.find_stack(&"swordsman").count, 17, "army kept")
			"overworld":
				assert_eq(loaded.overworld.day, 1)
				assert_eq(loaded.overworld.objects.size(), fresh.overworld.objects.size(), "every map object")
				assert_eq(loaded.overworld.resources, fresh.overworld.resources, "start resources")
				assert_eq(loaded.dungeon.player_position, game.dungeon.player_position, "dungeon kept")
			"progress":
				assert_eq([loaded.progress.cleared_dungeons.size(), loaded.progress.battles_won, loaded.progress.won],
					[0, 0, false], "nothing done yet")
			"rng":
				assert_eq(loaded.rng.get_seed(), SaveSystem.DEFAULT_SEED)
				assert_eq(loaded.rng.get_state(), fresh.rng.get_state(), "state fresh from the seed")
				assert_eq(loaded.overworld.day, game.overworld.day, "overworld kept")
			"version", "location":
				_assert_same_game(loaded, game) # current version; location follows the dungeon block


func test_missing_fields_inside_blocks_get_defaults() -> void:
	var game := _played_game_in_dungeon()
	var data := SaveSystem.to_dict(game)
	(data["overworld"] as Dictionary).erase("party_pos")
	(data["overworld"] as Dictionary).erase("stamina")
	(data["dungeon"] as Dictionary).erase("entrance_tile")
	(data["army"]["champions"][2] as Dictionary).erase("hp")
	(data["commander"] as Dictionary).erase("hp")
	(data["collection"] as Dictionary).erase("equipped")
	(data["collection"] as Dictionary).erase("next_instance")
	(data["overworld"]["resources"] as Dictionary).erase("gold")
	(data["overworld"] as Dictionary).erase("objects")
	(data["dungeon"] as Dictionary).erase("position")
	(data["dungeon"] as Dictionary).erase("yaw")
	(data["dungeon"] as Dictionary).erase("defeated")
	(data["rng"] as Dictionary).erase("state")
	var result := SaveSystem.from_dict(data, _content)
	assert_true(result.ok, result.error)
	var loaded := result.state
	var fresh := _new_game()
	assert_eq(loaded.overworld.party_pos, fresh.overworld.party_pos, "missing position: the map's start")
	assert_eq(loaded.dungeon.entrance_tile, fresh.overworld.get_party_tile(), "missing entrance: where the party is")
	assert_eq(loaded.overworld.stamina, float(OverworldNav.daily_stamina(_content.rules, game.commander)),
		"missing stamina: a full day of the saved army")
	assert_eq(loaded.army.get_champion(&"mage").top_hp, 60, "champion without hp: full HP")
	assert_eq(loaded.commander.current_hp, 380, "commander without hp: the level-3 maximum with the armor")
	assert_eq(loaded.collection.equipped, loaded.collection.get_instance_ids(), "every card equipped")
	assert_eq(loaded.collection.get_next_instance_id(), loaded.collection.get_instance_ids().max() + 1)
	assert_eq(loaded.overworld.get_resource(Ids.RESOURCE_GOLD), fresh.overworld.get_resource(Ids.RESOURCE_GOLD),
		"missing resource: the new-game amount")
	assert_eq(loaded.overworld.objects.size(), fresh.overworld.objects.size(), "missing objects: the map's")
	assert_eq(loaded.dungeon.player_position, _layout.start_position(), "missing position: the start")
	assert_eq(loaded.dungeon.player_yaw, _layout.start_yaw)
	assert_true(loaded.dungeon.defeated_encounters.is_empty())
	assert_eq(loaded.rng.get_seed(), game.rng.get_seed())
	var reseeded := Rng.new()
	reseeded.set_seed(game.rng.get_seed())
	assert_eq(loaded.rng.get_state(), reseeded.get_state(), "missing state: fresh from the seed")


func test_missing_location_follows_the_dungeon_block() -> void:
	var data := SaveSystem.to_dict(_played_game_in_dungeon())
	data.erase("location")
	assert_eq(SaveSystem.from_dict(data, _content).state.location, GameState.Location.DUNGEON)
	data.erase("dungeon")
	assert_eq(SaveSystem.from_dict(data, _content).state.location, GameState.Location.OVERWORLD)


# --- corrupt files return an error ---

func _expect_error(data: Variant, fragment: String) -> void:
	var text: String = data if typeof(data) == TYPE_STRING else JSON.stringify(data)
	var result := SaveSystem.from_json(text, _content)
	assert_false(result.ok, "refused: %s" % text.left(120))
	assert_null(result.state, "no state")
	assert_string_contains(result.error, fragment)


## A full save with one field replaced. `path` is a list of keys/indexes into the save.
func _with(path: Array, value: Variant) -> Dictionary:
	var data := SaveSystem.to_dict(_played_game_in_dungeon())
	var node: Variant = data
	for i in path.size() - 1:
		node = node[path[i]]
	node[path[-1]] = value
	return data


func test_not_json_is_an_error() -> void:
	_expect_error("", "not valid JSON")
	_expect_error("{\"version\": 3, \"army\": [", "not valid JSON")
	_expect_error("this is not a save", "not valid JSON")
	_expect_error("[1, 2, 3]", "must be a JSON object")
	_expect_error("42", "must be a JSON object")


func test_truncated_file_is_an_error() -> void:
	var text := SaveSystem.to_json(_played_game_in_dungeon())
	for cut in [1, text.length() / 3, text.length() / 2, text.length() - 2]:
		_expect_error(text.left(cut), "not valid JSON")


func test_wrong_version_is_an_error() -> void:
	_expect_error(_with(["version"], SaveSystem.SAVE_VERSION + 1), "newer than this game reads")
	_expect_error(_with(["version"], 0), "'version' must be a whole number of at least 1")
	_expect_error(_with(["version"], "one"), "'version'")


func test_wrong_types_and_ranges_are_errors() -> void:
	_expect_error(_with(["collection"], 3), "'collection' must be an object")
	_expect_error(_with(["collection", "cards", 0, "instance"], "first"), "collection.cards[0]")
	_expect_error(_with(["collection", "equipped"], [999]), "collection.equipped")
	_expect_error(_with(["collection", "next_instance"], 1), "must be above every instance id")
	_expect_error(_with(["overworld", "day"], "three"), "overworld.day must be a whole number")
	_expect_error(_with(["overworld", "day"], 0), "overworld.day")
	_expect_error(_with(["overworld", "stamina"], -1), "overworld.stamina")
	_expect_error(_with(["overworld", "resources", "gold"], -5), "overworld.resources.gold")
	_expect_error(_with(["overworld", "party_pos"], [1]), "overworld.party_pos must be [x, y]")
	_expect_error(_with(["overworld", "objects"], {}), "overworld.objects must be a list")
	_expect_error(_with(["location"], "moon"), "'location' must be")
	_expect_error(_with(["dungeon", "position"], [1, 2]), "dungeon.position must be [x, y, z]")
	_expect_error(_with(["dungeon", "yaw"], "north"), "dungeon.yaw must be a number")
	_expect_error(_with(["rng", "state"], "lots"), "rng.state")
	_expect_error(_with(["rng"], [1, 2]), "'rng' must be an object")


func test_unknown_ids_are_errors() -> void:
	_expect_error(_with(["collection", "cards", 0, "card"], "joker"), "unknown card 'joker'")
	_expect_error(_with(["overworld", "resources", "mana"], 3), "unknown resource 'mana'")
	_expect_error(_with(["overworld", "map"], "atlantis"), "overworld map 'atlantis' does not load")
	_expect_error(_with(["dungeon", "id"], "nowhere"), "dungeon 'nowhere' does not load")
	_expect_error(_with(["dungeon", "defeated"], ["ghost"]), "'ghost' is not an encounter")
	var data := SaveSystem.to_dict(_played_game())
	var objects: Array = data["overworld"]["objects"]
	for entry: Dictionary in objects:
		if entry["type"] == "enemy_group":
			entry["enemies"] = ["joker"]
			break
	_expect_error(data, "unknown enemy 'joker'")
	for entry: Dictionary in objects:
		if entry["type"] == "enemy_group":
			entry["enemies"] = ["goblin"]
			entry["army"] = {"clown": 3}
			break
	_expect_error(data, "unknown enemy 'clown'")


func test_state_that_does_not_fit_the_map_is_an_error() -> void:
	var game := _new_game()
	_expect_error(_with(["overworld", "party_pos"], [0.5, 0.5]), "is not on passable terrain") # mountains all around
	_expect_error(_with(["overworld", "party_pos"], [500, 500]), "is not on passable terrain")
	var data := SaveSystem.to_dict(game)
	var objects: Array = data["overworld"]["objects"]
	objects[1]["tile"] = objects[0]["tile"]
	_expect_error(data, "already has object")
	data = SaveSystem.to_dict(game)
	data["overworld"]["objects"][1]["id"] = data["overworld"]["objects"][0]["id"]
	_expect_error(data, "is used twice")
	data = SaveSystem.to_dict(game)
	data["overworld"]["objects"][0]["type"] = "castle"
	_expect_error(data, "unknown object type 'castle'")
	_expect_error(_with(["dungeon", "position"], [0.0, 0.0, 0.0]), "is not on a floor cell")


func test_location_and_dungeon_must_agree() -> void:
	_expect_error(_with(["dungeon"], null), "'location' is dungeon but the save has no dungeon")
	_expect_error(_with(["location"], "overworld"), "'location' is overworld but the save has a dungeon")


func test_corrupt_slot_file_returns_an_error() -> void:
	assert_eq(SaveSystem.save_to_slot(_played_game(), 1, TEST_DIR), OK)
	var file := FileAccess.open(SaveSystem.slot_path(1, TEST_DIR), FileAccess.WRITE)
	file.store_string("{\"version\": 3, \"army\": {\"stacks\": [{\"type\": \"swor")
	file.close()
	var result := SaveSystem.load_from_slot(1, _content, TEST_DIR)
	assert_false(result.ok)
	assert_null(result.state)
	assert_string_contains(result.error, "slot 1: the save is not valid JSON")


func test_empty_slot_returns_an_error() -> void:
	var result := SaveSystem.load_from_slot(3, _content, TEST_DIR)
	assert_false(result.ok)
	assert_eq(result.error, "slot 3 is empty")


func test_load_without_content_is_an_error() -> void:
	var result := SaveSystem.from_dict({}, null)
	assert_false(result.ok)
	assert_string_contains(result.error, "game data did not load")


# --- the helpers the loader uses ---

func test_map_apply_records_its_id_and_path_for_finds_it() -> void:
	var game := _new_game()
	assert_eq(game.overworld.map_id, &"overworld_03")
	assert_eq(OverworldMapData.path_for(&"overworld_03"), GameState.DEFAULT_MAP_PATH)


func test_a_save_from_before_the_bigger_map_goes_on_on_its_old_map() -> void:
	var old_map := OverworldMapData.load_file(OverworldMapData.path_for(&"overworld_02"))
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 7, old_map)
	assert_true(game.overworld.place_party_at(Vector2(88.5, 20.5)), "open ground there, a mountain on the bigger map")
	var loaded := SaveSystem.from_dict(SaveSystem.to_dict(game), _content)
	assert_true(loaded.ok, loaded.error)
	var world: OverworldState = loaded.state.overworld
	assert_eq([world.map_id, Vector2i(world.grid.width, world.grid.height), world.party_pos, world.objects.size()],
		[&"overworld_02", Vector2i(120, 40), Vector2(88.5, 20.5), old_map.objects.size()])


func test_collection_restore_checks_its_input() -> void:
	var collection := CardCollection.new()
	assert_true(collection.restore({2: &"mend", 5: &"rally"} as Dictionary[int, StringName], [5] as Array[int], 9))
	assert_eq(collection.get_instance_ids(), [2, 5] as Array[int])
	assert_eq(collection.equipped, [5] as Array[int])
	assert_eq(collection.add_card(&"sunder"), 9, "next id as restored")
	assert_false(collection.restore({2: &"mend"} as Dictionary[int, StringName], [3] as Array[int], 9))
	assert_push_error("not owned or listed twice")
	assert_false(collection.restore({9: &"mend"} as Dictionary[int, StringName], [] as Array[int], 9))
	assert_push_error("bad card 9")
	assert_eq(collection.size(), 3, "a refused restore changes nothing")


func test_restore_object_keeps_the_id_and_checks_it() -> void:
	var game := _new_game()
	var world := game.overworld
	var free_tile := world.get_party_tile() + Vector2i(0, -1)
	assert_true(world.is_passable(free_tile) and world.get_object_at(free_tile) == -1, "test tile is free")
	assert_true(world.restore_object(777, Ids.OBJECT_TOWN, free_tile))
	assert_eq(world.get_object_at(free_tile), 777)
	assert_false(world.restore_object(777, Ids.OBJECT_TOWN, world.get_party_tile()))
	assert_push_error("object id 777 is below 1 or taken")
	assert_false(world.restore_object(0, Ids.OBJECT_TOWN, world.get_party_tile()))
	assert_push_error("object id 0 is below 1 or taken")


func test_recruiting_stock_and_growth_day_survive_a_save() -> void:
	var game := _new_game()
	game.overworld.day = 17
	assert_true(game.recruiting.on_new_day(17, _content.units, _content.rules))
	game.recruiting.available[&"dragon"] = 0 # sold out stays sold out
	var loaded := _round_trip(game)
	_assert_same_game(loaded, game)
	assert_eq(loaded.recruiting.last_growth_day, 15)
	assert_eq(loaded.recruiting.available[&"swordsman"], 36, "three weeks of 12")
	assert_eq(loaded.recruiting.available[&"dragon"], 0)
	assert_false(loaded.recruiting.on_new_day(21, _content.units, _content.rules), "the calendar carries on")
	assert_true(loaded.recruiting.on_new_day(22, _content.units, _content.rules))


func test_missing_or_late_recruiting_fields() -> void:
	var data := SaveSystem.to_dict(_new_game())
	data["recruiting"] = {"available": {"bowman": 3}, "last_growth_day": 50}
	var loaded := SaveSystem.from_dict(data, _content).state
	assert_eq(loaded.recruiting.available[&"bowman"], 3)
	assert_eq(loaded.recruiting.available[&"swordsman"], 12, "a type not listed: the starting stock")
	assert_eq(loaded.recruiting.last_growth_day, 1, "never after the saved day")


func test_corrupt_recruiting_is_an_error() -> void:
	var full := SaveSystem.to_dict(_new_game())
	for case: Array in [
			[[], "'recruiting' must be an object"],
			[{"available": 5}, "recruiting.available must be an object"],
			[{"available": {"joker": 1}}, "recruiting.available: 'joker' is not a creature"],
			[{"available": {"knight": 1}}, "recruiting.available: 'knight' is not a creature"],
			[{"available": {"bowman": -1}}, "recruiting.available.bowman must be a whole number of at least 0"],
			[{"available": {"bowman": "3"}}, "recruiting.available.bowman"],
			[{"last_growth_day": 0}, "recruiting.last_growth_day must be a whole number of at least 1"]]:
		var data := full.duplicate(true)
		data["recruiting"] = case[0]
		_expect_error(data, case[1])


func test_corrupt_gear_progress_or_road_object_is_an_error() -> void:
	var full := SaveSystem.to_dict(_new_game())
	for case: Array in [
			["commander", {"gear": {"owned": ["excalibur"]}}, "'excalibur' is not a known item listed once"],
			["commander", {"gear": {"owned": ["old_tome", "old_tome"]}}, "'old_tome' is not a known item listed once"],
			["commander", {"gear": {"equipped": {"relic": "old_tome"}}}, "'old_tome' is not an owned item"],
			["commander", {"gear": {"owned": ["old_tome"], "equipped": ["old_tome", "old_tome"]}}, "'old_tome' is not an owned item listed once"],
			["commander", {"gear": {"commander": ["excalibur"]}}, "'excalibur' is not known equipment"],
			["commander", {"gear": {"commander": ["old_tome", "old_tome"]}}, "'commander' cannot wear 'old_tome'"],
			["commander", {"gear": {"knight": ["banner_of_war"]}}, "'knight' cannot wear 'banner_of_war'"],
			["settlement", {"levels": {"casino": 1}}, "'casino' is not a known building"],
			["settlement", {"levels": {"temple": 4}}, "'temple' is not a known building with a level 4"],
			["settlement", {"stock": ["excalibur"]}, "'excalibur' is not a known item listed once"],
			["progress", {"cleared_dungeons": ["atlantis"]}, "'atlantis' is not a known dungeon listed once"],
			["commander", {"passives": {"luck": 1}}, "'luck' is not a known passive"],
			["commander", {"passives": {"war_band": 3}}, "'war_band' can be found 2 times at most"],
			["progress", {"factions": ["moon_people"]}, "'moon_people' is not a known faction listed once"],
			["progress", {"seen_beats": ["the_gate", "the_gate"]}, "'the_gate' is not a known story moment listed once"],
			["overworld", {"objects": [{"id": 1, "type": "encounter", "tile": [6, 36], "encounter_id": "party"}]},
				"unknown encounter 'party'"],
			["overworld", {"objects": [{"id": 1, "type": "landmark", "tile": [6, 36], "landmark_id": "mill", "gold": 5, "xp": 5}]},
				"can have only one of"],
			["progress", {"battles_won": -1}, "progress.battles_won"],
			["progress", {"won": 1}, "progress.won must be true or false"],
			["overworld", {"objects": [{"id": 1, "type": "gear_chest", "tile": [6, 36], "gear_id": "excalibur"}]},
				"unknown object type 'gear_chest'"],
			["overworld", {"objects": [{"id": 1, "type": "red_castle", "tile": [6, 36], "enemies": ["joker"]}]},
				"unknown enemy 'joker'"],
			["overworld", {"objects": [{"id": 1, "type": "enemy_group", "tile": [6, 36], "enemies": ["wolf"],
				"stretch": 0}]}, "'stretch' must be an int of at least 1"]]:
		var data := full.duplicate(true)
		data[case[0]] = case[1]
		_expect_error(data, case[2])


func test_encounters_and_landmarks_on_the_map_survive_a_save() -> void:
	var game := _new_game()
	var tile := game.overworld.get_party_tile() + Vector2i(0, -1)
	var id := game.overworld.add_object(Ids.OBJECT_ENCOUNTER, tile, {"encounter_id": "goblin_toll"})
	assert_ne(id, -1)
	assert_ne(game.overworld.add_object(Ids.OBJECT_LANDMARK, tile + Vector2i(0, -1),
		{"landmark_id": "mill", "units": {"bowman": 4}}), -1)
	var loaded := _round_trip(game)
	_assert_same_game(loaded, game)
	assert_eq(loaded.overworld.objects[id]["encounter_id"], "goblin_toll")


## Before M32-T3 a landmark had a name and a story instead of something to take.
func test_the_landmarks_of_an_old_save_get_the_events_of_the_map() -> void:
	var game := _new_game()
	var data := SaveSystem.to_dict(game)
	for entry: Dictionary in data["overworld"]["objects"]:
		if entry["type"] == "landmark":
			for key: String in MapEvent.KEYS:
				entry.erase(key)
			entry.merge({"name": "A farm", "text": "Good soil."})
			if entry.has("freed_by"):
				entry["freed_text"] = "Free."
	var result := SaveSystem.from_dict(data, _content)
	assert_true(result.ok, result.error)
	_assert_same_game(result.state, game)


## The fields of M22-T1 are optional like all others.
func test_a_save_without_the_act_1_fields_still_loads() -> void:
	var data := SaveSystem.to_dict(_played_game())
	(data["commander"] as Dictionary).erase("passives")
	(data["progress"] as Dictionary).erase("extra_days")
	(data["progress"] as Dictionary).erase("factions")
	(data["progress"] as Dictionary).erase("seen_beats")
	(data["overworld"] as Dictionary).erase("visited_regions")
	var result := SaveSystem.from_dict(data, _content)
	assert_true(result.ok, result.error)
	assert_true(result.state.commander.passives.found.is_empty())
	assert_true(result.state.progress.factions.is_empty() and result.state.progress.seen_beats.is_empty())
	assert_eq(result.state.commander.gear.worn.size() + result.state.army.gear_bag.size(), 4, "the items found are still there")


func test_corrupt_army_or_commander_is_an_error() -> void:
	var full := SaveSystem.to_dict(_new_game())
	for case: Array in [
			["army", [], "'army' must be an object"],
			["army", {"stacks": 5}, "army.stacks must be a list"],
			["army", {"stacks": [5]}, "army.stacks[0] must be an object"],
			["army", {"stacks": [{"type": "joker", "count": 1}]}, "army.stacks[0]: 'joker' is not a creature"],
			["army", {"stacks": [{"type": "knight", "count": 1}]}, "'knight' is not a creature"],
			["army", {"stacks": [{"type": "wolf"}]}, "army.stacks[0] needs a 'count'"],
			["army", {"stacks": [{"type": "wolf", "count": 0}]}, "army.stacks[0].count must be a whole number of at least 1"],
			["army", {"stacks": [{"type": "wolf", "count": 1}, {"type": "wolf", "count": 2}]}, "'wolf' is listed twice"],
			["army", {"stacks": ["swordsman", "bowman", "acolyte", "wolf", "goblin", "griffin", "hydra", "dragon"].map(
				func(id: String) -> Dictionary: return {"type": id, "count": 1})}, "more than 7 stacks"],
			["army", {"champions": [{"type": "wolf"}]}, "'wolf' is not a champion"],
			["army", {"champions": [{"type": "mage", "hp": 0}]}, "army.champions[0].hp must be a whole number of at least 1"],
			["commander", {"type": "mage"}, "commander.type: 'mage' is not a commander"],
			["commander", {"level": 0}, "commander.level must be a whole number of at least 1"],
			["commander", {"sp": -1}, "commander.sp"], ["commander", {"kn": 1.5}, "commander.kn"],
			["commander", {"xp": "9"}, "commander.xp"], ["commander", {"hp": -1}, "commander.hp"]]:
		var data := full.duplicate(true)
		data[case[0]] = case[1]
		_expect_error(data, case[2])
	var too_healthy := full.duplicate(true)
	too_healthy["commander"]["hp"] = 9999
	too_healthy["army"]["champions"][0]["hp"] = 9999
	var loaded := SaveSystem.from_dict(too_healthy, _content).state
	assert_eq(loaded.commander.current_hp, 250, "capped at the maximum")
	assert_eq(loaded.army.champions[0].top_hp, 110)


func test_split_stacks_and_their_place_in_a_formation_are_saved() -> void:
	var game := _new_game()
	assert_true(game.split_stack(&"swordsman", _content.rules))
	game.tactics.start_own(&"own_1", game.army, game.commander, _content)
	assert_has(game.tactics.own[&"own_1"][Ids.ARENA_OVERWORLD], &"swordsman#2")
	var result := SaveSystem.from_dict(JSON.parse_string(JSON.stringify(SaveSystem.to_dict(game))), _content)
	assert_true(result.ok, result.error)
	assert_eq(result.state.army.stacks.map(func(stack: StackState) -> Array: return [stack.get_deploy_id(), stack.count]),
		game.army.stacks.map(func(stack: StackState) -> Array: return [stack.get_deploy_id(), stack.count]))
	assert_eq(result.state.tactics.own, game.tactics.own)
