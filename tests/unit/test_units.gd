extends GutTest
# M1-T3: stats, unit state and data loading.
# - The 6 heroes and 4 enemies load from data/ with the stats in ROADMAP section 2 ("Starting stats" table).
# - Taking damage lowers HP and never below 0; HP 0 sets is_down.
# - Stat modifiers (from buffs) add on top of base stats and are removed cleanly.

# Expected values copied by hand from the ROADMAP section 2 "Starting stats" table, so a changed data
# file fails here until the roadmap table is changed with it.
# Columns: max_hp, atk, def, mag, res, spd, mov, attack_range.
const HERO_STATS := {
	&"knight": [40, 12, 10, 2, 4, 3, 3, 1],
	&"archer": [28, 11, 5, 3, 5, 6, 3, 4],
	&"mage": [22, 3, 3, 14, 9, 4, 3, 3],
	&"cleric": [30, 6, 7, 10, 11, 3, 3, 1],
	&"rogue": [26, 10, 5, 2, 4, 9, 5, 1],
	&"shaman": [26, 4, 5, 12, 10, 5, 3, 3],
}
const ENEMY_STATS := {
	&"goblin": [18, 8, 4, 0, 2, 5, 4, 1],
	&"skeleton": [24, 9, 7, 0, 3, 2, 3, 1],
	&"wolf": [20, 9, 3, 0, 2, 8, 5, 1],
	&"cultist": [18, 3, 3, 10, 8, 4, 3, 4],
}
const DISPLAY_NAMES := {
	&"knight": "Knight", &"archer": "Archer", &"mage": "Mage", &"cleric": "Cleric", &"rogue": "Rogue",
	&"shaman": "Shaman", &"goblin": "Goblin", &"skeleton": "Skeleton", &"wolf": "Wolf", &"cultist": "Cultist",
}
# Basic attack: [damage type, power].
const ATTACKS := {
	&"knight": [&"physical", 100], &"archer": [&"physical", 100], &"mage": [&"fire", 100],
	&"cleric": [&"physical", 100], &"rogue": [&"physical", 100], &"shaman": [&"lightning", 100],
	&"goblin": [&"physical", 100], &"skeleton": [&"physical", 100], &"wolf": [&"physical", 100],
	&"cultist": [&"fire", 100],
}
# Resistance multipliers for all four damage types: physical, fire, ice, lightning.
const RESISTANCES := {
	&"knight": [1.0, 1.0, 1.0, 1.5],
	&"archer": [1.0, 1.0, 1.5, 1.0],
	&"mage": [1.5, 0.5, 0.5, 1.0],
	&"cleric": [1.0, 1.0, 1.0, 0.5],
	&"rogue": [1.0, 1.5, 1.0, 1.0],
	&"shaman": [1.0, 1.5, 1.0, 0.5],
	&"goblin": [1.0, 1.5, 1.0, 1.0],
	&"skeleton": [1.0, 1.5, 0.5, 1.0],
	&"wolf": [1.0, 1.5, 0.5, 1.0],
	&"cultist": [1.0, 0.5, 1.0, 1.5],
}
# Enemy extras: [ai_profile, gold_reward].
const ENEMY_EXTRAS := {
	&"goblin": [&"melee", 5], &"skeleton": [&"melee", 6], &"wolf": [&"melee", 4], &"cultist": [&"ranged", 8],
}

var _content: Content


func before_all():
	_content = Content.load_default()


func _knight() -> UnitData:
	return _content.heroes.get_by_id(&"knight")


func _fresh_knight() -> UnitState:
	return UnitState.from_data(1, _knight(), Ids.SIDE_HERO)


func _check_definition(definition: UnitData, unit_id: StringName, expected_stats: Array) -> void:
	assert_not_null(definition, "%s should be loaded" % unit_id)
	if definition == null:
		return
	assert_eq(definition.id, unit_id)
	assert_eq(definition.display_name, DISPLAY_NAMES[unit_id], "%s display name" % unit_id)
	for i in Ids.STATS.size():
		assert_eq(definition.stats.get_stat(Ids.STATS[i]), expected_stats[i],
			"%s %s should match ROADMAP section 2" % [unit_id, Ids.STATS[i]])
	assert_eq(definition.attack_damage_type, ATTACKS[unit_id][0], "%s attack type" % unit_id)
	assert_eq(definition.attack_power, ATTACKS[unit_id][1], "%s attack power" % unit_id)
	for i in Ids.DAMAGE_TYPES.size():
		assert_almost_eq(definition.get_resistance(Ids.DAMAGE_TYPES[i]), RESISTANCES[unit_id][i], 0.0001,
			"%s resistance to %s" % [unit_id, Ids.DAMAGE_TYPES[i]])


# --- Data loading -----------------------------------------------------------------------------

func test_hero_and_enemy_folders_load_without_errors():
	assert_eq(" | ".join(_content.heroes.errors), "", "data/heroes should load cleanly")
	assert_eq(" | ".join(_content.enemies.errors), "", "data/enemies should load cleanly")


func test_exactly_the_six_heroes_load():
	var expected: Array[StringName] = [&"archer", &"cleric", &"knight", &"mage", &"rogue", &"shaman"]
	assert_eq(_content.heroes.get_ids(), expected)


func test_exactly_the_four_enemies_load():
	var expected: Array[StringName] = [&"cultist", &"goblin", &"skeleton", &"wolf"]
	assert_eq(_content.enemies.get_ids(), expected)


func test_every_hero_has_the_section_2_stats():
	for hero_id: StringName in HERO_STATS:
		var hero: UnitData = _content.heroes.get_by_id(hero_id)
		_check_definition(hero, hero_id, HERO_STATS[hero_id])
		if hero != null:
			assert_false(hero is EnemyData, "%s is a hero, not an EnemyData" % hero_id)


func test_every_enemy_has_the_section_2_stats_ai_and_gold():
	for enemy_id: StringName in ENEMY_STATS:
		var enemy = _content.enemies.get_by_id(enemy_id)
		_check_definition(enemy, enemy_id, ENEMY_STATS[enemy_id])
		assert_true(enemy is EnemyData, "%s should load as EnemyData" % enemy_id)
		if enemy is EnemyData:
			assert_eq(enemy.ai_profile, ENEMY_EXTRAS[enemy_id][0], "%s ai_profile" % enemy_id)
			assert_eq(enemy.gold_reward, ENEMY_EXTRAS[enemy_id][1], "%s gold_reward" % enemy_id)


func test_roster_covers_melee_and_ranged_on_both_sides():
	# Later tasks rely on these: M2-T1 range 1 and 4, M2-T3 a melee and a ranged enemy.
	assert_false(_content.heroes.get_by_id(&"knight").is_ranged())
	assert_eq(_content.heroes.get_by_id(&"archer").stats.attack_range, 4)
	assert_true(_content.enemies.get_by_id(&"cultist").is_ranged())
	assert_false(_content.enemies.get_by_id(&"goblin").is_ranged())


func test_unit_state_from_every_definition_starts_at_full_hp_with_base_stats():
	var next_id := 1
	var all: Array[Array] = []
	for hero in _content.heroes.get_all():
		all.append([hero, Ids.SIDE_HERO])
	for enemy in _content.enemies.get_all():
		all.append([enemy, Ids.SIDE_ENEMY])
	assert_eq(all.size(), 10)
	for pair in all:
		var definition: UnitData = pair[0]
		var unit := UnitState.from_data(next_id, definition, pair[1])
		assert_not_null(unit, "%s should become a UnitState" % definition.id)
		if unit == null:
			continue
		assert_eq(unit.unit_id, next_id)
		assert_eq(unit.data, definition)
		assert_eq(unit.side, pair[1])
		assert_eq(unit.is_hero(), pair[1] == Ids.SIDE_HERO)
		assert_eq(unit.current_hp, definition.stats.max_hp, "%s starts at full HP" % definition.id)
		assert_eq(unit.get_max_hp(), definition.stats.max_hp)
		assert_false(unit.is_down)
		for stat in Ids.STATS:
			assert_eq(unit.get_stat(stat), definition.stats.get_stat(stat),
				"%s %s with no modifiers equals the base stat" % [definition.id, stat])
		next_id += 1


# --- Damage and healing -----------------------------------------------------------------------

func test_take_damage_lowers_hp_and_returns_hp_lost():
	var knight := _fresh_knight()
	assert_eq(knight.take_damage(7), 7)
	assert_eq(knight.current_hp, 33, "40 - 7")
	assert_eq(knight.take_damage(1), 1)
	assert_eq(knight.current_hp, 32, "33 - 1")
	assert_false(knight.is_down)


func test_take_damage_never_goes_below_zero_and_sets_is_down():
	var knight := _fresh_knight()
	knight.take_damage(35)
	assert_eq(knight.current_hp, 5)
	assert_eq(knight.take_damage(100), 5, "only the 5 HP left can be lost")
	assert_eq(knight.current_hp, 0, "HP never goes below 0")
	assert_true(knight.is_down, "HP 0 sets is_down")


func test_exact_lethal_damage_sets_is_down():
	var knight := _fresh_knight()
	assert_eq(knight.take_damage(40), 40)
	assert_eq(knight.current_hp, 0)
	assert_true(knight.is_down)


func test_hitting_a_down_unit_changes_nothing():
	var knight := _fresh_knight()
	knight.take_damage(40)
	assert_eq(knight.take_damage(10), 0)
	assert_eq(knight.current_hp, 0)
	assert_true(knight.is_down)


func test_zero_or_negative_damage_changes_nothing():
	var knight := _fresh_knight()
	knight.take_damage(10)
	assert_eq(knight.take_damage(0), 0)
	assert_eq(knight.take_damage(-5), 0, "negative damage must not heal")
	assert_eq(knight.current_hp, 30)


func test_heal_raises_hp_up_to_max_only():
	var knight := _fresh_knight()
	knight.take_damage(15)
	assert_eq(knight.heal(10), 10)
	assert_eq(knight.current_hp, 35, "25 + 10")
	assert_eq(knight.heal(10), 5, "only 5 HP missing")
	assert_eq(knight.current_hp, 40, "never above max HP")
	assert_eq(knight.heal(-3), 0)
	assert_eq(knight.current_hp, 40)


func test_down_unit_is_not_healed():
	var knight := _fresh_knight()
	knight.take_damage(40)
	assert_eq(knight.heal(20), 0)
	assert_eq(knight.current_hp, 0)
	assert_true(knight.is_down)


# --- Stat modifiers ---------------------------------------------------------------------------

func test_modifier_adds_on_top_of_base_stat_and_is_removed_cleanly():
	var knight := _fresh_knight()
	knight.set_modifier(&"atk_up", Ids.STAT_ATK, 5)
	assert_true(knight.has_modifier(&"atk_up"))
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17, "base 12 + 5")
	assert_eq(knight.get_base_stat(Ids.STAT_ATK), 12, "base is untouched")
	assert_eq(knight.data.stats.atk, 12, "the data file is untouched")
	knight.remove_modifier(&"atk_up")
	assert_false(knight.has_modifier(&"atk_up"))
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12, "back to base after removal")


func test_modifier_only_changes_its_own_stat():
	var knight := _fresh_knight()
	knight.set_modifier(&"atk_up", Ids.STAT_ATK, 5)
	for stat in Ids.STATS:
		if stat != Ids.STAT_ATK:
			assert_eq(knight.get_stat(stat), knight.get_base_stat(stat), "%s unchanged" % stat)


func test_modifiers_from_different_sources_add_up_and_remove_independently():
	var knight := _fresh_knight()
	knight.set_modifier(&"atk_up", Ids.STAT_ATK, 5)
	knight.set_modifier(&"battle_cry", Ids.STAT_ATK, 3)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 20, "12 + 5 + 3")
	knight.remove_modifier(&"atk_up")
	assert_eq(knight.get_stat(Ids.STAT_ATK), 15, "12 + 3 after one source is removed")
	assert_true(knight.has_modifier(&"battle_cry"))
	knight.remove_modifier(&"battle_cry")
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)


func test_setting_the_same_source_and_stat_again_replaces_instead_of_stacking():
	var knight := _fresh_knight()
	knight.set_modifier(&"atk_up", Ids.STAT_ATK, 5)
	knight.set_modifier(&"atk_up", Ids.STAT_ATK, 5)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17, "12 + 5, not 12 + 10")
	knight.set_modifier(&"atk_up", Ids.STAT_ATK, 2)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 14, "replaced by the new value: 12 + 2")


func test_one_source_can_hold_several_stats_and_removing_it_clears_all():
	var knight := _fresh_knight()
	knight.set_modifier(&"blessing", Ids.STAT_DEF, 2)
	knight.set_modifier(&"blessing", Ids.STAT_RES, 3)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 12, "10 + 2")
	assert_eq(knight.get_stat(Ids.STAT_RES), 7, "4 + 3")
	knight.remove_modifier(&"blessing")
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10)
	assert_eq(knight.get_stat(Ids.STAT_RES), 4)
	assert_eq(knight.get_modifier_sources(), [] as Array[StringName])


func test_adds_apply_before_mults_and_the_result_is_rounded():
	var knight := _fresh_knight()
	# Defend-style multiplier: DEF 10 * 1.5 = 15.
	knight.set_modifier(&"defend", Ids.STAT_DEF, 0, 1.5)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15)
	# Add first, then multiply: (10 + 3) * 1.5 = 19.5, rounds to 20.
	knight.set_modifier(&"def_up", Ids.STAT_DEF, 3)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 20)
	knight.remove_modifier(&"defend")
	assert_eq(knight.get_stat(Ids.STAT_DEF), 13, "10 + 3 once the multiplier is gone")
	knight.remove_modifier(&"def_up")
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10)


func test_two_multipliers_on_one_stat_multiply():
	var knight := _fresh_knight()
	# RES 4 * 1.5 * 2.0 = 12.
	knight.set_modifier(&"defend", Ids.STAT_RES, 0, 1.5)
	knight.set_modifier(&"ward", Ids.STAT_RES, 0, 2.0)
	assert_eq(knight.get_stat(Ids.STAT_RES), 12)


func test_debuff_lowers_a_stat_but_never_below_zero_and_is_removed_cleanly():
	var knight := _fresh_knight()
	knight.set_modifier(&"def_down", Ids.STAT_DEF, -4)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 6, "10 - 4")
	knight.set_modifier(&"def_down", Ids.STAT_DEF, -25)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 0, "10 - 25 is clamped to 0")
	knight.remove_modifier(&"def_down")
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10)


func test_max_hp_buff_raises_the_cap_and_removal_lowers_hp_back_to_base_max():
	var knight := _fresh_knight()
	knight.set_modifier(&"vigor", Ids.STAT_MAX_HP, 10)
	assert_eq(knight.get_max_hp(), 50, "40 + 10")
	assert_eq(knight.current_hp, 40, "a max HP buff does not heal by itself")
	assert_eq(knight.heal(20), 10, "can heal up to the raised cap")
	assert_eq(knight.current_hp, 50)
	knight.remove_modifier(&"vigor")
	assert_eq(knight.get_max_hp(), 40)
	assert_eq(knight.current_hp, 40, "HP above the restored max is cut back to it")


func test_max_hp_debuff_never_downs_a_unit():
	var knight := _fresh_knight()
	knight.set_modifier(&"curse", Ids.STAT_MAX_HP, -100)
	assert_eq(knight.get_max_hp(), 1, "max HP never below 1")
	assert_eq(knight.current_hp, 1)
	assert_false(knight.is_down)


func test_removing_an_unknown_source_changes_nothing():
	var knight := _fresh_knight()
	knight.set_modifier(&"atk_up", Ids.STAT_ATK, 5)
	knight.remove_modifier(&"never_added")
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17)
	assert_eq(knight.get_modifier_sources(), [&"atk_up"] as Array[StringName])


func test_modifiers_on_one_unit_never_touch_another_unit_of_the_same_type():
	var first := UnitState.from_data(1, _knight(), Ids.SIDE_HERO)
	var second := UnitState.from_data(2, _knight(), Ids.SIDE_HERO)
	first.set_modifier(&"atk_up", Ids.STAT_ATK, 5)
	first.take_damage(10)
	assert_eq(second.get_stat(Ids.STAT_ATK), 12)
	assert_eq(second.current_hp, 40)


# --- Copies for battle ------------------------------------------------------------------------

func test_copy_for_battle_keeps_identity_and_hp_but_not_modifiers():
	var knight := _fresh_knight()
	knight.take_damage(12)
	knight.set_modifier(&"atk_up", Ids.STAT_ATK, 5)
	var copy := knight.copy_for_battle()
	assert_not_null(copy)
	assert_ne(copy, knight, "a separate object")
	assert_eq(copy.unit_id, 1)
	assert_eq(copy.data, knight.data)
	assert_eq(copy.side, Ids.SIDE_HERO)
	assert_eq(copy.current_hp, 28, "40 - 12")
	assert_false(copy.is_down)
	assert_false(copy.has_modifier(&"atk_up"), "modifiers are not copied")
	assert_eq(copy.get_stat(Ids.STAT_ATK), 12)
	assert_ne(copy.statuses, knight.statuses, "a fresh StatusEffects, not shared")


func test_changing_the_copy_never_changes_the_original():
	var knight := _fresh_knight()
	var copy := knight.copy_for_battle()
	copy.take_damage(40)
	copy.set_modifier(&"atk_up", Ids.STAT_ATK, 5)
	assert_true(copy.is_down)
	assert_eq(knight.current_hp, 40)
	assert_false(knight.is_down)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)


func test_copy_of_a_down_unit_is_down():
	var knight := _fresh_knight()
	knight.take_damage(40)
	var copy := knight.copy_for_battle()
	assert_eq(copy.current_hp, 0)
	assert_true(copy.is_down)
