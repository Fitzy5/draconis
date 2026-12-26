class_name ItemPool
extends RefCounted
## Every piece of equipment as one pool, whoever wears it: GearData (the commander), HeroGearData (heroes) and ArmyGearData
## (creature stacks). Their ids are unique over all three. Stateless; used by the shop
## (GameState.restock_shop, buy_item) and by what fights give (EncounterRewards).


## The item with this id, or null.
static func find(item_id: StringName, content: Content) -> Resource:
	for catalog: DataCatalog in [content.gear, content.hero_gear, content.army_gear]:
		if catalog.has_id(item_id):
			return catalog.get_by_id(item_id)
	return null


## Every item up to a tier that the player can still get: the commander's and the heroes' exist once per game. An item for
## a class of hero the army does not have is left out.
static func get_left(max_tier: int, game: GameState, content: Content) -> Array[Resource]:
	var left: Array[Resource] = []
	for catalog: DataCatalog in [content.gear, content.hero_gear, content.army_gear]:
		for item in catalog.get_all():
			if item.get("tier") <= max_tier and not is_owned(item, game) and _has_wearer(item, game):
				left.append(item)
	return left


static func _has_wearer(item: Resource, game: GameState) -> bool:
	return not item is HeroGearData or game.army.champions.any(func(hero: StackState) -> bool: return item.fits(hero.type))


## True for an item that exists once per game and is found already.
static func is_owned(item: Resource, game: GameState) -> bool:
	return (item is GearData and game.commander.gear.has_item(item.id)) \
		or (item is HeroGearData and game.commander.hero_gear.has_item(item.id))


## Puts an item in the inventory of whoever can wear it.
static func give(item: Resource, game: GameState) -> void:
	if item is GearData:
		game.commander.gear.add_item(item)
	elif item is HeroGearData:
		game.commander.hero_gear.add_item(item)
	else:
		game.army.add_gear(item)


## Gold for an item in the shop.
static func price(item: Resource, rules: RulesConfig) -> int:
	return item.price if item is ArmyGearData else rules.item_prices[item.get("tier") - 1]
