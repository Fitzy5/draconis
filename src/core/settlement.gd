class_name Settlement
extends RefCounted
## The buildings of the player's town, with their levels, and what the shop has in stock. Owned by GameState (`settlement`)
## and saved. A new game starts with the free ones (the Town Hall and the barracks); the rest is bought with gold through GameState.build.

# Event types in ActionResult.events.
## A building was built or improved. {"type", "building": StringName, "level": int (now), "cost": int (gold), "gold_left": int}
const EVENT_BUILT := &"built"

var levels: Dictionary[StringName, int] = {} ## Building id -> its level, 1 or more. Missing = not built.
var stock: Array[StringName] = [] ## Ids of the items the shop sells now (ItemPool).
var stock_day: int = 0 ## Day the stock was last changed.


## The buildings a new game has.
func setup(buildings: DataCatalog) -> void:
	levels.clear()
	for building: BuildingData in buildings.get_all():
		if building.is_free():
			levels[building.id] = 1


func has_building(building_id: StringName) -> bool:
	return levels.has(building_id)


## 0 when it is not built.
func get_level(building_id: StringName) -> int:
	return levels.get(building_id, 0)


## The level of the town: that of its Town Hall, at least 1.
func get_town_level() -> int:
	return maxi(get_level(Ids.BUILDING_TOWN_HALL), 1)


## Gold for the next level of a building, or 0 when it has them all.
func next_price(building: BuildingData) -> int:
	var level := get_level(building.id)
	return building.prices[level] if level < building.get_max_level() else 0


## Builds a building, or improves it by a level. Fails and changes nothing, checked in this order: no building
## (ERR_INVALID_TARGET), it has every level (ERR_NOT_AVAILABLE), the Town Hall is too low (ERR_TOWN_LEVEL), too little gold
## (ERR_NOT_ENOUGH_GOLD).
func build(building: BuildingData, overworld: OverworldState) -> ActionResult:
	if building == null:
		return ActionResult.failure(ActionResult.ERR_INVALID_TARGET)
	var level := get_level(building.id) + 1
	if level > building.get_max_level():
		return ActionResult.failure(ActionResult.ERR_NOT_AVAILABLE)
	if building.get_needed_town_level(level) > get_town_level():
		return ActionResult.failure(ActionResult.ERR_TOWN_LEVEL)
	var price := next_price(building)
	if price > overworld.get_resource(Ids.RESOURCE_GOLD):
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_GOLD)
	overworld.add_resource(Ids.RESOURCE_GOLD, -price)
	levels[building.id] = level
	return ActionResult.success([{"type": EVENT_BUILT, "building": building.id, "level": level, "cost": price,
		"gold_left": overworld.get_resource(Ids.RESOURCE_GOLD)}])
