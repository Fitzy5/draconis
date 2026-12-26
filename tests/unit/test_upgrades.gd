extends GutTest
# M25-T1: daily gold (ROADMAP 4g). M22-T3: passives (4d.6) and hero places in the rules.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")

var _content: Content
var _rules: RulesConfig
var _game: GameState


func before_all() -> void:
	_content = Content.load_default()
	_rules = _content.rules


func before_each() -> void:
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), 5)
	_game.army.stacks.clear()
	_game.army.add_creatures(_type(&"swordsman"), 30, _rules)
	_game.army.add_creatures(_type(&"bowman"), 20, _rules)
	AllChampions.add_to(_game, _content)
	for item: GearData in _content.gear.get_all():
		_game.army.add_gear(item)


func _type(type_id: StringName) -> UnitTypeData:
	return _content.units.get_by_id(type_id) as UnitTypeData


func _find(passive_id: StringName) -> void:
	assert_true(_game.commander.passives.add(_content.passives.get_by_id(passive_id) as PassiveData), passive_id)


## Begins the battle against the first enemy group with these units in it.
func _begin(type_ids: Array[StringName]) -> BattleState:
	var group := -1
	for object_id: int in _game.overworld.objects:
		if group == -1 and _game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			group = object_id
	var placements: Array[BattleState.Placement] = []
	for type_id in type_ids:
		var placement := BattleState.Placement.new()
		placement.source = _game.army.find_unit(type_id)
		placement.anchor = Vector2i(2, placements.size())
		placements.append(placement)
	var battle := BattleState.new()
	assert_true(battle.setup(_game.begin_battle(group, [&"swordsman", &"swordsman"], placements, _content)))
	assert_true(battle.start().ok)
	return battle


## Knocks the enemies out; the active unit's turn then ends the battle.
func _win(battle: BattleState) -> GameState.Loot:
	for enemy in battle.get_stacks_on_side(Ids.SIDE_ENEMY):
		enemy.take_damage(enemy.get_total_hp())
	battle.apply_action(CombatAction.defend(battle.active_unit_id))
	assert_eq(battle.outcome, Ids.SIDE_HERO)
	return _game.apply_battle_result(battle.get_result(), _content)


func test_banner_passives_and_a_spell_add_up() -> void:
	var plain := _type(&"swordsman")
	var banner := _content.gear.get_by_id(&"banner_of_war") as GearData
	assert_true(_game.equip_item(&"commander", banner, _rules))
	var more := func(atk: int) -> int: return atk + roundi(atk * banner.get_bonus(Ids.STAT_ATK) / 100.0) + 1
	_find(&"veteran_drill")
	_find(&"swift_heroes")
	var battle := _begin([&"swordsman", &"bowman", &"knight"])
	var swords := battle.stacks[2]
	assert_eq(swords.get_stat(Ids.STAT_ATK), more.call(plain.atk))
	swords.set_modifier(&"spell", Ids.STAT_ATK, 0, 1.5)
	assert_eq(swords.get_stat(Ids.STAT_ATK), roundi(more.call(plain.atk) * 1.5), "spells multiply the raised base")
	assert_eq(battle.stacks[3].get_stat(Ids.STAT_ATK), more.call(_type(&"bowman").atk))
	var heroes := {battle.stacks[1]: _type(&"commander"), battle.stacks[4]: _type(&"knight")}
	for hero: StackState in heroes:
		assert_eq([hero.get_stat(Ids.STAT_MOV), hero.get_stat(Ids.STAT_INI)], [heroes[hero].mov + 1, heroes[hero].ini + 1])
	assert_eq(battle.get_stacks_on_side(Ids.SIDE_ENEMY)[0].type, plain, "enemies get nothing, also of the same type")


func test_the_daily_gold_stops_until_the_next_victory() -> void:
	var days := _rules.income_days_per_victory
	var gold := _game.overworld.get_resource(Ids.RESOURCE_GOLD)
	for day in days + 2:
		assert_eq(_game.on_new_day(_content), _rules.town_income[0] if day < days else 0)
	assert_eq(_game.overworld.get_resource(Ids.RESOURCE_GOLD), gold + days * _rules.town_income[0])
	_win(_begin([&"swordsman"]))
	assert_eq(_game.progress.paid_days_left, days)
	assert_eq(_game.on_new_day(_content), _rules.town_income[0])


func test_wins_pay_the_passives() -> void:
	for passive_id: StringName in [&"field_medic", &"spoils_of_war", &"quick_learner"]:
		_find(passive_id)
	_game.army.set_creature_count(&"bowman", 9)
	var battle := _begin([&"swordsman", &"bowman"])
	battle.deal_damage(battle.stacks[2], 25 * battle.stacks[2].type.hp)
	battle.deal_damage(battle.stacks[3], battle.stacks[3].get_total_hp())
	var loot := _win(battle)
	assert_eq(_game.army.find_stack(&"swordsman").count, 5 + 2, "10% of 25, rounded down")
	assert_eq(loot.recovered, {&"swordsman": 2} as Dictionary[StringName, int], "nothing for the 9 bowmen")
	assert_null(_game.army.find_stack(&"bowman"))
	var result := battle.get_result()
	assert_eq(loot.offer_gold, roundi(_rules.battle_gold_fraction * 2 * _type(&"swordsman").gold_cost * 1.15))
	assert_eq(loot.xp, roundi(result.killed_enemy_power / _rules.xp_power_divisor * 1.15))


func test_passives_that_change_counts() -> void:
	var commander := _game.commander
	var before := [commander.get_hand_size(_rules), commander.get_max_mana(_rules),
		OverworldNav.daily_stamina(_rules, commander)]
	var places := func() -> Array:
		return [commander.get_stack_places(Ids.ARENA_OVERWORLD, _rules), commander.get_stack_places(Ids.ARENA_DUNGEON, _rules),
			commander.get_hero_places(Ids.ARENA_OVERWORLD, _rules), commander.get_hero_places(Ids.ARENA_DUNGEON, _rules)]
	assert_eq(places.call(), [5, 3, 1, 1])
	for passive_id: StringName in [&"quick_mind", &"deep_focus", &"long_march", &"healing_hands", &"wide_front", &"war_band"]:
		_find(passive_id)
	assert_eq(places.call(), [6, 4, 2, 2])
	_find(&"war_band")
	assert_eq(places.call(), [6, 4, 3, 2])
	assert_eq([commander.get_hand_size(_rules), commander.get_max_mana(_rules),
		OverworldNav.daily_stamina(_rules, commander)], [before[0] + 1, before[1] + 1, before[2] + 3])
	var battle := _begin([&"swordsman", &"knight", &"mage", &"rogue"])
	assert_eq(battle.deck.mana, before[1] + 1)
	var mend := _content.cards.get_by_id(&"mend") as CardData
	var healed := BattleCards.scaled_amount(mend, 2)
	assert_eq(BattleCards.heal_amount(battle, mend, 2, Ids.SIDE_HERO), roundi(healed * 1.2))
	assert_eq(BattleCards.heal_amount(battle, mend, 2, Ids.SIDE_ENEMY), healed)


func test_army_power_counts_only_the_heroes_that_fit() -> void:
	var commander := _game.commander
	var strongest := _game.army.champions.duplicate()
	strongest.sort_custom(func(a: StackState, b: StackState) -> bool:
		return PowerRating.stack_power(BaseStats.make_unit(a, commander, _rules), _rules) \
			> PowerRating.stack_power(BaseStats.make_unit(b, commander, _rules), _rules))
	var one := PowerRating.army_power(_game.army, commander, 0.0, _rules)
	_find(&"war_band")
	var two := PowerRating.army_power(_game.army, commander, 0.0, _rules)
	assert_gt(two, one)
	_game.collection = CardCollection.new() # an empty deck: no card tiers in the power
	var battle := _begin([&"swordsman", &"bowman", strongest[0].type.id, strongest[1].type.id])
	assert_almost_eq(AutoCombat.player_power(battle), two, 0.001, "auto combat sees the same army")
