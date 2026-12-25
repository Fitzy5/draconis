extends GutTest
# M28-T1: stealth of the army, the notice meter and the first strike (ROADMAP 4j.1).

const MAP := Ids.ARENA_OVERWORLD
const DUNGEON := Ids.ARENA_DUNGEON

var content: Content
var rules: RulesConfig
var commander: CommanderState


func before_each():
	content = Content.load_default()
	rules = content.rules
	commander = CommanderState.create(content.units.get_by_id(rules.starter_commander), rules)


func _army(creatures: Dictionary[StringName, int]) -> Army:
	var army := Army.new()
	for id: StringName in creatures:
		army.add_creatures(content.units.get_by_id(id), creatures[id], rules)
	army.add_champion(content.units.get_by_id(&"cleric"))
	return army


func _ids(creatures: Dictionary) -> Array[StringName]:
	return EnemyArmy.ids_from({EnemyArmy.KEY: creatures})


func _power(ids: Array[StringName]) -> float:
	return PowerRating.stacks_power(GameState.make_enemy_stacks(ids, content), rules)


func test_army_stealth_matches_the_worked_examples():
	var new_game := _army({&"swordsman": 10, &"bowman": 6})
	assert_eq(roundi(new_game.get_average_stealth(commander, rules)), 34)
	assert_eq(roundi(new_game.get_stealth(commander, MAP, rules)), 24)
	assert_eq(roundi(new_game.get_stealth(commander, DUNGEON, rules)), 33)
	var big := _army({&"swordsman": 120, &"skirmisher": 60})
	assert_eq(roundi(big.get_average_stealth(commander, rules)), 43)
	assert_eq(roundi(big.get_stealth(commander, MAP, rules)), 8)
	assert_eq(roundi(big.get_stealth(commander, DUNGEON, rules)), 29)


func test_meter_fills_by_closeness_stealth_and_sneaking():
	# Map: 0.40 per unit, range 5. Dungeon: 0.35 per second, range 9.
	assert_almost_eq(NoticeMeter.fill_rate(5.0, 0.0, false, MAP, rules), 0.2, 0.0001, "half speed at the edge")
	assert_almost_eq(NoticeMeter.fill_rate(0.0, 0.0, false, MAP, rules), 0.6, 0.0001, "1.5 times next to it")
	assert_almost_eq(NoticeMeter.fill_rate(2.5, 25.0, true, MAP, rules), 0.4 * 0.75 * 0.6, 0.0001)
	assert_almost_eq(NoticeMeter.fill_rate(4.5, 50.0, true, DUNGEON, rules), 0.35 * 0.5 * 0.4, 0.0001)
	assert_eq(NoticeMeter.fill_rate(5.1, 0.0, false, MAP, rules), 0.0, "out of range")
	var meter := NoticeMeter.new()
	meter.advance(0.0, 0.0, 0.0, false, MAP, rules)
	assert_eq(meter.value, 0.0, "standing still on the map is safe")
	meter.advance(1.0, 2.5, 0.0, false, MAP, rules)
	assert_almost_eq(meter.value, 0.4, 0.0001)
	assert_false(meter.is_alarmed(rules))
	meter.add_hit(rules)
	assert_almost_eq(meter.value, 0.52, 0.0001)
	assert_true(meter.is_alarmed(rules))
	assert_false(meter.is_full())
	meter.advance(5.0, 2.5, 0.0, false, MAP, rules)
	assert_eq(meter.value, 1.0, "never above full")
	assert_true(meter.is_full())


func test_meter_falls_out_of_range_and_out_of_sight():
	var meter := NoticeMeter.new()
	meter.value = 0.8
	meter.advance(2.0, 6.0, 0.0, false, MAP, rules)
	assert_almost_eq(meter.value, 0.5, 0.0001)
	meter.advance(1.0, 1.0, 0.0, false, DUNGEON, rules, false)
	assert_almost_eq(meter.value, 0.35, 0.0001, "behind a wall")
	meter.advance(10.0, 6.0, 0.0, false, MAP, rules)
	assert_eq(meter.value, 0.0, "never below empty")


func test_strike_kills_whole_creatures_weakest_first():
	var goblin := _power([&"goblin"])
	var swordsman := _power([&"swordsman"])
	assert_lt(goblin, swordsman)
	assert_almost_eq(FirstStrike.strength(1000.0, MAP, rules), 80.0, 0.0001)
	var group := _ids({&"swordsman": 3, &"goblin": 2})
	var first := FirstStrike.strike(group, 2 * goblin + 0.6 * swordsman, content)
	assert_eq(first.killed, _ids({&"goblin": 2}))
	assert_eq(first.left, _ids({&"swordsman": 3}))
	assert_almost_eq(first.leftover, 0.6 * swordsman, 0.001)
	var second := FirstStrike.strike(first.left, 0.6 * swordsman + first.leftover, content)
	assert_eq(second.left, _ids({&"swordsman": 2}), "small hits add up")
	# Nobody left: everything a won battle gives for these creatures.
	var last := FirstStrike.strike(second.left, 10000.0, content)
	assert_eq(last.left.size(), 0)
	var result := FirstStrike.won_outright(first.killed + second.killed + last.killed, commander, content)
	assert_eq(result.outcome, Ids.SIDE_HERO)
	assert_eq(result.commander_hp, commander.current_hp)
	assert_almost_eq(result.killed_enemy_power, _power(group), 0.001)
	assert_eq(GameState.victory_gold(result, rules), roundi(rules.battle_gold_fraction * (3 * 40 + 2 * 30)))


func test_guards_and_bosses_keep_half_their_power():
	var whole := _ids({&"swordsman": 10})
	var outcome := FirstStrike.strike(whole, 10000.0, content, whole)
	assert_eq(outcome.left.size(), 5)
	assert_eq(outcome.leftover, 0.0)
	outcome = FirstStrike.strike(outcome.left, 10000.0, content, whole)
	assert_eq(outcome.left.size(), 5, "half of the whole army, not of who is left")
	var boss := _ids({&"castle_lord": 1, &"goblin": 3})
	assert_eq(FirstStrike.strike(boss, 100000.0, content, boss).left, _ids({&"castle_lord": 1}))
