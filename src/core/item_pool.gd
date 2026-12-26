class_name ItemPool
extends RefCounted
## All equipment (GearData) as one pool: what the shop (GameState.restock_shop, buy_item) and fights (EncounterRewards) draw
## from. Stateless.


## Every item up to a tier that the player can still get and somebody in the party can wear. Special pieces exist once per game.
static func get_left(max_tier: int, game: GameState, content: Content) -> Array[GearData]:
	var left: Array[GearData] = []
	for item: GearData in content.gear.get_all():
		if item.tier <= max_tier and not is_taken(item, game) and _has_wearer(item, game):
			left.append(item)
	return left


static func _has_wearer(item: GearData, game: GameState) -> bool:
	return item.fits(game.commander.type) \
		or (game.army.champions + game.army.stacks).any(func(unit: StackState) -> bool: return item.fits(unit.type))


## True for a special piece the player has already.
static func is_taken(item: GearData, game: GameState) -> bool:
	return item.is_unique() and (game.army.gear_bag.has(item) or game.commander.gear.is_worn(item)
		or game.army.stacks.any(func(stack: StackState) -> bool: return stack.gear.has(item)))


## Gold for an item in the shop.
static func price(item: GearData, rules: RulesConfig) -> int:
	return rules.item_prices[item.tier - 1]
