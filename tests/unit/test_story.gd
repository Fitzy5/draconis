extends GutTest
## M22-T4: what the friendly factions send to the battle for the city, and when the story moments are due (ROADMAP 4d.3).

const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const SEED := 2204

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


## A new game that can start the final battle.
func _game_at_the_city(factions: Array[StringName]) -> GameState:
	var game := _new_game()
	for object_id: int in game.overworld.objects.keys():
		if game.overworld.objects[object_id].has("stretch"):
			game.overworld.remove_object(object_id)
	for faction in factions:
		assert_true(game.progress.add_faction(faction))
	return game


func _new_game() -> GameState:
	return GameState.new_game(_content, GameState.default_starter_cards(_content), SEED)


func _object(game: GameState, key: String, value: Variant) -> int:
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id].get(key) == value:
			return object_id
	return -1


## The whole army and every ally on the field, one unit per row.
func _deploy_all(game: GameState, source_id: int) -> Deployment:
	var layout := Deployment.create(Ids.ARENA_OVERWORLD, game.army, game.commander,
		GameState.make_enemy_stacks(game.get_enemy_army(source_id), _content), _content.rules,
		game.get_allies(source_id, _content))
	var row := 0
	for unit in layout.get_units():
		assert_eq(layout.place(unit, Vector2i(2, row)), "", "%s has a place" % unit.get_deploy_id())
		row += 1
	return layout


func _begin(game: GameState, source_id: int, layout: Deployment) -> BattleState:
	var battle := BattleState.new()
	assert_true(battle.setup(game.begin_battle(source_id, game.get_enemy_army(source_id), layout.get_placements(),
		_content, layout.commander_anchor)))
	battle.start()
	return battle


func test_each_friend_sends_a_stack_to_the_final_battle_only() -> void:
	var odds: Array[float] = []
	var own_power: Array[float] = []
	for factions: Array[StringName] in [[] as Array[StringName], [Ids.FACTION_MARSH_PEOPLE] as Array[StringName],
			Ids.FACTIONS]:
		var game := _game_at_the_city(factions)
		var city := _object(game, "type", Ids.OBJECT_RED_CASTLE)
		var guard := _object(game, "guard", "g2")
		assert_eq(game.get_allies(guard, _content).size(), 0, "nobody comes to another fight")
		var allies := game.get_allies(city, _content)
		assert_eq(allies.map(func(ally: StackState) -> StringName: return ally.faction), Array(factions))

		# Every place of the army is taken, and the allies still fit.
		for type_id: StringName in [&"goblin", &"wolf", &"skeleton"]:
			game.army.add_creatures(_content.units.get_by_id(type_id) as UnitTypeData, 2, _content.rules)
		var layout := _deploy_all(game, city)
		assert_eq([layout.get_deployed_stacks(), layout.get_deployed_heroes(), layout.get_deployed_allies()],
			[layout.get_stack_places(), layout.get_hero_places(), factions.size()])
		if not factions.is_empty():
			assert_null(game.begin_battle(guard, [&"goblin"] as Array[StringName], layout.get_placements(), _content))
			assert_push_error("not in the army")

		var battle := _begin(game, city, layout)
		for ally in allies:
			var sent := battle.stacks.values().filter(func(unit: StackState) -> bool: return unit.faction == ally.faction)
			assert_eq(sent.size(), 1)
			assert_eq([sent[0].side, sent[0].count], [Ids.SIDE_HERO, _content.rules.faction_allies[ally.faction]["count"]])
			assert_true(battle.timeline.has_unit(sent[0].unit_id), "it gets turns")
		odds.append(AutoCombat.preview(battle))
		own_power.append(PowerRating.army_power(game.army, game.commander, 1.0, game.collection.get_slot_counts(),
			_content.rules, Ids.ARENA_OVERWORLD, allies))

		var types := game.army.stacks.map(func(stack: StackState) -> StringName: return stack.type.id)
		ForceBattle.win(battle)
		assert_not_null(game.apply_battle_result(battle.get_result(), _content))
		assert_eq(game.army.stacks.map(func(stack: StackState) -> StringName: return stack.type.id), types,
			"no ally stays")
		assert_true(game.progress.won)
	assert_true(odds[0] < odds[1] and odds[1] < odds[2], "allies count in the odds: %s" % [odds])
	assert_true(own_power[0] < own_power[1] and own_power[1] < own_power[2], "and in the threat label: %s" % [own_power])


func test_an_ally_and_an_army_stack_of_the_same_type_stay_apart() -> void:
	var game := _game_at_the_city([Ids.FACTION_MINERS] as Array[StringName])
	var armor := _content.upgrades.get_by_id(&"armor") as UpgradePathData
	game.commander.upgrades.set_level(&"swordsman", armor, 2)
	var own := game.army.find_stack(&"swordsman")
	var own_count := own.count
	var city := _object(game, "type", Ids.OBJECT_RED_CASTLE)
	var battle := _begin(game, city, _deploy_all(game, city))
	var ours: StackState = null
	var ally: StackState = null
	for unit: StackState in battle.get_stacks_on_side(Ids.SIDE_HERO):
		if unit.type.id == &"swordsman":
			if unit.faction == &"":
				ours = unit
			else:
				ally = unit
	assert_eq([ours.count, ally.count], [own_count, _content.rules.faction_allies[Ids.FACTION_MINERS]["count"]])
	assert_ne(ours.type.get_resistance(Ids.DAMAGE_SLASH) * 1000 + ours.type.hp, ally.type.get_resistance(Ids.DAMAGE_SLASH) * 1000 + ally.type.hp, "the upgrade is on our stack only")

	battle.deal_damage(ally, (ally.count - 1) * ally.type.hp) # one miner is left, and we lose three
	battle.deal_damage(ours, 3 * ours.type.hp)
	ForceBattle.win(battle)
	var result := battle.get_result()
	assert_eq(result.counts_left[&"swordsman"], own_count - 3)
	assert_not_null(game.apply_battle_result(result, _content))
	assert_eq(own.count, own_count - 3)
	assert_eq(game.commander.upgrades.get_level(&"swordsman", armor), 2, "still there")


func test_story_moments_are_due_once_in_order_and_over_a_save() -> void:
	var game := _new_game()
	for beat_id: StringName in [&"night_of_red_banners", &"in_hiding", &"the_company"]:
		assert_eq(_show_next(game), beat_id)
	assert_eq(_show_next(game), &"", "nothing else yet")

	# Three at once: the last one happened first.
	game.overworld.remove_object(_object(game, "guard", "g1"))
	game.progress.mark_dungeon_cleared(&"dungeon_01")
	game = _reload(game)
	assert_eq(_show_next(game), &"the_company_chooses")
	game = _reload(game)
	assert_eq(_show_next(game), &"two_roads")
	assert_eq(_show_next(game), &"the_old_oath")
	assert_eq(_show_next(game), &"")

	# The party walks through a region without stopping in it, and saves before the moment is shown.
	var world := game.overworld
	world.clear_objects()
	var road := _road_tiles(world)
	var from: Vector2i = road.filter(func(tile: Vector2i) -> bool: return world.region_at(tile) == &"old_forest").back()
	var to: Vector2i = road.filter(func(tile: Vector2i) -> bool: return world.region_at(tile) == &"red_lands").front()
	assert_true(world.place_party(from))
	world.stamina = 1000.0
	assert_true(world.move_party_to(OverworldState.tile_centre(to)).ok)
	assert_eq(world.region_at(world.get_party_tile()), &"red_lands")
	game = _reload(game)
	var shown: Array[StringName] = []
	for i in 5:
		shown.append(_show_next(game))
	assert_eq(shown, [&"into_the_forest", &"under_the_smoke", &"fires_behind_the_hill", &"the_generals_letters", &"the_gate"]
		as Array[StringName], "each once, in story order; the marsh was never entered")

	# The city's fall is for the victory screen.
	var ending := _content.story.get_by_id(&"the_city_retaken") as StoryBeatData
	assert_false(StoryBeats.is_due(ending, game))
	game.progress.won = true
	assert_true(StoryBeats.is_due(ending, game))
	assert_eq(_show_next(game), &"")


## Shows the next moment as the story panel does. Its id, or empty when none is due.
func _show_next(game: GameState) -> StringName:
	var beat := StoryBeats.next_due(game, _content)
	if beat == null:
		return &""
	assert_true(game.progress.mark_beat_seen(beat.id))
	return beat.id


func _reload(game: GameState) -> GameState:
	var result := SaveSystem.from_json(SaveSystem.to_json(game), _content)
	assert_true(result.ok, result.error)
	return result.state


## Every road tile of the map, west to east.
func _road_tiles(world: OverworldState) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for tile: Vector2i in world.terrain:
		if world.terrain[tile] == Ids.TERRAIN_ROAD:
			tiles.append(tile)
	tiles.sort()
	return tiles
