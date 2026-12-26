extends GutTest
# M1-T1: the data file format for rules, units and cards (see data/README.md).
# Uses the fixtures in tests/fixtures/data, not the game's real content (test_unit_roster.gd, test_card_pool.gd).

const FIXTURES := "res://tests/fixtures/data"


func _fixture_content() -> Content:
	return Content.load_from(Content.DEFAULT_RULES_PATH, FIXTURES + "/cards")


func _valid_card(effect: StringName, target: StringName) -> CardData:
	var card := CardData.new()
	card.id = &"card"
	card.display_name = "Card"
	card.cost = 1
	card.effect = effect
	card.target = target
	card.amount = 2
	card.stat = Ids.STAT_ATK
	card.duration_turns = 2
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
	assert_eq(rules.get_battle_grid_size(Ids.ARENA_OVERWORLD), rules.battle_grid_overworld)
	assert_eq(rules.get_battle_grid_size(Ids.ARENA_DUNGEON), rules.battle_grid_dungeon)


func test_empty_rules_are_rejected():
	var problems := RulesConfig.new().validate()
	assert_gt(problems.size(), 10, "a rules file with every number missing should list many problems")
	assert_string_contains(_joined(problems), "move_costs is empty")


func test_rules_reject_inverted_ranges_and_bad_terrain():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH).duplicate()
	rules.stack_mod_min = 1.2
	rules.stack_mod_max = 0.8
	rules.reward_kind_weights = {1: {&"card": 1}, 2: {&"gold": 1}, 3: {&"gear": 1}} as Dictionary[int, Dictionary]
	rules.crit_chance = 1.5
	rules.move_costs = {&"lava": 1.0, Ids.TERRAIN_GRASS: 0.0}
	var text := _joined(rules.validate())
	assert_string_contains(text, "stack_mod_min")
	assert_string_contains(text, "reward_kind_weights: tier 2 has a bad entry 'gold'")
	assert_string_contains(text, "reward_kind_weights: tier 2 needs a weight above 0")
	assert_string_contains(text, "crit_chance must be between 0 and 1")
	assert_string_contains(text, "unknown terrain 'lava'")
	assert_string_contains(text, "grass must cost above 0")


func test_rules_reject_bad_starter_army_champions_and_cards():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH).duplicate()
	assert_eq(_joined(rules.validate()), "", "default rules are valid")
	rules.starter_army = {} as Dictionary[StringName, int]
	rules.starter_champions = [] as Array[StringName]
	rules.starter_cards = rules.starter_cards.slice(0, 9)
	var text := _joined(rules.validate())
	assert_string_contains(text, "starter_army must have 1 to army_max_stacks (7) stacks (got 0)")
	assert_string_contains(text, "starter_champions is empty")
	assert_string_contains(text, "starter_cards must list starter_card_count (10) cards (got 9)")
	rules.starter_army = {&"wolf": 0} as Dictionary[StringName, int]
	rules.starter_champions = [&"knight", &"knight"] as Array[StringName]
	text = _joined(rules.validate())
	assert_string_contains(text, "starter_army: wolf must have at least 1 creature (got 0)")
	assert_string_contains(text, "starter_champions: 'knight' is listed more than once")


# --- Units ------------------------------------------------------------------------------------
# UnitTypeData.validate() is tested field by field in test_stacks.gd.

func test_fixture_unit_loads_with_its_fields():
	var catalog := DataCatalog.new()
	assert_true(catalog.load_dir(FIXTURES + "/units", UnitTypeData), _joined(catalog.errors))
	assert_eq(catalog.size(), 1)
	var archer := catalog.get_by_id(&"fixture_archer") as UnitTypeData
	assert_not_null(archer)
	assert_eq(archer.display_name, "Fixture Archer")
	assert_eq(archer.kind, Ids.UNIT_KIND_CHAMPION)
	assert_eq([archer.hp, archer.atk, archer.get_resistance(Ids.DAMAGE_SLASH), archer.dmg_min, archer.dmg_max, archer.ini, archer.mov, archer.mag],
		[40, 12, 20, 6, 9, 11, 4, 2])
	assert_true(archer.is_ranged(), "attack_range 6 is ranged")
	assert_eq(archer.shots, 12)
	assert_eq([archer.damage_type, archer.element], [Ids.DAMAGE_PIERCING, Ids.DAMAGE_COLD])
	assert_eq(archer.get_resistance(Ids.DAMAGE_ENERGY), -50, "listed weakness")
	assert_eq(archer.get_resistance(Ids.DAMAGE_FIRE), 0, "unlisted type is neutral")
	assert_eq(archer.get_ability(&"fixture_war_chant").amount, 2)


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
	assert_eq(rally.duration_turns, 1)
	assert_eq(rally.allowed_arenas, [Ids.ARENA_OVERWORLD] as Array[StringName], "overworld-only card")


func test_each_starter_effect_shape_is_valid():
	# The six starter effects from ROADMAP section 2, written in this format.
	var atk_up := _valid_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALLY)
	var def_down := _valid_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ENEMY)
	def_down.stat = Ids.STAT_RESIST
	def_down.amount = -2
	var heal := _valid_card(Ids.EFFECT_HEAL, Ids.TARGET_ALLY)
	var fire := _valid_card(Ids.EFFECT_DAMAGE, Ids.TARGET_ENEMY)
	var mov_all := _valid_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALL_ALLIES)
	mov_all.stat = Ids.STAT_MOV
	mov_all.amount = 1
	mov_all.duration_turns = 1
	var draw := _valid_card(Ids.EFFECT_DRAW, Ids.TARGET_NONE)
	for card in [atk_up, def_down, heal, fire, mov_all, draw]:
		assert_eq(_joined(card.validate()), "", "%s -> %s should be valid" % [card.effect, card.target])


func test_card_validation_catches_each_problem():
	var wrong_target := _valid_card(Ids.EFFECT_HEAL, Ids.TARGET_ENEMY)
	assert_string_contains(_joined(wrong_target.validate()), "target 'enemy' is not allowed for effect heal")

	var bad_modify := _valid_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALLY)
	bad_modify.stat = &"luck"
	bad_modify.amount = 0
	bad_modify.duration_turns = -1
	var text := _joined(bad_modify.validate())
	assert_string_contains(text, "modify_stat needs stat")
	assert_string_contains(text, "modify_stat needs a non-zero amount")
	assert_string_contains(text, "duration_turns must not be negative")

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
	assert_false(catalog.load_dir(FIXTURES + "/cards", UnitTypeData), "a card is not a UnitTypeData")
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
	var content := Content.load_from(FIXTURES + "/missing_rules.tres", FIXTURES + "/cards")
	assert_false(content.is_valid())
	assert_string_contains(_joined(content.errors), "missing or not a RulesConfig")


func test_gear_loads_three_tiers_per_slot_and_bad_gear_is_refused():
	var gear := Content.load_default().gear
	assert_eq(gear.errors.size(), 0, _joined(gear.errors))
	var tiers: Dictionary[StringName, Array] = {}
	for item: GearData in gear.get_all():
		tiers.get_or_add(item.slot, []).append(item.tier)
	for slot in Ids.GEAR_SLOTS:
		tiers[slot].sort()
		assert_eq(tiers[slot], [1, 2, 3], "one item per tier for %s" % slot)
	var banner := GearData.new()
	banner.id = &"bad"
	banner.display_name = "Bad"
	banner.slot = Ids.GEAR_BANNER
	banner.bonuses = {Ids.STAT_HP: 5, Ids.STAT_ATK: 0}
	var problems := _joined(banner.validate())
	for text in ["exactly one stat", "'hp' is not one of", "atk must be above 0"]:
		assert_string_contains(problems, text)


# --- Small shared types -----------------------------------------------------------------------

func test_combat_action_constructors():
	var move := CombatAction.move(3, Vector2i(2, 1))
	assert_eq(move.to_dict(), {"type": CombatAction.MOVE, "unit_id": 3, "tile": Vector2i(2, 1), "target_id": -1})
	assert_false(move.ends_turn(), "moving leaves the action still to take")
	var attack := CombatAction.attack(3, 7)
	assert_eq(attack.target_id, 7)
	assert_false(attack.ends_turn(), "BattleState ends it when nothing is left to do")
	assert_true(CombatAction.end_turn(3).ends_turn())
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
