extends GutTest
## The commander's hidden skill trees: what a level-up may offer, what learning does, what the abilities change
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


func _level_up(game: GameState, rng: Rng) -> void:
	HeroProgression.add_xp(game.commander, HeroProgression.xp_for_level(game.commander.level + 1, _content.rules)
		- game.commander.xp, _content.cards, rng, _content.rules, _content.skills, game.army, game.collection)


## The offer without the skill of the commander's class, which comes first.
func _tree_part(offer: Array[StringName]) -> Array[StringName]:
	assert_true(_skill(offer[0]).is_class_skill())
	return offer.slice(1)


func test_an_offer_holds_two_skills_of_started_trees_and_one_of_a_new_tree() -> void:
	for seed_value in 15:
		var game := _new_game()
		var skills := game.commander.skills
		var rng := _rng(seed_value)
		_level_up(game, rng)
		var first := _tree_part(game.commander.get_offer())
		var trees := {}
		for id in first:
			trees[_skill(id).tree] = true
			assert_true(_skill(id).requires.is_empty())
		assert_eq(trees.size(), 3, "nothing started yet: three new trees")
		skills.learn(_skill(&"closed_ranks"))
		game.commander.pending_offers.clear()
		_level_up(game, rng)
		var offer := _tree_part(game.commander.get_offer())
		assert_eq(offer.size(), 3)
		assert_eq(offer.filter(func(id: StringName) -> bool: return _skill(id).tree == SkillData.TREE_DEFENSE).size(), 2)
		for id in offer:
			assert_true(skills.is_open(_skill(id)), "%s is open" % id)


func test_skills_that_would_do_nothing_yet_are_not_offered() -> void:
	var game := _new_game()
	for id: StringName in [&"first_in_line", &"sharp_edges", &"weak_spot", &"steady_voice", &"higher_walls"]:
		game.commander.skills.learn(_skill(id))
	game.army.find_stack(SWORDS).traits.assign([_content.unit_traits.get_by_id(&"mass")])
	game.collection.add_card(&"battle_cry")
	var early := HeroProgression.roll_level_offer(game.commander, _content.cards, _content.skills, _rng(1), _content.rules)
	assert_true(early.all(func(id: StringName) -> bool: return not _content.skills.has_id(id) or _skill(id).opens_tier in [1, 2]),
		"the deep skills wait for later levels")
	game.commander.level = 9
	for with_mass: bool in [false, true]:
		game.army.find_stack(SWORDS).xp = _content.rules.unit_battles_per_level if with_mass else 0.0
		var seen: Array[StringName] = []
		for seed_value in 60:
			seen.append_array(HeroProgression.roll_level_offer(game.commander, _content.cards, _content.skills,
				_rng(seed_value), _content.rules, game.army, game.collection))
		assert_eq(seen.has(&"wide_swings"), with_mass, "it opens nothing new, and it needs a unit that knows mass")
		assert_true(seen.has(&"louder_drums"), "Battle Cry gets stronger")
		assert_true(seen.has(&"long_shadow"), "it opens hexes")
		assert_false(seen.has(&"shared_bread"), "Soothe costs 1 already")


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
	assert_eq(game.collection.count_of(&"fire_bolt"), 2)
	assert_true(game.commander.pending_offers.is_empty())


func test_trees_open_and_strengthen_their_cards() -> void:
	var skills := SkillState.new()
	var rules := _content.rules
	assert_same(skills.improve_card(_card(&"mend"), rules), _card(&"mend"))
	assert_true(skills.can_use(_card(&"soothe"), rules), "a starting card")
	assert_false(skills.can_use(_card(&"mend"), rules))
	var open := func(ids: Array) -> Array: return ids.map(func(id: StringName) -> bool: return skills.can_use(_card(id), rules))
	skills.learn(_skill(&"heavy_air"))
	assert_true(skills.can_use(_card(&"slow"), rules))
	for id: StringName in [&"steady_voice", &"louder_drums", &"shared_bread", &"one_banner", &"long_shadow", &"deeper_burn"]:
		assert_true(skills.learn(_skill(id)))
	assert_eq(open.call([&"mend", &"greater_mend", &"healing_rain"]), [true, true, true], "One Banner opens tier 3")
	assert_eq(open.call([&"weaken", &"cripple", &"ruin"]), [true, true, false], "Slow opens tier 2 of the hexes")
	assert_eq(open.call([&"battle_cry", &"iron_hide", &"haste"]), [false, false, false], "the kinds of other trees")
	# 4 Light skills = +40%, 2 Dark ones = +20%, 1 Arcane one = +10%, and what the skills say.
	# Card -> [amount, per SP, turns (0 = the whole battle), cost]
	var expected := {
		&"battle_cry": [18, 0, 2, 1], &"iron_hide": [18, 0, 0, 1], &"war_song": [96, 0, 0, 3],
		&"mend": [24, 8, 0, 1], &"greater_mend": [64, 24, 0, 2], &"healing_rain": [32, 13, 0, 3],
		&"weaken": [-21, 0, 2, 1], &"fire_bolt": [14, 5, 0, 2], &"stall": [0, 0, 0, 2],
	}
	for id: StringName in expected:
		var card := skills.improve_card(_card(id), rules)
		assert_eq([card.amount, card.per_sp, card.duration_turns, card.cost], expected[id], String(id))
		assert_eq(card.validate(), PackedStringArray(), String(id))
	assert_eq(_card(&"battle_cry").amount, 15, "the definition itself is untouched")


## A battle of 20 Swordsmen (unit 2) and the commander, who learned these, against stacks of 200 Goblins (from unit 3).
func _battle(learned: Array[StringName], enemies := 1) -> BattleState:
	var game := _new_game()
	for id in learned:
		game.commander.skills.learn(_skill(id))
	var config := BattleState.Setup.new()
	config.commander = game.commander
	config.commander_anchor = Vector2i(0, 9)
	config.collection = game.collection
	config.cards = _content.cards
	config.rules = _content.rules
	config.rng = _rng(3)
	var placement := BattleState.Placement.new()
	placement.source = StackState.from_type(-1, _content.units.get_by_id(SWORDS) as UnitTypeData, Ids.SIDE_HERO, 20)
	placement.anchor = Vector2i(1, 4)
	config.placements = [placement] as Array[BattleState.Placement]
	for i in enemies:
		config.enemies.append(StackState.from_type(-1, _content.units.get_by_id(&"goblin") as UnitTypeData, Ids.SIDE_ENEMY, 200))
	var battle := BattleState.new()
	assert_true(battle.setup(config))
	assert_true(battle.start().ok)
	return battle


func test_a_combo_opens_with_two_skills_in_both_trees_and_gives_temporary_hp() -> void:
	var game := _new_game()
	for id: StringName in [&"even_step", &"quick_feet", &"steady_voice"]:
		game.commander.skills.learn(_skill(id))
	game.commander.pending_offers = [[&"higher_walls"] as Array[StringName]]
	assert_true(game.choose_offer(&"higher_walls", _content))
	assert_true(game.commander.skills.has_skill(&"borrowed_breath"))
	assert_eq(game.commander.skills.learned.filter(func(skill: SkillData) -> bool: return skill.is_combo()).size(), 1)

	var battle := _battle([&"borrowed_breath", &"stolen_hours"])
	var sword := battle.stacks[2]
	var goblin := battle.stacks[3]
	var goblin_ini := goblin.get_stat(Ids.STAT_INI)
	for expected: int in [12, 24, 36, 36]: # 5% of 20 x 12 HP is 12, at most three gains
		BattleCards.apply_card(battle, _card(&"haste"), 0, 2, BattleCards.NO_TILE)
		assert_eq(sword.temp_hp, expected)
	assert_eq(goblin.get_stat(Ids.STAT_INI), goblin_ini - 1)
	var hp := sword.get_total_hp()
	battle.deal_damage(sword, 40)
	assert_eq([sword.temp_hp, sword.get_total_hp()], [0, hp - 4], "temporary HP goes first")


func test_perks_change_the_numbers_of_an_attack() -> void:
	var rules := _content.rules
	var plain := _battle([])
	var skilled := _battle([&"sharp_edges", &"first_blood", &"draconic_wall", &"hit_back", &"raised_shields", &"no_mercy"])
	var share := func(battle: BattleState) -> float:
		return Damage.expected_stack_damage(battle.stacks[2], battle.stacks[3], false,
			TraitRules.hit_multiplier(battle, battle.stacks[2], battle.stacks[3], false, 0), rules)
	assert_almost_eq(share.call(skilled) / share.call(plain), 1.1 * 1.2, 0.001, "edge and first attack")
	BattleCards.apply_card(skilled, _card(&"jinx"), 0, 3, BattleCards.NO_TILE)
	skilled.stacks[2].attacks_made = 1
	assert_almost_eq(share.call(skilled) / share.call(plain), 1.1 * 1.15, 0.001, "a hexed target, no first attack any more")
	var sword := skilled.stacks[2]
	var goblin := skilled.stacks[3]
	assert_almost_eq(TraitRules.hit_multiplier(skilled, sword, goblin, false, 0, true), 1.25, 0.001, "striking back")
	assert_almost_eq(TraitRules.hit_multiplier(skilled, goblin, sword, true, 0), 0.5, 0.001, "the first hit")
	sword.hits_taken = 1
	assert_almost_eq(TraitRules.hit_multiplier(skilled, goblin, sword, true, 0), 1.0, 0.001)
	sword.statuses.apply_defend(sword, rules)
	assert_almost_eq(TraitRules.hit_multiplier(skilled, goblin, sword, true, 0), 0.5, 0.001, "a shot at a defender")


func test_troop_bonuses_and_better_cards_count_in_battle_for_the_player_only() -> void:
	var game := _new_game()
	for id: StringName in [&"closed_ranks", &"even_step", &"louder_drums", &"first_in_line"]:
		game.commander.skills.learn(_skill(id))
	game.collection.add_card(&"battle_cry")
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
	assert_eq(own.get_stat(Ids.STAT_RESIST), 5)
	assert_eq(own.get_stat(Ids.STAT_INI), swords.type.ini + 1)
	assert_eq([enemy.get_stat(Ids.STAT_RESIST), enemy.get_stat(Ids.STAT_INI)], [0, swords.type.ini])
	for instance_id in game.collection.get_equipped_ids():
		if game.collection.get_card_id(instance_id) == &"battle_cry":
			assert_eq(battle.deck.get_card(instance_id).amount, 20)


func test_every_class_of_the_commander_has_its_own_tree_and_only_that_is_offered() -> void:
	var commanders := _content.get_commanders()
	assert_eq(commanders.size(), _content.classes.size())
	for type in commanders:
		var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 5, null, type.id)
		var own := type.hero_classes[0].id
		game.commander.level = _content.rules.skill_row_levels[-1]
		var learned := 0
		while true: # one class skill in every offer until the whole tree is learned
			var offer := HeroProgression.roll_level_offer(game.commander, _content.cards, _content.skills, _rng(learned), _content.rules)
			var of_class := offer.filter(func(id: StringName) -> bool: return _content.skills.has_id(id) and _skill(id).is_class_skill())
			if of_class.is_empty():
				break
			assert_eq([of_class.size(), _skill(of_class[0]).hero_class], [1, own])
			assert_eq(offer.size(), _content.rules.offer_card_count + 1)
			game.commander.skills.learn(_skill(of_class[0]))
			learned += 1
		assert_eq(learned, 7, own)
		var powers := BaseStats.raise(type, game.commander).abilities
		assert_true(powers.has(type.hero_classes[0].power) and powers.has(type.hero_classes[0].ultimate), own)


func test_class_skills_change_the_commander_in_battle() -> void:
	var battle := _battle([&"knight_iron_coat", &"knight_strong_arm", &"knight_oath", &"knight_stand_fast", &"knight_sweeping_blow"])
	var jan := battle.stacks[1]
	var plain := _content.units.get_by_id(&"commander") as UnitTypeData
	assert_eq([jan.type.hp, jan.top_hp], [313, 250], "+25% of 250; the skills came after the HP was set")
	assert_eq([jan.type.dmg_min, jan.type.dmg_max, jan.get_resistance(Ids.DAMAGE_SLASH)], [8, 16, 25])
	assert_eq([jan.get_shape(_content.rules), jan.get_perk(SkillData.PERK_STRIKE_BACK)], [Ids.SHAPE_MASS, 100])
	assert_eq(battle.stacks[2].get_perk(SkillData.PERK_STRIKE_BACK), 0, "only the commander")
	assert_eq(plain.dmg_min, 4, "the definition itself is untouched")
	for i in 20:
		if battle.active_unit_id == 1:
			break
		battle.apply_action(CombatAction.defend(battle.active_unit_id))
	var mana := battle.deck.mana
	assert_true(battle.apply_action(CombatAction.ability(1, &"battle_oath")).ok)
	assert_eq(battle.deck.mana, mana - 3, "it takes the mana of the cards")


func test_the_class_survives_a_save() -> void:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 5, null, &"commander_wizard")
	assert_eq(game.commander.get_spell_power(), _content.rules.commander_start_spell_power + 2)
	for id: StringName in [&"wizard_sharp_mind", &"wizard_open_book"]:
		game.commander.skills.learn(_skill(id))
	var result := SaveSystem.from_json(SaveSystem.to_json(game), _content)
	assert_true(result.ok, result.error)
	var loaded := result.state.commander
	assert_eq([loaded.type.id, loaded.get_hero_class().id], [&"commander_wizard", &"wizard"])
	assert_eq(loaded.get_spell_power(), _content.rules.commander_start_spell_power + 4)
	assert_eq(loaded.get_hand_size(_content.rules), _content.rules.commander_start_hand_size + 1)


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
