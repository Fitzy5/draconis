extends GutTest
## M10-T3: GameState and the v2 battle. begin_battle() builds a real BattleState from the army, the champions and
## the commander; the battle is ended with known losses and apply_battle_result() writes it back.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const BigArmy := preload("res://tests/fixtures/big_army.gd")
const SEED := 4242

var _content: Content
var _layout: DungeonData


func before_all() -> void:
	_content = Content.load_default()
	_content.rules = AllChampions.with_places(_content.rules)
	_layout = DungeonData.load_file(DungeonData.path_for(&"dungeon_01"))


func _new_game() -> GameState:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), SEED)
	assert_not_null(game, "new game builds")
	AllChampions.add_to(game, _content)
	BigArmy.add_to(game, _content)
	return game


func _group(game: GameState) -> int:
	var ids := game.overworld.objects.keys()
	ids.sort()
	for object_id: int in ids:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			return object_id
	return -1


func _at(source: StackState, anchor: Vector2i) -> BattleState.Placement:
	var placement := BattleState.Placement.new()
	placement.source = source
	placement.anchor = anchor
	return placement


## Swordsmen, Bowmen, the Knight and the Mage in column 2.
func _deployment(game: GameState) -> Array[BattleState.Placement]:
	return [_at(game.army.find_stack(&"swordsman"), Vector2i(2, 0)), _at(game.army.find_stack(&"bowman"), Vector2i(2, 1)),
		_at(game.army.get_champion(&"knight"), Vector2i(2, 2)), _at(game.army.get_champion(&"mage"), Vector2i(2, 3))]


## Deals `damage` (unit id -> HP), then knocks out the losing side and ends the turn of a unit of the winning side.
func _finish(setup: BattleState.Setup, winner: StringName, damage: Dictionary = {}) -> BattleState.Result:
	var battle := BattleState.new()
	assert_true(battle.setup(setup))
	battle.start()
	for i in 200:
		if battle.get_active_stack().side == winner and not damage.has(battle.active_unit_id):
			break
		battle.apply_action(CombatAction.wait(battle.active_unit_id))
	for unit_id: int in damage:
		battle.stacks[unit_id].take_damage(damage[unit_id])
	for stack: StackState in battle.stacks.values():
		if stack.side != winner:
			stack.take_damage(100000)
	battle.apply_action(CombatAction.wait(battle.active_unit_id))
	assert_true(battle.is_battle_over)
	assert_eq(battle.outcome, winner)
	return battle.get_result()


func test_new_game_has_the_starter_army_champions_and_commander() -> void:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), SEED)
	assert_eq(game.army.stacks.map(func(stack: StackState) -> Array: return [stack.type.id, stack.count]),
		[[&"swordsman", 10], [&"bowman", 6]])
	assert_eq(game.army.champions.map(func(unit: StackState) -> StringName: return unit.type.id), [&"cleric"])
	assert_eq(game.commander.type.id, &"commander")
	assert_eq([game.commander.level, game.commander.current_hp], [1, 250])


func test_begin_battle_builds_the_setup_from_the_game() -> void:
	var game := _new_game()
	var group := _group(game)
	var setup := game.begin_battle(group, [&"wolf", &"goblin", &"goblin"] as Array[StringName], _deployment(game), _content)
	assert_not_null(setup)
	assert_eq(setup.arena, Ids.ARENA_OVERWORLD)
	assert_eq(setup.commander, game.commander)
	assert_eq(setup.rng, game.rng)
	assert_eq(setup.collection, game.collection)
	assert_eq(setup.enemies.map(func(stack: StackState) -> Array: return [stack.type.id, stack.count, stack.side]),
		[[&"wolf", 1, Ids.SIDE_ENEMY], [&"goblin", 2, Ids.SIDE_ENEMY]], "the same id twice is one stack of 2")
	assert_eq(game.pending_encounter, {"source": GameState.SOURCE_OVERWORLD, "id": group})
	assert_false(SaveSystem.can_save(game), "no saving with a battle pending")


func test_victory_writes_counts_hp_gold_loot_and_removes_the_group() -> void:
	var game := _new_game()
	var group := _group(game)
	var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var cards := game.collection.size()
	var objects := game.overworld.objects.size()
	game.army.get_champion(&"rogue").top_hp = 11
	var setup := game.begin_battle(group, [&"goblin", &"goblin", &"wolf", &"wolf"] as Array[StringName],
		_deployment(game), _content)
	# Commander -37, 12 Swordsmen and a half, all Bowmen, Knight -30, Mage down.
	var result := _finish(setup, Ids.SIDE_HERO, {1: 37, 2: 12 * 12 + 6, 3: 1000, 5: 1000})
	assert_eq(game.army.find_stack(&"swordsman").count, 30, "nothing changes before the result is applied")
	var loot := game.apply_battle_result(result, _content)
	assert_not_null(loot)
	var swordsmen := game.army.find_stack(&"swordsman")
	assert_eq([swordsmen.count, swordsmen.start_count, swordsmen.top_hp], [18, 18, 12], "the hurt one is healed")
	assert_null(game.army.find_stack(&"bowman"), "a wiped stack leaves the army")
	assert_eq(game.army.find_stack(&"acolyte").count, 10, "not deployed")
	assert_eq(game.army.get_champion(&"knight").get_total_hp(), 110)
	assert_eq(game.army.get_champion(&"mage").get_total_hp(), 1, "a fallen champion comes back with 1 HP")
	assert_eq(game.army.get_champion(&"rogue").get_total_hp(), 11, "not deployed")
	assert_eq(game.commander.current_hp, 213)
	assert_eq([loot.offer_gold, loot.gold], [14, 0], "0.1 * (2 * 30 + 2 * 40), not taken yet")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold)
	assert_true(Ids.REWARDS.has(loot.offer_kind), "one find to choose (4d.5)")
	assert_eq(game.collection.size(), cards)
	assert_false(game.overworld.objects.has(group))
	assert_eq(game.overworld.objects.size(), objects - 1)
	assert_false(game.is_battle_pending())


func test_a_commander_who_fell_in_a_won_battle_is_back_at_1_hp() -> void:
	var game := _new_game()
	var setup := game.begin_battle(_group(game), [&"goblin"] as Array[StringName], _deployment(game), _content)
	var result := _finish(setup, Ids.SIDE_HERO, {1: 1000})
	assert_eq(result.commander_hp, 0)
	game.apply_battle_result(result, _content)
	assert_eq(game.commander.current_hp, 1)


func test_defeat_gives_nothing_and_keeps_the_group() -> void:
	var game := _new_game()
	var group := _group(game)
	var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var cards := game.collection.size()
	var setup := game.begin_battle(group, [&"goblin"] as Array[StringName], _deployment(game), _content)
	var loot := game.apply_battle_result(_finish(setup, Ids.SIDE_ENEMY), _content)
	assert_eq([loot.gold, loot.card_ids.size()], [0, 0])
	assert_eq(game.commander.current_hp, 0)
	assert_eq(game.army.stacks.size(), 1, "only the Acolytes, who stayed out")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold)
	assert_eq(game.collection.size(), cards)
	assert_true(game.overworld.objects.has(group))
	assert_false(game.is_battle_pending())
	assert_null(game.begin_battle(group, [&"goblin"] as Array[StringName], [], _content))
	assert_push_error("the commander is down")


func test_dungeon_battle_uses_the_dungeon_arena_and_marks_the_encounter() -> void:
	var game := _new_game()
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_DUNGEON_ENTRANCE:
			game.overworld.place_party(game.overworld.objects[object_id]["tile"])
			assert_true(game.enter_dungeon(object_id, _layout))
			break
	var encounter: Dictionary = _layout.encounters[0]
	var four: Array[BattleState.Placement] = []
	for id: StringName in [&"swordsman", &"bowman", &"acolyte", &"wolf"]:
		game.army.add_creatures(_content.units.get_by_id(id) as UnitTypeData, 1, _content.rules)
		four.append(_at(game.army.find_stack(id), Vector2i(2, four.size())))
	assert_null(game.begin_battle(encounter["id"], encounter["enemies"], four, _content))
	assert_push_error("4 stacks deployed, but only 3 fit")
	assert_false(game.is_battle_pending(), "a refused deployment records nothing")
	var three := _deployment(game).slice(0, 3)
	var setup := game.begin_battle(encounter["id"], encounter["enemies"], three, _content)
	assert_eq(setup.arena, Ids.ARENA_DUNGEON)
	game.apply_battle_result(_finish(setup, Ids.SIDE_HERO), _content)
	assert_true(game.dungeon.is_encounter_defeated(encounter["id"]))
	assert_null(game.begin_battle(encounter["id"], encounter["enemies"], three, _content))
	assert_push_error("already defeated")


func test_begin_battle_refuses_bad_requests_and_records_nothing() -> void:
	var game := _new_game()
	var group := _group(game)
	var goblin: Array[StringName] = [&"goblin"]
	assert_null(game.begin_battle(group, goblin, [], null))
	assert_push_error("content did not load")
	assert_null(game.begin_battle(9999, goblin, [], _content))
	assert_push_error("not an enemy group")
	assert_null(game.begin_battle(group, [&"joker"] as Array[StringName], [], _content))
	assert_push_error("unknown enemy unit 'joker'")
	assert_null(game.begin_battle(group, [] as Array[StringName], [], _content))
	assert_push_error("no enemies")
	var stranger := StackState.from_type(-1, _content.units.get_by_id(&"swordsman") as UnitTypeData, Ids.SIDE_HERO, 999)
	assert_null(game.begin_battle(group, goblin, [_at(stranger, Vector2i.ZERO)], _content))
	assert_push_error("not in the army")
	assert_null(game.begin_battle(group, goblin, _deployment(game), _content, Vector2i(9, 9)))
	assert_push_error("outside the deployment zone")
	assert_false(game.is_battle_pending())
	assert_null(game.apply_battle_result(BattleState.Result.new(), _content))
	assert_push_error("no battle is pending")
	assert_not_null(game.begin_battle(group, goblin, [], _content))
	assert_null(game.begin_battle(group, goblin, [], _content))
	assert_push_error("already pending")
	assert_null(game.apply_battle_result(null, _content))
	assert_push_error("needs a result")


func test_army_counts_can_be_set_after_a_battle() -> void:
	var army := _new_game().army
	assert_true(army.set_creature_count(&"swordsman", 4))
	assert_eq(army.find_stack(&"swordsman").get_total_hp(), 48)
	assert_false(army.set_creature_count(&"swordsman", -1))
	assert_false(army.set_creature_count(&"dragon", 3))
	assert_true(army.set_creature_count(&"swordsman", 0))
	assert_null(army.find_stack(&"swordsman"))


func test_two_stacks_of_one_type_fight_and_come_back_apart() -> void:
	var game := _new_game()
	assert_true(game.split_stack(&"swordsman", _content.rules))
	var half := game.army.find_stack(&"swordsman#2")
	assert_eq([game.army.find_stack(&"swordsman").count, half.count], [15, 15])
	var setup := game.begin_battle(_group(game), [&"goblin"] as Array[StringName],
		[_at(game.army.find_stack(&"swordsman"), Vector2i(2, 0)), _at(half, Vector2i(2, 1))] as Array[BattleState.Placement], _content)
	assert_false(game.split_stack(&"swordsman", _content.rules), "not during a battle")
	game.apply_battle_result(_finish(setup, Ids.SIDE_HERO, {3: 3 * 12}), _content)
	assert_eq([game.army.find_stack(&"swordsman").count, game.army.find_stack(&"swordsman#2").count], [15, 12])
