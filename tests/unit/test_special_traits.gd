extends GutTest
# The special traits of the units (ROADMAP 4h). The battles use the real units, without crits. Unit ids: 1 = the
# commander, then the placements, then the enemies.

const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY

var _content: Content
var _rules: RulesConfig


func before_all() -> void:
	_content = Content.load_default()
	_rules = _content.rules.duplicate()
	_rules.crit_chance = 0.0


func _stack(id: StringName, count: int, side: StringName) -> StackState:
	return StackState.from_type(-1, _content.units.get_by_id(id), side, count)


## A started battle. `places`: unit id -> anchor.
func _battle(player: Array, enemies: Array, places: Dictionary) -> BattleState:
	var config := BattleState.Setup.new()
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander"), _rules)
	config.commander_anchor = Vector2i(0, 11)
	for i in player.size():
		var placement := BattleState.Placement.new()
		placement.source = player[i]
		placement.anchor = Vector2i(3 - player[i].type.size, i * 2)
		config.placements.append(placement)
	config.enemies.assign(enemies)
	config.rng = Rng.new()
	config.rng.set_seed(1)
	config.rules = _rules
	var battle := BattleState.new()
	assert_true(battle.setup(config), "the test battle is legal")
	for unit_id: int in places:
		battle.stacks[unit_id].anchor = places[unit_id]
	assert_true(battle.start().ok)
	return battle


func _run_to(battle: BattleState, unit_id: int) -> void:
	for i in 500:
		if battle.active_unit_id == unit_id:
			return
		battle.apply_action(CombatAction.end_turn(battle.active_unit_id))
	fail_test("unit %d never got a turn" % unit_id)


func test_every_unit_has_its_own_valid_trait() -> void:
	assert_true(_content.is_valid(), "%s" % [_content.errors])
	var seen: Dictionary[StringName, bool] = {}
	var jan := (_content.units.get_by_id(&"commander") as UnitTypeData).special
	for type: UnitTypeData in _content.units.get_all():
		assert_not_null(type.special, "%s has a special trait" % type.id)
		if type.kind == Ids.UNIT_KIND_COMMANDER and type.id != &"commander":
			assert_eq(type.special, jan, "%s is the same person in another class" % type.id)
			continue
		if type.special != null:
			assert_false(seen.has(type.special.id), "%s is the only one with it" % type.id)
			assert_false(type.special.get_text().contains("{"), type.special.get_text())
			seen[type.special.id] = true


func test_an_aura_follows_its_unit_and_ends_with_it() -> void:
	var battle := _battle([_stack(&"swordsman", 20, HERO), _stack(&"bowman", 10, HERO)], [_stack(&"goblin", 5, ENEMY)],
		{2: Vector2i(3, 3), 3: Vector2i(3, 4)})
	var bowmen := battle.stacks[3]
	assert_eq(bowmen.get_stat(Ids.STAT_RESIST), 5, "next to the Swordsmen")
	assert_eq(battle.stacks[2].get_stat(Ids.STAT_RESIST), 0, "not for themselves")
	_run_to(battle, 2)
	assert_true(battle.apply_action(CombatAction.move(2, Vector2i(3, 1))).ok)
	assert_eq(bowmen.get_stat(Ids.STAT_RESIST), 0, "they walked away")
	_run_to(battle, 3)
	assert_true(battle.apply_action(CombatAction.move(3, Vector2i(3, 2))).ok)
	assert_eq(bowmen.get_stat(Ids.STAT_RESIST), 5)
	battle.deal_damage(battle.stacks[2], 10000)
	assert_eq(bowmen.get_stat(Ids.STAT_RESIST), 0, "nobody left to hold the line")


func test_wolves_multiply_for_the_battle_only() -> void:
	var battle := _battle([_stack(&"wolf", 10, HERO)], [_stack(&"goblin", 5, ENEMY)], {})
	var pack := battle.stacks[2]
	var counts: Array[int] = []
	for turn in 15:
		_run_to(battle, 2)
		counts.append(pack.count)
		battle.apply_action(CombatAction.end_turn(2))
	assert_eq(counts, [10, 10, 11, 11, 11, 12, 12, 12, 13, 13, 13, 13, 13, 13, 13] as Array[int], "+30% at most")
	pack.take_damage(9 * 2)
	battle.is_battle_over = true
	battle.outcome = HERO
	assert_eq(battle.get_result().counts_left[&"wolf"], 10, "11 left, but only 10 came")


func test_traits_change_the_damage() -> void:
	# Goblins with one friend next to the target; Skirmishers after 4 tiles; a Skeleton shot at and struck; half dead Bears.
	var battle := _battle([_stack(&"swordsman", 20, HERO), _stack(&"skirmisher", 5, HERO), _stack(&"cave_bear", 2, HERO)],
		[_stack(&"goblin", 20, ENEMY), _stack(&"skeleton", 10, ENEMY)],
		{2: Vector2i(5, 5), 3: Vector2i(2, 9), 4: Vector2i(1, 2), 5: Vector2i(6, 5), 6: Vector2i(6, 6)})
	var units := battle.stacks
	assert_almost_eq(TraitRules.hit_multiplier(battle, units[5], units[2], false, 0), 1.05, 0.001, "Gang Up")
	assert_almost_eq(TraitRules.hit_multiplier(battle, units[3], units[5], false, 4), 1.2, 0.001, "Running Start")
	assert_almost_eq(TraitRules.hit_multiplier(battle, units[2], units[6], true, 0), 0.9, 0.001, "Hollow Bones, shot")
	assert_almost_eq(TraitRules.hit_multiplier(battle, units[2], units[6], false, 0), 1.0, 0.001, "and struck")
	units[4].take_damage(45)
	assert_almost_eq(TraitRules.hit_multiplier(battle, units[4], units[5], false, 0), 1.1, 0.001, "Wounded Rage")


func test_traits_after_an_attack() -> void:
	# The Swordsmen strike the Storm Shamans, then the Battle Mages shoot them with Goblins next to them.
	var battle := _battle([_stack(&"swordsman", 40, HERO), _stack(&"battle_mage", 5, HERO)],
		[_stack(&"storm_shaman", 50, ENEMY), _stack(&"goblin", 50, ENEMY)],
		{2: Vector2i(7, 6), 3: Vector2i(3, 6), 4: Vector2i(8, 6), 5: Vector2i(8, 7)})
	_run_to(battle, 2)
	var events := battle.apply_action(CombatAction.attack(2, 4)).events
	var dealt: int = events.filter(func(e: Dictionary) -> bool: return e["type"] == BattleState.EVENT_ATTACKED)[0]["amount"]
	var hurt := events.filter(func(e: Dictionary) -> bool: return e["type"] == BattleState.EVENT_DAMAGED and e["unit_id"] == 2)
	assert_eq(hurt.back()["amount"], roundi(dealt * 0.2), "Storm Skin")
	_run_to(battle, 3)
	events = battle.apply_action(CombatAction.attack(3, 4)).events
	dealt = events.filter(func(e: Dictionary) -> bool: return e["type"] == BattleState.EVENT_ATTACKED)[0]["amount"]
	hurt = events.filter(func(e: Dictionary) -> bool: return e["type"] == BattleState.EVENT_DAMAGED and e["unit_id"] == 5)
	assert_eq(hurt[0]["amount"], roundi(dealt * 0.25), "Spreading Fire")


func test_bowmen_shoot_twice_as_far_for_half_the_damage() -> void:
	var battle := _battle([_stack(&"bowman", 20, HERO)], [_stack(&"goblin", 200, ENEMY)], {2: Vector2i(0, 5), 3: Vector2i(12, 5)})
	var bowmen := battle.stacks[2]
	var goblins := battle.stacks[3]
	assert_eq(bowmen.get_reach(), 16)
	var hits: Array[float] = []
	for x: int in [8, 9]:
		goblins.anchor = Vector2i(x, 5)
		assert_eq(battle.get_distance(bowmen, goblins), x)
		var sum := 0
		for i in 60:
			_run_to(battle, 2)
			goblins.count = 200
			var events := battle.apply_action(CombatAction.attack(2, 3)).events
			sum += events.filter(func(e: Dictionary) -> bool: return e["type"] == BattleState.EVENT_ATTACKED)[0]["amount"]
			bowmen.shots_left = 10
		hits.append(sum / 60.0)
	assert_almost_eq(hits[1] / hits[0], 0.5, 0.05)
	bowmen.shots_left = 0
	assert_eq(bowmen.get_reach(), 1, "no shots, no far shots")


func test_a_battle_with_the_commander_alone_ends() -> void:
	# It attacks, and its mana for healing runs out. The computer plays both sides.
	for enemy: StringName in [&"goblin", &"hydra", &"storm_shaman", &"skeleton"]:
		var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 3)
		var config := BattleState.Setup.new()
		config.commander = game.commander
		config.enemies = [_stack(enemy, 1 if enemy == &"hydra" else 12, ENEMY)]
		config.collection = game.collection
		config.cards = _content.cards
		config.rng = game.rng
		config.rules = _content.rules
		var battle := BattleState.new()
		assert_true(battle.setup(config))
		battle.start()
		var turns := 0
		while not battle.is_battle_over and turns < 300:
			turns += 1
			var card := BattleAI.choose_card(battle)
			if not card.is_empty():
				battle.play_card(card["instance_id"], card["target_id"], card["target_tile"])
				continue
			for action in BattleAI.choose_actions(battle, battle.active_unit_id):
				battle.apply_action(action)
		assert_true(battle.is_battle_over, "%s: over after %d steps" % [enemy, turns])
