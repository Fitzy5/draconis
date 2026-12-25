extends GutTest
## M5-T4, on the stack battle since M14-T1: a new game, and battles one after the other through GameState. The
## handoff itself (setup, write-back field by field, refusals) is in test_battle_handoff.gd.

const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const SEED := 4242

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _new_game(seed_value: int = SEED) -> GameState:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), seed_value)
	assert_not_null(game, "new game builds")
	return game


func _groups(game: GameState) -> Array[int]:
	var ids: Array[int] = []
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			ids.append(object_id)
	ids.sort()
	return ids


## Starts the battle against a group with the first stack and the Knight deployed.
func _battle(game: GameState, object_id: int) -> BattleState:
	var placements: Array[BattleState.Placement] = []
	for unit: StackState in [game.army.stacks[0], game.army.get_champion(&"cleric")]:
		var placement := BattleState.Placement.new()
		placement.source = unit
		placement.anchor = Vector2i(1, placements.size())
		placements.append(placement)
	var setup := game.begin_battle(object_id, game.get_enemy_army(object_id), placements, _content)
	assert_not_null(setup, "encounter builds")
	var battle := BattleState.new()
	assert_true(battle.setup(setup), "battle sets up")
	battle.start()
	return battle


func _win(game: GameState, object_id: int, cleric_damage: int = 0) -> GameState.Loot:
	var battle := _battle(game, object_id)
	battle.stacks[3].take_damage(cleric_damage)
	ForceBattle.win(battle)
	return game.apply_battle_result(battle.get_result(), _content)


# --- new game ---

func test_new_game_has_army_cards_map_and_stamina() -> void:
	var game := _new_game()
	assert_eq(game.army.stacks.size(), _content.rules.starter_army.size(), "the starter stacks")
	for champion in game.army.champions:
		assert_eq(champion.top_hp, champion.type.hp, "full HP")
		assert_eq(champion.side, Ids.SIDE_HERO)
	assert_eq(game.collection.size(), _content.rules.starter_card_count, "the starter cards")
	assert_eq(game.collection.get_equipped_ids().size(), _content.rules.starter_card_count, "all equipped")
	assert_eq(game.overworld.get_party_tile(), Vector2i(5, 34), "map's party start")
	assert_eq(game.overworld.stamina, 30.0, "4b.4.10: 20 + 10 on horseback, slowest stack MOV 4")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), 400, "map's start gold")
	assert_false(_groups(game).is_empty(), "map has enemy groups")
	assert_eq(game.location, GameState.Location.OVERWORLD)
	assert_true(game.pending_encounter.is_empty())
	assert_eq(game.rng.get_seed(), SEED)
	assert_false(game.is_defeated())


func test_starter_army_and_cards_come_from_rules_data() -> void:
	var game := _new_game()
	assert_eq(game.army.champions.map(func(champion: StackState) -> StringName: return champion.type.id),
		Array(_content.rules.starter_champions), "champions in the rules' order")
	assert_eq(game.commander.type.id, _content.rules.starter_commander)
	for stack in game.army.stacks:
		assert_eq(stack.count, _content.rules.starter_army[stack.type.id], String(stack.type.id))
	var cards := GameState.default_starter_cards(_content)
	assert_eq(cards, _content.rules.starter_cards)
	assert_eq(cards.size(), 20, "20 starter cards")
	for card_id in cards:
		assert_not_null(_content.cards.get_by_id(card_id), "starter card %s exists" % card_id)
	cards.append(&"joker")
	assert_eq(_content.rules.starter_cards.size(), 20, "callers get a copy, not the rules' own list")


func test_new_game_refuses_bad_input() -> void:
	assert_null(GameState.new_game(_content, [&"joker"] as Array[StringName], 1))
	assert_push_error("unknown card 'joker'")


## Content that failed to load (none, no errors listed, or several) is refused with a readable message,
## not a format-string script error (camilo's New Game log, 2026-12-18).
func test_new_game_refuses_content_that_did_not_load() -> void:
	var cards := GameState.default_starter_cards(_content)
	assert_null(GameState.new_game(null, cards, 1))
	assert_push_error("content did not load")
	var broken := Content.new()
	broken.errors.append("rules: missing")
	broken.errors.append("units: bad file")
	assert_null(GameState.new_game(broken, cards, 1))
	assert_push_error("content did not load: rules: missing; units: bad file")
	assert_engine_error_count(0, "no script error while reporting bad content")


# --- battles one after the other ---

func test_next_battle_starts_with_the_carried_hp_and_bigger_deck() -> void:
	var game := _new_game()
	var groups := _groups(game)
	var loot := _win(game, groups[0], 9)
	assert_eq(game.army.get_champion(&"cleric").top_hp, 81, "90 - 9")
	var second := _battle(game, groups[1])
	assert_eq(second.stacks[3].get_total_hp(), 81, "HP from the last battle")
	assert_eq(second.deck.total_cards(), 20 + loot.card_ids.size(), "loot in the deck")


func test_loot_follows_the_seed() -> void:
	var found: Array = []
	for attempt in 2:
		var game := _new_game(777)
		var loot := _win(game, _groups(game)[0])
		found.append([loot.card_ids, loot.gear_ids, loot.passive_ids])
	assert_eq(found[0], found[1], "same seed, same loot")


func test_a_group_gives_one_thing_of_any_kind_over_seeds() -> void:
	var seen: Dictionary[StringName, bool] = {}
	for seed_value in range(1, 31):
		var game := _new_game(seed_value)
		var loot := _win(game, _groups(game)[0])
		assert_eq(loot.card_ids.size() + loot.gear_ids.size() + loot.passive_ids.size(), 1, "seed %d" % seed_value)
		for kind: Array in [[Ids.REWARD_CARD, loot.card_ids], [Ids.REWARD_GEAR, loot.gear_ids],
				[Ids.REWARD_PASSIVE, loot.passive_ids]]:
			if not kind[1].is_empty():
				seen[kind[0]] = true
	assert_eq(seen.size(), 3, "cards, equipment and passives all happen: %s" % [seen.keys()])


func test_a_cancelled_battle_gives_nothing() -> void:
	var game := _new_game()
	var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var battle := _battle(game, _groups(game)[0])
	ForceBattle.win(battle)
	game.cancel_encounter()
	assert_null(game.apply_battle_result(battle.get_result(), _content))
	assert_push_error("no battle is pending")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold)
	assert_eq(game.collection.size(), 20)


func test_the_game_is_lost_when_the_commander_is_down() -> void:
	var game := _new_game()
	for champion in game.army.champions:
		champion.top_hp = 1
	game.commander.current_hp = 1
	assert_false(game.is_defeated(), "the commander stands")
	game.commander.current_hp = 0
	assert_true(game.is_defeated())
	assert_true(GameState.new().is_defeated(), "no commander counts as lost")
