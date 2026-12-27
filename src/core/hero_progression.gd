class_name HeroProgression
extends RefCounted
## Commander XP, levels and level-up card offers (ROADMAP 4b.4.11). Stateless: the state is in
## CommanderState (level, xp, SP, KN, pending_offers), which GameState saves.
##   XP from a victory      = power of the enemy creatures killed / xp_power_divisor
##   XP to go from L to L+1 = xp_level_base * L * (L + 1) / 2   (700, 2100, 4200, 7000, ...)
##   each level reached: more max HP, SP on odd levels, KN on even levels, and an offer of 3 different cards
##   with tier <= 1 + floor(level / offer_tier_step), weighted by rarity, rolled with the game Rng.
## With the skills of the hidden trees, an offer holds skills instead of cards: roll_level_offer.
## Every offer is rolled and stored in CommanderState.pending_offers at the moment the level is reached, so
## quitting cannot reroll it. Two levels at once store two offers, picked one after the other.


## XP for a victory in which creatures worth `killed_power` died (rounded), with the commander's passives (Quick Learner).
static func xp_for_victory(killed_power: float, rules: RulesConfig, commander: CommanderState = null) -> int:
	if rules == null or rules.xp_power_divisor <= 0.0 or killed_power < 0.0:
		push_error("HeroProgression.xp_for_victory: needs a power of 0 or more and rules with xp_power_divisor above 0")
		return 0
	var amount := killed_power / rules.xp_power_divisor
	return roundi(amount if commander == null else commander.raise_by_passive(amount, Ids.PASSIVE_XP_PCT))


## Total XP needed to reach `level` (level 1 needs 0): the steps from every level before it added up,
## which is xp_level_base * (level - 1) * level * (level + 1) / 6   (0, 700, 2800, 7000, 14000, ...).
static func xp_for_level(level: int, rules: RulesConfig) -> int:
	if level < 1 or rules == null:
		push_error("HeroProgression.xp_for_level: needs rules and a level of at least 1 (got %d)" % level)
		return 0
	@warning_ignore("integer_division") # three whole numbers in a row always divide by 6
	return rules.xp_level_base * ((level - 1) * level * (level + 1) / 6)


## The highest card tier offered at `level`: 1 + floor(level / offer_tier_step), at most CardData.MAX_TIER.
static func max_offer_tier(level: int, rules: RulesConfig) -> int:
	@warning_ignore("integer_division")
	return mini(1 + level / rules.offer_tier_step, CardData.MAX_TIER)


## Adds XP and applies every level it reaches: the stats, the HP gained (current HP goes up with the maximum)
## and one offer per level, added to commander.pending_offers. Without `skills` offers hold only cards; `army`
## and `collection` keep skills out that would do nothing for them. Returns the
## number of levels gained.
static func add_xp(commander: CommanderState, amount: int, cards: DataCatalog, rng: Rng, rules: RulesConfig,
		skills: DataCatalog = null, army: Army = null, collection: CardCollection = null) -> int:
	if commander == null or cards == null or rng == null or rules == null or amount < 0 or rules.xp_level_base < 1:
		push_error("HeroProgression.add_xp: needs a commander, cards, an Rng, valid rules and an amount of 0 or more (got %d)"
			% amount)
		return 0
	commander.xp += amount
	var gained := 0
	while commander.xp >= xp_for_level(commander.level + 1, rules):
		_level_up(commander, cards, rng, rules, skills, army, collection)
		gained += 1
	return gained


## Different card ids (offer_card_count of them) for a commander at `level`, in the order rolled. Each one: roll
## a rarity by offer_rarity_weights among the rarities that still have a card of an allowed tier, then any of
## those cards with equal chance. Cards that are not obtainable are never offered. Fewer ids only when the pool has fewer
## cards.
static func roll_offer(level: int, cards: DataCatalog, rng: Rng, rules: RulesConfig) -> Array[StringName]:
	var offer: Array[StringName] = []
	if level < 1 or cards == null or rng == null or rules == null:
		push_error("HeroProgression.roll_offer: needs a level of at least 1, cards, an Rng and rules (got level %d)" % level)
		return offer
	var pools: Dictionary[StringName, Array] = {}
	var top_tier := max_offer_tier(level, rules)
	for card: CardData in cards.get_all():
		if card.is_obtainable and card.tier <= top_tier:
			if not pools.has(card.rarity):
				pools[card.rarity] = []
			pools[card.rarity].append(card.id)
	while offer.size() < rules.offer_card_count and not pools.is_empty():
		var rarity := _roll_rarity(pools, rng, rules)
		var pool := pools[rarity]
		offer.append(pool.pop_at(rng.roll(0, pool.size() - 1)))
		if pool.is_empty():
			pools.erase(rarity)
	return offer


## The offer for the level the commander has just reached: offer_card_count different skills, offer_started_skills of them
## from trees the player has started and the rest from new trees, each from a different one as long as there are enough.
## Too few of one kind leave their places to the other, and cards (roll_offer) fill what is still empty. Shuffled, so that
## the order gives nothing away. Not offered: a skill in an offer still waiting, and one that would do nothing yet
## (_is_useful), and one that belongs to later levels (RulesConfig.skill_row_levels). Without `skills`, only cards.
## On top of these, first in the offer: offer_class_skills skills of the tree of the commander's class.
static func roll_level_offer(commander: CommanderState, cards: DataCatalog, skills: DataCatalog, rng: Rng,
		rules: RulesConfig, army: Army = null, collection: CardCollection = null) -> Array[StringName]:
	var offer: Array[StringName] = []
	var started: Array[SkillData] = []
	var fresh: Array[SkillData] = []
	var of_class: Array[SkillData] = []
	var own_class := commander.get_hero_class()
	if skills != null:
		for skill: SkillData in skills.get_all():
			if commander.skills.is_open(skill) and commander.level >= _level_for(skill, rules) and _is_useful(skill, commander, cards, rules, army, collection) \
					and not commander.pending_offers.any(func(waiting: Array) -> bool: return waiting.has(skill.id)):
				if not skill.is_class_skill():
					(started if commander.skills.count_in(skill.tree) > 0 else fresh).append(skill)
				elif own_class != null and own_class.id == skill.hero_class:
					of_class.append(skill)
	_take_skills(offer, started, rules.offer_started_skills, rng)
	_take_skills(offer, fresh, rules.offer_card_count, rng)
	_take_skills(offer, started, rules.offer_card_count, rng)
	if offer.size() < rules.offer_card_count:
		var card_ids := roll_offer(commander.level, cards, rng, rules)
		if offer.is_empty() and of_class.is_empty():
			return card_ids
		offer.append_array(card_ids.slice(0, rules.offer_card_count - offer.size()))
	rng.shuffle(offer)
	var class_offer: Array[StringName] = []
	_take_skills(class_offer, of_class, rules.offer_class_skills, rng)
	return class_offer + offer


## The commander's level from which this skill is offered.
static func _level_for(skill: SkillData, rules: RulesConfig) -> int:
	if skill.is_class_skill():
		return rules.skill_row_levels[skill.class_row - 1]
	return rules.skill_row_levels[skill.opens_tier - 1 if skill.opens_tier > 0 else -1]


## Moves skills from `pool` to the offer, each open one with equal chance, until the offer holds `most`. A tree that gave
## one waits until the other trees of the pool have too.
static func _take_skills(offer: Array[StringName], pool: Array[SkillData], most: int, rng: Rng) -> void:
	var trees: Array[StringName] = []
	while offer.size() < most and not pool.is_empty():
		var candidates := pool.filter(func(skill: SkillData) -> bool: return not trees.has(skill.tree))
		if candidates.is_empty():
			trees.clear()
			continue
		var skill: SkillData = candidates[rng.roll(0, candidates.size() - 1)]
		pool.erase(skill)
		trees.append(skill.tree)
		offer.append(skill.id)


## False for a skill that would change nothing for this player now: it opens no new tier of cards, and it improves cards nobody
## has or units the army does not have. Without an army or a collection to look at, that part is not checked.
static func _is_useful(skill: SkillData, commander: CommanderState, cards: DataCatalog, rules: RulesConfig, army: Army,
		collection: CardCollection) -> bool:
	if skill.is_class_skill():
		return true
	if skill.opens_tier > commander.skills.get_open_tier(skill.tree) or skill.card_id != &"":
		return true
	if skill.card_group != &"" and collection != null:
		return collection.get_instance_ids().any(func(id: int) -> bool:
			var card := cards.get_by_id(collection.get_card_id(id)) as CardData
			return card != null and commander.skills.can_use(card, rules) \
				and skill.improves_card(commander.skills.improve_card(card, rules)))
	if skill.needs == &"" or army == null:
		return true
	return (army.stacks + army.champions).any(func(stack: StackState) -> bool:
		match skill.needs:
			SkillData.NEEDS_BLUNT:
				return stack.type.damage_type == Ids.DAMAGE_BLUNT
			SkillData.NEEDS_ELEMENT:
				return stack.get_element(rules) != &""
		return stack.get_shape(rules) == (Ids.SHAPE_MASS if skill.needs == SkillData.NEEDS_MASS else Ids.SHAPE_CONCENTRATED))


## Picks one entry of the oldest pending offer and drops that offer: a card joins the collection; an ability of
## `skills` is learned and the cards it gives join the collection, and with it every combo it completes.
## False (nothing changes) when no offer is pending or the id is not in it.
static func choose_offer(commander: CommanderState, offer_id: StringName, collection: CardCollection,
		skills: DataCatalog, rules: RulesConfig) -> bool:
	if commander == null or collection == null:
		push_error("HeroProgression.choose_offer: needs a commander and a collection")
		return false
	if not commander.get_offer().has(offer_id):
		return false
	var skill := skills.get_by_id(offer_id) as SkillData if skills != null else null
	if skill == null:
		collection.add_card(offer_id)
	elif commander.skills.learn(skill):
		for i in skill.card_copies:
			collection.add_card(skill.card_id)
		commander.skills.learn_combos(skills, rules)
	commander.pending_offers.pop_front()
	return true


static func _level_up(commander: CommanderState, cards: DataCatalog, rng: Rng, rules: RulesConfig,
		skills: DataCatalog, army: Army, collection: CardCollection) -> void:
	commander.level += 1
	commander.current_hp += rules.commander_hp_per_level
	if commander.level % 2 == 1:
		commander.spell_power += rules.spell_power_per_odd_level
	else:
		commander.knowledge += rules.knowledge_per_even_level
	var offer := roll_level_offer(commander, cards, skills, rng, rules, army, collection)
	if not offer.is_empty():
		commander.pending_offers.append(offer)


## One of the rarities in `pools`, by weight.
static func _roll_rarity(pools: Dictionary[StringName, Array], rng: Rng, rules: RulesConfig) -> StringName:
	var listed := Ids.RARITIES.filter(func(rarity: StringName) -> bool: return pools.has(rarity))
	var total := 0
	for rarity: StringName in listed:
		total += rules.offer_rarity_weights[rarity]
	var left := rng.roll(1, total)
	for rarity: StringName in listed:
		left -= rules.offer_rarity_weights[rarity]
		if left <= 0:
			return rarity
	return listed.back()
