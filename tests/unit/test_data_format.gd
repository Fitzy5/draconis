extends GutTest
# M1-T1: the data file format for rules, heroes, enemies and cards (see data/README.md).
# Uses the fixtures in tests/fixtures/data, not the game's real content (that arrives in M1-T3 and M3-T1).

const FIXTURES := "res://tests/fixtures/data"


func _fixture_content() -> Content:
	return Content.load_from(Content.DEFAULT_RULES_PATH, FIXTURES + "/heroes", FIXTURES + "/enemies",
		FIXTURES + "/cards")


func _valid_stats() -> Stats:
	var stats := Stats.new()
	stats.max_hp = 10
	stats.atk = 5
	stats.def = 5
	stats.mov = 3
	stats.attack_range = 1
	return stats


func _valid_unit() -> UnitData:
	var unit := UnitData.new()
	unit.id = &"unit"
	unit.display_name = "Unit"
	unit.stats = _valid_stats()
	unit.attack_power = 100
	return unit


func _valid_card(effect: StringName, target: StringName) -> CardData:
	var card := CardData.new()
	card.id = &"card"
	card.display_name = "Card"
	card.cost = 1
	card.effect = effect
	card.target = target
	card.amount = 2
	card.stat = Ids.STAT_ATK
	card.duration_rounds = 2
	card.damage_type = Ids.DAMAGE_FIRE
	return card


func _joined(problems: PackedStringArray) -> String:
	return " | ".join(problems)


# --- Rules file -------------------------------------------------------------------------------

func test_default_rules_file_loads_and_is_valid():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH)
	assert_not_null(rules, "data/rules/default_rules.tres should load as RulesConfig")
	assert_eq(_joined(rules.validate()), "", "default rules should have no problems")


func test_default_rules_terrain_and_grid_sizes():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH)
	for terrain in [Ids.TERRAIN_GRASS, Ids.TERRAIN_FOREST, Ids.TERRAIN_SWAMP]:
		assert_true(rules.is_passable(terrain), "%s should be passable" % terrain)
	for terrain in [Ids.TERRAIN_WATER, Ids.TERRAIN_MOUNTAIN]:
		assert_false(rules.is_passable(terrain), "%s should be impassable (no cost listed)" % terrain)
	assert_eq(rules.get_combat_grid_size(Ids.ARENA_OVERWORLD), rules.combat_grid_overworld)
	assert_eq(rules.get_combat_grid_size(Ids.ARENA_DUNGEON), rules.combat_grid_dungeon)


func test_empty_rules_are_rejected():
	var problems := RulesConfig.new().validate()
	assert_gt(problems.size(), 10, "a rules file with every number missing should list many problems")
	assert_string_contains(_joined(problems), "terrain_costs is empty")


func test_rules_reject_inverted_ranges_and_bad_terrain():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH).duplicate()
	rules.variance_min = 1.2
	rules.variance_max = 0.8
	rules.loot_cards_min = 3
	rules.loot_cards_max = 1
	rules.hit_chance_melee = 1.5
	rules.terrain_costs = {&"lava": 1, Ids.TERRAIN_GRASS: 0}
	var text := _joined(rules.validate())
	assert_string_contains(text, "variance_min")
	assert_string_contains(text, "loot_cards_min")
	assert_string_contains(text, "hit_chance_melee must be between 0 and 1")
	assert_string_contains(text, "unknown terrain 'lava'")
	assert_string_contains(text, "grass must cost at least 1")


func test_rules_reject_bad_starter_party_and_cards():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH).duplicate()
	assert_eq(_joined(rules.validate()), "", "default rules are valid")
	rules.starter_party = [] as Array[StringName]
	rules.starter_cards = rules.starter_cards.slice(0, 9)
	var text := _joined(rules.validate())
	assert_string_contains(text, "starter_party must have 1 to max_party_size (6) heroes (got 0)")
	assert_string_contains(text, "starter_cards must list starter_card_count (10) cards (got 9)")
	rules.starter_party = [&"a", &"b", &"c", &"d", &"e", &"f", &"g"] as Array[StringName]
	assert_string_contains(_joined(rules.validate()), "(got 7)")


# --- Units and enemies ------------------------------------------------------------------------

func test_fixture_hero_loads_with_its_fields():
	var content := _fixture_content()
	assert_eq(_joined(content.errors), "", "fixture content should load without errors")
	assert_eq(content.heroes.size(), 1)
	var knight: UnitData = content.heroes.get_by_id(&"fixture_knight")
	assert_not_null(knight)
	assert_eq(knight.display_name, "Fixture Knight")
	assert_eq(knight.stats.max_hp, 40)
	assert_eq(knight.stats.get_stat(Ids.STAT_ATK), 12)
	assert_eq(knight.stats.get_stat(Ids.STAT_MAG), 2)
	assert_eq(knight.attack_damage_type, Ids.DAMAGE_PHYSICAL)
	assert_eq(knight.attack_power, 100)
	assert_false(knight.is_ranged(), "attack_range 1 is melee")
	assert_almost_eq(knight.get_resistance(Ids.DAMAGE_LIGHTNING), 1.5, 0.0001, "listed weakness")
	assert_almost_eq(knight.get_resistance(Ids.DAMAGE_FIRE), 1.0, 0.0001, "unlisted type is neutral")


func test_fixture_enemy_loads_as_enemy_data():
	var content := _fixture_content()
	assert_eq(content.enemies.size(), 1)
	var goblin = content.enemies.get_by_id(&"fixture_goblin")
	assert_true(goblin is EnemyData, "enemy files use EnemyData")
	assert_eq(goblin.ai_profile, Ids.AI_MELEE)
	assert_eq(goblin.gold_reward, 5)
	assert_almost_eq(goblin.get_resistance(Ids.DAMAGE_ICE), 0.5, 0.0001)
	assert_almost_eq(goblin.get_resistance(Ids.DAMAGE_FIRE), 1.5, 0.0001)


func test_stats_get_stat_reads_every_stat_by_id():
	var stats := Stats.new()
	var value := 1
	for stat in Ids.STATS:
		stats.set(stat, value)
		value += 1
	value = 1
	for stat in Ids.STATS:
		assert_eq(stats.get_stat(stat), value, "get_stat(%s)" % stat)
		value += 1


func test_unit_validation_catches_each_problem():
	assert_eq(_joined(_valid_unit().validate()), "", "the helper unit should be valid")

	var no_stats := _valid_unit()
	no_stats.stats = null
	assert_string_contains(_joined(no_stats.validate()), "stats is missing")

	var unnamed := _valid_unit()
	unnamed.id = &""
	unnamed.display_name = " "
	var text := _joined(unnamed.validate())
	assert_string_contains(text, "id is empty")
	assert_string_contains(text, "display_name is empty")

	var bad_attack := _valid_unit()
	bad_attack.attack_damage_type = &"poison"
	bad_attack.attack_power = 0
	text = _joined(bad_attack.validate())
	assert_string_contains(text, "attack_damage_type 'poison'")
	assert_string_contains(text, "attack_power must be at least 1")

	var bad_resist := _valid_unit()
	bad_resist.resistances = {&"poison": 1.0, Ids.DAMAGE_ICE: 0.0}
	text = _joined(bad_resist.validate())
	assert_string_contains(text, "unknown damage type 'poison'")
	assert_string_contains(text, "ice must be above 0")

	var bad_stats := _valid_unit()
	bad_stats.stats.max_hp = 0
	bad_stats.stats.attack_range = 0
	bad_stats.stats.spd = -1
	text = _joined(bad_stats.validate())
	assert_string_contains(text, "stats: max_hp must be at least 1")
	assert_string_contains(text, "stats: attack_range must be at least 1")
	assert_string_contains(text, "stats: spd must not be negative")


func test_enemy_validation_checks_ai_profile_against_range():
	var enemy := EnemyData.new()
	enemy.id = &"enemy"
	enemy.display_name = "Enemy"
	enemy.stats = _valid_stats()
	enemy.attack_power = 100
	assert_string_contains(_joined(enemy.validate()), "ai_profile ''")

	enemy.ai_profile = Ids.AI_RANGED
	assert_string_contains(_joined(enemy.validate()), "ai_profile ranged needs attack_range above 1")

	enemy.stats.attack_range = 4
	assert_eq(_joined(enemy.validate()), "", "ranged profile with range 4 is valid")

	enemy.ai_profile = Ids.AI_MELEE
	assert_string_contains(_joined(enemy.validate()), "ai_profile melee needs attack_range 1")

	enemy.stats.attack_range = 1
	enemy.gold_reward = -3
	assert_string_contains(_joined(enemy.validate()), "gold_reward must not be negative")


# --- Cards ------------------------------------------------------------------------------------

func test_fixture_cards_load_with_their_fields():
	var content := _fixture_content()
	assert_eq(content.cards.get_ids(), [&"fixture_fire_bolt", &"fixture_rally"] as Array[StringName],
		"ids come back sorted")
	var bolt: CardData = content.cards.get_by_id(&"fixture_fire_bolt")
	assert_eq(bolt.effect, Ids.EFFECT_DAMAGE)
	assert_eq(bolt.target, Ids.TARGET_ENEMY)
	assert_eq(bolt.amount, 8)
	assert_eq(bolt.damage_type, Ids.DAMAGE_FIRE)
	assert_eq(bolt.allowed_arenas, [Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON] as Array[StringName])
	var rally: CardData = content.cards.get_by_id(&"fixture_rally")
	assert_eq(rally.effect, Ids.EFFECT_MODIFY_STAT)
	assert_eq(rally.stat, Ids.STAT_MOV)
	assert_eq(rally.duration_rounds, 1)
	assert_eq(rally.allowed_arenas, [Ids.ARENA_OVERWORLD] as Array[StringName], "overworld-only card")


func test_each_starter_effect_shape_is_valid():
	# The six starter effects from ROADMAP section 2, written in this format.
	var atk_up := _valid_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALLY)
	var def_down := _valid_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ENEMY)
	def_down.stat = Ids.STAT_DEF
	def_down.amount = -2
	var heal := _valid_card(Ids.EFFECT_HEAL, Ids.TARGET_ALLY)
	var fire := _valid_card(Ids.EFFECT_DAMAGE, Ids.TARGET_ENEMY)
	var mov_all := _valid_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALL_ALLIES)
	mov_all.stat = Ids.STAT_MOV
	mov_all.amount = 1
	mov_all.duration_rounds = 1
	var draw := _valid_card(Ids.EFFECT_DRAW, Ids.TARGET_NONE)
	for card in [atk_up, def_down, heal, fire, mov_all, draw]:
		assert_eq(_joined(card.validate()), "", "%s -> %s should be valid" % [card.effect, card.target])


func test_card_validation_catches_each_problem():
	var wrong_target := _valid_card(Ids.EFFECT_HEAL, Ids.TARGET_ENEMY)
	assert_string_contains(_joined(wrong_target.validate()), "target 'enemy' is not allowed for effect heal")

	var bad_modify := _valid_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALLY)
	bad_modify.stat = &"luck"
	bad_modify.amount = 0
	bad_modify.duration_rounds = 0
	var text := _joined(bad_modify.validate())
	assert_string_contains(text, "modify_stat needs stat")
	assert_string_contains(text, "modify_stat needs a non-zero amount")
	assert_string_contains(text, "modify_stat needs duration_rounds")

	var bad_damage := _valid_card(Ids.EFFECT_DAMAGE, Ids.TARGET_ENEMY)
	bad_damage.damage_type = &""
	bad_damage.amount = 0
	text = _joined(bad_damage.validate())
	assert_string_contains(text, "damage needs damage_type")
	assert_string_contains(text, "damage needs amount of at least 1")

	var bad_draw := _valid_card(Ids.EFFECT_DRAW, Ids.TARGET_NONE)
	bad_draw.amount = 0
	bad_draw.cost = -1
	text = _joined(bad_draw.validate())
	assert_string_contains(text, "draw needs amount of at least 1")
	assert_string_contains(text, "cost must not be negative")

	var unknown := _valid_card(&"teleport", Ids.TARGET_NONE)
	assert_string_contains(_joined(unknown.validate()), "effect 'teleport'")

	var no_arena := _valid_card(Ids.EFFECT_DRAW, Ids.TARGET_NONE)
	no_arena.allowed_arenas = []
	assert_string_contains(_joined(no_arena.validate()), "allowed_arenas is empty")

	var bad_arena := _valid_card(Ids.EFFECT_DRAW, Ids.TARGET_NONE)
	bad_arena.allowed_arenas = [&"space", Ids.ARENA_DUNGEON, Ids.ARENA_DUNGEON]
	text = _joined(bad_arena.validate())
	assert_string_contains(text, "unknown arena 'space'")
	assert_string_contains(text, "'dungeon' is listed more than once")


func test_new_cards_default_to_every_arena():
	assert_eq(CardData.new().allowed_arenas, Ids.ARENAS)


# --- Catalog loading --------------------------------------------------------------------------

func test_catalog_skips_and_reports_bad_files():
	var catalog := DataCatalog.new()
	var ok := catalog.load_dir(FIXTURES + "/bad_cards", CardData)
	assert_false(ok, "a folder with bad files should report failure")
	assert_eq(catalog.get_ids(), [&"fixture_draw"] as Array[StringName], "only the valid card is kept")
	assert_eq(catalog.errors.size(), 3, "duplicate id, invalid fields, wrong type: " + _joined(catalog.errors))
	var text := _joined(catalog.errors)
	assert_string_contains(text, "b_same_id_again.tres: id 'fixture_draw' is already used")
	assert_string_contains(text, "c_invalid_fields.tres: cost must not be negative")
	assert_string_contains(text, "target 'enemy' is not allowed for effect heal")
	assert_string_contains(text, "d_not_a_card.tres: is not a CardData")


func test_catalog_reports_missing_folder():
	var catalog := DataCatalog.new()
	assert_false(catalog.load_dir(FIXTURES + "/no_such_folder", CardData))
	assert_string_contains(_joined(catalog.errors), "folder not found")


func test_catalog_rejects_wrong_class():
	var catalog := DataCatalog.new()
	assert_false(catalog.load_dir(FIXTURES + "/heroes", EnemyData), "a hero is not an EnemyData")
	assert_eq(catalog.size(), 0)


func test_catalog_get_all_follows_id_order():
	var catalog := DataCatalog.new()
	var b := _valid_card(Ids.EFFECT_DRAW, Ids.TARGET_NONE)
	b.id = &"b_card"
	var a := _valid_card(Ids.EFFECT_DRAW, Ids.TARGET_NONE)
	a.id = &"a_card"
	assert_true(catalog.add_resource(b, CardData))
	assert_true(catalog.add_resource(a, CardData))
	assert_eq(catalog.get_all(), [a, b] as Array[Resource])
	assert_null(catalog.get_by_id(&"missing"))
	assert_false(catalog.has_id(&"missing"))


func test_content_reports_missing_rules_file():
	var content := Content.load_from(FIXTURES + "/missing_rules.tres", FIXTURES + "/heroes",
		FIXTURES + "/enemies", FIXTURES + "/cards")
	assert_false(content.is_valid())
	assert_string_contains(_joined(content.errors), "missing or not a RulesConfig")


# --- Small shared types -----------------------------------------------------------------------

func test_combat_action_constructors():
	var move := CombatAction.move(3, Vector2i(2, 1))
	assert_eq(move.to_dict(), {"type": CombatAction.MOVE, "unit_id": 3, "tile": Vector2i(2, 1), "target_id": -1})
	assert_false(move.ends_turn(), "moving leaves the action still to take")
	var attack := CombatAction.attack(3, 7)
	assert_eq(attack.target_id, 7)
	assert_true(attack.ends_turn())
	assert_true(CombatAction.defend(3).ends_turn())
	assert_true(CombatAction.wait(3).ends_turn())


func test_action_result_constructors():
	var events: Array[Dictionary] = [{"type": &"moved"}]
	var good := ActionResult.success(events)
	assert_true(good.ok)
	assert_eq(good.error, ActionResult.ERR_NONE)
	assert_eq(good.events, events)
	var bad := ActionResult.failure(ActionResult.ERR_OUT_OF_RANGE)
	assert_false(bad.ok)
	assert_eq(bad.error, ActionResult.ERR_OUT_OF_RANGE)
	assert_eq(bad.events.size(), 0)
