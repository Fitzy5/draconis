extends GutTest
# M1-T4: damage formula (ROADMAP section 2).
#   physical:  raw = ATK * power / 100 - DEF / 2
#   elemental: raw = MAG * power / 100 - RES / 2
#   damage = max(1, round(raw * resist * variance * crit * ranged_adjacent))
#   hit 90% melee / 80% ranged, crit 1.5x on 5%, variance 0.9..1.1, ranged on adjacent target 0.5x.
# Roll order: hit (randf), variance (0.9..1.1), crit (randf). A miss uses only the hit roll.
#
# Every exact case uses the real rules (data/rules/default_rules.tres) and units (data/heroes, data/enemies)
# with a fixed seed. The three rolls each seed produces are written in the comment and checked by
# _expect_rolls(), so if Godot's random generator ever changes, that check says so before the damage does.
# Stats used (ROADMAP section 2 "Starting stats"):
#   Knight ATK 12 DEF 10 RES 4, lightning 1.5, range 1   Goblin ATK 8 DEF 4 RES 2, fire 1.5, range 1
#   Archer ATK 11, range 4                               Skeleton DEF 7 RES 3, fire 1.5, ice 0.5
#   Mage ATK 3 MAG 14 RES 9, fire 0.5 ice 0.5, range 3   Cultist MAG 10, range 4
#   Shaman MAG 12, range 3

const ROLL_TOLERANCE := 0.000001

var _content: Content
var _rules: RulesConfig
var _next_id := 1


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func _hero(id: StringName) -> UnitState:
	_next_id += 1
	return UnitState.from_data(_next_id, _content.heroes.get_by_id(id), Ids.SIDE_HERO)


func _enemy(id: StringName) -> UnitState:
	_next_id += 1
	return UnitState.from_data(_next_id, _content.enemies.get_by_id(id), Ids.SIDE_ENEMY)


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


## Checks the first three rolls of a seed are the ones written in the test's comment.
func _expect_rolls(seed_value: int, hit_roll: float, variance: float, crit_roll: float) -> void:
	var probe := _rng(seed_value)
	assert_almost_eq(probe.range_float(0.0, 1.0), hit_roll, ROLL_TOLERANCE, "seed %d hit roll" % seed_value)
	assert_almost_eq(probe.range_float(_rules.variance_min, _rules.variance_max), variance, ROLL_TOLERANCE,
		"seed %d variance" % seed_value)
	assert_almost_eq(probe.range_float(0.0, 1.0), crit_roll, ROLL_TOLERANCE, "seed %d crit roll" % seed_value)


func _attack(attacker: UnitState, target: UnitState, distance: int, seed_value: int,
		power: int = -1, damage_type: StringName = &"") -> Damage.Result:
	if power < 0:
		power = attacker.data.attack_power
	if damage_type == &"":
		damage_type = attacker.data.attack_damage_type
	return Damage.roll_attack(attacker, target, power, damage_type, distance, _rng(seed_value), _rules)


func _expect(result: Damage.Result, hit: bool, crit: bool, amount: int, label: String) -> void:
	assert_not_null(result, label)
	if result == null:
		return
	assert_eq(result.hit, hit, label + ": hit")
	assert_eq(result.crit, crit, label + ": crit")
	assert_eq(result.amount, amount, label + ": amount")


# --- The rules file holds the section 2 numbers --------------------------------------------------

func test_rules_data_has_section_2_numbers():
	assert_almost_eq(_rules.hit_chance_melee, 0.9, 0.0001)
	assert_almost_eq(_rules.hit_chance_ranged, 0.8, 0.0001)
	assert_almost_eq(_rules.crit_chance, 0.05, 0.0001)
	assert_almost_eq(_rules.crit_multiplier, 1.5, 0.0001)
	assert_almost_eq(_rules.variance_min, 0.9, 0.0001)
	assert_almost_eq(_rules.variance_max, 1.1, 0.0001)
	assert_eq(_rules.min_damage, 1)
	assert_almost_eq(_rules.ranged_adjacent_multiplier, 0.5, 0.0001)
	assert_almost_eq(_rules.defense_stat_divisor, 2.0, 0.0001)


# --- Exact cases (hand-calculated) ------------------------------------------------------------------

func test_physical_hit_knight_on_goblin():
	# Seed 5 rolls: hit 0.560776 (< 0.9 melee: hit), variance 1.067010, crit 0.281092 (>= 0.05: no crit).
	# raw = 12 * 100/100 - 4/2 = 12 - 2 = 10. Goblin physical 1.0. Melee, so no distance multiplier.
	# 10 * 1.0 * 1.067010 * 1.0 = 10.6701 -> round 11.
	_expect_rolls(5, 0.560776, 1.067010, 0.281092)
	_expect(_attack(_hero(&"knight"), _enemy(&"goblin"), 1, 5), true, false, 11, "knight -> goblin seed 5")


func test_fire_on_weak_target_is_one_and_a_half_times():
	# Seed 1 rolls: hit 0.329559 (< 0.8 ranged: hit), variance 0.955319, crit 0.509810 (no crit).
	# Mage fire on Goblin (fire 1.5) from 3 tiles: raw = 14 * 100/100 - 2/2 = 13.
	# 13 * 1.5 = 19.5; 19.5 * 0.955319 = 18.6287 -> round 19.
	_expect_rolls(1, 0.329559, 0.955319, 0.509810)
	_expect(_attack(_hero(&"mage"), _enemy(&"goblin"), 3, 1), true, false, 19, "mage fire -> goblin seed 1")


func test_ice_on_resistant_target_is_half():
	# Seed 10 rolls: hit 0.647081 (< 0.8: hit), variance 1.096246, crit 0.705897 (no crit).
	# Mage ice (power 100) on Skeleton (ice 0.5) from 2 tiles: raw = 14 - 3/2 = 12.5.
	# 12.5 * 0.5 = 6.25; 6.25 * 1.096246 = 6.8515 -> round 7.
	_expect_rolls(10, 0.647081, 1.096246, 0.705897)
	_expect(_attack(_hero(&"mage"), _enemy(&"skeleton"), 2, 10, 100, Ids.DAMAGE_ICE), true, false, 7,
		"mage ice -> skeleton seed 10")


func test_lightning_on_weak_hero():
	# Seed 17 rolls: hit 0.233695 (< 0.8: hit), variance 0.937283, crit 0.307338 (no crit).
	# Shaman lightning on Knight (lightning 1.5, RES 4) from 3 tiles: raw = 12 - 4/2 = 10.
	# 10 * 1.5 = 15; 15 * 0.937283 = 14.0592 -> round 14.
	_expect_rolls(17, 0.233695, 0.937283, 0.307338)
	_expect(_attack(_hero(&"shaman"), _hero(&"knight"), 3, 17), true, false, 14, "shaman -> knight seed 17")


func test_crit_is_one_and_a_half_times():
	# Seed 29 rolls: hit 0.684862 (< 0.9: hit), variance 1.079440, crit 0.034594 (< 0.05: crit).
	# raw = 12 - 4/2 = 10; 10 * 1.0 * 1.079440 * 1.5 = 16.1916 -> round 16.
	_expect_rolls(29, 0.684862, 1.079440, 0.034594)
	_expect(_attack(_hero(&"knight"), _enemy(&"goblin"), 1, 29), true, true, 16, "knight crit seed 29")


func test_second_crit_seed():
	# Seed 87 rolls: hit 0.447076 (hit), variance 0.983779, crit 0.018390 (crit).
	# 10 * 0.983779 * 1.5 = 14.7567 -> round 15.
	_expect_rolls(87, 0.447076, 0.983779, 0.018390)
	_expect(_attack(_hero(&"knight"), _enemy(&"goblin"), 1, 87), true, true, 15, "knight crit seed 87")


func test_melee_miss_deals_zero():
	# Seed 4 rolls: hit 0.900177 (>= 0.9: melee miss). Variance and crit are not rolled.
	# Miss = 0 damage, never a crit.
	_expect_rolls(4, 0.900177, 0.956668, 0.731092)
	_expect(_attack(_hero(&"knight"), _enemy(&"goblin"), 1, 4), false, false, 0, "knight miss seed 4")


func test_ranged_hit_chance_is_lower_than_melee():
	# Seed 11 rolls: hit 0.826620, variance 0.981930, crit 0.295134.
	# Knight (melee, 90%): 0.826620 < 0.9 hits. 10 * 0.981930 = 9.8193 -> round 10.
	# Archer (ranged, 80%): 0.826620 >= 0.8 misses -> 0.
	_expect_rolls(11, 0.826620, 0.981930, 0.295134)
	_expect(_attack(_hero(&"knight"), _enemy(&"goblin"), 1, 11), true, false, 10, "knight seed 11")
	_expect(_attack(_hero(&"archer"), _enemy(&"goblin"), 4, 11), false, false, 0, "archer seed 11")


func test_minimum_damage_when_raw_is_negative():
	# Seed 2 rolls: hit 0.702882 (< 0.8: hit), variance 1.003873, crit 0.213472 (no crit).
	# Mage physical (ATK 3) on Knight (DEF 10) from 3 tiles: raw = 3 - 10/2 = -2.
	# -2 * 1.0 * 1.003873 = -2.0077 -> round -2 -> max(1, -2) = 1.
	_expect_rolls(2, 0.702882, 1.003873, 0.213472)
	_expect(_attack(_hero(&"mage"), _hero(&"knight"), 3, 2, 100, Ids.DAMAGE_PHYSICAL), true, false, 1,
		"mage physical -> knight seed 2")


func test_minimum_damage_when_result_rounds_to_zero():
	# Seed 13 rolls: hit 0.062118 (hit), variance 0.971639, crit 0.479569 (no crit).
	# Cultist fire at power 50 on Mage (RES 9, fire 0.5) from 4 tiles: raw = 10 * 50/100 - 9/2 = 0.5.
	# 0.5 * 0.5 = 0.25; 0.25 * 0.971639 = 0.2429 -> round 0 -> max(1, 0) = 1.
	_expect_rolls(13, 0.062118, 0.971639, 0.479569)
	_expect(_attack(_enemy(&"cultist"), _hero(&"mage"), 4, 13, 50), true, false, 1, "cultist -> mage seed 13")


func test_ranged_attack_on_adjacent_target_is_half():
	# Seed 8 rolls: hit 0.422659 (< 0.8: hit), variance 1.023082, crit 0.229091 (no crit).
	# Archer on Goblin: raw = 11 - 4/2 = 9.
	# Adjacent (distance 1): 9 * 0.5 = 4.5; 4.5 * 1.023082 = 4.6039 -> round 5.
	# Distance 2 and 4 (not adjacent): 9 * 1.023082 = 9.2077 -> round 9.
	_expect_rolls(8, 0.422659, 1.023082, 0.229091)
	_expect(_attack(_hero(&"archer"), _enemy(&"goblin"), 1, 8), true, false, 5, "archer adjacent seed 8")
	_expect(_attack(_hero(&"archer"), _enemy(&"goblin"), 2, 8), true, false, 9, "archer at 2 seed 8")
	_expect(_attack(_hero(&"archer"), _enemy(&"goblin"), 4, 8), true, false, 9, "archer at 4 seed 8")


func test_melee_attack_on_adjacent_target_is_not_halved():
	# Seed 8 again: Knight on Goblin, raw 10; 10 * 1.023082 = 10.2308 -> round 10 (no 0.5x for melee).
	_expect(_attack(_hero(&"knight"), _enemy(&"goblin"), 1, 8), true, false, 10, "knight adjacent seed 8")


func test_everything_together_weak_adjacent_crit():
	# Seed 105 rolls: hit 0.064877 (hit), variance 0.983906, crit 0.041581 (< 0.05: crit).
	# Mage fire on adjacent Goblin: raw 13; * 1.5 weak = 19.5; * 0.5 adjacent = 9.75;
	# * 0.983906 = 9.5931; * 1.5 crit = 14.3896 -> round 14.
	_expect_rolls(105, 0.064877, 0.983906, 0.041581)
	_expect(_attack(_hero(&"mage"), _enemy(&"goblin"), 1, 105), true, true, 14, "mage all together seed 105")


func test_attack_buff_counts():
	# Seed 5 (variance 1.067010, no crit). Knight with +5 ATK: raw = 17 - 4/2 = 15.
	# 15 * 1.067010 = 16.0052 -> round 16 (without the buff it was 11, see test_physical_hit_knight_on_goblin).
	var knight := _hero(&"knight")
	knight.set_modifier(&"test_buff", Ids.STAT_ATK, 5)
	_expect(_attack(knight, _enemy(&"goblin"), 1, 5), true, false, 16, "buffed knight seed 5")


func test_defense_modifier_on_target_counts():
	# Seed 5 (variance 1.067010, no crit). Goblin DEF 4 with a Defend-style x1.5: round(6.0) = 6.
	# raw = 12 - 6/2 = 9; 9 * 1.067010 = 9.6031 -> round 10.
	var goblin := _enemy(&"goblin")
	goblin.set_modifier(&"defend", Ids.STAT_DEF, 0, 1.5)
	_expect(_attack(_hero(&"knight"), goblin, 1, 5), true, false, 10, "knight on defending goblin seed 5")


func test_power_scales_the_attack_stat():
	# Seed 5 (variance 1.067010, no crit). Knight at power 150: raw = 12 * 150/100 - 2 = 16.
	# 16 * 1.067010 = 17.0722 -> round 17.
	_expect(_attack(_hero(&"knight"), _enemy(&"goblin"), 1, 5, 150), true, false, 17, "knight power 150 seed 5")


# --- Rolls and determinism ------------------------------------------------------------------------

func test_hit_uses_three_rolls_and_miss_uses_one():
	var probe := _rng(5)
	for i in 3:
		probe.range_float(0.0, 1.0)
	var rng := _rng(5)
	Damage.roll_attack(_hero(&"knight"), _enemy(&"goblin"), 100, Ids.DAMAGE_PHYSICAL, 1, rng, _rules)
	assert_eq(rng.get_state(), probe.get_state(), "a hit uses hit, variance and crit rolls")

	var miss_probe := _rng(4)
	miss_probe.range_float(0.0, 1.0)
	var miss_rng := _rng(4)
	Damage.roll_attack(_hero(&"knight"), _enemy(&"goblin"), 100, Ids.DAMAGE_PHYSICAL, 1, miss_rng, _rules)
	assert_eq(miss_rng.get_state(), miss_probe.get_state(), "a miss uses only the hit roll")


func test_same_seed_gives_same_sequence_of_attacks():
	var first := _rng(2024)
	var second := _rng(2024)
	var knight := _hero(&"knight")
	var goblin := _enemy(&"goblin")
	for i in 200:
		var a := Damage.roll_attack(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, first, _rules)
		var b := Damage.roll_attack(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, second, _rules)
		if a.hit != b.hit or a.crit != b.crit or a.amount != b.amount:
			fail_test("attack %d differs between two Rngs with the same seed" % i)
			return
	pass_test("200 attacks matched")


func test_does_not_change_the_units():
	var knight := _hero(&"knight")
	var goblin := _enemy(&"goblin")
	_attack(knight, goblin, 1, 29)
	assert_eq(goblin.current_hp, 18, "CombatState applies damage, not Damage")
	assert_eq(knight.current_hp, 40)


func test_ten_thousand_attacks_stay_in_range():
	# Knight on Goblin, raw 10. Normal hit: 10 * 0.9 = 9 to 10 * 1.1 = 11.
	# Crit: 10 * 0.9 * 1.5 = 13.5 -> 14 to 10 * 1.1 * 1.5 = 16.5 -> 17 (halves round up).
	# Hits should be near 90% and crits near 5% of hits.
	var rng := _rng(99)
	var knight := _hero(&"knight")
	var goblin := _enemy(&"goblin")
	var hits := 0
	var crits := 0
	var bad := []
	for i in 10000:
		var r := Damage.roll_attack(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, rng, _rules)
		if not r.hit:
			if r.amount != 0 or r.crit:
				bad.append(i)
			continue
		hits += 1
		if r.crit:
			crits += 1
			if r.amount < 14 or r.amount > 17:
				bad.append(i)
		elif r.amount < 9 or r.amount > 11:
			bad.append(i)
	assert_eq(bad.size(), 0, "attacks out of range: %s" % str(bad.slice(0, 10)))
	assert_between(hits, 8800, 9200, "hit rate near 90%")
	assert_between(crits, int(hits * 0.04), int(hits * 0.06), "crit rate near 5% of hits")


# --- Preview without randomness -------------------------------------------------------------------

func test_expected_damage_matches_the_formula_without_rolls():
	var knight := _hero(&"knight")
	var goblin := _enemy(&"goblin")
	# 12 - 2 = 10.
	assert_almost_eq(Damage.expected_damage(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, _rules), 10.0, 0.0001)
	# Mage fire on Goblin: 13 * 1.5 = 19.5.
	assert_almost_eq(Damage.expected_damage(_hero(&"mage"), goblin, 100, Ids.DAMAGE_FIRE, 3, _rules), 19.5, 0.0001)
	# Archer adjacent: 9 * 0.5 = 4.5.
	assert_almost_eq(Damage.expected_damage(_hero(&"archer"), goblin, 100, Ids.DAMAGE_PHYSICAL, 1, _rules),
		4.5, 0.0001)
	# Negative raw (3 - 5 = -2) is shown as the minimum 1.
	assert_almost_eq(Damage.expected_damage(_hero(&"mage"), knight, 100, Ids.DAMAGE_PHYSICAL, 3, _rules),
		1.0, 0.0001)


func test_hit_chance_by_attacker_range():
	assert_almost_eq(Damage.hit_chance(_hero(&"knight"), _rules), 0.9, 0.0001, "melee")
	assert_almost_eq(Damage.hit_chance(_hero(&"archer"), _rules), 0.8, 0.0001, "ranged")
	assert_almost_eq(Damage.hit_chance(_enemy(&"cultist"), _rules), 0.8, 0.0001, "ranged enemy")


# --- Bad input ------------------------------------------------------------------------------------

func test_unknown_damage_type_is_an_error_and_a_miss():
	var rng := _rng(5)
	var state_before := rng.get_state()
	var r := Damage.roll_attack(_hero(&"knight"), _enemy(&"goblin"), 100, &"poison", 1, rng, _rules)
	assert_push_error("unknown damage type")
	_expect(r, false, false, 0, "unknown type")
	assert_eq(rng.get_state(), state_before, "no roll used on bad input")


func test_missing_target_is_an_error_and_a_miss():
	var r := Damage.roll_attack(_hero(&"knight"), null, 100, Ids.DAMAGE_PHYSICAL, 1, _rng(5), _rules)
	assert_push_error("target is missing")
	_expect(r, false, false, 0, "missing target")
