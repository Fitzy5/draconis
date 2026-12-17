extends GutTest
# M1-T5: initiative and round order (ROADMAP section 2).
#   Round start: every living unit rolls d20 + SPD. Highest total acts first.
#   Ties: higher SPD wins, then heroes before enemies, then lower unit id.
#   A downed unit is skipped; a unit that goes down mid-round loses its remaining turn.
#   A new round re-rolls everyone still standing.
# Units roll in ascending unit id order, so a seed fixes every roll. The rolls each seed gives are written
# in the comments and checked by _expect_rolls(), so if Godot's random generator ever changes, that check
# says so before the order does.
# SPD used (ROADMAP section 2 "Starting stats"):
#   Knight 3, Archer 6, Mage 4, Rogue 9          Goblin 5, Skeleton 2, Wolf 8, Cultist 4

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func _hero(unit_id: int, id: StringName) -> UnitState:
	return UnitState.from_data(unit_id, _content.heroes.get_by_id(id), Ids.SIDE_HERO)


func _enemy(unit_id: int, id: StringName) -> UnitState:
	return UnitState.from_data(unit_id, _content.enemies.get_by_id(id), Ids.SIDE_ENEMY)


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


func _by_id(units: Array[UnitState]) -> Dictionary[int, UnitState]:
	var result: Dictionary[int, UnitState] = {}
	for unit: UnitState in units:
		result[unit.unit_id] = unit
	return result


func _entry(unit_id: int, total: int, spd: int, side: StringName) -> Dictionary:
	return {"unit_id": unit_id, "total": total, "spd": spd, "side": side}


## A copy of the real rules with a different die, so a test can make every roll the same.
func _rules_with_die(sides: int) -> RulesConfig:
	var rules: RulesConfig = _rules.duplicate()
	rules.initiative_die = sides
	return rules


## Checks the first d20 rolls of a seed are the ones written in the test's comment.
func _expect_rolls(seed_value: int, expected: Array[int]) -> void:
	var probe := _rng(seed_value)
	for i in expected.size():
		assert_eq(probe.roll(1, 20), expected[i], "seed %d roll %d" % [seed_value, i + 1])


## Calls next_unit until the round is over and returns every id handed out.
func _drain(init: Initiative, by_id: Dictionary[int, UnitState]) -> Array[int]:
	var ids: Array[int] = []
	var id := init.next_unit(by_id)
	while id != -1:
		ids.append(id)
		id = init.next_unit(by_id)
	return ids


# Knight 1 (SPD 3), Rogue 2 (SPD 9), Goblin 10 (SPD 5), Wolf 11 (SPD 8).
func _four_units() -> Array[UnitState]:
	return [_hero(1, &"knight"), _hero(2, &"rogue"), _enemy(10, &"goblin"), _enemy(11, &"wolf")]


# --- Rules data ----------------------------------------------------------------------------------

func test_rules_data_uses_a_d20():
	assert_eq(_rules.initiative_die, 20)


# --- sort_order with fixed rolls -----------------------------------------------------------------

func test_sort_order_highest_total_first():
	var entries: Array[Dictionary] = [
		_entry(1, 12, 3, Ids.SIDE_HERO),
		_entry(2, 25, 9, Ids.SIDE_HERO),
		_entry(10, 7, 5, Ids.SIDE_ENEMY),
		_entry(11, 19, 8, Ids.SIDE_ENEMY),
	]
	assert_eq(Initiative.sort_order(entries), [2, 11, 1, 10] as Array[int])


func test_tie_on_total_higher_spd_wins():
	# Same total 15. SPD 8 beats SPD 3, even though the slower one is a hero with a lower id.
	var entries: Array[Dictionary] = [
		_entry(1, 15, 3, Ids.SIDE_HERO),
		_entry(11, 15, 8, Ids.SIDE_ENEMY),
	]
	assert_eq(Initiative.sort_order(entries), [11, 1] as Array[int])


func test_tie_on_total_and_spd_hero_before_enemy():
	# Same total 14 and SPD 4. The hero goes first, even though the enemy has the lower id.
	var entries: Array[Dictionary] = [
		_entry(3, 14, 4, Ids.SIDE_ENEMY),
		_entry(7, 14, 4, Ids.SIDE_HERO),
	]
	assert_eq(Initiative.sort_order(entries), [7, 3] as Array[int])


func test_tie_on_total_spd_and_side_lower_id_first():
	# Two heroes and two enemies, all total 10 and SPD 4: heroes by id, then enemies by id.
	var entries: Array[Dictionary] = [
		_entry(12, 10, 4, Ids.SIDE_ENEMY),
		_entry(5, 10, 4, Ids.SIDE_HERO),
		_entry(10, 10, 4, Ids.SIDE_ENEMY),
		_entry(2, 10, 4, Ids.SIDE_HERO),
	]
	assert_eq(Initiative.sort_order(entries), [2, 5, 10, 12] as Array[int])


func test_tie_breaks_apply_in_rule_order():
	# Total decides first, SPD only between equal totals, side only between equal SPD, id last.
	var entries: Array[Dictionary] = [
		_entry(1, 20, 2, Ids.SIDE_HERO), # tie group 20: SPD 2 (last of the group)
		_entry(2, 20, 6, Ids.SIDE_HERO), # tie group 20: SPD 6, hero, id 2
		_entry(3, 20, 6, Ids.SIDE_HERO), # tie group 20: SPD 6, hero, id 3
		_entry(9, 20, 6, Ids.SIDE_ENEMY), # tie group 20: SPD 6, enemy
		_entry(8, 20, 7, Ids.SIDE_ENEMY), # tie group 20: SPD 7 (first of the group)
		_entry(4, 21, 1, Ids.SIDE_ENEMY), # highest total, slowest unit: still first
		_entry(5, 5, 9, Ids.SIDE_HERO), # lowest total: last
	]
	assert_eq(Initiative.sort_order(entries), [4, 8, 2, 3, 9, 1, 5] as Array[int])


func test_sort_order_does_not_depend_on_input_order():
	var base: Array[Dictionary] = [
		_entry(1, 20, 2, Ids.SIDE_HERO),
		_entry(2, 20, 6, Ids.SIDE_HERO),
		_entry(3, 20, 6, Ids.SIDE_HERO),
		_entry(9, 20, 6, Ids.SIDE_ENEMY),
		_entry(8, 20, 7, Ids.SIDE_ENEMY),
		_entry(4, 21, 1, Ids.SIDE_ENEMY),
		_entry(5, 5, 9, Ids.SIDE_HERO),
	]
	var expected := Initiative.sort_order(base)
	var rng := _rng(5)
	for i in 50:
		var shuffled: Array[Dictionary] = base.duplicate()
		rng.shuffle(shuffled)
		assert_eq(Initiative.sort_order(shuffled), expected, "shuffle %d" % i)


func test_sort_order_does_not_change_its_input():
	var entries: Array[Dictionary] = [_entry(1, 3, 3, Ids.SIDE_HERO), _entry(2, 9, 3, Ids.SIDE_HERO)]
	Initiative.sort_order(entries)
	assert_eq(int(entries[0]["unit_id"]), 1)
	assert_eq(int(entries[1]["unit_id"]), 2)


func test_sort_order_of_nothing_is_empty():
	var entries: Array[Dictionary] = []
	assert_eq(Initiative.sort_order(entries), [] as Array[int])


# --- start_round: rolls d20 + SPD ----------------------------------------------------------------

func test_start_round_seeded_rolls_and_order():
	# Seed 42 d20 rolls in unit id order: 18, 9, 1, 16.
	#   Knight 1: 18 + 3 = 21   Rogue 2: 9 + 9 = 18   Goblin 10: 1 + 5 = 6   Wolf 11: 16 + 8 = 24
	# Order: Wolf 24, Knight 21, Rogue 18, Goblin 6.
	_expect_rolls(42, [18, 9, 1, 16] as Array[int])
	var init := Initiative.new()
	init.start_round(_four_units(), _rng(42), _rules)
	assert_eq(init.rolls, {1: 21, 2: 18, 10: 6, 11: 24} as Dictionary[int, int])
	assert_eq(init.order, [11, 1, 2, 10] as Array[int])


func test_start_round_seeded_spd_tie_break():
	# Seed 1 d20 rolls in unit id order: 18, 9, 10, 9.
	#   Knight 1: 18 + 3 = 21   Archer 2: 9 + 6 = 15   Goblin 10: 10 + 5 = 15   Wolf 11: 9 + 8 = 17
	# Archer and Goblin tie on 15; Archer has SPD 6 against 5, so Archer goes first.
	# Order: Knight 21, Wolf 17, Archer 15, Goblin 15.
	_expect_rolls(1, [18, 9, 10, 9] as Array[int])
	var units: Array[UnitState] = [_hero(1, &"knight"), _hero(2, &"archer"), _enemy(10, &"goblin"), _enemy(11, &"wolf")]
	var init := Initiative.new()
	init.start_round(units, _rng(1), _rules)
	assert_eq(init.rolls, {1: 21, 2: 15, 10: 15, 11: 17} as Dictionary[int, int])
	assert_eq(init.order, [1, 11, 2, 10] as Array[int])


func test_start_round_rolls_do_not_depend_on_unit_list_order():
	# Same seed and units as the seed 42 case, passed in a different order: same rolls, same order.
	var units: Array[UnitState] = [_enemy(10, &"goblin"), _enemy(11, &"wolf"), _hero(2, &"rogue"), _hero(1, &"knight")]
	var init := Initiative.new()
	init.start_round(units, _rng(42), _rules)
	assert_eq(init.rolls, {1: 21, 2: 18, 10: 6, 11: 24} as Dictionary[int, int])
	assert_eq(init.order, [11, 1, 2, 10] as Array[int])


func test_start_round_uses_the_die_from_rules():
	# A 1-sided die makes every roll 1, so each total is 1 + SPD and order is by SPD alone:
	#   Rogue 2: 10   Wolf 11: 9   Archer 3: 7   Goblin 10: 6   Mage 4: 5   Cultist 12: 5   Skeleton 13: 3
	# Mage and Cultist tie on 5 with SPD 4: hero (Mage) first.
	var units: Array[UnitState] = [
		_hero(2, &"rogue"), _hero(3, &"archer"), _hero(4, &"mage"),
		_enemy(10, &"goblin"), _enemy(11, &"wolf"), _enemy(12, &"cultist"), _enemy(13, &"skeleton"),
	]
	var init := Initiative.new()
	init.start_round(units, _rng(3), _rules_with_die(1))
	assert_eq(init.rolls, {2: 10, 3: 7, 4: 5, 10: 6, 11: 9, 12: 5, 13: 3} as Dictionary[int, int])
	assert_eq(init.order, [2, 11, 3, 10, 4, 12, 13] as Array[int])


func test_start_round_ties_on_everything_but_id():
	# Two Knights (heroes) and two Goblins (enemies) with a 1-sided die:
	#   Knights total 1 + 3 = 4, Goblins 1 + 5 = 6. Goblins first by total; inside each pair the lower id.
	var units: Array[UnitState] = [_hero(5, &"knight"), _hero(1, &"knight"), _enemy(20, &"goblin"), _enemy(14, &"goblin")]
	var init := Initiative.new()
	init.start_round(units, _rng(3), _rules_with_die(1))
	assert_eq(init.order, [14, 20, 1, 5] as Array[int])


func test_start_round_uses_spd_with_modifiers():
	# 1-sided die. Knight SPD 3 + 10 (buff) = 13 beats Rogue SPD 9; Wolf SPD 8 - 8 (debuff) = 0 is last.
	var knight := _hero(1, &"knight")
	var rogue := _hero(2, &"rogue")
	var wolf := _enemy(10, &"wolf")
	knight.set_modifier(&"haste", Ids.STAT_SPD, 10)
	wolf.set_modifier(&"slow", Ids.STAT_SPD, -8)
	var init := Initiative.new()
	init.start_round([knight, rogue, wolf] as Array[UnitState], _rng(3), _rules_with_die(1))
	assert_eq(init.rolls, {1: 14, 2: 10, 10: 1} as Dictionary[int, int])
	assert_eq(init.order, [1, 2, 10] as Array[int])


func test_totals_stay_within_die_plus_spd_over_many_seeds():
	var units := _four_units()
	for seed_value in range(1, 201):
		var init := Initiative.new()
		init.start_round(units, _rng(seed_value), _rules)
		assert_eq(init.order.size(), 4, "seed %d: every living unit gets one turn" % seed_value)
		for unit: UnitState in units:
			var spd := unit.get_stat(Ids.STAT_SPD)
			var total: int = init.rolls[unit.unit_id]
			assert_between(total, 1 + spd, 20 + spd, "seed %d unit %d" % [seed_value, unit.unit_id])
			assert_eq(init.order.count(unit.unit_id), 1, "seed %d unit %d once" % [seed_value, unit.unit_id])


# --- Downed units --------------------------------------------------------------------------------

func test_unit_down_at_round_start_is_skipped():
	# Seed 42 again, but the Rogue is down, so only three units roll: 18, 9, 1.
	#   Knight 1: 18 + 3 = 21   Goblin 10: 9 + 5 = 14   Wolf 11: 1 + 8 = 9
	var units := _four_units()
	units[1].take_damage(1000)
	assert_true(units[1].is_down)
	var init := Initiative.new()
	init.start_round(units, _rng(42), _rules)
	assert_eq(init.rolls, {1: 21, 10: 14, 11: 9} as Dictionary[int, int])
	assert_eq(init.order, [1, 10, 11] as Array[int])
	assert_eq(_drain(init, _by_id(units)), [1, 10, 11] as Array[int])


func test_next_unit_walks_the_order_then_returns_minus_one():
	var units := _four_units()
	var by_id := _by_id(units)
	var init := Initiative.new()
	init.start_round(units, _rng(42), _rules) # order 11, 1, 2, 10 (see the seed 42 case)
	assert_eq(init.remaining(by_id), [11, 1, 2, 10] as Array[int])
	assert_eq(init.next_unit(by_id), 11)
	assert_eq(init.remaining(by_id), [1, 2, 10] as Array[int])
	assert_eq(init.next_unit(by_id), 1)
	assert_eq(init.next_unit(by_id), 2)
	assert_false(init.is_round_over(by_id))
	assert_eq(init.next_unit(by_id), 10)
	assert_true(init.is_round_over(by_id))
	assert_eq(init.remaining(by_id), [] as Array[int])
	assert_eq(init.next_unit(by_id), -1)
	assert_eq(init.next_unit(by_id), -1, "stays over until the next round")


func test_unit_that_goes_down_mid_round_loses_its_turn():
	# Order 11, 1, 2, 10. The Wolf acts first and downs the Rogue (still to act): the Rogue is skipped.
	var units := _four_units()
	var by_id := _by_id(units)
	var init := Initiative.new()
	init.start_round(units, _rng(42), _rules)
	assert_eq(init.next_unit(by_id), 11)
	by_id[2].take_damage(1000)
	assert_eq(init.remaining(by_id), [1, 10] as Array[int], "the UI no longer shows the Rogue")
	assert_eq(init.next_unit(by_id), 1)
	assert_eq(init.next_unit(by_id), 10, "the Rogue's turn is skipped")
	assert_eq(init.next_unit(by_id), -1)


func test_unit_that_goes_down_after_acting_changes_nothing_else():
	# The Wolf acts first, then the Knight downs it. Everyone else still acts once.
	var units := _four_units()
	var by_id := _by_id(units)
	var init := Initiative.new()
	init.start_round(units, _rng(42), _rules)
	assert_eq(init.next_unit(by_id), 11)
	assert_eq(init.next_unit(by_id), 1)
	by_id[11].take_damage(1000)
	assert_eq(_drain(init, by_id), [2, 10] as Array[int])


func test_last_units_going_down_ends_the_round():
	var units := _four_units()
	var by_id := _by_id(units)
	var init := Initiative.new()
	init.start_round(units, _rng(42), _rules)
	assert_eq(init.next_unit(by_id), 11)
	for id in [1, 2, 10]:
		by_id[id].take_damage(1000)
	assert_true(init.is_round_over(by_id))
	assert_eq(init.next_unit(by_id), -1)


func test_unit_removed_from_battle_is_skipped():
	var units := _four_units()
	var by_id := _by_id(units)
	var init := Initiative.new()
	init.start_round(units, _rng(42), _rules)
	by_id.erase(1)
	assert_eq(_drain(init, by_id), [11, 2, 10] as Array[int])


func test_no_living_units_means_an_empty_round():
	var units := _four_units()
	for unit: UnitState in units:
		unit.take_damage(1000)
	var init := Initiative.new()
	init.start_round(units, _rng(42), _rules)
	assert_eq(init.order, [] as Array[int])
	assert_eq(init.rolls, {} as Dictionary[int, int])
	assert_eq(init.next_unit(_by_id(units)), -1)


# --- New rounds re-roll --------------------------------------------------------------------------

func test_new_round_rerolls():
	# One Rng for the battle. Seed 42 d20 rolls: 18, 9, 1, 16, then 13, 17, 19, 4.
	# Round 1: Knight 21, Rogue 18, Goblin 6, Wolf 24 -> 11, 1, 2, 10
	# Round 2: Knight 13 + 3 = 16, Rogue 17 + 9 = 26, Goblin 19 + 5 = 24, Wolf 4 + 8 = 12 -> 2, 10, 1, 11
	_expect_rolls(42, [18, 9, 1, 16, 13, 17, 19, 4] as Array[int])
	var units := _four_units()
	var by_id := _by_id(units)
	var rng := _rng(42)
	var init := Initiative.new()
	init.start_round(units, rng, _rules)
	assert_eq(_drain(init, by_id), [11, 1, 2, 10] as Array[int])
	init.start_round(units, rng, _rules)
	assert_eq(init.rolls, {1: 16, 2: 26, 10: 24, 11: 12} as Dictionary[int, int])
	assert_eq(init.order, [2, 10, 1, 11] as Array[int])
	assert_eq(_drain(init, by_id), [2, 10, 1, 11] as Array[int])


func test_new_round_leaves_out_units_downed_last_round():
	# Seed 42. Round 1 as above; the Goblin goes down during it.
	# Round 2 rolls only for Knight, Rogue, Wolf: 13, 17, 19.
	#   Knight 13 + 3 = 16   Rogue 17 + 9 = 26   Wolf 19 + 8 = 27 -> 11, 2, 1
	var units := _four_units()
	var by_id := _by_id(units)
	var rng := _rng(42)
	var init := Initiative.new()
	init.start_round(units, rng, _rules)
	assert_eq(init.next_unit(by_id), 11)
	by_id[10].take_damage(1000)
	assert_eq(_drain(init, by_id), [1, 2] as Array[int])
	init.start_round(units, rng, _rules)
	assert_eq(init.rolls, {1: 16, 2: 26, 11: 27} as Dictionary[int, int])
	assert_eq(init.order, [11, 2, 1] as Array[int])


func test_new_round_started_early_replaces_the_old_one():
	# Starting a round mid-round drops the turns that were left and starts from the top of the new order.
	var units := _four_units()
	var by_id := _by_id(units)
	var rng := _rng(42)
	var init := Initiative.new()
	init.start_round(units, rng, _rules)
	assert_eq(init.next_unit(by_id), 11)
	init.start_round(units, rng, _rules)
	assert_eq(init.remaining(by_id), [2, 10, 1, 11] as Array[int])
	assert_eq(_drain(init, by_id), [2, 10, 1, 11] as Array[int])


func test_rounds_differ_across_a_battle():
	# Over 20 rounds with one Rng the order is not frozen: at least two different orders appear,
	# and every round gives each living unit exactly one turn.
	var units := _four_units()
	var by_id := _by_id(units)
	var rng := _rng(7)
	var init := Initiative.new()
	var orders := {}
	for round_index in 20:
		init.start_round(units, rng, _rules)
		var turns := _drain(init, by_id)
		assert_eq(turns.size(), 4, "round %d" % round_index)
		for unit: UnitState in units:
			assert_eq(turns.count(unit.unit_id), 1, "round %d unit %d" % [round_index, unit.unit_id])
		orders[str(turns)] = true
	assert_gt(orders.size(), 1)


func test_same_seed_gives_the_same_rounds():
	var units := _four_units()
	var a := Initiative.new()
	var b := Initiative.new()
	var rng_a := _rng(2026)
	var rng_b := _rng(2026)
	for round_index in 10:
		a.start_round(units, rng_a, _rules)
		b.start_round(units, rng_b, _rules)
		assert_eq(a.rolls, b.rolls, "round %d rolls" % round_index)
		assert_eq(a.order, b.order, "round %d order" % round_index)


# --- Bad input -----------------------------------------------------------------------------------

func test_sort_order_with_a_repeated_id_is_an_error():
	var entries: Array[Dictionary] = [_entry(1, 10, 3, Ids.SIDE_HERO), _entry(1, 12, 3, Ids.SIDE_HERO)]
	assert_eq(Initiative.sort_order(entries), [] as Array[int])
	assert_push_error("appears twice")


func test_sort_order_with_a_missing_field_is_an_error():
	var entries: Array[Dictionary] = [{"unit_id": 1, "total": 10, "side": Ids.SIDE_HERO}]
	assert_eq(Initiative.sort_order(entries), [] as Array[int])
	assert_push_error("has no 'spd'")


func test_start_round_with_a_repeated_unit_id_is_an_error_and_uses_no_rolls():
	var units: Array[UnitState] = [_hero(1, &"knight"), _enemy(1, &"goblin")]
	var rng := _rng(42)
	var state_before := rng.get_state()
	var init := Initiative.new()
	init.start_round(units, rng, _rules)
	assert_push_error("appears twice")
	assert_eq(init.order, [] as Array[int])
	assert_eq(rng.get_state(), state_before, "no roll used on bad input")


func test_start_round_without_rng_is_an_error_and_clears_the_old_round():
	var units := _four_units()
	var init := Initiative.new()
	init.start_round(units, _rng(42), _rules)
	init.start_round(units, null, _rules)
	assert_push_error("needs an Rng")
	assert_eq(init.order, [] as Array[int])
	assert_eq(init.rolls, {} as Dictionary[int, int])
	assert_eq(init.next_unit(_by_id(units)), -1)


func test_start_round_with_a_zero_sided_die_is_an_error():
	var init := Initiative.new()
	init.start_round(_four_units(), _rng(42), _rules_with_die(0))
	assert_push_error("initiative_die must be at least 1")
	assert_eq(init.order, [] as Array[int])
