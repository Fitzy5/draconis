extends GutTest
## M22-T2: encounter fights and what a won fight gives (ROADMAP 4d.4, 4d.5).

const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const SEED := 2202

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _new_game(seed_value: int = SEED) -> GameState:
	return GameState.new_game(_content, GameState.default_starter_cards(_content), seed_value)


## Puts an encounter on the map, next to the party.
func _place(game: GameState, encounter_id: StringName) -> int:
	for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var tile := game.overworld.get_party_tile() + step
		if game.overworld.is_passable(tile) and game.overworld.get_object_at(tile) == -1:
			return game.overworld.add_object(Ids.OBJECT_ENCOUNTER, tile, {"encounter_id": encounter_id})
	return -1


## Walks onto the encounter and wins it with the commander alone: by hand, or by auto combat.
func _win(game: GameState, object_id: int, auto := false) -> GameState.Loot:
	game.overworld.place_party(game.overworld.objects[object_id]["tile"])
	var setup := game.begin_battle(object_id, game.get_enemy_army(object_id, _content), [], _content)
	assert_not_null(setup, "the fight begins")
	var battle := BattleState.new()
	assert_true(battle.setup(setup))
	battle.start()
	if auto:
		for enemy in battle.get_stacks_on_side(Ids.SIDE_ENEMY):
			enemy.take_damage(enemy.get_total_hp() - 1) # one hurt creature left in each stack, so the commander wins
		assert_not_null(AutoCombat.resolve(battle), "auto combat settles it")
	else:
		ForceBattle.win(battle)
	return game.apply_battle_result(battle.get_result(), _content)


func _found(loot: GameState.Loot) -> Array:
	return [loot.card_ids, loot.gear_ids, loot.passive_ids]


func _count(loot: GameState.Loot) -> int:
	return loot.card_ids.size() + loot.gear_ids.size() + loot.passive_ids.size()


func test_an_encounter_is_fought_where_it_stands_and_pays_by_its_stars() -> void:
	# Encounter, by auto combat, things found, champion, faction.
	for case: Array in [[&"goblin_toll", true, 1, &"", &""], [&"great_oak", false, 1, &"archer", Ids.FACTION_FOREST_PEOPLE],
			[&"meadow_bear", false, 2, &"", &""]]:
		var game := _new_game()
		var id := _place(game, case[0])
		var before := SaveSystem.to_json(game)
		assert_null(game.begin_battle(id, game.get_enemy_army(id, _content), [], _content), "not from the tile beside it")
		assert_push_error("the party is not on encounter")
		assert_eq(SaveSystem.to_json(game), before, "a refusal changes nothing")
		var cards := game.collection.size()
		var loot := _win(game, id, case[1])
		assert_false(game.overworld.objects.has(id), "%s leaves the map" % case[0])
		assert_eq([loot.encounter_id, loot.champion_id, loot.faction], [case[0], case[3], case[4]])
		assert_eq(_count(loot), case[2], "things found at %s" % case[0])
		assert_eq(game.collection.size(), cards + loot.card_ids.size())
		for gear_id in loot.gear_ids:
			assert_true(game.commander.gear.has_item(gear_id))
		for passive_id in loot.passive_ids:
			assert_eq(game.commander.passives.count_of(passive_id), 1)
		assert_eq(loot.passive_ids.has(&"war_band"), case[0] == &"meadow_bear", "the first tough win gives War Band")
		if case[3] != &"":
			var champion := game.army.get_champion(case[3])
			assert_eq(champion.top_hp, champion.type.hp, "joins at full HP")
			assert_eq(game.progress.factions, [case[4]] as Array[StringName])


func test_a_won_encounter_frees_its_settlement() -> void:
	var game := _new_game()
	var world := game.overworld
	var waits_for := {}
	for id: int in world.objects:
		if world.objects[id].has("freed_by"):
			waits_for[world.objects[id]["freed_by"]] = id
	assert_eq(waits_for.size(), 3)
	for encounter_id: String in waits_for:
		assert_true(_content.encounters.has_id(StringName(encounter_id)), encounter_id)
	var village: int = waits_for["great_oak"]
	var freed_look: String = world.objects[village]["freed_look"]
	var id := _place(game, &"great_oak")
	var loaded := SaveSystem.from_json(SaveSystem.to_json(game), _content) # the settlement still waits after loading
	assert_true(loaded.ok, loaded.error)
	_win(loaded.state, id)
	var after := SaveSystem.from_json(SaveSystem.to_json(loaded.state), _content)
	assert_true(after.ok, after.error)
	assert_eq(after.state.overworld.objects[village]["landmark_id"], freed_look)
	assert_eq(after.state.overworld.count_held_settlements(), 2, "the others are still held")
	assert_ne(OverworldState.check_object_fields(Ids.OBJECT_LANDMARK,
		{"landmark_id": "village", "name": "A", "text": "B", "freed_by": "great_oak"}), "", "half a settlement is refused")


func test_rolls_follow_the_weights_of_each_tier() -> void:
	const ROLLS := 1500
	for tier in range(1, EncounterRewards.MAX_TIER + 1):
		var game := _new_game(tier)
		var kinds: Dictionary[StringName, int] = {Ids.REWARD_CARD: 0, Ids.REWARD_GEAR: 0, Ids.REWARD_PASSIVE: 0}
		var gear_tiers: Dictionary[int, int] = {1: 0, 2: 0, 3: 0}
		for i in ROLLS:
			game.commander.gear = GearState.new() # nothing runs out
			game.commander.passives = PassiveState.new()
			var loot := GameState.Loot.new()
			EncounterRewards.give(tier, game, _content, loot)
			if tier == _content.rules.tough_reward_tier:
				assert_eq(loot.passive_ids.pop_back(), &"war_band", "always one on top")
			kinds[Ids.REWARD_CARD] += loot.card_ids.size()
			kinds[Ids.REWARD_GEAR] += loot.gear_ids.size()
			kinds[Ids.REWARD_PASSIVE] += loot.passive_ids.size()
			for gear_id in loot.gear_ids:
				var item := _content.gear.get_by_id(gear_id) as GearData
				gear_tiers[item.tier] += 1
			for passive_id in loot.passive_ids:
				assert_eq((_content.passives.get_by_id(passive_id) as PassiveData).rarity, Ids.RARITY_COMMON)
		for kind in kinds:
			assert_almost_eq(100.0 * kinds[kind] / ROLLS, float(_content.rules.reward_kind_weights[tier][kind]), 5.0,
				"tier %d %s" % [tier, kind])
		for gear_tier in gear_tiers:
			assert_almost_eq(100.0 * gear_tiers[gear_tier] / kinds[Ids.REWARD_GEAR],
				float(_content.rules.reward_gear_tier_weights[tier][gear_tier]), 7.0, "tier %d gear %d" % [tier, gear_tier])


func test_empty_pools_fall_back() -> void:
	var game := _new_game()
	var tough: Array[StringName] = []
	for i in 13: # every passive once, War Band twice
		var loot := GameState.Loot.new()
		EncounterRewards.give_tough_passive(game, _content, loot)
		tough.append_array(loot.passive_ids)
	assert_eq([tough.size(), tough[0], tough.count(&"war_band")], [13, &"war_band", 2])
	for i in 13:
		var rarity := (_content.passives.get_by_id(tough[i]) as PassiveData).rarity
		assert_eq(rarity, Ids.RARITY_RARE if i < 6 else Ids.RARITY_COMMON, "rare ones first: %d" % i)

	# No passive left: equipment, one of each, a tier 1 fight taking tier 3 only when tiers 1 and 2 are empty.
	var tiers: Array[int] = []
	for i in 12:
		var loot := GameState.Loot.new()
		EncounterRewards._give_passive([], 1, game, _content, loot)
		assert_eq([loot.passive_ids.size(), loot.gear_ids.size(), loot.card_ids.size()], [0, 1, 0])
		tiers.append((_content.gear.get_by_id(loot.gear_ids[0]) as GearData).tier)
	assert_eq(game.commander.gear.owned.size(), 12, "all of the commander's items")
	assert_eq([tiers.count(3), tiers.find(3)], [4, 8], "the higher tier comes last")

	# No equipment left either: a card.
	var last := GameState.Loot.new()
	EncounterRewards.give_tough_passive(game, _content, last)
	assert_eq([last.passive_ids.size(), last.gear_ids.size(), last.card_ids.size()], [0, 0, 1])


func test_the_prison_wagon_brings_whoever_is_missing() -> void:
	for case: Array in [[[], &"knight"], [[&"knight"], &"mage"], [[&"mage"], &"knight"], [[&"knight", &"mage"], &""]]:
		var game := _new_game()
		for champion_id: StringName in case[0]:
			game.army.add_champion(_content.units.get_by_id(champion_id) as UnitTypeData)
		var champions := game.army.champions.size()
		var loot := _win(game, _place(game, &"prison_wagon"))
		assert_eq(loot.champion_id, case[1], "with %s in the army" % [case[0]])
		assert_eq(game.army.champions.size(), champions + (0 if case[1] == &"" else 1))
		assert_eq(_count(loot), 1, "the reward comes either way")


func test_a_save_before_the_fight_gives_the_same_reward() -> void:
	for encounter_id: StringName in [&"wolves_at_the_farm", &"stone_circle", &"deserters"]:
		var game := _new_game()
		var id := _place(game, encounter_id)
		var loaded := SaveSystem.from_json(SaveSystem.to_json(game), _content)
		assert_true(loaded.ok, loaded.error)
		assert_eq(_found(_win(loaded.state, id)), _found(_win(game, id)), String(encounter_id))
