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
	return [loot.offer_kind, loot.offer_item, loot.offer_xp, loot.offer_gold]


func test_an_encounter_is_fought_where_it_stands_and_pays_by_its_stars() -> void:
	# Encounter, by auto combat, champion, faction.
	for case: Array in [[&"goblin_toll", true, &"", &""], [&"great_oak", false, &"archer", Ids.FACTION_FOREST_PEOPLE],
			[&"meadow_bear", false, &"", &""]]:
		var game := _new_game()
		var id := _place(game, case[0])
		var before := SaveSystem.to_json(game)
		assert_null(game.begin_battle(id, game.get_enemy_army(id, _content), [], _content), "not from the tile beside it")
		assert_push_error("the party is not on encounter")
		assert_eq(SaveSystem.to_json(game), before, "a refusal changes nothing")
		var cards := game.collection.size()
		var loot := _win(game, id, case[1])
		assert_false(game.overworld.objects.has(id), "%s leaves the map" % case[0])
		assert_eq([loot.encounter_id, loot.champion_id, loot.faction], [case[0], case[2], case[3]])
		assert_true(Ids.REWARDS.has(loot.offer_kind), "a find at %s" % case[0])
		assert_gt(loot.offer_gold, 0)
		assert_eq(game.collection.size(), cards, "nothing before the choice")
		if case[2] != &"":
			var champion := game.army.get_champion(case[2])
			assert_eq(champion.top_hp, champion.type.hp, "joins at full HP")
			assert_eq(game.progress.factions, [case[3]] as Array[StringName])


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
		{"landmark_id": "village", "freed_by": "great_oak"}), "", "half a settlement is refused")


func test_rolls_follow_the_weights_of_each_tier() -> void:
	const ROLLS := 1500
	for tier in range(1, EncounterRewards.MAX_TIER + 1):
		var game := _new_game(tier)
		var kinds: Dictionary[StringName, int] = {Ids.REWARD_CARD: 0, Ids.REWARD_GEAR: 0, Ids.REWARD_XP: 0}
		var gear_tiers: Dictionary[int, int] = {1: 0, 2: 0, 3: 0}
		for i in ROLLS:
			var loot := GameState.Loot.new()
			loot.xp = 80
			EncounterRewards.roll_offer(tier, false, game, _content, loot)
			kinds[loot.offer_kind] += 1
			match loot.offer_kind:
				Ids.REWARD_GEAR:
					gear_tiers[loot.offer_item.tier] += 1
				Ids.REWARD_CARD:
					assert_true(game.commander.skills.can_use(loot.offer_item, _content.rules) or loot.offer_item.tier == 1)
				Ids.REWARD_XP:
					assert_eq(loot.offer_xp, roundi(80 * _content.rules.reward_xp_share))
		for kind in kinds:
			assert_almost_eq(100.0 * kinds[kind] / ROLLS, float(_content.rules.reward_kind_weights[tier][kind]), 5.0,
				"tier %d %s" % [tier, kind])
		for gear_tier in gear_tiers:
			assert_almost_eq(100.0 * gear_tiers[gear_tier] / kinds[Ids.REWARD_GEAR],
				float(_content.rules.reward_gear_tier_weights[tier][gear_tier]), 7.0, "tier %d gear %d" % [tier, gear_tier])


func test_the_player_takes_the_find_or_the_gold_never_both() -> void:
	for take_gold: bool in [true, false]:
		for seed_value in range(1, 13):
			var game := _new_game(seed_value)
			var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
			var cards := game.collection.size()
			var loot := _win(game, _place(game, &"goblin_toll"))
			var xp := game.commander.xp
			assert_false(SaveSystem.can_save(game), "not before the choice")
			assert_true(game.choose_loot(take_gold, _content))
			assert_false(game.choose_loot(not take_gold, _content), "only once")
			assert_true(SaveSystem.can_save(game))
			assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold + (loot.offer_gold if take_gold else 0))
			var items := game.army.gear_bag.size()
			var gained := {Ids.REWARD_CARD: game.collection.size() - cards, Ids.REWARD_GEAR: items,
				Ids.REWARD_XP: game.commander.xp - xp}
			for kind: StringName in gained:
				var expected := 0 if take_gold or kind != loot.offer_kind else maxi(1, loot.offer_xp)
				assert_eq(gained[kind], expected, "seed %d %s" % [seed_value, kind])


func test_every_event_on_the_map_has_a_harder_battle_than_the_groups_around_it() -> void:
	var game := _new_game()
	var world := game.overworld
	var groups: Dictionary[StringName, Array] = {}
	var events: Array[Dictionary] = []
	for id: int in world.objects:
		var entry: Dictionary = world.objects[id]
		var region := world.region_at(entry["tile"])
		match entry["type"]:
			Ids.OBJECT_ENEMY_GROUP:
				if not entry.has("guard"):
					groups.get_or_add(region, []).append(_power(game.get_enemy_army(id)))
			Ids.OBJECT_ENCOUNTER:
				events.append({"name": entry["encounter_id"], "region": region, "power": _power(game.get_enemy_army(id, _content))})
			Ids.OBJECT_DUNGEON_ENTRANCE:
				var layout := DungeonData.load_file(DungeonData.path_for(entry["dungeon_id"]))
				var powers := layout.encounters.map(func(fight: Dictionary) -> float: return _power(EnemyArmy.ids_from(fight)))
				events.append({"name": layout.id, "region": region, "power": powers.max()})
	assert_eq(events.size(), 31)
	for event in events:
		var around: Array = groups[event["region"]]
		around.sort()
		@warning_ignore("integer_division")
		assert_gt(event["power"], 1.3 * around[around.size() / 2], "%s is a harder battle" % event["name"])


func _power(enemy_ids: Array[StringName]) -> float:
	return PowerRating.stacks_power(GameState.make_enemy_stacks(enemy_ids, _content), _content.rules)


## Event field of a landmark -> what it gives, once (M32-T3). The place itself stays.
func test_a_landmark_gives_its_one_event_once() -> void:
	for event: Dictionary in [{"gold": 120}, {"item": 2}, {"units": {"bowman": 7}}, {"xp": 90}]:
		var game := _new_game()
		var world := game.overworld
		var tile := world.get_party_tile() + Vector2i.RIGHT
		var id := world.add_object(Ids.OBJECT_LANDMARK, tile, {"landmark_id": "farm"}.merged(event))
		assert_null(game.take_event(id, _content), "not from the tile beside it")
		world.place_party(tile)
		var before := [world.get_resource(Ids.RESOURCE_GOLD), game.army.gear_bag.size(), _count(game, &"bowman"), game.commander.xp]
		var loot := game.take_event(id, _content)
		assert_not_null(loot)
		var gained := [world.get_resource(Ids.RESOURCE_GOLD) - before[0], game.army.gear_bag.size() - before[1],
			_count(game, &"bowman") - before[2], game.commander.xp - before[3]]
		assert_eq(gained, [event.get("gold", 0), 1 if event.has("item") else 0, 7 if event.has("units") else 0, event.get("xp", 0)])
		assert_null(game.take_event(id, _content), "only once")
		assert_eq(world.objects[id], {"type": Ids.OBJECT_LANDMARK, "tile": tile, "landmark_id": "farm"})


func test_recruits_wait_while_the_army_is_full_or_the_enemy_holds_the_place() -> void:
	var game := _new_game()
	var tile := game.overworld.get_party_tile() + Vector2i.RIGHT
	var id := game.overworld.add_object(Ids.OBJECT_LANDMARK, tile,
		{"landmark_id": "a", "units": {"griffin": 2}, "freed_by": "great_oak", "freed_look": "b"})
	game.overworld.place_party(tile)
	assert_null(game.take_event(id, _content), "held")
	game.overworld.free_settlements(&"great_oak")
	var rules := _content.rules.duplicate() as RulesConfig
	for type_id: StringName in [&"wolf", &"goblin", &"skeleton", &"cultist", &"hydra", &"dragon", &"acolyte", &"cave_bear", &"battle_mage", &"storm_shaman"]:
		game.army.add_creatures(_content.units.get_by_id(type_id) as UnitTypeData, 1, rules)
	assert_eq(game.army.stacks.size(), rules.army_max_stacks)
	assert_null(game.take_event(id, _content), "full")
	game.army.remove_stack(game.army.stacks[0].get_deploy_id())
	assert_eq(game.take_event(id, _content).recruits, {&"griffin": 2} as Dictionary[StringName, int])


func _count(game: GameState, type_id: StringName) -> int:
	var stack := game.army.find_of_type(type_id)
	return stack.count if stack != null else 0


func test_the_prison_wagon_brings_whoever_is_missing() -> void:
	for case: Array in [[[], &"knight"], [[&"knight"], &"mage"], [[&"mage"], &"knight"], [[&"knight", &"mage"], &""]]:
		var game := _new_game()
		for champion_id: StringName in case[0]:
			game.army.add_champion(_content.units.get_by_id(champion_id) as UnitTypeData)
		var champions := game.army.champions.size()
		var loot := _win(game, _place(game, &"prison_wagon"))
		assert_eq(loot.champion_id, case[1], "with %s in the army" % [case[0]])
		assert_eq(game.army.champions.size(), champions + (0 if case[1] == &"" else 1))
		assert_true(Ids.REWARDS.has(loot.offer_kind), "the reward comes either way")


func test_a_save_before_the_fight_gives_the_same_reward() -> void:
	for encounter_id: StringName in [&"wolves_at_the_farm", &"stone_circle", &"deserters"]:
		var game := _new_game()
		var id := _place(game, encounter_id)
		var loaded := SaveSystem.from_json(SaveSystem.to_json(game), _content)
		assert_true(loaded.ok, loaded.error)
		assert_eq(_found(_win(loaded.state, id)), _found(_win(game, id)), String(encounter_id))
