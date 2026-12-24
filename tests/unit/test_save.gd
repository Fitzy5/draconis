extends GutTest
## M7-T1: the save format. A played game (moved, battles won on the overworld and in a dungeon, a resource
## pile collected, cards looted, removed and unequipped, a day ended, dice rolled) is saved and loaded, and
## every field is compared one by one. Then: missing fields load with the new-game defaults, and corrupt
## files return an error (never a crash, never a push_error). Files go to a test folder under user://,
## except one test that checks the real user://saves/slot_N.json path and removes its file afterwards.

const ForceBattle := preload("res://tests/fixtures/force_battle.gd")
const TEST_DIR := "user://test_saves_m7"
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
	var game := GameState.new_game(_content, GameState.default_hero_ids(_content),
		GameState.default_starter_cards(_content), seed_value)
	assert_not_null(game, "new game builds")
	return game


func _object_of_type(game: GameState, object_type: StringName) -> int:
	var ids := game.overworld.objects.keys()
	ids.sort()
	for object_id: int in ids:
		if game.overworld.objects[object_id]["type"] == object_type:
			return object_id
	return -1


## Wins the battle against an overworld enemy group, with some damage on two heroes and one hero downed.
func _win_overworld_battle(game: GameState) -> void:
	var group := _object_of_type(game, Ids.OBJECT_ENEMY_GROUP)
	game.overworld.place_party(game.overworld.objects[group]["tile"])
	var setup := game.begin_encounter(group, game.get_enemy_group(group), _content)
	assert_not_null(setup)
	var combat := CombatState.new()
	assert_true(combat.setup(setup))
	combat.start()
	ForceBattle.win(combat, {1: 7, 2: 3, 6: 999})
	assert_not_null(game.apply_combat_result(combat.get_result(), _content))


## A game with as many fields away from their defaults as the rules allow, ending on the overworld.
func _played_game(seed_value: int = SEED) -> GameState:
	var game := _new_game(seed_value)
	var world := game.overworld
	# Collect a resource pile (it leaves the map) by walking onto it.
	var pile := _object_of_type(game, Ids.OBJECT_RESOURCE_PILE)
	world.place_party(world.objects[pile]["tile"] + Vector2i(1, 0) if world.is_passable(
		world.objects[pile]["tile"] + Vector2i(1, 0)) else world.objects[pile]["tile"] + Vector2i(-1, 0))
	world.stamina = 50
	assert_true(world.move_party(world.objects[pile]["tile"]).ok, "walked onto the pile")
	assert_false(world.objects.has(pile), "pile collected")
	_win_overworld_battle(game)
	assert_true(game.party[5].is_down, "a hero is down")
	# Cards: remove one (its id is never reused) and unequip another.
	game.collection.remove_card(3)
	game.collection.unequip(5)
	game.collection.equip(5) # equip order now differs from instance order
	game.collection.unequip(1)
	# v2 army and commander (M10-T3): losses, a new stack, a hurt champion, a level-3 commander.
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
	# Recruiting (M12-T3): creatures bought, paid with gold added for it.
	world.add_resource(Ids.RESOURCE_GOLD, 180)
	assert_true(game.recruiting.buy(&"skirmisher", 4, game.army, world, _content.units, _content.rules).ok)
	# A day passes (food eaten), then some stamina is spent and dice are rolled.
	assert_true(world.end_day(game.party, _content.rules).ok)
	world.stamina = 13
	world.add_resource(Ids.RESOURCE_WOOD, 9)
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
	var setup := game.begin_dungeon_encounter(encounter_id, _layout, _content)
	var combat := CombatState.new()
	assert_true(combat.setup(setup))
	combat.start()
	ForceBattle.win(combat, {3: 5})
	assert_not_null(game.apply_combat_result(combat.get_result(), _content))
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
	# Party.
	assert_eq(loaded.party.size(), original.party.size(), "party size")
	for i in original.party.size():
		var a := loaded.party[i]
		var b := original.party[i]
		assert_eq(a.unit_id, b.unit_id, "hero %d unit id" % i)
		assert_eq(a.data, b.data, "hero %d is the same hero definition" % i)
		assert_eq(a.side, Ids.SIDE_HERO)
		assert_eq(a.current_hp, b.current_hp, "hero %d HP" % i)
		assert_eq(a.is_down, b.is_down, "hero %d down" % i)
	# Army and commander (M10-T3).
	for pair: Array in [[loaded.army.stacks, original.army.stacks], [loaded.army.champions, original.army.champions]]:
		assert_eq(pair[0].size(), pair[1].size(), "army size")
		for i in mini(pair[0].size(), pair[1].size()):
			var a: StackState = pair[0][i]
			var b: StackState = pair[1][i]
			assert_eq(a.type, b.type, "unit %d type" % i)
			assert_eq([a.count, a.start_count, a.top_hp, a.side], [b.count, b.start_count, b.top_hp, b.side], "unit %d" % i)
	assert_eq(loaded.commander.type, original.commander.type, "commander type")
	assert_eq([loaded.commander.level, loaded.commander.xp, loaded.commander.spell_power, loaded.commander.knowledge,
		loaded.commander.current_hp], [original.commander.level, original.commander.xp, original.commander.spell_power,
		original.commander.knowledge, original.commander.current_hp], "commander")
	assert_eq(loaded.commander.pending_offers, original.commander.pending_offers, "level-up offers, in order")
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
	assert_eq(w1.party_tile, w2.party_tile, "party tile")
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
	for key in ["location", "party", "army", "commander", "recruiting", "collection", "overworld", "dungeon", "rng"]:
		assert_true(data.has(key), "has '%s'" % key)
	assert_eq(data["overworld"]["map"], "overworld_01", "the map is saved by id, not tile by tile")
	assert_false(data["overworld"].has("terrain"))
	assert_eq(data["party"][0]["hero"], String(game.party[0].data.id), "heroes are saved by id")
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
	loaded.party[0].take_damage(1)
	loaded.collection.add_card(&"mend")
	assert_ne(game.overworld.get_resource(Ids.RESOURCE_GOLD), loaded.overworld.get_resource(Ids.RESOURCE_GOLD))
	assert_ne(game.party[0].current_hp, loaded.party[0].current_hp)
	assert_ne(game.collection.size(), loaded.collection.size())
	# The loaded game can fight its next enemy group.
	var group := _object_of_type(loaded, Ids.OBJECT_ENEMY_GROUP)
	loaded.overworld.place_party(loaded.overworld.objects[group]["tile"])
	assert_not_null(loaded.begin_encounter(group, loaded.get_enemy_group(group), _content), "battle builds")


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


# --- saving is refused ---

func test_save_refused_while_a_battle_is_pending() -> void:
	var game := _new_game()
	var group := _object_of_type(game, Ids.OBJECT_ENEMY_GROUP)
	assert_true(SaveSystem.can_save(game))
	assert_not_null(game.begin_encounter(group, game.get_enemy_group(group), _content))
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
	var fresh := GameState.new_game(_content, GameState.default_hero_ids(_content),
		GameState.default_starter_cards(_content), SaveSystem.DEFAULT_SEED)
	_assert_same_game(result.state, fresh)
	assert_eq(result.saved_at, 0)


## Removes one field at a time from a full save: that field gets its new-game value, the rest stay as saved.
func test_each_missing_top_level_field_gets_its_default() -> void:
	var game := _played_game_in_dungeon()
	var fresh := _new_game(SaveSystem.DEFAULT_SEED)
	var full := SaveSystem.to_dict(game)
	for key in ["version", "location", "party", "army", "commander", "recruiting", "collection", "overworld", "rng"]:
		var data := full.duplicate(true)
		data.erase(key)
		var result := SaveSystem.from_dict(data, _content)
		assert_true(result.ok, "loads without '%s': %s" % [key, result.error])
		if not result.ok:
			continue
		var loaded := result.state
		match key:
			"party":
				assert_eq(loaded.party.size(), fresh.party.size(), "default party")
				assert_eq(loaded.party[5].current_hp, loaded.party[5].get_max_hp(), "at full HP")
				assert_eq(loaded.collection.equipped, game.collection.equipped, "cards kept")
			"army":
				assert_eq(loaded.army.find_stack(&"bowman").count, 20, "starter army")
				assert_eq(loaded.army.get_champion(&"mage").get_total_hp(), 60, "champions at full HP")
				assert_eq(loaded.commander.level, 3, "commander kept")
			"commander":
				assert_eq([loaded.commander.level, loaded.commander.current_hp], [1, 250], "a new commander")
				assert_eq(loaded.army.find_stack(&"swordsman").count, 17, "army kept")
			"recruiting":
				assert_eq(loaded.recruiting.available, fresh.recruiting.available, "a new game's stock")
				assert_eq(loaded.army.find_stack(&"skirmisher").count, 4, "army kept")
			"collection":
				assert_eq(loaded.collection.get_instance_ids(), fresh.collection.get_instance_ids(), "starter cards")
				assert_eq(loaded.party[0].current_hp, game.party[0].current_hp, "party kept")
			"overworld":
				assert_eq(loaded.overworld.day, 1)
				assert_eq(loaded.overworld.objects.size(), fresh.overworld.objects.size(), "every map object")
				assert_eq(loaded.overworld.resources, fresh.overworld.resources, "start resources")
				assert_eq(loaded.dungeon.player_position, game.dungeon.player_position, "dungeon kept")
			"rng":
				assert_eq(loaded.rng.get_seed(), SaveSystem.DEFAULT_SEED)
				assert_eq(loaded.rng.get_state(), fresh.rng.get_state(), "state fresh from the seed")
				assert_eq(loaded.overworld.day, game.overworld.day, "overworld kept")
			"version", "location":
				_assert_same_game(loaded, game) # current version; location follows the dungeon block


func test_missing_fields_inside_blocks_get_defaults() -> void:
	var game := _played_game_in_dungeon()
	var data := SaveSystem.to_dict(game)
	(data["party"][1] as Dictionary).erase("hp")
	(data["army"]["champions"][2] as Dictionary).erase("hp")
	(data["commander"] as Dictionary).erase("hp")
	(data["collection"] as Dictionary).erase("equipped")
	(data["collection"] as Dictionary).erase("next_instance")
	(data["overworld"]["resources"] as Dictionary).erase("wood")
	(data["overworld"] as Dictionary).erase("objects")
	(data["dungeon"] as Dictionary).erase("position")
	(data["dungeon"] as Dictionary).erase("yaw")
	(data["dungeon"] as Dictionary).erase("defeated")
	(data["rng"] as Dictionary).erase("state")
	var result := SaveSystem.from_dict(data, _content)
	assert_true(result.ok, result.error)
	var loaded := result.state
	var fresh := _new_game()
	assert_eq(loaded.party[1].current_hp, loaded.party[1].get_max_hp(), "hero without hp: full HP")
	assert_eq(loaded.party[0].current_hp, game.party[0].current_hp, "other heroes as saved")
	assert_eq(loaded.army.get_champion(&"mage").top_hp, 60, "champion without hp: full HP")
	assert_eq(loaded.commander.current_hp, 290, "commander without hp: the level-3 maximum")
	assert_eq(loaded.collection.equipped, loaded.collection.get_instance_ids(), "every card equipped")
	assert_eq(loaded.collection.get_next_instance_id(), loaded.collection.get_instance_ids().max() + 1)
	assert_eq(loaded.overworld.get_resource(Ids.RESOURCE_WOOD), fresh.overworld.get_resource(Ids.RESOURCE_WOOD),
		"missing resource: the new-game amount")
	assert_eq(loaded.overworld.get_resource(Ids.RESOURCE_GOLD), game.overworld.get_resource(Ids.RESOURCE_GOLD))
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
	_expect_error("{\"version\": 1, \"party\": [", "not valid JSON")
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
	_expect_error(_with(["party"], "everyone"), "'party' must be a list")
	_expect_error(_with(["party"], []), "'party' must have 1 to 6 heroes")
	_expect_error(_with(["party", 0], 5), "party[0] must be an object")
	_expect_error(_with(["party", 0, "hp"], -3), "party[0].hp must be a whole number of at least 0")
	_expect_error(_with(["party", 0, "hp"], 2.5), "party[0].hp")
	_expect_error(_with(["party", 1, "unit_id"], 1), "unit_id 1 is used twice")
	_expect_error(_with(["collection"], 3), "'collection' must be an object")
	_expect_error(_with(["collection", "cards", 0, "instance"], "first"), "collection.cards[0]")
	_expect_error(_with(["collection", "equipped"], [999]), "collection.equipped")
	_expect_error(_with(["collection", "next_instance"], 1), "must be above every instance id")
	_expect_error(_with(["overworld", "day"], "three"), "overworld.day must be a whole number")
	_expect_error(_with(["overworld", "day"], 0), "overworld.day")
	_expect_error(_with(["overworld", "stamina"], -1), "overworld.stamina")
	_expect_error(_with(["overworld", "resources", "gold"], -5), "overworld.resources.gold")
	_expect_error(_with(["overworld", "party_tile"], [1]), "overworld.party_tile must be [x, y]")
	_expect_error(_with(["overworld", "objects"], {}), "overworld.objects must be a list")
	_expect_error(_with(["location"], "moon"), "'location' must be")
	_expect_error(_with(["dungeon", "position"], [1, 2]), "dungeon.position must be [x, y, z]")
	_expect_error(_with(["dungeon", "yaw"], "north"), "dungeon.yaw must be a number")
	_expect_error(_with(["rng", "state"], "lots"), "rng.state")
	_expect_error(_with(["rng"], [1, 2]), "'rng' must be an object")


func test_unknown_ids_are_errors() -> void:
	_expect_error(_with(["party", 0, "hero"], "dragon"), "unknown hero 'dragon'")
	_expect_error(_with(["collection", "cards", 0, "card"], "joker"), "unknown card 'joker'")
	_expect_error(_with(["overworld", "resources", "mana"], 3), "unknown resource 'mana'")
	_expect_error(_with(["overworld", "map"], "atlantis"), "overworld map 'atlantis' does not load")
	_expect_error(_with(["dungeon", "id"], "nowhere"), "dungeon 'nowhere' does not load")
	_expect_error(_with(["dungeon", "defeated"], ["ghost"]), "'ghost' is not an encounter")
	var data := SaveSystem.to_dict(_played_game())
	var objects: Array = data["overworld"]["objects"]
	for entry: Dictionary in objects:
		if entry["type"] == "enemy_group":
			entry["enemies"] = ["dragon"]
			break
	_expect_error(data, "unknown enemy 'dragon'")


func test_state_that_does_not_fit_the_map_is_an_error() -> void:
	var game := _new_game()
	var water := Vector2i(-1, -1)
	for tile: Vector2i in game.overworld.terrain:
		if game.overworld.terrain[tile] == Ids.TERRAIN_WATER:
			water = tile
			break
	_expect_error(_with(["overworld", "party_tile"], [water.x, water.y]), "is not a passable tile")
	_expect_error(_with(["overworld", "party_tile"], [500, 500]), "is not a passable tile")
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
	file.store_string("{\"version\": 1, \"party\": [{\"hero\": \"kni")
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
	assert_eq(game.overworld.map_id, &"overworld_01")
	assert_eq(OverworldMapData.path_for(&"overworld_01"), GameState.DEFAULT_MAP_PATH)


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
	var free_tile := world.party_tile + Vector2i(0, -1)
	assert_true(world.is_passable(free_tile) and world.get_object_at(free_tile) == -1, "test tile is free")
	assert_true(world.restore_object(77, Ids.OBJECT_TOWN, free_tile))
	assert_eq(world.get_object_at(free_tile), 77)
	assert_false(world.restore_object(77, Ids.OBJECT_TOWN, world.party_tile))
	assert_push_error("object id 77 is below 1 or taken")
	assert_false(world.restore_object(0, Ids.OBJECT_TOWN, world.party_tile))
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
