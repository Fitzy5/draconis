extends GutTest
# M9-T5: the phase 2 unit roster in data/units (ROADMAP 4b.4.5, 4b.4.13, 4b.5).
# Each file is checked field by field against the roadmap tables, written out again below so a changed
# number in data fails here until the roadmap and this table agree.
# Not in the roadmap tables, so [PLACEHOLDER] values chosen in this task: weekly growth, resistances
# (copied from the v1 hero or enemy each unit comes from; Dragon resists fire) and the four converted
# enemies' stat blocks (tier 1, size 1, scaled from the v1 enemies to the size of a tier 1 creature).
# Creature lesser abilities (4b.5) were added in M10-T5; their numbers are checked in test_abilities_v2.gd.

const UNITS_DIR := "res://data/units"

const FIELDS := ["kind", "tier", "size", "hp", "atk", "dmg_min", "dmg_max", "ini", "mov",
	"attack_range", "shots", "damage_type", "element", "traits", "gold_cost", "weekly_growth", "mag", "abilities", "ai_profile"]

const C := Ids.UNIT_KIND_CREATURE
const H := Ids.UNIT_KIND_CHAMPION
const K := Ids.UNIT_KIND_COMMANDER
const E := Ids.UNIT_KIND_ENEMY_COMMANDER
const SLASH := Ids.DAMAGE_SLASH
const PIERCE := Ids.DAMAGE_PIERCING
const BLUNT := Ids.DAMAGE_BLUNT

# id: [kind, tier, size, hp, atk, dmg_min, dmg_max, ini, mov, rng, shots, damage type, element, traits,
#      gold, growth, mag, ability ids, ai_profile]
const ROSTER := {
	# 4b.5 unit roster (the 10 recruitable types).
	&"swordsman": [C, 1, 1, 12, 5, 2, 4, 8, 4, 1, 0, SLASH, &"", [], 40, 12, 0, [&"shield_wall_lesser"], &""],
	&"bowman": [C, 1, 1, 8, 6, 2, 3, 9, 4, 8, 10, PIERCE, &"", [], 50, 10, 0, [], &""],
	&"skirmisher": [C, 1, 1, 9, 6, 2, 4, 13, 6, 1, 0, PIERCE, &"", [], 45, 10, 0, [], &""],
	&"acolyte": [C, 2, 1, 14, 4, 2, 4, 8, 4, 1, 0, BLUNT, &"", [], 70, 6, 0, [&"prayer_lesser"], &""],
	&"battle_mage": [C, 2, 1, 10, 7, 4, 6, 9, 4, 6, 8, BLUNT, &"fire", [], 90, 5, 0, [&"ember"], &""],
	&"storm_shaman": [C, 2, 1, 12, 5, 3, 5, 10, 4, 6, 8, BLUNT, &"energy", [], 85, 5, 0, [&"static"], &""],
	&"cave_bear": [C, 3, 2, 45, 10, 8, 12, 7, 4, 1, 0, SLASH, &"", [], 250, 3, 0, [], &""],
	&"griffin": [C, 3, 2, 35, 11, 6, 10, 12, 7, 1, 0, SLASH, &"", [&"flying"], 300, 3, 0, [], &""],
	&"hydra": [C, 4, 3, 140, 15, 18, 26, 6, 3, 1, 0, PIERCE, &"", [&"multi_strike", &"no_retaliation"], 1200, 1, 0, [], &""],
	&"dragon": [C, 5, 3, 220, 20, 30, 45, 11, 8, 1, 0, SLASH, &"fire", [&"flying"], 2500, 1, 0, [&"fire_breath"], &""],
	# 4b.4.13 champions: count 1, never recruited, MAG replaces SP for their cards.
	&"knight": [H, 1, 1, 110, 12, 10, 14, 8, 4, 1, 0, SLASH, &"", [], 0, 0, 1, [&"shield_wall"], &""],
	&"archer": [H, 1, 1, 70, 13, 8, 12, 10, 4, 10, 16, PIERCE, &"", [], 0, 0, 1, [&"volley"], &""],
	&"mage": [H, 1, 1, 60, 8, 10, 14, 9, 4, 7, 12, BLUNT, &"fire", [], 0, 0, 4, [&"flame_burst"], &""],
	&"cleric": [H, 1, 1, 90, 8, 6, 10, 8, 4, 1, 0, BLUNT, &"", [], 0, 0, 3, [&"prayer"], &""],
	&"rogue": [H, 1, 1, 70, 14, 9, 13, 14, 6, 1, 0, PIERCE, &"", [], 0, 0, 1, [&"thrown_knife"], &""],
	&"shaman": [H, 1, 1, 75, 9, 8, 12, 10, 4, 7, 12, BLUNT, &"energy", [], 0, 0, 3, [&"call_lightning"], &""],
	# 4b.5 converted enemies: tier 1, size 1 [PLACEHOLDER numbers]; never sold at the base (growth 0).
	&"goblin": [C, 1, 1, 8, 5, 1, 3, 10, 4, 1, 0, SLASH, &"", [], 30, 0, 0, [], &"melee"],
	&"skeleton": [C, 1, 1, 11, 5, 2, 3, 7, 3, 1, 0, SLASH, &"", [], 40, 0, 0, [], &"melee"],
	&"wolf": [C, 1, 1, 9, 7, 3, 5, 12, 5, 1, 0, PIERCE, &"", [&"split"], 40, 0, 0, [], &"melee"],
	&"cultist": [C, 1, 1, 8, 4, 2, 3, 8, 3, 4, 8, BLUNT, &"fire", [], 45, 0, 0, [], &"ranged"],
	# 4k enemy commanders: count 1, never sold [PLACEHOLDER numbers]. Lord Corvane is the castle's boss (4c.5.1).
	&"goblin_chief": [E, 2, 1, 120, 7, 10, 16, 10, 5, 1, 0, SLASH, &"", [], 300, 0, 2,
		[&"weaken", &"battle_hymn"], &"melee"],
	&"bone_caller": [E, 3, 1, 150, 8, 12, 18, 8, 4, 6, 8, BLUNT, &"fire", [], 500, 0, 4,
		[&"greater_mend", &"dread"], &"ranged"],
	&"red_captain": [E, 3, 1, 220, 12, 18, 26, 9, 4, 1, 0, SLASH, &"", [], 700, 0, 4,
		[&"rain_of_arrows", &"shield_chant"], &"melee"],
	&"storm_caller": [E, 3, 1, 170, 10, 14, 22, 10, 4, 6, 8, BLUNT, &"energy", [], 700, 0, 4,
		[&"chain_lightning", &"slow"], &"ranged"],
	&"red_magister": [E, 4, 1, 200, 13, 20, 30, 9, 4, 6, 8, BLUNT, &"fire", [], 1000, 0, 8,
		[&"fire_bolt", &"sunder", &"dread"], &"ranged"],
	&"griffin_marshal": [E, 4, 1, 260, 15, 24, 34, 11, 6, 1, 0, SLASH, &"", [], 1000, 0, 5,
		[&"forced_march", &"battle_hymn", &"rain_of_arrows"], &"melee"],
	&"castle_lord": [E, 5, 2, 240, 20, 30, 45, 9, 4, 1, 0, SLASH, &"", [], 2000, 0, 10,
		[&"fire_bolt", &"dread", &"shield_chant"], &"melee"],
	# 4k minibosses, without the ranks of their classes (HeroClassData.raise).
	&"captain_harl": [E, 3, 1, 160, 9, 12, 18, 9, 4, 1, 0, SLASH, &"", [], 900, 0, 2, [], &"melee"],
	&"general_varga": [E, 4, 1, 180, 10, 14, 20, 9, 5, 1, 0, BLUNT, &"", [], 1300, 0, 3, [], &"melee"],
	&"chancellor_merrin": [E, 5, 1, 160, 9, 12, 18, 9, 4, 7, 10, BLUNT, &"fire", [], 1600, 0, 5, [], &"ranged"],
	# 4b.4.5 commander, level 1: SIZE 2 (mounted), HP 250, INI 9, MOV 5.
	# That is the Knight; the four after him are the other classes a player can pick for a new game [PLACEHOLDER numbers].
	&"commander": [K, 1, 2, 250, 4, 4, 8, 9, 5, 1, 0, SLASH, &"", [], 0, 0, 0, [], &""],
	&"commander_wizard": [K, 1, 2, 180, 2, 3, 6, 9, 5, 1, 0, BLUNT, &"", [], 0, 0, 2, [], &""],
	&"commander_cleric": [K, 1, 2, 220, 3, 4, 7, 8, 5, 1, 0, BLUNT, &"", [], 0, 0, 1, [], &""],
	&"commander_rogue": [K, 1, 2, 250, 8, 7, 11, 12, 6, 1, 0, PIERCE, &"", [], 0, 0, 0, [], &""],
	&"commander_ranger": [K, 1, 2, 200, 8, 8, 12, 10, 5, 8, 14, PIERCE, &"", [], 0, 0, 0, [], &""],
}

const RESISTANCES := {
	&"swordsman": {&"piercing": 15, &"slash": 55, &"blunt": -30, &"energy": -50},
	&"bowman": {&"piercing": 5, &"slash": -40, &"blunt": 5, &"cold": -50},
	&"skirmisher": {&"piercing": 10, &"slash": 10, &"blunt": 10, &"fire": -50},
	&"acolyte": {&"piercing": -30, &"slash": 10, &"blunt": 10, &"energy": 50},
	&"battle_mage": {&"piercing": -40, &"slash": -40, &"blunt": -40, &"cold": 50, &"fire": 50},
	&"storm_shaman": {&"piercing": 10, &"slash": 10, &"blunt": 10, &"earth": -50, &"fire": -50, &"energy": 50},
	&"cave_bear": {&"piercing": -25, &"slash": 20, &"blunt": 20, &"cold": 50},
	&"griffin": {&"piercing": -25, &"slash": 15, &"blunt": 15, &"earth": 50},
	&"hydra": {&"piercing": 30, &"slash": 30, &"blunt": 65, &"fire": -50},
	&"dragon": {&"piercing": 35, &"slash": 35, &"blunt": 35, &"cold": -50, &"fire": 50},
	&"knight": {&"piercing": 30, &"slash": 30, &"blunt": 30, &"energy": -50},
	&"archer": {&"piercing": 15, &"slash": 15, &"blunt": 15, &"cold": -50},
	&"mage": {&"piercing": -30, &"slash": -30, &"blunt": -30, &"cold": 50, &"fire": 50},
	&"cleric": {&"piercing": 20, &"slash": 20, &"blunt": 20, &"energy": 50},
	&"rogue": {&"piercing": 15, &"slash": 15, &"blunt": 15, &"fire": -50},
	&"shaman": {&"piercing": 15, &"slash": 15, &"blunt": 15, &"fire": -50, &"energy": 50},
	&"goblin": {&"piercing": 5, &"slash": 5, &"blunt": 5, &"fire": -50},
	&"skeleton": {&"piercing": 55, &"slash": 10, &"blunt": -30, &"cold": 50, &"fire": -50},
	&"wolf": {&"piercing": 5, &"slash": 5, &"blunt": 5, &"cold": 50, &"fire": -50},
	&"cultist": {&"piercing": 5, &"slash": 5, &"blunt": 5, &"fire": 50, &"energy": -50},
	&"goblin_chief": {&"piercing": 10, &"slash": 10, &"blunt": 10},
	&"bone_caller": {&"piercing": 15, &"slash": 15, &"blunt": 15, &"cold": 50, &"energy": -50},
	&"red_captain": {&"piercing": 25, &"slash": 25, &"blunt": 25},
	&"storm_caller": {&"piercing": 15, &"slash": 15, &"blunt": 15, &"energy": 50},
	&"red_magister": {&"piercing": 20, &"slash": 20, &"blunt": 20, &"cold": -50, &"fire": 50},
	&"griffin_marshal": {&"piercing": 25, &"slash": 25, &"blunt": 25},
	&"castle_lord": {&"piercing": 35, &"slash": 35, &"blunt": 35, &"fire": 50},
	&"captain_harl": {&"piercing": 15, &"slash": 15, &"blunt": 15},
	&"general_varga": {&"piercing": 20, &"slash": 20, &"blunt": 20, &"energy": -50},
	&"chancellor_merrin": {&"piercing": 15, &"slash": 15, &"blunt": 15, &"cold": -50, &"fire": 50},
	&"commander": {&"piercing": 10, &"slash": 10, &"blunt": 10},
	&"commander_wizard": {&"energy": 50},
	&"commander_cleric": {&"piercing": 10, &"slash": 10, &"blunt": 10, &"energy": 25},
	&"commander_rogue": {&"piercing": 15, &"slash": 15, &"blunt": 15},
	&"commander_ranger": {},
}

# 4j.1; the last five are enemy-only units, not in the roadmap [PLACEHOLDER].
const STEALTH := {
	&"rogue": 90, &"skirmisher": 70, &"archer": 45, &"bowman": 45, &"griffin": 45, &"cleric": 35, &"mage": 35,
	&"shaman": 35, &"acolyte": 35, &"swordsman": 30, &"commander": 30, &"battle_mage": 30, &"storm_shaman": 30,
	&"knight": 15, &"cave_bear": 20, &"hydra": 5, &"dragon": 5,
	&"goblin": 50, &"wolf": 60, &"skeleton": 25, &"cultist": 40, &"castle_lord": 10,
	&"goblin_chief": 40, &"bone_caller": 25, &"red_captain": 15, &"storm_caller": 25, &"red_magister": 25, &"griffin_marshal": 15,
	&"captain_harl": 30, &"general_varga": 10, &"chancellor_merrin": 25,
	&"commander_wizard": 35, &"commander_cleric": 35, &"commander_rogue": 70, &"commander_ranger": 45,
}

const DISPLAY_NAMES := {
	&"swordsman": "Swordsman", &"bowman": "Bowman", &"skirmisher": "Skirmisher", &"acolyte": "Acolyte",
	&"battle_mage": "Battle Mage", &"storm_shaman": "Storm Shaman", &"cave_bear": "Cave Bear",
	&"griffin": "Griffin", &"hydra": "Hydra", &"dragon": "Dragon", &"knight": "Bastian", &"archer": "Wren",
	&"mage": "Iria", &"cleric": "Odell", &"rogue": "Pim", &"shaman": "Oru", &"goblin": "Goblin",
	&"skeleton": "Skeleton", &"wolf": "Wolf", &"cultist": "Cultist", &"commander": "Jan", &"castle_lord": "Lord Corvane",
	&"goblin_chief": "Goblin Chief", &"bone_caller": "Bone Caller", &"red_captain": "Red Captain", &"storm_caller": "Storm Caller", &"red_magister": "Red Magister", &"griffin_marshal": "Griffin Marshal",
	&"captain_harl": "Captain Harl", &"general_varga": "General Varga", &"chancellor_merrin": "Chancellor Merrin",
	&"commander_wizard": "Jan", &"commander_cleric": "Jan", &"commander_rogue": "Jan", &"commander_ranger": "Jan",
}


func _catalog() -> DataCatalog:
	var catalog := DataCatalog.new()
	catalog.load_dir(UNITS_DIR, UnitTypeData)
	return catalog


func _ids_of_kind(catalog: DataCatalog, kind: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in catalog.get_ids():
		if (catalog.get_by_id(id) as UnitTypeData).kind == kind:
			ids.append(id)
	return ids


func test_every_unit_file_loads_with_no_errors():
	var catalog := _catalog()
	assert_eq(catalog.errors.size(), 0, "load errors: %s" % "; ".join(catalog.errors))
	assert_eq(catalog.size(), ROSTER.size(), "data/units should hold exactly the roster files")
	for id: StringName in ROSTER:
		assert_true(catalog.has_id(id), "data/units/%s.tres is missing" % id)


func test_roster_counts_by_kind():
	var catalog := _catalog()
	var creatures := _ids_of_kind(catalog, C)
	assert_eq(creatures.size(), 14, "10 roster types + 4 converted enemies")
	assert_eq(_ids_of_kind(catalog, E).size(), 10, "7 commanders and 3 minibosses")
	assert_eq(_ids_of_kind(catalog, H),
		[&"archer", &"cleric", &"knight", &"mage", &"rogue", &"shaman"] as Array[StringName])
	assert_eq(_ids_of_kind(catalog, K),
		[&"commander", &"commander_cleric", &"commander_ranger", &"commander_rogue", &"commander_wizard"] as Array[StringName])


func test_each_unit_matches_the_roadmap_numbers():
	var catalog := _catalog()
	for id: StringName in ROSTER:
		var unit := catalog.get_by_id(id) as UnitTypeData
		if unit == null:
			fail_test("%s did not load" % id)
			continue
		var expected: Array = ROSTER[id]
		for i in FIELDS.size():
			var field: String = FIELDS[i]
			var actual: Variant = unit.get(field)
			if field == "abilities":
				var ability_ids: Array = []
				for ability: AbilityData in unit.abilities:
					ability_ids.append(ability.id)
				actual = ability_ids
			elif field == "traits":
				actual = Array(unit.traits)
			assert_eq(actual, expected[i], "%s.%s" % [id, field])
		assert_eq(unit.display_name, DISPLAY_NAMES[id], "%s.display_name" % id)
		assert_eq(unit.stealth, STEALTH[id], "%s.stealth" % id)
		var resistances: Dictionary = RESISTANCES.get(id, {})
		assert_eq(unit.resistances.size(), resistances.size(), "%s: resistance count" % id)
		for damage_type: StringName in resistances:
			assert_eq(unit.get_resistance(damage_type), resistances[damage_type],
				"%s resistance to %s" % [id, damage_type])


func test_ranged_units_and_shots_follow_the_table():
	var catalog := _catalog()
	var ranged: Array[StringName] = []
	for id in catalog.get_ids():
		if (catalog.get_by_id(id) as UnitTypeData).is_ranged():
			ranged.append(id)
	assert_eq(ranged, [&"archer", &"battle_mage", &"bone_caller", &"bowman", &"chancellor_merrin", &"commander_ranger", &"cultist", &"mage", &"red_magister", &"shaman",
		&"storm_caller", &"storm_shaman"] as Array[StringName])


func test_commander_is_more_robust_than_any_creature():
	# 4b.4.5: "more than any single creature, a Dragon has 220".
	var catalog := _catalog()
	var commander := catalog.get_by_id(&"commander") as UnitTypeData
	for id in _ids_of_kind(catalog, C):
		assert_gt(commander.hp, (catalog.get_by_id(id) as UnitTypeData).hp, "commander HP above %s" % id)
	for id in _ids_of_kind(catalog, H):
		assert_gt(commander.hp, (catalog.get_by_id(id) as UnitTypeData).hp, "commander HP above %s" % id)


func test_default_rules_hold_the_starter_army_and_champions():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH)
	assert_eq(rules.starter_army, {&"swordsman": 10, &"bowman": 6} as Dictionary[StringName, int])
	assert_eq(rules.starter_champions, [&"cleric"] as Array[StringName])


func test_starter_army_builds_an_army():
	var content := Content.load_default()
	assert_true(content.is_valid(), "default content errors: %s" % "; ".join(content.errors))
	assert_eq(content.units.size(), ROSTER.size())
	var army := Army.new()
	for type_id: StringName in content.rules.starter_army:
		var definition := content.units.get_by_id(type_id) as UnitTypeData
		assert_true(army.add_creatures(definition, content.rules.starter_army[type_id], content.rules),
			"starter stack %s" % type_id)
	for type_id in content.rules.starter_champions:
		assert_true(army.add_champion(content.units.get_by_id(type_id) as UnitTypeData), "champion %s" % type_id)
	assert_eq(army.stacks.size(), 2, "one melee and one ranged stack")
	assert_eq(army.find_stack(&"swordsman").count, 10)
	assert_eq(army.find_stack(&"bowman").count, 6)
	assert_eq(army.champions.size(), 1)


func test_rules_reject_a_bad_starter_army():
	var rules: RulesConfig = load(Content.DEFAULT_RULES_PATH).duplicate()
	rules.starter_army = {&"swordsman": 0} as Dictionary[StringName, int]
	rules.starter_champions = [&"knight", &"knight"] as Array[StringName]
	var text := "\n".join(rules.validate())
	assert_string_contains(text, "starter_army: swordsman must have at least 1 creature (got 0)")
	assert_string_contains(text, "starter_champions: 'knight' is listed more than once")
	rules.starter_army = {} as Dictionary[StringName, int]
	rules.starter_champions = [] as Array[StringName]
	text = "\n".join(rules.validate())
	assert_string_contains(text, "starter_army must have 1 to army_max_stacks (7) stacks (got 0)")
	assert_string_contains(text, "starter_champions is empty")


func test_content_rejects_starter_ids_of_the_wrong_kind():
	var content := Content.load_default()
	content.rules = content.rules.duplicate()
	content.rules.starter_army = {&"knight": 5, &"nobody": 3} as Dictionary[StringName, int]
	content.rules.starter_champions = [&"swordsman", &"commander"] as Array[StringName]
	var text := "\n".join(content.check_starter_units())
	assert_string_contains(text, "starter_army: 'knight' is not a creature in the units catalog")
	assert_string_contains(text, "starter_army: 'nobody' is not a creature in the units catalog")
	assert_string_contains(text, "starter_champions: 'swordsman' is not a champion in the units catalog")
	assert_string_contains(text, "starter_champions: 'commander' is not a champion in the units catalog")
	assert_eq(Content.load_default().check_starter_units().size(), 0)
