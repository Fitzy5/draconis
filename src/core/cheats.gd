class_name Cheats
extends RefCounted
## Codes typed into the cheat box on the map (CheatPanel, F1), to try things out. Stateless. What a code gives is changed
## in the running game like anything else, so it can be saved; the numbers are in data/cheats.

const TEST_ARMY := "testarmy"
const TEST_ARMY_PATH := "res://data/cheats/test_army.json"


## Runs a code, in any case and with spaces around it. Returns the line that says what it did, or "" (nothing changes)
## for an unknown code, during a battle or while a find waits to be chosen.
static func run(code: String, game: GameState, content: Content) -> String:
	if game == null or content == null or game.is_battle_pending() or game.pending_loot != null:
		return ""
	match code.strip_edges().to_lower():
		TEST_ARMY:
			return _test_army(game, content)
	return ""


## Replaces the creature stacks with as many different types as the army has places, first those it does not have now, so
## running it again shows the others. Levels, tiers, traits, equipment and hero ranks are dealt out at random. Also every
## hero, one of every item in the bag, a high level for Jan with every skill, passive and ability card, gold and stamina.
static func _test_army(game: GameState, content: Content) -> String:
	var numbers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_ARMY_PATH))
	_train_commander(game, content, int(numbers["commander_level"]))
	_fill_bag(game, content)
	_replace_stacks(game, content, numbers)
	_gather_heroes(game, content, numbers)
	var missing_gold := int(numbers["gold"]) - game.overworld.get_resource(Ids.RESOURCE_GOLD)
	game.overworld.add_resource(Ids.RESOURCE_GOLD, maxi(missing_gold, 0))
	game.commander.current_hp = game.commander.get_max_hp(content.rules)
	game.overworld.stamina = maxf(game.overworld.stamina, OverworldNav.daily_stamina(content.rules, game.commander))
	return "Test army: %d types of units. Type it again for others." % game.army.stacks.size()


## The level-up choices are dropped: there is nothing left to choose.
static func _train_commander(game: GameState, content: Content, level: int) -> void:
	var commander := game.commander
	var missing_xp := HeroProgression.xp_for_level(level, content.rules) - commander.xp
	if missing_xp > 0:
		HeroProgression.add_xp(commander, missing_xp, content.cards, game.rng, content.rules)
	commander.pending_offers.clear()
	var own_class := commander.get_hero_class()
	for skill: SkillData in content.skills.get_all():
		if not skill.is_combo() and (not skill.is_class_skill() or (own_class != null and skill.hero_class == own_class.id)):
			commander.skills.learn(skill)
	commander.skills.learn_combos(content.skills, content.rules)
	for passive: PassiveData in content.passives.get_all():
		commander.passives.found[passive] = passive.max_times
	for card: CardData in content.cards.get_all():
		if game.collection.count_of(card.id) == 0:
			game.collection.add_card(card.id)


static func _fill_bag(game: GameState, content: Content) -> void:
	for item: GearData in content.gear.get_all():
		if not game.army.gear_bag.has(item) and not ItemPool.is_taken(item, game):
			game.army.add_gear(item)


static func _replace_stacks(game: GameState, content: Content, numbers: Dictionary) -> void:
	var army := game.army
	var fresh: Array[UnitTypeData] = []
	var known: Array[UnitTypeData] = []
	for type: UnitTypeData in content.units.get_all():
		if type.kind == Ids.UNIT_KIND_CREATURE:
			(fresh if army.find_of_type(type.id) == null else known).append(type)
	game.rng.shuffle(known)
	for stack: StackState in army.stacks.duplicate():
		army.remove_stack(stack.get_deploy_id())
	var levels: Array = numbers["levels"]
	var tiers: Array = numbers["tiers"]
	game.rng.shuffle(levels)
	game.rng.shuffle(tiers)
	var chosen := (fresh + known).slice(0, content.rules.army_max_stacks)
	for i in chosen.size():
		var type: UnitTypeData = chosen[i]
		army.add_creatures(type, maxi(1, roundi(float(numbers["stack_worth"]) / type.gold_cost)), content.rules)
		var stack := army.find_stack(type.id)
		stack.xp = (int(levels[i % levels.size()]) - 1) * content.rules.unit_battles_per_level
		stack.barracks_tier = int(tiers[i % tiers.size()])
		game.roll_trait_offers(content)
		while not stack.trait_offer.is_empty():
			var picked := stack.trait_offer[game.rng.roll(0, stack.trait_offer.size() - 1)]
			if not game.pick_trait(type.id, picked.id, content):
				break
		_dress(type.id, game, content)


static func _gather_heroes(game: GameState, content: Content, numbers: Dictionary) -> void:
	var ranks: Array = numbers["hero_ranks"]
	game.rng.shuffle(ranks)
	for type: UnitTypeData in content.units.get_all():
		if type.kind == Ids.UNIT_KIND_CHAMPION:
			game.army.add_champion(type)
	var commander := game.commander
	for i in game.army.champions.size():
		var hero := game.army.champions[i]
		if not hero.type.hero_classes.is_empty():
			commander.hero_ranks.xp[hero.type.id] = hero.type.hero_classes[0].rank_xp[int(ranks[i % ranks.size()]) - 1]
		_dress(hero.type.id, game, content)
	for hero in game.army.champions: # last, because banners and passives count too
		hero.top_hp = BaseStats.max_hp(hero.type, commander)


## Random ordinary items in every free place of a unit. One of each stays in the bag, and so do the special pieces.
static func _dress(wearer: StringName, game: GameState, content: Content) -> void:
	var items: Array[GearData] = []
	for item: GearData in content.gear.get_all():
		if not item.is_unique():
			items.append(item)
	game.rng.shuffle(items)
	for item in items:
		if not game.can_wear(wearer, item, content.rules):
			continue
		if game.army.gear_bag.get(item, 0) < 2:
			game.army.add_gear(item)
		game.equip_item(wearer, item, content.rules)
