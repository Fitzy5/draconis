class_name HeroProgression
extends RefCounted
## Commander XP, levels and level-up card offers (ROADMAP 4b.4.11). Stateless: the state is in
## CommanderState (level, xp, SP, KN, pending_offers), which GameState saves.
##   XP from a victory      = power of the enemy creatures killed / xp_power_divisor
##   XP to go from L to L+1 = xp_level_base * L * (L + 1) / 2   (100, 300, 600, 1000, ...)
##   each level reached: more max HP, SP on odd levels, KN on even levels, and an offer of 3 different cards
##   with tier <= 1 + floor(level / offer_tier_step), weighted by rarity, rolled with the game Rng.
## Abilities of the hidden skill tree (4e) take the place of some of the cards: roll_level_offer.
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
## which is xp_level_base * (level - 1) * level * (level + 1) / 6   (0, 100, 400, 1000, 2000, ...).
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
## and one offer per level, added to commander.pending_offers. Without `skills` offers hold only cards. Returns the
## number of levels gained.
static func add_xp(commander: CommanderState, amount: int, cards: DataCatalog, rng: Rng, rules: RulesConfig,
		skills: DataCatalog = null) -> int:
	if commander == null or cards == null or rng == null or rules == null or amount < 0 or rules.xp_level_base < 1:
		push_error("HeroProgression.add_xp: needs a commander, cards, an Rng, valid rules and an amount of 0 or more (got %d)"
			% amount)
		return 0
	commander.xp += amount
	var gained := 0
	while commander.xp >= xp_for_level(commander.level + 1, rules):
		_level_up(commander, cards, rng, rules, skills)
		gained += 1
	return gained


## Different card ids (offer_card_count of them) for a commander at `level`, in the order rolled. Each one: roll
## a rarity by offer_rarity_weights among the rarities that still have a card of an allowed tier, then any of
## those cards with equal chance. Cards that are not obtainable yet are never offered. Fewer ids only when the pool has fewer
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


## The offer for the level the commander has just reached: for each path of the skill tree offer_skills_per_path of its
## open abilities (SkillState.is_open, equal chance), and cards (roll_offer) for the places left. Shuffled, so that the
## order gives no path away. An ability in an offer still waiting is not offered again. A path with nothing open leaves its
## place to a card. Without `skills`, only cards.
static func roll_level_offer(commander: CommanderState, cards: DataCatalog, skills: DataCatalog, rng: Rng,
		rules: RulesConfig) -> Array[StringName]:
	var offer: Array[StringName] = []
	if skills != null:
		for path in SkillData.PATHS:
			var open: Array[StringName] = []
			for skill: SkillData in skills.get_all():
				if skill.path == path and commander.skills.is_open(skill, commander.level) \
						and not commander.pending_offers.any(func(waiting: Array) -> bool: return waiting.has(skill.id)):
					open.append(skill.id)
			for i in mini(rules.offer_skills_per_path, open.size()):
				if offer.size() < rules.offer_card_count:
					offer.append(open.pop_at(rng.roll(0, open.size() - 1)))
	var card_ids := roll_offer(commander.level, cards, rng, rules)
	if offer.is_empty():
		return card_ids
	offer.append_array(card_ids.slice(0, rules.offer_card_count - offer.size()))
	rng.shuffle(offer)
	return offer


## Picks one entry of the oldest pending offer and drops that offer: a card joins the collection; an ability of
## `skills` is learned and the cards it gives join the collection.
## False (nothing changes) when no offer is pending or the id is not in it.
static func choose_offer(commander: CommanderState, offer_id: StringName, collection: CardCollection,
		skills: DataCatalog) -> bool:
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
	commander.pending_offers.pop_front()
	return true


static func _level_up(commander: CommanderState, cards: DataCatalog, rng: Rng, rules: RulesConfig,
		skills: DataCatalog) -> void:
	commander.level += 1
	commander.current_hp += rules.commander_hp_per_level
	if commander.level % 2 == 1:
		commander.spell_power += rules.spell_power_per_odd_level
	else:
		commander.knowledge += rules.knowledge_per_even_level
	var offer := roll_level_offer(commander, cards, skills, rng, rules)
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
