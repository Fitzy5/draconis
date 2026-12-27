extends GutTest
## M12-T1: commander XP, levels and level-up card offers (ROADMAP 4b.4.11), from HeroProgression up to a won
## battle in GameState and a save made while an offer is still open.

const SEED := 1212
const COMMON := Ids.RARITY_COMMON
const UNCOMMON := Ids.RARITY_UNCOMMON
const RARE := Ids.RARITY_RARE

## Rarity of every card in the pool [PLACEHOLDER].
const RARITY_OF := {
	&"embolden": COMMON, &"spark": COMMON, &"soothe": COMMON, &"jinx": COMMON,
	&"battle_cry": COMMON, &"iron_hide": COMMON, &"weaken": COMMON, &"sunder": COMMON, &"fire_bolt": COMMON,
	&"mend": COMMON, &"haste": UNCOMMON, &"slow": UNCOMMON, &"quick_draw": UNCOMMON, &"rally": UNCOMMON,
	&"forced_march": COMMON, &"rain_of_arrows": COMMON, &"battle_hymn": UNCOMMON, &"dread": UNCOMMON,
	&"greater_mend": UNCOMMON, &"war_fury": UNCOMMON, &"stone_skin": UNCOMMON, &"cripple": UNCOMMON, &"shatter": UNCOMMON,
	&"healing_rain": RARE, &"war_song": RARE, &"shield_chant": RARE, &"terror": RARE, &"ruin": RARE,
	&"ambush_orders": RARE, &"stall": UNCOMMON, &"chain_lightning": RARE, &"firestorm": RARE,
}

var _content: Content
var _rules: RulesConfig


func before_all() -> void:
	_content = Content.load_default()
	# Round numbers of its own, so that balancing the game does not touch the tests of the formulas.
	_rules = _content.rules.duplicate()
	_rules.xp_level_base = 100
	_rules.spell_power_per_odd_level = 1
	_rules.knowledge_per_even_level = 1
	_rules.commander_hp_per_level = 20
	_rules.offer_tier_step = 3
	_content.rules = _rules


func _rng(seed_value: int = SEED) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


func _commander() -> CommanderState:
	return CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _rules)


func _add(commander: CommanderState, amount: int, rng: Rng = _rng()) -> int:
	return HeroProgression.add_xp(commander, amount, _content.cards, rng, _rules)


func _tier(card_id: StringName) -> int:
	return (_content.cards.get_by_id(card_id) as CardData).tier


## The ids as text in ABC order (sorting StringNames directly is not alphabetical).
func _sorted(ids: Array) -> Array:
	var names := ids.map(func(id: StringName) -> String: return String(id))
	names.sort()
	return names


## A catalog of made-up cards: id -> [tier, rarity].
func _catalog(cards: Dictionary) -> DataCatalog:
	var catalog := DataCatalog.new()
	for id: StringName in cards:
		var card := (_content.cards.get_by_id(&"mend") as CardData).duplicate() as CardData
		card.id = id
		card.tier = cards[id][0]
		card.rarity = cards[id][1]
		assert_true(catalog.add_resource(card, CardData), "%s: %s" % [id, catalog.errors])
	return catalog


func _new_game(seed_value: int = SEED) -> GameState:
	return GameState.new_game(_content, GameState.default_starter_cards(_content), seed_value)


func _group(game: GameState) -> int:
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			return object_id
	return -1


## Fights the first enemy group as `goblins` goblins against the commander alone; `winner`'s other side is wiped.
func _fight(game: GameState, goblins: int, winner: StringName) -> GameState.Loot:
	var enemies: Array[StringName] = []
	for i in goblins:
		enemies.append(&"goblin")
	var battle := BattleState.new()
	assert_true(battle.setup(game.begin_battle(_group(game), enemies, [], _content)))
	battle.start()
	while battle.get_active_stack().side != winner:
		battle.apply_action(CombatAction.wait(battle.active_unit_id))
	for stack: StackState in battle.stacks.values():
		if stack.side != winner:
			stack.take_damage(1000000)
	battle.apply_action(CombatAction.wait(battle.active_unit_id))
	assert_eq(battle.outcome, winner)
	return game.apply_battle_result(battle.get_result(), _content)


# --- XP and thresholds ---

func test_xp_is_the_killed_power_divided_by_10() -> void:
	for case: Array in [[0.0, 0], [4.0, 0], [5.0, 1], [680.0, 68], [684.9, 68], [22400.0, 2240]]:
		assert_eq(HeroProgression.xp_for_victory(case[0], _rules), case[1], "power %s" % case[0])


func test_each_level_needs_100_300_600_1000_more_xp() -> void:
	var steps: Array[int] = []
	for level in range(1, 7):
		steps.append(HeroProgression.xp_for_level(level + 1, _rules) - HeroProgression.xp_for_level(level, _rules))
	assert_eq(steps, [100, 300, 600, 1000, 1500, 2100] as Array[int])
	assert_eq(range(1, 6).map(func(level: int) -> int: return HeroProgression.xp_for_level(level, _rules)),
		[0, 100, 400, 1000, 2000], "total XP to reach levels 1 to 5")


func test_a_level_comes_exactly_at_its_threshold() -> void:
	var commander := _commander()
	assert_eq(_add(commander, 99), 0)
	assert_eq([commander.level, commander.xp, commander.pending_offers.size()], [1, 99, 0])
	assert_eq(_add(commander, 0), 0, "no XP, no level")
	assert_eq(_add(commander, 1), 1)
	assert_eq([commander.level, commander.xp, commander.pending_offers.size()], [2, 100, 1])
	assert_eq(_add(commander, 299), 0, "XP is kept, not spent: level 3 is at 400 in all")
	assert_eq(_add(commander, 1), 1)
	assert_eq([commander.level, commander.xp], [3, 400])


# --- stat gains ---

func test_levels_give_hp_and_sp_on_odd_and_kn_on_even_levels() -> void:
	var commander := _commander()
	# level -> [SP, KN, max HP, max mana]
	for expected: Array in [[2, 2, 3, 270, 11], [3, 3, 3, 290, 11], [4, 3, 4, 310, 12], [5, 4, 4, 330, 12]]:
		_add(commander, HeroProgression.xp_for_level(expected[0], _rules) - commander.xp)
		assert_eq([commander.level, commander.spell_power, commander.knowledge, commander.get_max_hp(_rules),
			commander.get_max_mana(_rules)], expected)
		assert_eq(commander.current_hp, commander.get_max_hp(_rules), "an unhurt commander stays unhurt")


func test_a_hurt_commander_gains_only_the_new_hp() -> void:
	var commander := _commander()
	commander.current_hp = 40
	_add(commander, 100)
	assert_eq(commander.current_hp, 40 + _rules.commander_hp_per_level)


func test_gains_come_from_the_rules() -> void:
	var rules: RulesConfig = _rules.duplicate()
	rules.xp_level_base = 10
	rules.spell_power_per_odd_level = 5
	rules.knowledge_per_even_level = 7
	rules.offer_card_count = 2
	var commander := _commander()
	assert_eq(HeroProgression.add_xp(commander, 40, _content.cards, _rng(), rules), 2)
	assert_eq([commander.level, commander.spell_power, commander.knowledge], [3, 7, 9])
	assert_eq(commander.pending_offers.map(func(offer: Array) -> int: return offer.size()), [2, 2])


func test_several_levels_at_once_equal_the_same_levels_one_by_one() -> void:
	var at_once := _commander()
	var rng_a := _rng()
	assert_eq(_add(at_once, 5000, rng_a), 5, "level 6 is at 3500, level 7 at 5600")
	assert_eq(at_once.level, 6)
	assert_eq(at_once.pending_offers.size(), 5, "one offer per level")
	var stepwise := _commander()
	var rng_b := _rng()
	for i in 50:
		_add(stepwise, 100, rng_b)
	assert_eq([stepwise.level, stepwise.xp, stepwise.spell_power, stepwise.knowledge, stepwise.current_hp],
		[at_once.level, at_once.xp, at_once.spell_power, at_once.knowledge, at_once.current_hp])
	assert_eq(stepwise.pending_offers, at_once.pending_offers)


# --- offers ---

func test_offers_are_3_different_cards_within_the_tier_of_the_level() -> void:
	var expected_tier := {1: 1, 2: 1, 3: 2, 4: 2, 5: 2, 6: 3, 7: 3, 9: 3, 30: 3}
	for level: int in expected_tier:
		var seen: Dictionary[StringName, bool] = {}
		var rng := _rng(level)
		for i in 400:
			var offer := HeroProgression.roll_offer(level, _content.cards, rng, _rules)
			var unique: Dictionary[StringName, bool] = {}
			for card_id in offer:
				unique[card_id] = true
				seen[card_id] = true
			if offer.size() != 3 or unique.size() != 3:
				fail_test("level %d: %s is not 3 different cards" % [level, offer])
		var allowed := _content.cards.get_ids().filter(
			func(id: StringName) -> bool: return _tier(id) <= expected_tier[level] and _content.is_card_obtainable(id))
		assert_eq(_sorted(seen.keys()), _sorted(allowed), "level %d offers every card up to tier %d and no other" % [level, expected_tier[level]])


func test_the_first_card_is_common_60_uncommon_30_rare_10_percent() -> void:
	var counts := {COMMON: 0, UNCOMMON: 0, RARE: 0}
	var per_card: Dictionary[StringName, int] = {}
	var rng := _rng()
	const ROLLS := 10000
	for i in ROLLS:
		var first := HeroProgression.roll_offer(6, _content.cards, rng, _rules)[0]
		counts[RARITY_OF[first]] += 1
		per_card[first] = per_card.get(first, 0) + 1
	assert_almost_eq(counts[COMMON] / float(ROLLS), 0.6, 0.02)
	assert_almost_eq(counts[UNCOMMON] / float(ROLLS), 0.3, 0.02)
	assert_almost_eq(counts[RARE] / float(ROLLS), 0.1, 0.02)
	var pool: Array = RARITY_OF.keys().filter(func(id: StringName) -> bool: return _content.is_card_obtainable(id))
	for card_id: StringName in pool:
		var group := pool.filter(func(id: StringName) -> bool: return RARITY_OF[id] == RARITY_OF[card_id]).size()
		var share := {COMMON: 0.6, UNCOMMON: 0.3, RARE: 0.1}[RARITY_OF[card_id]] as float / group
		assert_almost_eq(per_card.get(card_id, 0) / float(ROLLS), share, 0.012, "%s: equal chance inside its rarity" % card_id)


func test_a_rarity_with_no_card_left_gives_its_share_to_the_others() -> void:
	var cards := _catalog({&"a": [1, COMMON], &"b": [1, RARE], &"c": [2, UNCOMMON], &"d": [1, COMMON]})
	var first_b := 0
	var rng := _rng()
	for i in 4000:
		var offer := HeroProgression.roll_offer(1, cards, rng, _rules)
		first_b += int(offer[0] == &"b")
		if _sorted(offer) != ["a", "b", "d"]:
			fail_test("the only 3 cards of tier 1 are always the offer, got %s" % [offer])
	assert_almost_eq(first_b / 4000.0, 10.0 / 70.0, 0.02, "rare 10 against common 60")


func test_a_pool_smaller_than_an_offer_is_offered_whole() -> void:
	var two := HeroProgression.roll_offer(1, _catalog({&"a": [1, COMMON], &"b": [1, RARE], &"c": [3, RARE]}), _rng(), _rules)
	assert_eq(_sorted(two), ["a", "b"])
	var commander := _commander()
	assert_eq(HeroProgression.add_xp(commander, 100, DataCatalog.new(), _rng(), _rules), 1)
	assert_eq(commander.pending_offers.size(), 0, "no cards at all: a level without an offer")


func test_the_same_seed_gives_the_same_offers() -> void:
	var different := 0
	for seed_value in 20:
		var offer := HeroProgression.roll_offer(6, _content.cards, _rng(seed_value), _rules)
		assert_eq(HeroProgression.roll_offer(6, _content.cards, _rng(seed_value), _rules), offer, "seed %d" % seed_value)
		different += int(offer != HeroProgression.roll_offer(6, _content.cards, _rng(seed_value + 1000), _rules))
	assert_gt(different, 10, "other seeds give other offers")


func test_offers_of_several_levels_use_the_tier_of_their_own_level() -> void:
	for seed_value in 200:
		var commander := _commander()
		_add(commander, HeroProgression.xp_for_level(6, _rules), _rng(seed_value))
		for i in 5:
			for card_id: StringName in commander.pending_offers[i]:
				if _tier(card_id) > HeroProgression.max_offer_tier(i + 2, _rules):
					fail_test("seed %d: %s offered at level %d" % [seed_value, card_id, i + 2])
	assert_eq(range(2, 7).map(func(level: int) -> int: return HeroProgression.max_offer_tier(level, _rules)), [1, 2, 2, 2, 3])


# --- choosing ---

func test_choosing_adds_the_card_equipped_and_moves_to_the_next_offer() -> void:
	var game := _new_game()
	assert_eq(_add(game.commander, 400, game.rng), 2)
	var first := game.commander.get_offer()
	var second: Array = game.commander.pending_offers[1]
	var before := game.collection.size()
	var copies := game.collection.count_of(first[1])
	assert_true(game.choose_offer(first[1], _content))
	assert_eq(game.collection.size(), before + 1)
	assert_eq(game.collection.count_of(first[1]), copies + 1)
	assert_true(game.collection.is_equipped(game.collection.get_instance_ids().back()), "it is in the deck")
	assert_eq(Array(game.commander.get_offer()), Array(second), "the next level's offer")
	assert_true(game.choose_offer(second[0], _content))
	assert_true(game.commander.get_offer().is_empty())
	assert_false(game.choose_offer(second[0], _content), "nothing left to pick")
	assert_eq(game.collection.size(), before + 2)


func test_a_card_that_is_not_offered_is_refused_and_changes_nothing() -> void:
	var game := _new_game()
	_add(game.commander, 100, game.rng)
	var offer := game.commander.get_offer()
	var before := game.collection.size()
	for card_id: StringName in _content.cards.get_ids() + ([&"", &"joker"] as Array[StringName]):
		if not offer.has(card_id):
			assert_false(game.choose_offer(card_id, _content), String(card_id))
	assert_eq(game.collection.size(), before)
	assert_eq(game.commander.get_offer(), offer)


func test_changing_the_list_from_get_offer_does_not_change_the_offer() -> void:
	var commander := _commander()
	_add(commander, 100)
	commander.get_offer().clear()
	assert_eq(commander.get_offer().size(), 3)


# --- in the game ---

func test_a_victory_gives_xp_for_the_killed_power_and_a_level() -> void:
	var game := _new_game()
	var goblin := PowerRating.creature_power(_content.units.get_by_id(&"goblin") as UnitTypeData, _rules)
	var loot := _fight(game, 40, Ids.SIDE_HERO)
	assert_eq(loot.xp, roundi(40 * goblin / 10.0))
	assert_between(loot.xp, 100, 399, "enough for level 2 only")
	assert_eq(loot.levels_gained, 1)
	assert_eq([game.commander.level, game.commander.xp, game.commander.knowledge], [2, loot.xp, 3])
	assert_eq(game.commander.get_offer().size(), 4, "one skill of the class of the commander and three others")
	assert_eq(game.commander.current_hp, 270)


func test_a_small_victory_gives_xp_without_a_level() -> void:
	var game := _new_game()
	var loot := _fight(game, 1, Ids.SIDE_HERO)
	assert_gt(loot.xp, 0)
	assert_eq([loot.levels_gained, game.commander.level, game.commander.xp], [0, 1, loot.xp])
	assert_true(game.commander.pending_offers.is_empty())


func test_a_defeat_gives_no_xp() -> void:
	var game := _new_game()
	var loot := _fight(game, 40, Ids.SIDE_ENEMY)
	assert_eq([loot.xp, loot.levels_gained, game.commander.level, game.commander.xp], [0, 0, 1, 0])


# --- save and load ---

func test_a_pending_choice_survives_save_and_load_and_cannot_be_rerolled() -> void:
	var game := _new_game()
	_fight(game, 100, Ids.SIDE_HERO)
	assert_eq(game.commander.pending_offers.size(), 2, "two levels in one battle")
	var text := SaveSystem.to_json(game)
	var offers := game.commander.pending_offers.duplicate(true)
	for attempt in 3:
		var result := SaveSystem.from_json(text, _content)
		assert_true(result.ok, result.error)
		var loaded := result.state
		assert_eq(loaded.commander.pending_offers, offers, "the same cards on load %d" % attempt)
		assert_eq([loaded.commander.level, loaded.commander.xp], [game.commander.level, game.commander.xp])
		assert_true(loaded.choose_offer(offers[0][attempt], _content))
		assert_eq(Array(loaded.commander.get_offer()), offers[1])
		var again := SaveSystem.from_json(SaveSystem.to_json(loaded), _content).state
		assert_eq(again.commander.pending_offers, [offers[1]], "a picked offer does not come back")
		var skill := _content.skills.get_by_id(offers[0][attempt]) as SkillData
		if skill != null: # an ability of the skill tree (4e)
			assert_true(again.commander.skills.has_skill(skill.id))
		else:
			assert_eq(again.collection.count_of(offers[0][attempt]), game.collection.count_of(offers[0][attempt]) + 1)


func test_a_save_without_offers_has_none_and_a_corrupt_one_is_refused() -> void:
	var full := SaveSystem.to_dict(_new_game())
	assert_eq(full["commander"]["pending_offers"], [])
	var old := full.duplicate(true)
	old["commander"].erase("pending_offers")
	assert_eq(SaveSystem.from_dict(old, _content).state.commander.pending_offers.size(), 0)
	for case: Array in [
			[5, "commander.pending_offers must be a list"],
			[["mend"], "commander.pending_offers[0] must be a list of card ids"],
			[[["mend"], []], "commander.pending_offers[1] must be a list of card ids"],
			[[["mend", "joker"]], "'joker' is not a known card"],
			[[["mend", "mend"]], "'mend' is not a known card or ability listed once"],
			[[["mend", 3]], "'3' is not a known card"]]:
		var data := full.duplicate(true)
		data["commander"]["pending_offers"] = case[0]
		var result := SaveSystem.from_dict(data, _content)
		assert_false(result.ok, str(case[0]))
		assert_string_contains(result.error, case[1])


# --- data ---

func test_every_card_has_its_rarity() -> void:
	assert_eq(RARITY_OF.size(), _content.cards.size())
	for card: CardData in _content.cards.get_all():
		assert_eq(card.rarity, RARITY_OF.get(card.id), String(card.id))
	var bad := (_content.cards.get_by_id(&"mend") as CardData).duplicate() as CardData
	bad.rarity = &"legendary"
	assert_string_contains("\n".join(bad.validate()), "rarity 'legendary' is not one of")


func test_rules_hold_the_level_numbers_and_refuse_bad_ones() -> void:
	var real := Content.load_default().rules
	assert_eq([real.xp_power_divisor, real.xp_level_base, real.spell_power_per_odd_level,
		real.knowledge_per_even_level, real.offer_card_count, real.offer_tier_step], [10.0, 700, 2, 2, 3, 2])
	assert_eq(_rules.offer_rarity_weights, {COMMON: 60, UNCOMMON: 30, RARE: 10} as Dictionary[StringName, int])
	var empty := "\n".join(RulesConfig.new().validate())
	for field in ["xp_power_divisor", "xp_level_base", "offer_card_count", "offer_tier_step", "offer_rarity_weights"]:
		assert_string_contains(empty, field)
	var bad: RulesConfig = _rules.duplicate()
	bad.spell_power_per_odd_level = -1
	bad.offer_rarity_weights = {COMMON: 60, UNCOMMON: 0, &"legendary": 1} as Dictionary[StringName, int]
	var text := "\n".join(bad.validate())
	assert_string_contains(text, "spell_power_per_odd_level must not be negative")
	assert_string_contains(text, "uncommon needs a weight of at least 1")
	assert_string_contains(text, "rare needs a weight of at least 1")
	assert_string_contains(text, "unknown rarity 'legendary'")


func test_bad_calls_report_an_error_and_change_nothing() -> void:
	var commander := _commander()
	assert_eq(_add(commander, -5), 0)
	assert_push_error("HeroProgression.add_xp")
	assert_eq(HeroProgression.add_xp(commander, 500, _content.cards, _rng(), RulesConfig.new()), 0, "no endless loop")
	assert_push_error("HeroProgression.add_xp")
	assert_eq([commander.level, commander.xp], [1, 0])
	assert_eq(HeroProgression.xp_for_level(0, _rules), 0)
	assert_push_error("HeroProgression.xp_for_level")
	assert_eq(HeroProgression.xp_for_victory(-1.0, _rules), 0)
	assert_push_error("HeroProgression.xp_for_victory")
	assert_eq(HeroProgression.roll_offer(0, _content.cards, _rng(), _rules).size(), 0)
	assert_push_error("HeroProgression.roll_offer")
	assert_false(HeroProgression.choose_offer(commander, &"mend", null, null, null))
	assert_push_error("HeroProgression.choose_offer")
