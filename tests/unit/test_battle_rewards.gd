extends GutTest
## M4-T5: BattleRewards (what the result screen shows) and QuickBattle (the demo and sandbox battles).
## Gold and XP per enemy are the [PLACEHOLDER] numbers from ROADMAP section 2 / data/enemies/*.tres:
## Goblin 5 gold 10 XP, Skeleton 6 / 12, Wolf 4 / 8, Cultist 8 / 15.

const XP := {&"goblin": 10, &"skeleton": 12, &"wolf": 8, &"cultist": 15}

var _content: Content


func before_all() -> void:
	_content = Content.load_default()


func _enemy(enemy_id: StringName) -> EnemyData:
	return _content.enemies.get_by_id(enemy_id) as EnemyData


func _result(outcome: StringName, defeated: Array[StringName], hero_hp: Dictionary[int, int], rounds: int) -> CombatState.Result:
	var result := CombatState.Result.new()
	result.outcome = outcome
	for enemy_id in defeated:
		result.defeated_enemies.append(_enemy(enemy_id))
	result.hero_hp = hero_hp
	result.rounds = rounds
	return result


func test_every_enemy_has_the_section_2_xp():
	for enemy_id: StringName in XP:
		assert_eq(_enemy(enemy_id).xp_reward, XP[enemy_id], "%s XP" % enemy_id)


func test_negative_xp_is_invalid():
	var enemy := _enemy(&"goblin").duplicate(true) as EnemyData
	assert_eq(" | ".join(enemy.validate()), "")
	enemy.xp_reward = -1
	assert_string_contains(" | ".join(enemy.validate()), "xp_reward must not be negative")


func test_victory_adds_up_gold_and_xp_of_every_defeated_enemy():
	var rewards := BattleRewards.from_result(_result(Ids.SIDE_HERO,
		[&"goblin", &"wolf", &"cultist", &"goblin"], {1: 30, 2: 0, 3: 12}, 4))
	assert_true(rewards.won)
	assert_eq(rewards.gold, 5 + 4 + 8 + 5)
	assert_eq(rewards.xp, 10 + 8 + 15 + 10)
	assert_eq(rewards.enemies_defeated, 4)
	assert_eq(rewards.heroes_standing, 2, "the hero at 0 HP is not standing")
	assert_eq(rewards.heroes_total, 3)
	assert_eq(rewards.rounds, 4)


func test_defeat_gives_nothing_even_for_enemies_that_went_down():
	var rewards := BattleRewards.from_result(_result(Ids.SIDE_ENEMY, [&"skeleton"], {1: 0, 2: 0}, 6))
	assert_false(rewards.won)
	assert_eq(rewards.gold, 0)
	assert_eq(rewards.xp, 0)
	assert_eq(rewards.enemies_defeated, 1)
	assert_eq(rewards.heroes_standing, 0)
	assert_eq(rewards.rounds, 6)


func test_rewards_from_a_real_finished_battle():
	var battle := QuickBattle.new()
	battle.hero_ids = [&"knight"]
	battle.enemy_ids = [&"skeleton", &"cultist"]
	var state := battle.build(_content)
	assert_not_null(state)
	assert_true(state.start().ok)
	for unit_id: int in state.units:
		if not state.units[unit_id].is_hero():
			state.units[unit_id].take_damage(999)
	# Victory is checked when a turn ends: end turns until it is noticed.
	for i in 10:
		if state.is_over():
			break
		state.apply_action(CombatAction.wait(state.active_unit_id))
	assert_eq(state.phase, CombatState.Phase.VICTORY)
	var rewards := BattleRewards.from_result(state.get_result())
	assert_eq(rewards.gold, 6 + 8)
	assert_eq(rewards.xp, 12 + 15)
	assert_eq(rewards.heroes_standing, 1)


func test_null_result_reports_an_error():
	assert_null(BattleRewards.from_result(null))
	assert_push_error("no result")



func test_quick_battle_reports_content_that_did_not_load():
	var battle := QuickBattle.new()
	assert_null(battle.build(null))
	assert_eq(battle.errors, PackedStringArray(["content did not load: no content"]))
	var broken := Content.new()
	broken.errors.append("rules: missing")
	broken.errors.append("units: bad file")
	assert_null(battle.build(broken))
	assert_eq(battle.errors, PackedStringArray(["content did not load: rules: missing; units: bad file"]))
	assert_engine_error_count(0, "no script error while reporting bad content")

func test_quick_battle_builds_the_asked_battle():
	var battle := QuickBattle.new()
	battle.arena = Ids.ARENA_DUNGEON
	battle.hero_ids = [&"rogue", &"shaman"]
	battle.enemy_ids = [&"wolf", &"wolf", &"cultist"]
	battle.blocked_tiles = [Vector2i(2, 2), Vector2i(8, 6)] # (8, 6) is outside the 6 x 5 dungeon
	battle.rng_seed = 42
	battle.card_copies = 1
	var state := battle.build(_content)
	assert_not_null(state, "built: %s" % [battle.errors])
	assert_eq(state.arena, Ids.ARENA_DUNGEON)
	assert_eq(Vector2i(state.grid.width, state.grid.height), _content.rules.combat_grid_dungeon)
	assert_true(state.grid.is_blocked(Vector2i(2, 2)), "the wall inside the grid is kept")
	assert_eq(state.units[1].data.id, &"rogue", "heroes get ids 1, 2... in list order")
	assert_eq(state.units[2].data.id, &"shaman")
	assert_eq(state.get_units_on_side(Ids.SIDE_ENEMY).size(), 3)
	assert_not_null(state.deck, "card_copies above 0 gives a deck")
	var v1_cards := _content.cards.get_all().filter(func(card: CardData) -> bool: return card.works_in_v1())
	assert_eq(state.deck.size(), v1_cards.size(), "one copy of every card the v1 battle can play")
	assert_eq(state.phase, CombatState.Phase.SETUP, "set up, not started")


func test_quick_battle_hero_hp_percent_and_no_cards():
	var battle := QuickBattle.new()
	battle.hero_ids = [&"knight", &"mage"]
	battle.enemy_ids = [&"goblin"]
	battle.hero_hp_percent = 50
	var state := battle.build(_content)
	assert_eq(state.units[1].current_hp, 20, "Knight 40 HP at 50%")
	assert_eq(state.units[2].current_hp, 11, "Mage 22 HP at 50%")
	assert_null(state.deck, "no cards asked, no deck")
	battle.hero_hp_percent = 1
	state = battle.build(_content)
	assert_eq(state.units[1].current_hp, 1, "never below 1 HP")
	assert_false(state.units[1].is_down)


func test_quick_battle_same_seed_same_battle():
	var battle := QuickBattle.new()
	battle.hero_ids = [&"knight", &"archer", &"mage"]
	battle.enemy_ids = [&"goblin", &"cultist"]
	battle.card_copies = 2
	battle.rng_seed = 9
	var first := battle.build(_content)
	var second := battle.build(_content)
	first.start()
	second.start()
	assert_eq(first.event_log, second.event_log, "same seed, same start")
	assert_eq(first.deck.hand, second.deck.hand)


func test_quick_battle_refuses_bad_ids():
	var battle := QuickBattle.new()
	battle.hero_ids = [&"knight", &"dragon_lord"]
	battle.enemy_ids = [&"goblin", &"bandit"]
	assert_null(battle.build(_content))
	assert_true(" ".join(battle.errors).contains("unknown hero 'dragon_lord'"), str(battle.errors))
	assert_true(" ".join(battle.errors).contains("unknown enemy 'bandit'"), str(battle.errors))
	battle.hero_ids = []
	battle.enemy_ids = [&"goblin"]
	assert_null(battle.build(_content))
	assert_eq(battle.errors, PackedStringArray(["no hero"]))
	battle.hero_ids = [&"knight"]
	battle.arena = &"moon"
	assert_null(battle.build(_content))
	assert_eq(battle.errors, PackedStringArray(["unknown arena 'moon'"]))
