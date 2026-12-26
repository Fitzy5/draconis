class_name EncounterRewards
extends RefCounted
## What a won fight gives besides gold and XP (ROADMAP 4d.5). Stateless: every roll uses the game's Rng, every weight is
## in RulesConfig (reward_*), and what is found goes into the game and into the Loot at once.
##   A fight of a tier gives one thing: a card, a piece of equipment or a common passive, by reward_kind_weights.
##   A tough fight (tough_reward_tier) also gives a passive on top: give_tough_passive.
##   A dungeon fight gives a card and has no tier: give_card.
##   Any fight may give equipment for a hero on top, a boss and a chest always do: roll_hero_gear, give_hero_gear.
##   Nothing left of the kind rolled: equipment instead of a passive, a card instead of equipment.

const DEFAULT_TIER := 1 ## Of a guard whose data names no `reward_tier`.
const MAX_TIER := EncounterData.MAX_STARS ## An encounter's stars are its tier.


## Why a `reward_tier` read from a file is refused. Empty = it is usable.
static func check_tier(value: Variant) -> String:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or value != floorf(value) or value < 1 or value > MAX_TIER:
		return "'reward_tier' must be a whole number from 1 to %d (got %s)" % [MAX_TIER, value]
	return ""


## Rolls the reward of a won fight of this tier, and gives it.
static func give(tier: int, game: GameState, content: Content, loot: GameState.Loot) -> void:
	if tier < 1 or tier > MAX_TIER:
		push_error("EncounterRewards.give: tier must be 1 to %d (got %d)" % [MAX_TIER, tier])
		return
	match _pick_weighted(content.rules.reward_kind_weights[tier], game.rng):
		Ids.REWARD_CARD:
			give_card(game, content, loot)
		Ids.REWARD_GEAR:
			_give_gear(tier, game, content, loot)
		Ids.REWARD_PASSIVE:
			_give_passive(_passives_left(Ids.RARITY_COMMON, game, content), tier, game, content, loot)
	if tier == content.rules.tough_reward_tier:
		give_tough_passive(game, content, loot)


## The passive every tough fight gives: first_tough_passive the first time, then a rare one while any is
## left, then a common one.
static func give_tough_passive(game: GameState, content: Content, loot: GameState.Loot) -> void:
	var pool := _passives_left(Ids.RARITY_RARE, game, content)
	var first := content.passives.get_by_id(content.rules.first_tough_passive) as PassiveData
	if first != null and game.commander.passives.count_of(first.id) == 0:
		pool = [first]
	elif pool.is_empty():
		pool = _passives_left(Ids.RARITY_COMMON, game, content)
	_give_passive(pool, content.rules.tough_reward_tier, game, content, loot)


## One passive of `pool` with equal chance. `tier` is for the equipment given when the pool is empty.
static func _give_passive(pool: Array[PassiveData], tier: int, game: GameState, content: Content,
		loot: GameState.Loot) -> void:
	if pool.is_empty():
		_give_gear(tier, game, content, loot)
		return
	var passive := pool[game.rng.roll(0, pool.size() - 1)]
	game.commander.passives.add(passive)
	loot.passive_ids.append(passive.id)


## An item for the commander that the player does not own yet, of a tier rolled by reward_gear_tier_weights. When that
## tier has none left: the lower tiers, nearest first, then the higher ones.
static func _give_gear(tier: int, game: GameState, content: Content, loot: GameState.Loot) -> void:
	var rolled: int = _pick_weighted(content.rules.reward_gear_tier_weights[tier], game.rng)
	for gear_tier: int in range(rolled, 0, -1) + range(rolled + 1, GearData.MAX_TIER + 1):
		var pool := _gear_left(gear_tier, game, content)
		if not pool.is_empty():
			var item := pool[game.rng.roll(0, pool.size() - 1)]
			game.commander.gear.add_item(item)
			loot.gear_ids.append(item.id)
			return
	give_card(game, content, loot)


## Equipment for a hero on top of a won fight: always for a boss, else by hero_gear_chance.
static func roll_hero_gear(tier: int, is_boss: bool, game: GameState, content: Content, loot: GameState.Loot) -> void:
	if is_boss:
		give_hero_gear(content.rules.hero_gear_boss_tier, game, content, loot)
	elif game.rng.chance(content.rules.hero_gear_chance):
		give_hero_gear(tier, game, content, loot)


## An item for the heroes that the player does not own yet, of a tier rolled like the commander's gear. Those a hero of the
## army can wear come first. Nothing when all of them are found.
static func give_hero_gear(tier: int, game: GameState, content: Content, loot: GameState.Loot) -> void:
	var left := content.hero_gear.get_all().filter(func(item: HeroGearData) -> bool:
		return not game.commander.hero_gear.has_item(item.id))
	var useful := left.filter(func(item: HeroGearData) -> bool:
		return game.army.champions.any(func(hero: StackState) -> bool: return item.fits(hero.type)))
	if not useful.is_empty():
		left = useful
	if left.is_empty():
		return
	var rolled: int = _pick_weighted(content.rules.reward_gear_tier_weights[tier], game.rng)
	for gear_tier: int in range(rolled, 0, -1) + range(rolled + 1, HeroGearData.MAX_TIER + 1):
		var pool := left.filter(func(item: HeroGearData) -> bool: return item.tier == gear_tier)
		if not pool.is_empty():
			var item: HeroGearData = pool[game.rng.roll(0, pool.size() - 1)]
			game.commander.hero_gear.add_item(item)
			loot.hero_gear_ids.append(item.id)
			return


## A found card: a rarity by the level-up weights, then any card of it. Cards the commander can already use come first; only
## when there are none, any other.
static func give_card(game: GameState, content: Content, loot: GameState.Loot) -> void:
	var pools: Dictionary[StringName, Array] = {}
	var cards := content.obtainable_cards()
	var usable := cards.filter(func(card: CardData) -> bool:
		return card.tree != &"" and game.commander.skills.can_use(card, content.rules))
	for card: CardData in cards if usable.is_empty() else usable:
		if not pools.has(card.rarity):
			pools[card.rarity] = []
		pools[card.rarity].append(card.id)
	if pools.is_empty():
		push_error("EncounterRewards: no card is obtainable")
		return
	var weights: Dictionary[StringName, int] = {}
	for rarity in Ids.RARITIES:
		if pools.has(rarity):
			weights[rarity] = content.rules.offer_rarity_weights[rarity]
	var pool := pools[_pick_weighted(weights, game.rng)]
	loot.add_card(pool[game.rng.roll(0, pool.size() - 1)], game.collection)


static func _passives_left(rarity: StringName, game: GameState, content: Content) -> Array[PassiveData]:
	var left: Array[PassiveData] = []
	for passive: PassiveData in content.passives.get_all():
		if passive.rarity == rarity and game.commander.passives.count_of(passive.id) < passive.max_times:
			left.append(passive)
	return left


static func _gear_left(tier: int, game: GameState, content: Content) -> Array[GearData]:
	var left: Array[GearData] = []
	for item: GearData in content.gear.get_all():
		if item.tier == tier and not game.commander.gear.has_item(item.id):
			left.append(item)
	return left


## One key of `weights` (key -> weight). A weight of 0 is never picked. The rules check that they add up to at least 1.
static func _pick_weighted(weights: Dictionary, rng: Rng) -> Variant:
	var total := 0
	for key: Variant in weights:
		total += int(weights[key])
	var left := rng.roll(1, total)
	for key: Variant in weights:
		left -= int(weights[key])
		if left <= 0:
			return key
	return null
