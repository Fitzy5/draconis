extends GutTest
# M22-T1: the data of act 1 (ROADMAP 4d.3 to 4d.7): encounters, story moments, passives and army items. Acceptance:
#   - the real files load, with the plan's armies, stars, champions, factions, triggers, effects and bonuses;
#   - unknown units, champions, factions, stats, effects and tiers are refused.
# That the new state is saved is tested in test_save.gd.

## Id -> [stars, army, champions, faction] (4d.4).
const ENCOUNTERS: Dictionary[StringName, Array] = {
	&"wolves_at_the_farm": [1, {&"wolf": 16}, [], &""],
	&"goblin_toll": [1, {&"goblin": 38}, [], &""],
	&"chapel_bell": [2, {&"skeleton": 40}, [&"rogue"], &""],
	&"meadow_bear": [3, {&"cave_bear": 9, &"wolf": 12}, [], &""],
	&"uncles_stand": [2, {&"swordsman": 22, &"bowman": 24}, [&"knight"], &""],
	&"great_oak": [2, {&"cultist": 34, &"skeleton": 16}, [&"archer"], Ids.FACTION_FOREST_PEOPLE],
	&"griffin_nest": [3, {&"skirmisher": 30, &"bowman": 36}, [], &""],
	&"sisters_ferry": [2, {&"skirmisher": 26, &"cultist": 22}, [&"mage"], &""],
	&"stone_circle": [2, {&"cultist": 38, &"skeleton": 20}, [&"shaman"], Ids.FACTION_MARSH_PEOPLE],
	&"thing_in_the_reeds": [3, {&"hydra": 3, &"goblin": 40}, [], &""],
	&"buried_miners": [2, {&"goblin": 50, &"storm_shaman": 12}, [], Ids.FACTION_MINERS],
	&"old_captain": [2, {&"swordsman": 28, &"battle_mage": 16}, [], &""],
	&"dragons_doorstep": [3, {&"dragon": 2, &"goblin": 15}, [], &""],
	&"prison_wagon": [2, {&"swordsman": 30, &"bowman": 30}, [&"knight", &"mage"], &""],
	&"deserters": [3, {&"hydra": 2, &"skeleton": 40, &"battle_mage": 14}, [], &""],
}
## Trigger and trigger id of each story moment, in story order (4d.3).
const BEATS: Array[Array] = [
	[&"new_game", &""], [&"dungeon_cleared", &"dungeon_01"], [&"guard_beaten", &"g1"],
	[&"region_entered", &"old_forest"], [&"region_entered", &"river_marsh"], [&"region_entered", &"ash_mountains"],
	[&"region_entered", &"red_lands"], [&"guard_beaten", &"l4"], [&"castle_taken", &""],
]
## Id -> [rarity, max times, effects] (4d.6).
const PASSIVES: Dictionary[StringName, Array] = {
	&"war_band": [&"rare", 2, {&"hero_places": 1}],
	&"veteran_drill": [&"common", 1, {&"army_atk": 1}],
	&"thick_skin": [&"common", 1, {&"army_def": 1}],
	&"long_march": [&"common", 1, {&"stamina": 3}],
	&"quick_learner": [&"common", 1, {&"xp_pct": 15}],
	&"spoils_of_war": [&"common", 1, {&"gold_pct": 15}],
	&"field_medic": [&"common", 1, {&"recover_pct": 10}],
	&"healing_hands": [&"common", 1, {&"healing_pct": 20}],
	&"wide_front": [&"rare", 1, {&"stack_places": 1}],
	&"quick_mind": [&"rare", 1, {&"hand_size": 1}],
	&"deep_focus": [&"rare", 1, {&"start_energy": 1}],
	&"swift_heroes": [&"rare", 1, {&"hero_mov": 1, &"hero_ini": 1}],
}
## Id -> [tier, bonuses] (4d.7).
const ARMY_ITEMS: Dictionary[StringName, Array] = {
	&"sharpened_blades": [1, {&"atk": 2}], &"oak_shields": [1, {&"def": 2}],
	&"padded_coats": [1, {&"hp_pct": 15}], &"light_boots": [1, {&"mov": 1}],
	&"forged_weapons": [2, {&"atk": 4}], &"steel_shields": [2, {&"def": 4}],
	&"field_kits": [2, {&"hp_pct": 30}], &"war_drum": [2, {&"ini": 2}],
	&"long_bows": [2, {&"attack_range": 2, &"shots": 4}],
	&"dragonscale_coats": [3, {&"def": 5, &"hp_pct": 25}], &"runed_weapons": [3, {&"atk": 6, &"ini": 1}],
	&"wind_cloaks": [3, {&"ini": 3, &"mov": 2}],
}


func test_the_real_data_has_the_values_of_the_plan() -> void:
	var content := Content.load_default()
	assert_eq("\n".join(content.errors), "")

	assert_eq(content.encounters.size(), ENCOUNTERS.size())
	for id in ENCOUNTERS:
		var encounter := content.encounters.get_by_id(id) as EncounterData
		assert_eq([encounter.stars, Dictionary(encounter.army), Array(encounter.champions), encounter.faction],
			ENCOUNTERS[id], id)
	var wagon := content.encounters.get_by_id(&"prison_wagon") as EncounterData
	assert_string_contains(wagon.get_closing_text(&"knight"), "attack uphill")
	assert_string_contains(wagon.get_closing_text(&"mage"), "Uncle first")
	assert_string_contains(wagon.get_closing_text(), "A cousin climbs out")

	assert_eq(content.story.size(), BEATS.size())
	for beat: StoryBeatData in content.story.get_all():
		assert_eq([beat.trigger, beat.trigger_id], BEATS[beat.order - 1], beat.id)

	assert_eq(content.passives.size(), PASSIVES.size())
	for id in PASSIVES:
		var passive := content.passives.get_by_id(id) as PassiveData
		assert_eq([passive.rarity, passive.max_times, Dictionary(passive.effects)], PASSIVES[id], id)

	var items := content.gear.get_all().filter(func(item: GearData) -> bool: return item.is_army_item())
	assert_eq(items.size(), ARMY_ITEMS.size())
	for item: GearData in items:
		assert_eq([item.tier, Dictionary(item.bonuses)], ARMY_ITEMS[item.id], item.id)


func test_bad_data_is_refused() -> void:
	var content := Content.load_default()
	for case: Array in [
			[&"encounters", &"goblin_toll", {"stars": 4}, "stars must be 1 to 3"],
			[&"encounters", &"goblin_toll", {"faction": &"moon_people"}, "faction 'moon_people' is not one of"],
			[&"encounters", &"goblin_toll", {"army": {&"goblin": 0}}, "goblin must be at least 1"],
			[&"encounters", &"goblin_toll", {"champion_closing_texts": {&"mage": "Hello."}}, "'mage' is not one of its champions"],
			[&"story", &"the_gate", {"trigger": &"full_moon"}, "trigger 'full_moon' is not one of"],
			[&"story", &"into_the_forest", {"trigger_id": &"moon"}, "trigger_id 'moon' is not one of"],
			[&"passives", &"war_band", {"effects": {&"luck": 1}}, "'luck' is not one of"],
			[&"passives", &"war_band", {"rarity": &"uncommon"}, "rarity 'uncommon' is not one of"],
			[&"gear", &"long_bows", {"bonuses": {&"spell_power": 1}}, "'spell_power' is not one of"],
			[&"gear", &"long_bows", {"tier": 4}, "tier must be 1 to 3"]]:
		var bad := (content.get(case[0]) as DataCatalog).get_by_id(case[1]).duplicate(true)
		for field: String in case[2]:
			var value: Variant = case[2][field]
			if typeof(value) == TYPE_DICTIONARY:
				(bad.get(field) as Dictionary).assign(value)
			else:
				bad.set(field, value)
		assert_string_contains("; ".join(bad.call("validate")), case[3])

	# Units are checked by Content, which has the units catalog.
	var stranger := (content.encounters.get_by_id(&"goblin_toll") as EncounterData).duplicate(true) as EncounterData
	stranger.id = &"strangers"
	stranger.army = {&"joker": 2}
	stranger.champions = [&"wolf"]
	assert_true(content.encounters.add_resource(stranger, EncounterData))
	var problems := "; ".join(content.check_encounter_units())
	assert_string_contains(problems, "'joker' is not a creature")
	assert_string_contains(problems, "'wolf' is not a champion")
