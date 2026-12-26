class_name EncounterRewards
extends RefCounted
## What a won fight gives besides XP (ROADMAP 4d.5): the player takes either one random find or gold, never both.
## Stateless: every roll uses the game's Rng, every weight is in RulesConfig (reward_*).
##   roll_offer rolls the find of a won fight and writes it into the Loot, without giving it: an ability card, a piece of
##   equipment for Jan, a hero or the soldiers, or extra XP for Jan, by reward_kind_weights of the fight's tier.
##   An enemy commander always has equipment, of reward_boss_tier. A boss whose data names a card has that card.
##   GameState.choose_loot gives what the player picked: give_offer.
## The chest of a dungeon is not a fight: it gives equipment for a hero at once (give_hero_gear).

const DEFAULT_TIER := 1 ## Of a guard whose data names no `reward_tier`.
const MAX_TIER := EncounterData.MAX_STARS ## An encounter's stars are its tier.


## Why a `reward_tier` read from a file is refused. Empty = it is usable.
static func check_tier(value: Variant) -> String:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or value != floorf(value) or value < 1 or value > MAX_TIER:
		return "'reward_tier' must be a whole number from 1 to %d (got %s)" % [MAX_TIER, value]
	return ""


## Rolls the find of a won fight of this tier into loot.offer_*. loot.xp must be set: extra XP is a share of it.
static func roll_offer(tier: int, is_boss: bool, game: GameState, content: Content, loot: GameState.Loot) -> void:
	if tier < 1 or tier > MAX_TIER:
		push_error("EncounterRewards.roll_offer: tier must be 1 to %d (got %d)" % [MAX_TIER, tier])
		return
	var kind: StringName = Ids.REWARD_GEAR if is_boss else _pick_weighted(content.rules.reward_kind_weights[tier], game.rng)
	match kind:
		Ids.REWARD_CARD:
			offer_card(_roll_card(tier, game, content), loot)
		Ids.REWARD_GEAR:
			loot.offer_kind = kind
			loot.offer_item = pick_gear(content.rules.reward_boss_tier if is_boss else tier, game, content)
		Ids.REWARD_XP:
			loot.offer_kind = kind
			loot.offer_xp = maxi(1, roundi(loot.xp * content.rules.reward_xp_share))


## Makes this card the find.
static func offer_card(card: CardData, loot: GameState.Loot) -> void:
	loot.offer_kind = Ids.REWARD_CARD
	loot.offer_item = card


## Gives the find of `loot` to the player and names it in the loot.
static func give_offer(game: GameState, content: Content, loot: GameState.Loot) -> void:
	match loot.offer_kind:
		Ids.REWARD_CARD:
			loot.add_card((loot.offer_item as CardData).id, game.collection)
		Ids.REWARD_GEAR:
			give_gear(loot.offer_item, game, loot)
		Ids.REWARD_XP:
			loot.xp += loot.offer_xp
			loot.levels_gained += HeroProgression.add_xp(game.commander, loot.offer_xp, content.cards, game.rng, content.rules,
				content.skills, game.army, game.collection)


## Picks any piece of equipment without giving it (GearData, HeroGearData or ArmyGearData): for Jan and the heroes those not owned yet, for the soldiers every one. The tier is rolled by
## reward_gear_tier_weights; soldiers have items of every tier, so there is always one.
static func pick_gear(tier: int, game: GameState, content: Content) -> Resource:
	var pool: Array = content.gear.get_all().filter(func(item: GearData) -> bool:
		return not game.commander.gear.has_item(item.id))
	pool.append_array(_hero_gear_left(game, content))
	pool.append_array(content.army_gear.get_all())
	return _roll_tier(pool, tier, game, content)


## Equipment for a hero, given at once. Nothing when all of it is found.
static func give_hero_gear(tier: int, game: GameState, content: Content, loot: GameState.Loot) -> void:
	var item := _roll_tier(_hero_gear_left(game, content), tier, game, content)
	if item != null:
		give_gear(item, game, loot)


## Puts a picked piece of equipment where it belongs, and names it in `loot`.
static func give_gear(item: Resource, game: GameState, loot: GameState.Loot) -> void:
	if item is GearData:
		game.commander.gear.add_item(item)
		loot.gear_ids.append(item.id)
	elif item is HeroGearData:
		game.commander.hero_gear.add_item(item)
		loot.hero_gear_ids.append(item.id)
	elif item is ArmyGearData:
		game.army.add_gear(item)
		loot.army_gear_ids.append(item.id)


## The items for heroes that the player does not own yet: those a hero of the army can wear, or all when there are none.
static func _hero_gear_left(game: GameState, content: Content) -> Array:
	var left := content.hero_gear.get_all().filter(func(item: HeroGearData) -> bool:
		return not game.commander.hero_gear.has_item(item.id))
	var useful := left.filter(func(item: HeroGearData) -> bool:
		return game.army.champions.any(func(hero: StackState) -> bool: return item.fits(hero.type)))
	return left if useful.is_empty() else useful


## One item of `pool` of a tier rolled by reward_gear_tier_weights. When that tier has none: the lower tiers, nearest
## first, then the higher ones. Null when the pool is empty.
static func _roll_tier(pool: Array, tier: int, game: GameState, content: Content) -> Resource:
	if pool.is_empty():
		return null
	var rolled: int = _pick_weighted(content.rules.reward_gear_tier_weights[tier], game.rng)
	for gear_tier: int in range(rolled, 0, -1) + range(rolled + 1, GearData.MAX_TIER + 1):
		var of_tier := pool.filter(func(item: Resource) -> bool: return item.tier == gear_tier)
		if not of_tier.is_empty():
			return of_tier[game.rng.roll(0, of_tier.size() - 1)]
	return null


## A card up to the fight's tier that the commander can use now: a rarity by the level-up weights, then any card of it.
## When there is none, any obtainable card of tier 1.
static func _roll_card(tier: int, game: GameState, content: Content) -> CardData:
	var cards := content.obtainable_cards()
	var usable := cards.filter(func(card: CardData) -> bool:
		return card.tier <= tier and game.commander.skills.can_use(card, content.rules))
	if usable.is_empty():
		usable = cards.filter(func(card: CardData) -> bool: return card.tier == 1)
	var weights: Dictionary[StringName, int] = {}
	for card: CardData in usable:
		weights[card.rarity] = content.rules.offer_rarity_weights[card.rarity]
	var rarity: StringName = _pick_weighted(weights, game.rng)
	var pool := usable.filter(func(card: CardData) -> bool: return card.rarity == rarity)
	return pool[game.rng.roll(0, pool.size() - 1)]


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
