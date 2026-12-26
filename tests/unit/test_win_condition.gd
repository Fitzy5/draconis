extends GutTest
# M17-T1: the red castle, dungeon bosses and winning (ROADMAP 4c.5.1). Acceptance, in four tests:
#   - the final battle starts only after all four last guards are beaten, dungeons cleared or not;
#   - winning it sets the won state, which survives save and load; losing does not set it;
#   - a boss gives its rewards once, and a cleared dungeon stays empty after leaving and after save and load;
#   - broken boss data is refused; and a main objective missed by its last day loses the game.
# Visiting the base heals the commander: test_visit_base.gd.

const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const SEED := 1701

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _new_game() -> GameState:
	return GameState.new_game(_content, GameState.default_starter_cards(_content), SEED)


func _object(game: GameState, key: String, value: Variant) -> int:
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id].get(key) == value:
			return object_id
	return -1


## Fights with the commander alone and ends the battle for `winner`.
func _fight(game: GameState, source_id: Variant, enemies: Array[StringName], winner := Ids.SIDE_HERO) -> GameState.Loot:
	var setup := game.begin_battle(source_id, enemies, [], _content)
	assert_not_null(setup, "battle %s starts" % source_id)
	var battle := BattleState.new()
	assert_true(battle.setup(setup))
	battle.start()
	if winner == Ids.SIDE_HERO:
		ForceBattle.win(battle)
	else:
		ForceBattle.lose(battle)
	return game.apply_battle_result(battle.get_result(), _content)


func _beat_guards(game: GameState, guards: Array) -> void:
	for guard: String in guards:
		var object_id := _object(game, "guard", guard)
		_fight(game, object_id, game.get_enemy_army(object_id))


func _reload(game: GameState) -> GameState:
	var result := SaveSystem.from_json(SaveSystem.to_json(game), _content)
	assert_true(result.ok, result.error)
	return result.state


## dungeon_01 as in its file, but without its puzzle and chest, and with this "boss" on its last encounter only.
func _boss_layout(boss: Variant, also_on_first := false) -> DungeonData:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DungeonData.path_for(&"dungeon_01")))
	for key: String in ["switches", "doors", "chest", "shortcut"]:
		data.erase(key)
	for encounter: Dictionary in data["encounters"]:
		encounter.erase("boss")
	data["encounters"][-1]["boss"] = boss
	if also_on_first:
		data["encounters"][0]["boss"] = boss
	return DungeonData.parse(JSON.stringify(data))


func test_the_castle_opens_when_the_last_stretch_is_beaten() -> void:
	for cleared: bool in [false, true]:
		var game := _new_game()
		if cleared:
			game.progress.mark_dungeon_cleared(&"dungeon_01")
			game.progress.mark_dungeon_cleared(&"dungeon_02")
		var castle := _object(game, "type", Ids.OBJECT_RED_CASTLE)
		var goals: Array[Dictionary] = []
		goals.append(game.progress.get_goal(game.overworld))
		_beat_guards(game, ["g1"])
		for guard: String in ["l1", "l2", "l3", "l4"]:
			goals.append(game.progress.get_goal(game.overworld))
			assert_eq(game.get_enemy_army(castle).size(), 0, "closed before %s falls" % guard)
			assert_null(game.begin_battle(castle, [&"goblin"] as Array[StringName], [], _content))
			assert_push_error("closed until the last stretch is beaten")
			_beat_guards(game, [guard])
		goals.append(game.progress.get_goal(game.overworld))
		assert_eq(goals, [
			{"goal": RoadProgress.GOAL_FOLLOW_ROAD, "step": 0, "total": 0},
			{"goal": RoadProgress.GOAL_REACH_CASTLE, "step": 0, "total": 0},
			{"goal": RoadProgress.GOAL_LAST_STRETCH, "step": 2, "total": 4},
			{"goal": RoadProgress.GOAL_LAST_STRETCH, "step": 3, "total": 4},
			{"goal": RoadProgress.GOAL_LAST_STRETCH, "step": 4, "total": 4},
			{"goal": RoadProgress.GOAL_CASTLE, "step": 0, "total": 0}] as Array[Dictionary])
		assert_gt(game.get_enemy_army(castle).size(), 0)
		assert_not_null(game.begin_battle(castle, game.get_enemy_army(castle), [], _content), "the final battle starts")


func test_winning_at_the_castle_wins_the_game_and_losing_does_not() -> void:
	var game := _new_game()
	_beat_guards(game, ["l1", "l2", "l3", "l4"])
	var castle := _object(game, "type", Ids.OBJECT_RED_CASTLE)
	assert_eq([game.progress.battles_won, game.progress.won], [4, false])

	var lost := _reload(game)
	_fight(lost, castle, lost.get_enemy_army(castle), Ids.SIDE_ENEMY)
	assert_eq([lost.is_defeated(), lost.progress.battles_won, lost.progress.won], [true, 4, false])

	_fight(game, castle, game.get_enemy_army(castle))
	for state: GameState in [game, _reload(game)]:
		assert_eq([state.progress.battles_won, state.progress.won], [5, true])
		assert_eq(state.progress.get_goal(state.overworld)["goal"], RoadProgress.GOAL_WON)
		assert_true(state.overworld.objects.has(castle), "the castle stays on the map")
		assert_null(state.begin_battle(castle, [&"goblin"] as Array[StringName], [], _content))
		assert_push_error("already fallen")


func test_a_boss_pays_once_and_its_dungeon_stays_cleared() -> void:
	var layout := _boss_layout({"card": "firestorm"})
	assert_true(layout.is_valid(), "; ".join(layout.errors))
	var first: Dictionary = layout.encounters[0]
	var boss := layout.get_boss()
	assert_ne(first["id"], boss["id"])
	var game := _new_game()
	var entrance := _object(game, "dungeon_id", "dungeon_01")
	game.overworld.place_party(game.overworld.objects[entrance]["tile"])

	# Left before the boss falls: nothing is cleared and everyone is back.
	assert_true(game.enter_dungeon(entrance, layout))
	var loot := _fight(game, first["id"], first["enemies"])
	assert_true(Ids.REWARDS.has(loot.offer_kind), "a room has a find")
	assert_true(game.leave_dungeon())
	assert_true(game.enter_dungeon(entrance, layout))
	assert_eq(game.dungeon.defeated_encounters.size(), 0)
	assert_false(game.progress.is_dungeon_cleared(&"dungeon_01"))

	var cards := game.collection.size()
	loot = _fight(game, boss["id"], boss["enemies"])
	assert_true(game.choose_loot(false, _content))
	assert_eq(loot.card_ids, [&"firestorm"] as Array[StringName], "its card and nothing rolled")
	assert_eq(game.collection.get_card_id(loot.instance_ids[-1]), &"firestorm")
	assert_eq(game.collection.size(), cards + loot.card_ids.size())

	assert_eq(_reload(game).dungeon.boss, DungeonData.load_file(DungeonData.path_for(&"dungeon_01")).get_boss(),
		"a save made inside finds the boss of the file again")
	assert_true(game.leave_dungeon())
	for state: GameState in [game, _reload(game)]:
		assert_eq(state.progress.cleared_dungeons, [&"dungeon_01"] as Array[StringName])
		assert_true(state.enter_dungeon(entrance, layout))
		for encounter in layout.encounters:
			assert_true(state.dungeon.is_encounter_defeated(encounter["id"]), "%s stays beaten" % encounter["id"])
		assert_null(state.begin_battle(boss["id"], boss["enemies"], [], _content), "no second reward")
		assert_push_error("already defeated")


func test_broken_boss_data_is_refused() -> void:
	for boss: Variant in ["firestorm", {}, {"card": ""}, {"card": 3}]:
		var layout := _boss_layout(boss)
		assert_string_contains("; ".join(layout.errors), "'boss' needs a", str(boss))
	assert_string_contains("; ".join(_boss_layout({"card": "firestorm"}, true).errors),
		"is already the boss")


func test_a_missed_main_objective_loses_the_game() -> void:
	var game := _new_game()
	var rules := _content.rules
	var last_days := rules.main_objectives.map(func(objective: Dictionary) -> int: return objective["last_day"])
	game.overworld.day = last_days[0]
	assert_eq(game.progress.get_days_left(game.overworld, rules), 0)
	assert_false(game.is_out_of_time(rules), "the last day still counts")
	game.overworld.day += 1
	assert_true(game.is_out_of_time(rules))
	assert_true(_reload(game).is_out_of_time(rules), "loading does not give more time")
	_beat_guards(game, ["g1"])
	assert_eq(game.progress.get_days_left(game.overworld, rules), last_days[1] - game.overworld.day, "the next objective counts")
	_beat_guards(game, ["g3"]) # either pass will do
	assert_eq(game.progress.get_objective(game.overworld, rules), rules.main_objectives[2])
	_beat_guards(game, ["l1", "l2", "l3", "l4"])
	game.overworld.day = last_days[-1] + 1
	assert_true(game.is_out_of_time(rules), "the castle has a last day too")
	game.progress.won = true
	assert_false(game.is_out_of_time(rules))


func test_a_save_from_before_the_deadlines_gets_time_for_its_objective() -> void:
	var game := _new_game()
	_beat_guards(game, ["g1"])
	game.overworld.day = 200
	var data := SaveSystem.to_dict(game)
	(data["progress"] as Dictionary).erase("extra_days")
	var loaded := SaveSystem.from_dict(data, _content).state
	var objectives := _content.rules.main_objectives
	assert_eq(loaded.progress.get_days_left(loaded.overworld, _content.rules), objectives[1]["last_day"] - objectives[0]["last_day"])
	assert_eq(SaveSystem.from_dict({"version": 3}, _content).state.progress.extra_days, 0, "a new game gets none")
