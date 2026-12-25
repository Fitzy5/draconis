extends GutTest
# M10-T7: auto combat (src/core/auto_combat.gd, ROADMAP 4b.4.9). Acceptance:
#   - p_win = r^e / (r^e + 1);
#   - over 10,000 seeded battles at r = 1.25 the player wins as often as the odds say;
#   - the winner loses clamp(0.5 * (loser / winner)^1.5, 0.02, 0.9) of its HP, spread by power, whole creatures;
#   - works on a fresh battle and on one in progress, and the result goes through GameState like a played battle.
#
# Hand-worked powers of the made-up types (_type): ATK 5, DEF 5, damage 3, INI 10 give offense 3 * 1.25 = 3.75.
#   hp 10:  round(10 * sqrt(3.75 * 12.5))  = round(68.47)  = 68
#   hp 40:  round(10 * sqrt(3.75 * 50))    = round(136.93) = 137
#   hp 10, damage 100: round(10 * sqrt(125 * 12.5)) = round(395.28) = 395
# Tests about the spread fix the share lost by setting auto_loss_min = auto_loss_max.

const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY
const EPS := 0.0001

var _content: Content
var _rules: RulesConfig


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_rules = _content.rules.duplicate()
	# Fixed here, so that a new fit of the numbers in data/ (tools/fit_power.py) changes no test.
	_rules.power_combine_exponent = 1.0
	_rules.hero_bonus_sp_kn_weight = 0.01
	_rules.hero_bonus_tier_weight = 0.05
	_rules.auto_win_exponent = 6.0


# --- Helpers --------------------------------------------------------------------------------

func _type(id: StringName, fields: Dictionary = {}) -> UnitTypeData:
	var type := UnitTypeData.new()
	type.id = id
	type.display_name = String(id)
	var all := {"hp": 10, "atk": 5, "def": 5, "dmg_min": 3, "dmg_max": 3, "ini": 10, "mov": 4}
	all.merge(fields, true)
	for field: String in all:
		type.set(field, all[field])
	return type


func _made(id: StringName, count: int, side: StringName, fields: Dictionary = {}) -> StackState:
	return StackState.from_type(-1, _type(id, fields), side, count)


func _champion(id: StringName, fields: Dictionary = {}) -> StackState:
	var all := {"kind": Ids.UNIT_KIND_CHAMPION, "hp": 100}
	all.merge(fields, true)
	return _made(id, 1, HERO, all)


## A battle that is set up but not started. Player units stand in column 2 (the commander is unit 1, they are 2, 3...).
func _battle(player: Array, enemies: Array, seed_value: int = 1, commander: CommanderState = null) -> BattleState:
	var config := BattleState.Setup.new()
	config.commander = commander
	if commander == null:
		config.commander = CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _rules)
	for i in player.size():
		var placement := BattleState.Placement.new()
		placement.source = player[i]
		placement.anchor = Vector2i(2, i)
		config.placements.append(placement)
	config.enemies.assign(enemies)
	config.rng = Rng.new()
	config.rng.set_seed(seed_value)
	config.rules = _rules
	var battle := BattleState.new()
	assert_true(battle.setup(config), "the test battle is legal")
	return battle


## Re-seeds the battle's Rng so that the coming roll makes `side` win, then resolves.
func _resolve_won_by(battle: BattleState, side: StringName) -> AutoCombat.Result:
	var odds := AutoCombat.preview(battle)
	for seed_value in range(1, 5000):
		battle.rng.set_seed(seed_value)
		if battle.rng.chance(odds) == (side == HERO):
			battle.rng.set_seed(seed_value)
			var result := AutoCombat.resolve(battle)
			assert_eq(result.player_won, side == HERO)
			return result
	fail_test("no seed makes %s win at %f" % [side, odds])
	return null


func _fix_loss(fraction: float) -> void:
	_rules.auto_loss_min = fraction
	_rules.auto_loss_max = fraction


## An enemy whose power is exactly `power` (to 1e-6): one huge creature, wounded down to the right share of HP.
func _enemy_of_power(power: float) -> StackState:
	var giant := _made(&"giant", 1, ENEMY, {"hp": 1000000000})
	var full := PowerRating.stack_power(giant, _rules)
	assert_gt(full, power, "the giant is strong enough to scale down")
	giant.top_hp = roundi(giant.type.hp * power / full)
	return giant


func _event_types(battle: BattleState, from: int = 0) -> Array:
	return battle.event_log.slice(from).map(func(event: Dictionary) -> StringName: return event["type"])


# --- Formulas -------------------------------------------------------------------------------

func test_win_chance_matches_the_table() -> void:
	assert_almost_eq(AutoCombat.win_chance(100.0, 100.0, _rules), 0.5, EPS, "equal")
	assert_almost_eq(AutoCombat.win_chance(200.0, 100.0, _rules), 64.0 / 65.0, EPS, "double: 2^6 to 1")
	assert_almost_eq(AutoCombat.win_chance(300.0, 100.0, _rules), 729.0 / 730.0, EPS, "triple: 3^6 to 1")
	assert_almost_eq(AutoCombat.win_chance(100.0, 200.0, _rules), 1.0 / 65.0, EPS, "half: 1 to 2^6")
	assert_almost_eq(AutoCombat.win_chance(150.0, 100.0, _rules), 729.0 / 793.0, EPS, "one and a half: 3^6 to 2^6")


func test_win_chance_with_a_side_without_power() -> void:
	assert_eq(AutoCombat.win_chance(0.0, 100.0, _rules), 0.0)
	assert_eq(AutoCombat.win_chance(100.0, 0.0, _rules), 1.0)


func test_winner_loss_fraction() -> void:
	assert_almost_eq(AutoCombat.winner_loss_fraction(100.0, 100.0, _rules), 0.5, EPS, "equal")
	assert_almost_eq(AutoCombat.winner_loss_fraction(400.0, 100.0, _rules), 0.0625, EPS, "0.5 * 0.25^1.5 = 0.5 / 8")
	assert_almost_eq(AutoCombat.winner_loss_fraction(200.0, 100.0, _rules), 0.176777, EPS, "0.5 * 0.5^1.5")
	assert_almost_eq(AutoCombat.winner_loss_fraction(10000.0, 100.0, _rules), 0.02, EPS, "never below the minimum")
	assert_almost_eq(AutoCombat.winner_loss_fraction(100.0, 400.0, _rules), 0.9, EPS, "never above the maximum")


func test_numbers_come_from_the_rules() -> void:
	var problems := "\n".join(RulesConfig.new().validate())
	for field in ["auto_win_exponent", "auto_loss_scale", "auto_loss_exponent", "auto_loss_max"]:
		assert_string_contains(problems, field)
	assert_eq(_rules.validate(), PackedStringArray())
	_rules.auto_loss_max = 1.0
	assert_string_contains("\n".join(_rules.validate()), "auto_loss_max", "a winner that loses everything is refused")
	_rules.auto_win_exponent = 1.0
	_rules.auto_loss_scale = 0.2
	_rules.auto_loss_exponent = 1.0
	assert_almost_eq(AutoCombat.win_chance(200.0, 100.0, _rules), 2.0 / 3.0, EPS)
	assert_almost_eq(AutoCombat.winner_loss_fraction(200.0, 100.0, _rules), 0.1, EPS)


# --- Powers of a battle ---------------------------------------------------------------------

func test_fresh_battle_power_equals_the_army_power_formula() -> void:
	var army := Army.new()
	army.add_creatures(_content.units.get_by_id(&"swordsman"), 30, _rules)
	army.add_creatures(_content.units.get_by_id(&"bowman"), 20, _rules)
	army.add_champion(_content.units.get_by_id(&"knight"))
	var commander := CommanderState.create(_content.units.get_by_id(&"commander"), _rules)
	commander.level = 3 # its battle stack then has its own stat block with more HP
	commander.current_hp = 200
	var battle := _battle(army.stacks + army.champions, [_made(&"foe", 10, ENEMY)], 1, commander)
	var none: Dictionary[StringName, int] = {}
	assert_almost_eq(AutoCombat.player_power(battle), PowerRating.army_power(army, commander, 0.0, none, _rules), EPS)
	assert_almost_eq(AutoCombat.enemy_power(battle), 680.0, EPS, "10 * 68")


func test_power_of_a_battle_in_progress_uses_the_units_as_they_stand() -> void:
	var battle := _battle([_made(&"men", 10, HERO), _made(&"big", 5, HERO, {"hp": 40})],
		[_made(&"foe", 10, ENEMY), _made(&"foe_big", 2, ENEMY, {"hp": 40})])
	battle.start()
	battle.stacks[2].take_damage(35) # 65 of 100 HP
	battle.stacks[3].take_damage(1000) # dead
	battle.stacks[1].take_damage(125) # commander at 125 of 250 HP
	battle.stacks[5].take_damage(60) # 20 of 80 HP
	var rider := PowerRating.creature_power(battle.commander.type, _rules)
	# hero bonus = 0.01 * (2 + 2) = 0.04
	assert_almost_eq(AutoCombat.player_power(battle), 6.5 * 68.0 * 1.04 + rider * 0.5, EPS)
	assert_almost_eq(AutoCombat.enemy_power(battle), 680.0 + 137.0 * 20.0 / 40.0, EPS)
	battle.stacks[1].take_damage(1000)
	assert_almost_eq(AutoCombat.player_power(battle), 6.5 * 68.0, EPS, "a fallen commander gives no bonus")


## CardData with a `tier` value whether or not the class declares one yet (M10-T4 adds it).
class TieredCard:
	extends CardData
	var _values := {}

	func _set(property: StringName, value: Variant) -> bool:
		_values[property] = value
		return true

	func _get(property: StringName) -> Variant:
		return _values.get(property)


func test_card_tiers_raise_the_hero_bonus() -> void:
	var battle := _battle([_made(&"men", 10, HERO)], [_made(&"foe", 10, ENEMY)])
	var without_deck := AutoCombat.player_power(battle)
	battle.deck = Deck.new()
	var tiers := [1, 2, 3] # average 2: +0.05
	for i in tiers.size():
		var card := TieredCard.new()
		card.set(&"tier", tiers[i])
		battle.deck._card_data[i] = card
	battle.deck.draw_pile = [0]
	battle.deck.hand = [1]
	battle.deck.discard_pile = [2]
	assert_almost_eq(AutoCombat.player_power(battle), without_deck + 680.0 * 0.05, EPS)


# --- The roll -------------------------------------------------------------------------------

func test_a_quarter_more_power_wins_about_79_percent_of_10000_battles() -> void:
	var probe := _battle([_made(&"men", 10, HERO)], [_made(&"foe", 1, ENEMY)])
	var enemy := _enemy_of_power(AutoCombat.player_power(probe) / 1.25)
	var chance := pow(1.25, 6) / (pow(1.25, 6) + 1.0) # 0.7923
	var rng := Rng.new()
	rng.set_seed(20261223)
	var wins := 0
	var wrong_odds := 0
	for i in 10000:
		var battle := _fast_battle(enemy, rng)
		var result := AutoCombat.resolve(battle)
		wins += 1 if result.player_won else 0
		if absf(result.p_win - chance) > EPS or (battle.outcome == HERO) != result.player_won:
			wrong_odds += 1
	assert_eq(wrong_odds, 0, "every battle had r = 1.25 and ended with the rolled winner")
	assert_between(wins, 7723, 8123, "wins of 10,000")


## Same battle each time, without an assert per battle.
func _fast_battle(enemy: StackState, rng: Rng) -> BattleState:
	var config := BattleState.Setup.new()
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _rules)
	var placement := BattleState.Placement.new()
	placement.source = _made(&"men", 10, HERO)
	placement.anchor = Vector2i(2, 0)
	config.placements = [placement]
	config.enemies = [enemy]
	config.rng = rng
	config.rules = _rules
	var battle := BattleState.new()
	battle.setup(config)
	return battle


func test_preview_changes_nothing_and_is_the_chance_used() -> void:
	var battle := _battle([_made(&"men", 10, HERO)], [_made(&"foe", 10, ENEMY)])
	battle.start()
	var state := battle.rng.get_state()
	var events := battle.event_log.size()
	var odds := AutoCombat.preview(battle)
	assert_almost_eq(odds, AutoCombat.win_chance(AutoCombat.player_power(battle), AutoCombat.enemy_power(battle), _rules), EPS)
	assert_eq(battle.rng.get_state(), state, "no roll")
	assert_eq(battle.event_log.size(), events, "no event")
	assert_false(battle.is_battle_over)
	assert_eq(AutoCombat.resolve(battle).p_win, odds)


func test_same_seed_same_result() -> void:
	var outcomes: Array = []
	for i in 2:
		var battle := _battle([_made(&"men", 12, HERO)], [_made(&"foe", 15, ENEMY)], 77)
		var result := AutoCombat.resolve(battle)
		outcomes.append([result.player_won, result.losses, result.commander_hp_lost])
	assert_eq(outcomes[0], outcomes[1])


# --- Losses ---------------------------------------------------------------------------------

func test_losses_are_spread_by_power_in_whole_creatures() -> void:
	# 20 x 10 HP (power 1360) and 5 x 40 HP (power 685): 400 HP, 30% = 120 HP.
	# Shares 120 * 1360 / 2045 = 79.8 and 40.2: 7 creatures (70 HP) and 1 (40 HP). The 10 HP left over buy an 8th.
	_fix_loss(0.3)
	var battle := _battle([_made(&"men", 20, HERO), _made(&"big", 5, HERO, {"hp": 40})], [_made(&"foe", 10, ENEMY)])
	var result := _resolve_won_by(battle, HERO)
	assert_eq(result.losses, {2: 8, 3: 1, 4: 10} as Dictionary[int, int])
	assert_eq([battle.stacks[2].count, battle.stacks[2].top_hp], [12, 10], "survivors are whole")
	assert_eq([battle.stacks[3].count, battle.stacks[3].top_hp], [4, 40])
	assert_true(battle.stacks[4].is_dead(), "the loser loses everything")


func test_the_same_spread_applies_to_an_enemy_that_wins() -> void:
	_fix_loss(0.3)
	var battle := _battle([_made(&"men", 5, HERO), _champion(&"hero")],
		[_made(&"foe", 20, ENEMY), _made(&"foe_big", 5, ENEMY, {"hp": 40})])
	var result := _resolve_won_by(battle, ENEMY)
	assert_eq(result.losses, {2: 5, 3: 1, 4: 8, 5: 1} as Dictionary[int, int])
	assert_eq(result.champion_hp_lost, {3: 100} as Dictionary[int, int])
	assert_eq(result.commander_hp_lost, 250)
	assert_eq(battle.get_stacks_on_side(HERO), [] as Array[StackState], "commander included")
	assert_eq(battle.outcome, ENEMY)


func test_a_share_bigger_than_its_stack_goes_to_the_others() -> void:
	# 2 x 10 HP with damage 100 (power 790) and 20 x 40 HP (power 2740): 820 HP, 30% = 246.
	# The first share would be 246 * 790 / 3530 = 55 of 20 HP, so it takes 20 and 226 go to the other: 5 creatures.
	_fix_loss(0.3)
	var battle := _battle([_made(&"glass", 2, HERO, {"dmg_min": 100, "dmg_max": 100}), _made(&"big", 20, HERO, {"hp": 40})],
		[_made(&"foe", 10, ENEMY)])
	var result := _resolve_won_by(battle, HERO)
	assert_eq(result.losses, {2: 2, 3: 5, 4: 10} as Dictionary[int, int])


func test_the_wounded_top_creature_goes_first() -> void:
	# 9 whole creatures and one with 3 HP: 93 HP, half = 46.5: the wounded one (3) and 4 whole ones (40).
	_fix_loss(0.5)
	var battle := _battle([_made(&"men", 10, HERO)], [_made(&"foe", 10, ENEMY)])
	battle.start()
	battle.stacks[2].take_damage(7)
	var result := _resolve_won_by(battle, HERO)
	assert_eq(result.losses[2], 5)
	assert_eq([battle.stacks[2].count, battle.stacks[2].top_hp], [5, 10])


func test_a_loss_smaller_than_a_creature_removes_none_and_leaves_no_wound() -> void:
	_fix_loss(0.02)
	var battle := _battle([_made(&"big", 5, HERO, {"hp": 40})], [_made(&"foe", 10, ENEMY)])
	var result := _resolve_won_by(battle, HERO)
	assert_eq(result.losses[2], 0, "4 HP do not pay for a creature of 40")
	assert_eq(battle.stacks[2].get_total_hp(), 200)


func test_champion_and_commander_lose_hp() -> void:
	_fix_loss(0.3)
	var battle := _battle([_champion(&"hero")], [_made(&"foe", 3, ENEMY)])
	var result := _resolve_won_by(battle, HERO)
	assert_eq(result.losses[2], 0)
	assert_eq(result.champion_hp_lost, {2: 30} as Dictionary[int, int])
	assert_eq(battle.stacks[2].get_total_hp(), 70)
	assert_eq(result.commander_hp_lost, 75, "30% of 250")
	assert_eq(battle.get_result().commander_hp, 175)


func test_the_commander_keeps_1_hp_after_a_win() -> void:
	_fix_loss(0.9)
	var battle := _battle([_made(&"men", 10, HERO)], [_made(&"foe", 10, ENEMY)])
	battle.stacks[1].take_damage(248) # 2 HP: 90% rounds to 2
	var result := _resolve_won_by(battle, HERO)
	assert_eq(result.commander_hp_lost, 1)
	assert_eq(battle.stacks[1].get_total_hp(), 1)


func test_a_fallen_commander_stays_down_and_a_lone_commander_can_win() -> void:
	var battle := _battle([_made(&"men", 10, HERO)], [_made(&"foe", 5, ENEMY)])
	battle.stacks[1].take_damage(1000)
	var result := _resolve_won_by(battle, HERO)
	assert_eq(result.commander_hp_lost, 0)
	assert_true(battle.is_commander_down())
	_fix_loss(0.2)
	var alone := _battle([], [_made(&"foe", 1, ENEMY)])
	assert_eq(_resolve_won_by(alone, HERO).commander_hp_lost, 50)
	assert_eq(alone.get_result().outcome, HERO)


func test_losses_stay_within_the_share_over_many_random_armies() -> void:
	var rng := Rng.new()
	rng.set_seed(99)
	var ids: Array[StringName] = [&"swordsman", &"bowman", &"acolyte", &"cave_bear", &"griffin"]
	var problems := PackedStringArray()
	for i in 300:
		var player: Array = []
		var enemies: Array = []
		for id in ids:
			var type := _content.units.get_by_id(id) as UnitTypeData
			if type.size == 1 and rng.chance(0.7):
				player.append(StackState.from_type(-1, type, HERO, rng.roll(1, 40)))
			if rng.chance(0.6):
				enemies.append(StackState.from_type(-1, type, ENEMY, rng.roll(1, 20)))
		if enemies.is_empty():
			continue
		var battle := _battle(player, enemies, i)
		var player_power := AutoCombat.player_power(battle)
		var enemy_power := AutoCombat.enemy_power(battle)
		var hp_before: Dictionary[int, int] = {}
		for id: int in battle.stacks:
			hp_before[id] = battle.stacks[id].get_total_hp()
		var result := AutoCombat.resolve(battle)
		var winner_units := battle.stacks.values().filter(func(stack: StackState) -> bool:
			return stack.side == battle.outcome and stack.unit_id != 1)
		var fraction := AutoCombat.winner_loss_fraction(player_power, enemy_power, _rules) if result.player_won \
			else AutoCombat.winner_loss_fraction(enemy_power, player_power, _rules)
		var before := 0
		var lost := 0
		var biggest := 0
		for stack: StackState in winner_units:
			before += hp_before[stack.unit_id]
			lost += hp_before[stack.unit_id] - stack.get_total_hp()
			biggest = maxi(biggest, stack.type.hp)
			if stack.count > 0 and stack.top_hp != stack.type.hp:
				problems.append("battle %d: %s has a wounded survivor" % [i, stack.type.id])
		if lost > fraction * before + 0.001:
			problems.append("battle %d: lost %d HP, more than %f of %d" % [i, lost, fraction, before])
		if lost < fraction * before - biggest * winner_units.size():
			problems.append("battle %d: lost only %d HP of %f" % [i, lost, fraction * before])
		if battle.get_stacks_on_side(battle.outcome).is_empty():
			problems.append("battle %d: nobody of the winner is left" % i)
	assert_eq(problems, PackedStringArray())


# --- Ending the battle ----------------------------------------------------------------------

func test_resolving_a_battle_in_progress_ends_it_like_a_played_one() -> void:
	var battle := _battle([_made(&"men", 10, HERO), _made(&"more", 10, HERO)], [_made(&"foe", 10, ENEMY)], 5)
	battle.start()
	for i in 6:
		battle.apply_action(CombatAction.defend(battle.active_unit_id))
	assert_true(battle.stacks.values().any(func(stack: StackState) -> bool:
		return stack.statuses.has_effect(StatusEffects.DEFEND)), "somebody is defending")
	var heard: Array = []
	battle.event_added.connect(func(event: Dictionary) -> void: heard.append(event["type"]))
	var from := battle.event_log.size()
	var result := _resolve_won_by(battle, HERO)

	assert_true(battle.is_battle_over)
	assert_eq(battle.outcome, HERO)
	assert_null(battle.get_active_stack())
	assert_eq(battle.preview_turns(5), [] as Array[int])
	assert_false(battle.timeline.has_unit(4), "the fallen enemy left the timeline")
	for stack: StackState in battle.stacks.values():
		assert_false(stack.statuses.has_effect(StatusEffects.DEFEND), "effects never outlive the battle")
	var types := _event_types(battle, from)
	assert_eq(heard, types, "listeners hear every logged event")
	assert_eq(types.back(), BattleState.EVENT_BATTLE_ENDED)
	assert_eq(types.count(BattleState.EVENT_BATTLE_ENDED), 1)
	assert_eq(types.count(BattleState.EVENT_WENT_DOWN), 1)
	assert_eq(types.count(BattleState.EVENT_TURN_ENDED), 1)
	assert_eq(battle.apply_action(CombatAction.wait(2)).error, ActionResult.ERR_BATTLE_OVER)
	assert_eq(battle.get_result().counts_left,
		{&"men": 10 - result.losses[2], &"more": 10 - result.losses[3]} as Dictionary[StringName, int])


func test_creatures_lost_before_the_auto_button_are_not_counted_again() -> void:
	var battle := _battle([_made(&"men", 10, HERO)], [_made(&"foe", 10, ENEMY)])
	battle.start()
	battle.stacks[3].take_damage(40)
	var result := _resolve_won_by(battle, HERO)
	assert_eq(result.losses[3], 6, "4 of the 10 were already gone")
	assert_almost_eq(battle.get_result().killed_enemy_power, 680.0, EPS, "XP still counts all 10")


func test_a_fresh_battle_cannot_be_started_after_it_was_resolved() -> void:
	var battle := _battle([_made(&"men", 10, HERO)], [_made(&"foe", 10, ENEMY)])
	AutoCombat.resolve(battle)
	assert_eq(battle.start().error, ActionResult.ERR_BATTLE_OVER)


func test_a_battle_that_cannot_be_resolved_is_refused() -> void:
	assert_null(AutoCombat.resolve(null))
	assert_push_error("needs a battle that was set up")
	assert_null(AutoCombat.resolve(BattleState.new()))
	assert_push_error("needs a battle that was set up")
	var battle := _battle([_made(&"men", 10, HERO)], [_made(&"foe", 10, ENEMY)])
	AutoCombat.resolve(battle)
	var events := battle.event_log.size()
	assert_null(AutoCombat.resolve(battle))
	assert_push_error("already over")
	assert_eq(battle.event_log.size(), events)


# --- Back to the game -----------------------------------------------------------------------

func test_the_result_goes_back_to_the_game() -> void:
	for winner: StringName in [HERO, ENEMY]:
		var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 4242)
		var group := -1
		for object_id: int in game.overworld.objects:
			if game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
				group = object_id
		var placements: Array[BattleState.Placement] = []
		for unit: StackState in [game.army.find_stack(&"swordsman"), game.army.get_champion(&"cleric")]:
			var placement := BattleState.Placement.new()
			placement.source = unit
			placement.anchor = Vector2i(2, placements.size())
			placements.append(placement)
		var enemies: Array[StringName] = []
		for i in 7: # enough of them that both sides can win, too few for a level-up
			enemies.append_array([&"wolf", &"goblin"])
		var setup := game.begin_battle(group, enemies, placements, _content)
		var battle := BattleState.new()
		assert_true(battle.setup(setup))
		var result := _resolve_won_by(battle, winner)
		var loot := game.apply_battle_result(battle.get_result(), _content)
		assert_not_null(loot)
		assert_false(game.is_battle_pending())
		if winner == HERO:
			assert_eq(game.army.find_stack(&"swordsman").count, 10 - result.losses[2])
			assert_eq(game.army.get_champion(&"cleric").top_hp, 90 - result.champion_hp_lost[3])
			assert_eq(game.commander.current_hp, 250 - result.commander_hp_lost)
			assert_false(game.overworld.objects.has(group), "the beaten group is gone")
		else:
			assert_null(game.army.find_stack(&"swordsman"), "the deployed stack is lost")
			assert_eq(game.commander.current_hp, 0)
