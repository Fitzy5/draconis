extends GutTest
## The commander's hidden skill tree (ROADMAP 4e): what a level-up may offer, what learning does, what the abilities change
## in a battle, and the save.

const SWORDS := &"swordsman"

var _content: Content


func before_all() -> void:
	_content = Content.load_default()
	assert_true(_content.is_valid(), "\n".join(_content.errors))


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


func _new_game() -> GameState:
	var map := OverworldMapData.load_file(OverworldMapData.path_for(&"overworld_03"))
	return GameState.new_game(_content, GameState.default_starter_cards(_content), 5, map)


func _skill(id: StringName) -> SkillData:
	return _content.skills.get_by_id(id) as SkillData


func _card(id: StringName) -> CardData:
	return _content.cards.get_by_id(id) as CardData


## Whole games of level-ups, always taking an ability of `path` when there is one, else the first entry.
func test_offers_hold_one_open_ability_per_path_and_picks_open_the_next_ones() -> void:
	for path in SkillData.PATHS:
		for seed_value in 15:
			var game := _new_game()
			var rng := _rng(seed_value)
			while game.commander.level < 12:
				var level := game.commander.level + 1
				var before := game.commander.skills.learned.duplicate()
				HeroProgression.add_xp(game.commander,
					HeroProgression.xp_for_level(level, _content.rules) - game.commander.xp,
					_content.cards, rng, _content.rules, _content.skills)
				var offer := game.commander.get_offer()
				assert_eq(offer.size(), 3)
				var offered := offer.filter(func(id: StringName) -> bool: return _content.skills.has_id(id))
				var paths := offered.map(func(id: StringName) -> StringName: return _skill(id).path)
				for each in SkillData.PATHS:
					var open := _content.skills.get_all().filter(func(skill: SkillData) -> bool:
						return skill.path == each and not before.has(skill) and skill.min_level <= level \
							and (skill.requires.is_empty() or before.any(func(known: SkillData) -> bool:
								return skill.requires.has(known.id))))
					assert_eq(paths.count(each), mini(1, open.size()), "level %d, path %s" % [level, each])
					for id: StringName in offered:
						if _skill(id).path == each:
							assert_has(open, _skill(id), "%s is open" % id)
				var pick: StringName = offer[0]
				for id: StringName in offered:
					if _skill(id).path == path:
						pick = id
				assert_true(game.choose_offer(pick, _content))
			var own := game.commander.skills.learned.filter(func(skill: SkillData) -> bool: return skill.path == path)
			assert_gt(own.size(), 8, "following one path to level 12 learns all of it")


func test_an_ability_waiting_in_an_offer_is_not_offered_twice_and_gives_its_spell() -> void:
	for seed_value in 30:
		var game := _new_game()
		HeroProgression.add_xp(game.commander, HeroProgression.xp_for_level(4, _content.rules), _content.cards,
			_rng(seed_value), _content.rules, _content.skills)
		var seen: Array[StringName] = []
		for offer: Array in game.commander.pending_offers:
			for id: StringName in offer:
				if _content.skills.has_id(id):
					assert_does_not_have(seen, id)
					seen.append(id)
	var game := _new_game()
	game.commander.pending_offers = [[&"first_spark", &"mend"] as Array[StringName]]
	assert_true(game.choose_offer(&"first_spark", _content))
	assert_true(game.commander.skills.has_skill(&"first_spark"))
	assert_eq(game.collection.count_of(&"fire_bolt"), 2, "a switched-off spell comes back through the tree")
	assert_true(game.commander.pending_offers.is_empty())


func test_abilities_change_only_the_cards_of_their_group() -> void:
	var skills := SkillState.new()
	assert_same(skills.improve_card(_card(&"mend")), _card(&"mend"))
	for id: StringName in [&"steady_voice", &"louder_drums", &"shared_bread", &"one_banner", &"long_shadow", &"deeper_burn"]:
		assert_true(skills.learn(_skill(id)))
	# card -> [amount, per SP, turns, cost]
	var expected := {
		&"battle_cry": [50, 0, 4, 1], &"iron_hide": [40, 0, 4, 1], &"war_song": [100, 0, 3, 3],
		&"mend": [15, 5, 0, 1], &"greater_mend": [40, 15, 0, 2], &"healing_rain": [20, 8, 0, 3],
		&"weaken": [-40, 0, 4, 1], &"fire_bolt": [13, 5, 0, 2], &"stall": [0, 0, 0, 2],
	}
	for id: StringName in expected:
		var card := skills.improve_card(_card(id))
		assert_eq([card.amount, card.per_sp, card.duration_turns, card.cost], expected[id], String(id))
		assert_eq(card.validate(), PackedStringArray(), String(id))
	assert_eq(_card(&"battle_cry").amount, 40, "the definition itself is untouched")


func test_troop_bonuses_and_better_cards_count_in_battle_for_the_player_only() -> void:
	var game := _new_game()
	for id: StringName in [&"closed_ranks", &"even_step", &"louder_drums"]:
		game.commander.skills.learn(_skill(id))
	var swords := game.army.find_stack(SWORDS)
	var config := BattleState.Setup.new()
	config.commander = game.commander
	config.collection = game.collection
	config.cards = _content.cards
	config.rules = _content.rules
	config.rng = _rng(1)
	var placement := BattleState.Placement.new()
	placement.source = swords
	config.placements = [placement] as Array[BattleState.Placement]
	config.enemies = [StackState.from_type(-1, swords.type, Ids.SIDE_ENEMY, 5)] as Array[StackState]
	var battle := BattleState.new()
	assert_true(battle.setup(config))
	var own := battle.stacks[2]
	var enemy := battle.stacks[3]
	assert_eq(own.get_stat(Ids.STAT_DEF), roundi(swords.type.def * 1.2))
	assert_eq(own.get_stat(Ids.STAT_INI), swords.type.ini + 1)
	assert_eq([enemy.get_stat(Ids.STAT_DEF), enemy.get_stat(Ids.STAT_INI)], [swords.type.def, swords.type.ini])
	for instance_id in game.collection.get_equipped_ids():
		if game.collection.get_card_id(instance_id) == &"battle_cry":
			assert_eq(battle.deck.get_card(instance_id).amount, 50)


func test_learned_abilities_and_offers_with_abilities_survive_a_save() -> void:
	var game := _new_game()
	game.commander.skills.learn(_skill(&"long_shadow"))
	game.commander.skills.learn(_skill(&"closed_ranks"))
	game.commander.pending_offers = [[&"bad_dreams", &"even_step", &"mend"] as Array[StringName]]
	var result := SaveSystem.from_json(SaveSystem.to_json(game), _content)
	assert_true(result.ok, result.error)
	assert_eq(result.state.commander.skills.learned, game.commander.skills.learned)
	assert_eq(result.state.commander.pending_offers, game.commander.pending_offers)
	var data := SaveSystem.to_dict(game)
	data["commander"].erase("skills")
	assert_eq(SaveSystem.from_dict(data, _content).state.commander.skills.learned.size(), 0, "an older save")
	data["commander"]["skills"] = ["closed_ranks", "closed_ranks"]
	assert_string_contains(SaveSystem.from_dict(data, _content).error, "commander.skills: 'closed_ranks'")
