extends GutTest
# M28-T2: enemy groups that notice, chase and go home, and the strike before a battle (ROADMAP 4j.1, 4j.2).

const MAP_SIZE := Vector2i(60, 9)
const SEED := 2828

var content: Content


func before_each():
	content = Content.load_default()


## A new game on a field of grass, the party at the left end with plenty of stamina.
func _game() -> GameState:
	var game := GameState.new_game(content, GameState.default_starter_cards(content), SEED)
	var tiles: Dictionary[Vector2i, StringName] = {}
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			tiles[Vector2i(x, y)] = Ids.TERRAIN_GRASS
	game.overworld.setup_map(MAP_SIZE.x, MAP_SIZE.y, tiles, content.rules)
	game.overworld.place_party_at(Vector2(2.5, 4.5))
	game.overworld.stamina = 100.0
	return game


func _group(game: GameState, x: float, army: Dictionary, fields: Dictionary = {}, y := 4.5) -> int:
	fields["enemies"] = army.keys()
	fields["army"] = army
	fields["pos"] = Vector2(x, y)
	return game.overworld.add_object(Ids.OBJECT_ENEMY_GROUP, OverworldState.tile_of(Vector2(x, y)), fields)


func _types(result: ActionResult) -> Array:
	return result.events.map(func(event: Dictionary) -> StringName: return event["type"])


func test_a_group_chases_gives_up_and_walks_home():
	var game := _game()
	var world := game.overworld
	var id := _group(game, 12.5, {&"skeleton": 40}) # MOV 3 against the army's slowest
	var march := world.marches[id]
	var rules := content.rules
	assert_eq(EnemyMarch.full_points(3, rules), 6.0)
	assert_eq(EnemyMarch.full_points(9, rules), 12.0, "at most 2 MOV count")
	march.meter.value = 0.6 # it has nearly seen the party
	assert_true(game.move_party(Vector2(3.0, 4.5), content).ok)
	assert_eq(march.mode, EnemyMarch.Mode.AT_HOME, "too far away to start")
	march.meter.value = 0.6
	world.place_party_at(Vector2(17.0, 4.5))
	var result := game.move_party(Vector2(19.0, 4.5), content)
	assert_has(_types(result), OverworldState.EVENT_CHASE_STARTED)
	assert_eq(march.mode, EnemyMarch.Mode.CHASING)
	var spent := 6.0 - march.get_points(3, rules)
	assert_almost_eq(spent, result.events[0]["cost"] * 3.0 / game.army.get_slowest_mov(), 0.3, "its pace")
	assert_almost_eq(march.pos.distance_to(march.home), spent, 0.01, "grass costs 1")
	assert_eq(world.get_object_pos(id), march.pos)
	result = game.move_party(Vector2(45.5, 4.5), content)
	assert_has(_types(result), OverworldState.EVENT_CHASE_ENDED)
	assert_eq(result.events[-1]["type"], OverworldState.EVENT_GROUP_MOVED, "no battle")
	assert_eq(march.pos, march.home, "home again")
	assert_eq(world.objects[id]["tile"], Vector2i(12, 4))
	assert_eq(march.mode, EnemyMarch.Mode.AT_HOME)
	assert_eq(march.meter.value, 0.0)


func test_the_party_can_outrun_a_group_that_is_no_faster():
	var game := _game()
	var id := _group(game, 12.5, {&"goblin": 9}) # as fast as the army
	var march := game.overworld.marches[id]
	march.meter.value = content.rules.notice_chase_at
	game.overworld.place_party_at(Vector2(16.0, 4.5))
	var result := game.move_party(Vector2(30.0, 4.5), content)
	assert_has(_types(result), OverworldState.EVENT_CHASE_STARTED)
	assert_has(_types(result), OverworldState.EVENT_CHASE_ENDED)
	assert_does_not_have(_types(result), OverworldState.EVENT_ENEMY_ZONE_ENTERED, "no battle")


func test_a_touch_or_a_full_meter_starts_the_battle_and_guards_stay():
	var game := _game()
	var world := game.overworld
	var wolves := _group(game, 20.5, {&"wolf": 30})
	world.put_group(wolves, Vector2(18.5, 4.5), EnemyMarch.Mode.CHASING)
	world.place_party_at(Vector2(12.5, 4.5))
	var result := game.move_party(Vector2(22.5, 1.5), content)
	assert_eq(result.events[-1], {"type": OverworldState.EVENT_ENEMY_ZONE_ENTERED, "object_id": wolves,
		"cause": OverworldState.CAUSE_CHASE, "is_target": false})
	assert_true(world.is_caught_by(wolves))
	assert_lt(world.party_pos.x, 15.5, "they came half of the way")
	world.remove_object(wolves)
	var guard := _group(game, 30.5, {&"wolf": 30}, {"guard": "g1"})
	world.marches[guard].meter.value = 0.9
	world.place_party_at(Vector2(26.5, 4.5))
	world.stamina = 100.0
	result = game.move_party(Vector2(26.5, 0.5), content)
	assert_eq(result.events[-1]["cause"], OverworldState.CAUSE_SEEN)
	assert_eq(world.marches[guard].pos, world.marches[guard].home)
	assert_true(world.is_caught_by(guard))


func test_a_chase_into_a_pass_ends_at_the_guard():
	var game := _game()
	var world := game.overworld
	var guard := _group(game, 12.5, {&"skeleton": 40}, {"guard": "g1"})
	var chaser := _group(game, 9.4, {&"wolf": 5}, {}, 5.6)
	world.place_party_at(Vector2(10.95, 4.5)) # the next step enters the pass, and the chaser is nearer than the guard
	world.put_group(chaser, Vector2(10.95, 5.6), EnemyMarch.Mode.CHASING)
	var result := game.move_party(Vector2(20.5, 4.5), content)
	assert_eq(result.events[-1]["type"], OverworldState.EVENT_ENEMY_ZONE_ENTERED)
	assert_eq(result.events[-1]["object_id"], guard, "the guard's battle is fought first, or the party would stand past it")
	assert_lt(world.party_pos.distance_to(world.get_object_pos(chaser)), content.rules.enemy_zone_radius, "the chaser is there too")


func test_end_day_finishes_the_chase_and_gives_new_points():
	var game := _game()
	var world := game.overworld
	var near := _group(game, 8.5, {&"skeleton": 10})
	var far := _group(game, 12.5, {&"wolf": 10})
	var away := _group(game, 30.5, {&"skeleton": 10})
	world.put_group(near, Vector2(8.5, 4.5), EnemyMarch.Mode.CHASING) # 6 away, stops 1.5 before the party
	world.marches[near].points = 5.0
	world.put_group(far, Vector2(9.5, 4.5), EnemyMarch.Mode.CHASING)
	world.marches[far].points = 2.0
	world.put_group(away, Vector2(27.5, 4.5), EnemyMarch.Mode.GOING_HOME)
	var result := game.end_day(content)
	assert_eq(result.events[-1]["object_id"], near)
	assert_eq(result.events[-1]["cause"], OverworldState.CAUSE_CHASE)
	assert_almost_eq(world.marches[near].pos.x, 4.0, 0.01)
	for id: int in [far, away]:
		assert_eq(world.marches[id].pos, world.marches[id].home, "home by the morning")
		assert_eq(world.marches[id].mode, EnemyMarch.Mode.AT_HOME)
	for id: int in [near, far, away]:
		assert_eq(world.marches[id].points, EnemyMarch.FULL_POINTS)
	world.remove_object(near)
	assert_eq(game.end_day(content).events[-1]["type"], OverworldState.EVENT_DAY_STARTED)


func test_reaching_a_group_unseen_strikes_it_first():
	var game := _game()
	var world := game.overworld
	var guard := _group(game, 5.5, {&"goblin": 1, &"skeleton": 1}, {"guard": "g1"})
	var result := game.move_party(Vector2(5.5, 4.5), content)
	assert_eq(result.events[-2]["type"], OverworldState.EVENT_GROUP_STRUCK)
	assert_eq(result.events[-1]["cause"], OverworldState.CAUSE_ZONE)
	assert_eq(result.events[-2]["left"], 1, "a guard keeps half")
	assert_eq(game.get_enemy_army(guard).size(), 1)
	var placement := BattleState.Placement.new()
	placement.source = game.army.stacks[0]
	placement.anchor = Vector2i(2, 0)
	var setup := game.begin_battle(guard, game.get_enemy_army(guard), [placement] as Array[BattleState.Placement], content)
	assert_eq(setup.killed_before.size(), 1, "the battle's result counts them")
	game.cancel_encounter()
	world.remove_object(guard)
	# Nobody left: won without a battle.
	var gold := world.get_resource(Ids.RESOURCE_GOLD)
	var lonely := _group(game, 9.5, {&"goblin": 1})
	result = game.move_party(Vector2(9.5, 4.5), content)
	assert_eq(result.events[-1]["type"], OverworldState.EVENT_GROUP_DESTROYED)
	assert_false(world.objects.has(lonely))
	assert_false(game.is_battle_pending())
	assert_eq(game.progress.battles_won, 1)
	assert_gt((result.events[-1]["loot"] as GameState.Loot).xp, 0)
	assert_gt(world.get_resource(Ids.RESOURCE_GOLD), gold)
	# A group that has seen the party is not surprised.
	var ready := _group(game, 13.5, {&"goblin": 1})
	world.marches[ready].meter.value = 0.95
	result = game.move_party(Vector2(13.5, 4.5), content)
	assert_eq(result.events[-1]["cause"], OverworldState.CAUSE_SEEN)
	assert_false(_types(result).has(OverworldState.EVENT_GROUP_STRUCK))


func test_save_keeps_the_chase_and_older_saves_have_everybody_at_home():
	var game := GameState.new_game(content, GameState.default_starter_cards(content), SEED)
	var world := game.overworld
	var home := world.party_pos.floor() + Vector2(0.5, 0.5)
	var id := world.add_object(Ids.OBJECT_ENEMY_GROUP, OverworldState.tile_of(home), {"enemies": [&"wolf", &"goblin"],
		"army": {"wolf": 5, "goblin": 3}, "pos": home})
	var before := SaveSystem.to_dict(game)
	assert_false(before["overworld"]["objects"][-1].has("march"), "written only when something has happened")
	before["overworld"].erase("sneaking") # as an older save
	var old := SaveSystem.from_json(JSON.stringify(before), content).state.overworld
	assert_false(old.marches[id].has_changed())
	assert_false(old.is_sneaking)
	world.is_sneaking = true
	world.put_group(id, home + Vector2(0.37, 0.21), EnemyMarch.Mode.CHASING)
	world.marches[id].meter.value = 0.7
	world.marches[id].points = 3.25
	var strike := FirstStrike.Outcome.new()
	strike.left.assign([&"wolf", &"wolf"])
	strike.killed.assign([&"goblin", &"goblin", &"goblin"])
	world.apply_strike(id, strike)
	var loaded := SaveSystem.from_json(SaveSystem.to_json(game), content)
	assert_true(loaded.ok, loaded.error)
	var march := loaded.state.overworld.marches[id]
	assert_eq([march.home, march.pos, march.mode, march.meter.value, march.points],
		[home, home + Vector2(0.37, 0.21), EnemyMarch.Mode.CHASING, 0.7, 3.25])
	assert_eq(march.killed, {&"goblin": 3} as Dictionary[StringName, int])
	assert_eq(loaded.state.overworld.get_object_pos(id), march.pos)
	assert_eq(loaded.state.get_enemy_army(id), [&"wolf", &"wolf"] as Array[StringName])
	assert_eq(loaded.state.overworld.objects[id]["enemies"], [&"wolf"])
	assert_true(loaded.state.overworld.is_sneaking)
