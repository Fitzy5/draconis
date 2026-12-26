extends GutTest
# M28-T5: enemies in a dungeon that look, walk, chase and go back, and the sword (ROADMAP 4j.1).

const SEED := 285
const PLACEHOLDER_MAP := "res://data/maps/overworld_02.json" ## It has the entrances of place_small and place_big.
const TICK := 1.0 / 60.0
const NO_CELLS: Array[Vector2i] = []

var _content: Content
var _rules: RulesConfig


func before_all() -> void:
	_content = Content.load_default()
	_rules = _content.rules


func _layout(dungeon_id: StringName) -> DungeonData:
	var layout := DungeonData.load_file(DungeonData.path_for(dungeon_id))
	assert_true(layout.is_valid(), "%s: %s" % [dungeon_id, layout.errors])
	return layout


## A new game inside a place.
func _game_in(layout: DungeonData) -> GameState:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), SEED,
		OverworldMapData.load_file(PLACEHOLDER_MAP))
	for object_id: int in game.overworld.objects:
		if game.get_dungeon_entrance(object_id) == layout.id:
			game.overworld.place_party(game.overworld.objects[object_id]["tile"])
			assert_true(game.enter_dungeon(object_id, layout))
			return game
	fail_test("no entrance to %s" % layout.id)
	return null


func _advance(watch: EnemyWatch, seconds: float, player: Vector3, closed := NO_CELLS) -> void:
	for i in roundi(seconds / TICK):
		watch.advance(TICK, player, 0.0, false, closed, _rules)


func test_a_group_sees_only_what_is_in_front_and_not_behind_walls_or_shut_doors() -> void:
	var layout := _layout(&"place_small")
	var watch := EnemyWatch.create(layout.get_encounter(&"guard_skeletons"), layout) # at (15, 2), walks east first
	var ahead := layout.cell_to_world(Vector2i(17, 2))
	assert_true(watch.sees(ahead, NO_CELLS, _rules))
	assert_false(watch.sees(layout.cell_to_world(Vector2i(13, 2)), NO_CELLS, _rules), "behind its back")
	assert_false(watch.sees(layout.cell_to_world(Vector2i(19, 2)), NO_CELLS, _rules), "12 m away")
	watch.yaw = DungeonData.FACING_YAW["south"]
	var below := layout.cell_to_world(Vector2i(15, 4)) + Vector3(0.0, 0.0, 2.0) # in the doorway
	assert_true(watch.sees(below, NO_CELLS, _rules))
	assert_false(watch.sees(below, [Vector2i(15, 5)] as Array[Vector2i], _rules), "the door is shut")
	watch.pos = layout.cell_to_world(Vector2i(13, 4))
	assert_false(watch.sees(layout.cell_to_world(Vector2i(13, 6)), NO_CELLS, _rules), "a wall between")
	watch = EnemyWatch.create(layout.get_encounter(&"guard_skeletons"), layout)
	watch.advance(1.0, ahead, 0.0, false, NO_CELLS, _rules)
	assert_almost_eq(watch.meter.value, NoticeMeter.fill_rate(6.0, 0.0, false, Ids.ARENA_DUNGEON, _rules), 0.0001)


func test_a_group_walks_its_round_chases_and_goes_back() -> void:
	var layout := _layout(&"place_small")
	var watch := EnemyWatch.create(layout.get_encounter(&"guard_skeletons"), layout)
	var far := layout.start_position()
	_advance(watch, 7.0, far)
	assert_gt(watch.pos.x, watch.home.x + 8.0, "at the end of the first leg")
	assert_eq(watch.meter.value, 0.0)
	watch = EnemyWatch.create(layout.get_encounter(&"guard_skeletons"), layout)
	watch.meter.value = 0.5
	watch.yaw = DungeonData.FACING_YAW["west"]
	var player := layout.cell_to_world(Vector2i(12, 2))
	_advance(watch, 0.5, player)
	assert_eq(watch.mode, EnemyWatch.Mode.CHASING)
	assert_lt(watch.pos.x, watch.home.x - 1.0)
	_advance(watch, 2.0, far) # out of sight: on to where it last saw the player
	assert_lt(watch.pos.distance_to(player), 0.2)
	_advance(watch, 2.0, far)
	assert_eq(watch.mode, EnemyWatch.Mode.GOING_BACK)
	_advance(watch, 7.0, far)
	assert_eq(watch.mode, EnemyWatch.Mode.ON_ROUND)
	# A boss looks at the player but stays.
	var big := _layout(&"place_big")
	var boss := EnemyWatch.create(big.get_boss(), big)
	boss.meter.value = 0.6
	boss.yaw = 0.0
	_advance(boss, 0.5, big.cell_to_world(Vector2i(34, 15)))
	assert_eq(boss.pos, boss.home)
	assert_gt(boss.meter.value, 0.6)


func test_hits_take_creatures_off_and_the_battle_starts_with_those_left() -> void:
	var layout := _layout(&"place_small")
	var game := _game_in(layout)
	var encounter := layout.get_encounter(&"guard_skeletons")
	var watch := EnemyWatch.create(encounter, layout)
	var behind := watch.pos + Vector3.LEFT * (_rules.strike_reach + watch.spread - 0.1)
	assert_true(watch.is_in_reach(behind, DungeonData.FACING_YAW["east"], NO_CELLS, _rules))
	assert_false(watch.is_in_reach(behind, DungeonData.FACING_YAW["west"], NO_CELLS, _rules), "looking away")
	assert_false(watch.is_in_reach(behind + Vector3.LEFT * 0.2, DungeonData.FACING_YAW["east"], NO_CELLS, _rules), "too far")
	watch.take_hit(behind, _rules)
	assert_almost_eq(watch.meter.value, _rules.strike_notice_fill, 0.0001)
	_advance(watch, 0.9, behind)
	assert_true(watch.sees(behind, NO_CELLS, _rules), "it turned round")
	assert_eq(watch.pos, watch.home, "a hit keeps it on the spot")

	var whole := EnemyArmy.ids_from(encounter)
	for i in 2:
		assert_true(game.strike_dungeon_group(&"guard_skeletons", layout, _content).ok)
	var left := game.dungeon.get_army(encounter)
	var killed := game.dungeon.get_killed(&"guard_skeletons")
	assert_gt(killed.size(), 0)
	assert_eq(left.size() + killed.size(), whole.size())
	var placement := BattleState.Placement.new()
	placement.source = game.army.stacks[0]
	var setup := game.begin_battle(&"guard_skeletons", left, [placement] as Array[BattleState.Placement], _content)
	assert_not_null(setup)
	assert_eq(PowerRating.stacks_power(setup.killed_before, _rules),
		PowerRating.stacks_power(GameState.make_enemy_stacks(killed, _content), _rules), "they count for gold and XP")


func test_nobody_left_is_a_victory_but_a_boss_keeps_half() -> void:
	var layout := _layout(&"place_big")
	var game := _game_in(layout)
	game.army.add_creatures(_content.units.get_by_id(&"swordsman"), 5000, _rules)
	var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var result := game.strike_dungeon_group(&"vault_wolves", layout, _content)
	assert_eq(result.events.map(func(event: Dictionary) -> StringName: return event["type"]),
		[OverworldState.EVENT_GROUP_STRUCK, OverworldState.EVENT_GROUP_DESTROYED])
	var loot: GameState.Loot = result.events[1]["loot"]
	assert_true(Ids.REWARDS.has(loot.offer_kind), "the find of a won fight")
	assert_true(game.choose_loot(true, _content))
	assert_gt(loot.xp, 0)
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold + loot.gold)
	assert_true(game.dungeon.is_encounter_defeated(&"vault_wolves"))
	assert_false(game.is_battle_pending())
	assert_false(game.strike_dungeon_group(&"vault_wolves", layout, _content).ok, "gone")
	for i in 3:
		assert_eq(game.strike_dungeon_group(&"warden", layout, _content).events.size(), 1)
	var left := GameState.make_enemy_stacks(game.dungeon.get_army(layout.get_boss()), _content)
	var whole := GameState.make_enemy_stacks(EnemyArmy.ids_from(layout.get_boss()), _content)
	assert_true(PowerRating.stacks_power(left, _rules) >= PowerRating.stacks_power(whole, _rules) * 0.5)


func test_the_save_keeps_the_losses() -> void:
	var layout := _layout(&"place_small")
	var game := _game_in(layout)
	for i in 2:
		game.strike_dungeon_group(&"guard_skeletons", layout, _content)
	var text := SaveSystem.to_json(game)
	var loaded := SaveSystem.from_json(text, _content)
	assert_true(loaded.ok, loaded.error)
	assert_eq(loaded.state.dungeon.get_army(layout.get_encounter(&"guard_skeletons")),
		game.dungeon.get_army(layout.get_encounter(&"guard_skeletons")))
	assert_eq(SaveSystem.to_json(loaded.state), text)
	for wrong: Dictionary in [{"ghost": {"goblin": 1}}, {"guard_skeletons": {"goblin": 9}},
			{"guard_skeletons": {"goblin": 8, "skeleton": 12}}, {"guard_skeletons": {"goblin": 0}}]:
		var data: Dictionary = JSON.parse_string(text)
		data["dungeon"]["killed"] = wrong
		assert_false(SaveSystem.from_dict(data, _content).ok, "%s is refused" % [wrong])
