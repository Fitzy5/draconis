extends GutTest
## M5-T4: GameState new game and battle handoff. Battles are real CombatStates built from
## begin_encounter() and ended with tests/fixtures/force_battle.gd (forced victory or defeat), then
## written back with apply_combat_result() and checked field by field.

const ForceBattle := preload("res://tests/fixtures/force_battle.gd")
const SEED := 4242

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _new_game(seed_value: int = SEED) -> GameState:
	var game := GameState.new_game(_content, GameState.default_hero_ids(_content),
		GameState.default_starter_cards(_content), seed_value)
	assert_not_null(game, "new game builds")
	return game


func _first_group(game: GameState) -> int:
	var ids := game.overworld.objects.keys()
	ids.sort()
	for object_id: int in ids:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			return object_id
	return -1


## Starts the battle for a group; returns the started CombatState.
func _battle(game: GameState, object_id: int) -> CombatState:
	var setup := game.begin_encounter(object_id, game.get_enemy_group(object_id), _content)
	assert_not_null(setup, "encounter builds")
	var combat := CombatState.new()
	assert_true(combat.setup(setup), "battle sets up")
	combat.start()
	return combat


# --- new game ---

func test_new_game_has_party_cards_map_and_stamina() -> void:
	var game := _new_game()
	assert_eq(game.party.size(), _content.rules.max_party_size, "6 heroes")
	for i in game.party.size():
		assert_eq(game.party[i].unit_id, i + 1)
		assert_eq(game.party[i].current_hp, game.party[i].get_max_hp(), "full HP")
		assert_eq(game.party[i].side, Ids.SIDE_HERO)
	assert_eq(game.collection.size(), _content.rules.starter_card_count, "10 starter cards")
	assert_eq(game.collection.get_equipped_ids().size(), _content.rules.starter_card_count, "all equipped")
	assert_eq(game.overworld.party_tile, Vector2i(5, 34), "map's party start")
	assert_eq(game.overworld.stamina, _content.rules.stamina_per_day)
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_FOOD), 18, "map's start food")
	assert_gt(_first_group(game), 0, "map has enemy groups")
	assert_eq(game.location, GameState.Location.OVERWORLD)
	assert_true(game.pending_encounter.is_empty())
	assert_eq(game.rng.get_seed(), SEED)
	assert_false(game.is_party_wiped())


func test_starter_party_and_cards_come_from_rules_data() -> void:
	var heroes := GameState.default_hero_ids(_content)
	var cards := GameState.default_starter_cards(_content)
	assert_eq(heroes, _content.rules.starter_party)
	assert_eq(cards, _content.rules.starter_cards)
	assert_eq(heroes.size(), 6, "6-hero starter party")
	assert_eq(cards.size(), 10, "10 starter cards")
	for hero_id in heroes:
		assert_not_null(_content.heroes.get_by_id(hero_id), "starter hero %s exists" % hero_id)
	for card_id in cards:
		assert_not_null(_content.cards.get_by_id(card_id), "starter card %s exists" % card_id)
	var unique := {}
	for hero_id in heroes:
		unique[hero_id] = true
	assert_eq(unique.size(), 6, "six different heroes")
	heroes.append(&"dragon")
	assert_eq(_content.rules.starter_party.size(), 6, "callers get a copy, not the rules' own list")


func test_new_game_refuses_bad_input() -> void:
	var cards := GameState.default_starter_cards(_content)
	assert_null(GameState.new_game(_content, [&"dragon"] as Array[StringName], cards, 1))
	assert_push_error("unknown hero 'dragon'")
	assert_null(GameState.new_game(_content, [] as Array[StringName], cards, 1))
	assert_push_error("party must have 1 to 6 heroes")
	assert_null(GameState.new_game(_content, [&"knight"] as Array[StringName], [&"joker"] as Array[StringName], 1))
	assert_push_error("unknown card 'joker'")



## Content that failed to load (none, no errors listed, or several) is refused with a readable message,
## not a format-string script error (camilo's New Game log, 2026-12-18).
func test_new_game_refuses_content_that_did_not_load() -> void:
	var cards := GameState.default_starter_cards(_content)
	var heroes := GameState.default_hero_ids(_content)
	assert_null(GameState.new_game(null, heroes, cards, 1))
	assert_push_error("content did not load")
	var broken := Content.new()
	broken.errors.append("rules: missing")
	broken.errors.append("units: bad file")
	assert_null(GameState.new_game(broken, heroes, cards, 1))
	assert_push_error("content did not load: rules: missing; units: bad file")
	assert_engine_error_count(0, "no script error while reporting bad content")

# --- begin_encounter ---

func test_encounter_setup_carries_party_hp_cards_and_rng() -> void:
	var game := _new_game()
	game.party[0].take_damage(15)
	game.party[2].take_damage(game.party[2].current_hp) # down
	var group := _first_group(game)
	var setup := game.begin_encounter(group, game.get_enemy_group(group), _content)
	assert_eq(setup.arena, Ids.ARENA_OVERWORLD)
	assert_eq(setup.heroes.size(), 6)
	assert_eq(setup.enemies.size(), game.get_enemy_group(group).size())
	for i in setup.enemies.size():
		assert_eq(setup.enemies[i].id, game.get_enemy_group(group)[i], "enemies of that group, in order")
	assert_same(setup.rng, game.rng, "the game's Rng")
	assert_same(setup.collection, game.collection)
	assert_same(setup.rules, _content.rules)
	assert_eq(game.pending_encounter, {"source": GameState.SOURCE_OVERWORLD, "id": group})
	var combat := CombatState.new()
	assert_true(combat.setup(setup))
	assert_eq(combat.grid.width, 10, "overworld arena is 10 wide")
	assert_eq(combat.grid.height, 8, "and 8 deep")
	var hero := combat.units[1]
	assert_eq(hero.current_hp, game.party[0].current_hp, "current party HP goes into battle")
	assert_true(combat.units[3].is_down, "a down hero stays down")
	assert_eq(combat.units[3].grid_pos, CombatState.OFF_GRID)
	assert_not_null(combat.deck, "battle has the party's deck")
	assert_eq(combat.deck.draw_pile.size() + combat.deck.hand.size(), 10)


func test_encounter_refusals_change_nothing() -> void:
	var game := _new_game()
	var group := _first_group(game)
	assert_null(game.begin_encounter(999, [&"goblin"] as Array[StringName], _content))
	assert_push_error("not an enemy group")
	var town := -1
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_TOWN:
			town = object_id
	assert_null(game.begin_encounter(town, [&"goblin"] as Array[StringName], _content))
	assert_push_error("not an enemy group")
	assert_null(game.begin_encounter(group, [&"dragon"] as Array[StringName], _content))
	assert_push_error("unknown enemy 'dragon'")
	assert_null(game.begin_encounter(group, [] as Array[StringName], _content))
	assert_push_error("no enemies")
	assert_true(game.pending_encounter.is_empty(), "nothing recorded")
	assert_not_null(game.begin_encounter(group, game.get_enemy_group(group), _content))
	assert_null(game.begin_encounter(group, game.get_enemy_group(group), _content))
	assert_push_error("already pending")
	game.cancel_encounter()
	assert_true(game.pending_encounter.is_empty())
	for hero in game.party:
		hero.take_damage(hero.current_hp)
	assert_null(game.begin_encounter(group, game.get_enemy_group(group), _content))
	assert_push_error("party is wiped")


# --- the handoff with a forced victory ---

func test_forced_victory_writes_hp_gold_loot_and_removes_the_group() -> void:
	var game := _new_game()
	game.party[1].take_damage(5) # comes in hurt
	var group := _first_group(game)
	var group_tile: Vector2i = game.overworld.objects[group]["tile"]
	var enemies := game.get_enemy_group(group)
	var objects_before := game.overworld.objects.size()
	var gold_before := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var cards_before := game.collection.size()
	var party_tile := game.overworld.party_tile
	var combat := _battle(game, group)
	ForceBattle.win(combat, {1: 7, 4: 3})
	assert_eq(combat.phase, CombatState.Phase.VICTORY)
	var result := combat.get_result()

	var loot := game.apply_combat_result(result, _content)

	assert_not_null(loot)
	# hero HP carries over exactly
	for hero in game.party:
		assert_eq(hero.current_hp, result.hero_hp[hero.unit_id], "hero %d HP from the battle" % hero.unit_id)
	assert_eq(game.party[0].current_hp, game.party[0].get_max_hp() - 7)
	assert_eq(game.party[1].current_hp, game.party[1].get_max_hp() - 5, "came in hurt, stays hurt")
	assert_eq(game.party[3].current_hp, game.party[3].get_max_hp() - 3)
	# gold = the group's gold rewards
	var gold := 0
	for enemy_id in enemies:
		gold += (_content.enemies.get_by_id(enemy_id) as EnemyData).gold_reward
	assert_gt(gold, 0)
	assert_eq(loot.gold, gold)
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold_before + gold)
	# 1 to 2 random cards, in the collection and equipped
	assert_between(loot.card_ids.size(), _content.rules.loot_cards_min, _content.rules.loot_cards_max)
	assert_eq(game.collection.size(), cards_before + loot.card_ids.size())
	for i in loot.card_ids.size():
		assert_true((_content.cards.get_by_id(loot.card_ids[i]) as CardData).works_in_v1(), "no v2-only card in v1 loot")
		assert_eq(game.collection.get_card_id(loot.instance_ids[i]), loot.card_ids[i])
		assert_true(game.collection.is_equipped(loot.instance_ids[i]))
	# the group is gone, nothing else changed on the map, the party is where it was
	assert_false(game.overworld.objects.has(group))
	assert_eq(game.overworld.get_object_at(group_tile), -1)
	assert_eq(game.overworld.objects.size(), objects_before - 1)
	assert_eq(game.overworld.party_tile, party_tile)
	assert_true(game.pending_encounter.is_empty())
	assert_false(game.is_party_wiped())


func test_next_battle_starts_with_the_carried_hp_and_bigger_deck() -> void:
	var game := _new_game()
	var groups: Array[int] = []
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			groups.append(object_id)
	var first := _battle(game, groups[0])
	ForceBattle.win(first, {2: 9})
	var loot := game.apply_combat_result(first.get_result(), _content)
	var second := _battle(game, groups[1])
	assert_eq(second.units[2].current_hp, game.party[1].get_max_hp() - 9, "HP from the last battle")
	assert_eq(second.deck.draw_pile.size() + second.deck.hand.size(), 10 + loot.card_ids.size(), "loot in the deck")


func test_a_hero_down_after_victory_stays_down() -> void:
	var game := _new_game()
	var combat := _battle(game, _first_group(game))
	ForceBattle.win(combat, {5: 999})
	game.apply_combat_result(combat.get_result(), _content)
	assert_eq(game.party[4].current_hp, 0)
	assert_true(game.party[4].is_down)
	assert_false(game.is_party_wiped())


func test_loot_follows_the_seed() -> void:
	var cards: Array = []
	for attempt in 2:
		var game := _new_game(777)
		var combat := _battle(game, _first_group(game))
		ForceBattle.win(combat)
		cards.append(game.apply_combat_result(combat.get_result(), _content).card_ids)
	assert_eq(cards[0], cards[1], "same seed, same loot")


func test_loot_count_covers_min_and_max_over_seeds() -> void:
	var seen: Dictionary[int, bool] = {}
	for seed_value in range(1, 31):
		var game := _new_game(seed_value)
		var combat := _battle(game, _first_group(game))
		ForceBattle.win(combat)
		var loot := game.apply_combat_result(combat.get_result(), _content)
		seen[loot.card_ids.size()] = true
	assert_eq(seen.keys().size(), 2, "both 1 and 2 cards happen: %s" % [seen.keys()])


# --- defeat ---

func test_forced_defeat_wipes_the_party_and_keeps_the_group() -> void:
	var game := _new_game()
	var group := _first_group(game)
	var gold_before := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var combat := _battle(game, group)
	ForceBattle.lose(combat)
	assert_eq(combat.phase, CombatState.Phase.DEFEAT)
	var loot := game.apply_combat_result(combat.get_result(), _content)
	assert_eq(loot.gold, 0)
	assert_eq(loot.card_ids.size(), 0)
	assert_true(game.is_party_wiped())
	for hero in game.party:
		assert_eq(hero.current_hp, 0)
		assert_true(hero.is_down)
	assert_true(game.overworld.objects.has(group), "enemy group still there")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold_before)
	assert_eq(game.collection.size(), 10)
	assert_true(game.pending_encounter.is_empty())


func test_apply_without_pending_battle_changes_nothing() -> void:
	var game := _new_game()
	var combat := _battle(game, _first_group(game))
	ForceBattle.win(combat)
	game.cancel_encounter()
	assert_null(game.apply_combat_result(combat.get_result(), _content))
	assert_push_error("no battle is pending")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), 0)
	assert_eq(game.collection.size(), 10)


func test_is_party_wiped() -> void:
	var game := _new_game()
	for i in 5:
		game.party[i].take_damage(999)
	assert_false(game.is_party_wiped(), "one hero standing")
	game.party[5].take_damage(999)
	assert_true(game.is_party_wiped())
	assert_true(GameState.new().is_party_wiped(), "no party counts as wiped")
