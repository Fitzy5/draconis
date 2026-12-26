class_name Settlement
extends RefCounted
## The buildings that stand at the player's base. Owned by GameState (`settlement`) and saved. A new game starts with the free
## ones; the others are bought with gold through GameState.build.

# Event types in ActionResult.events.
## A building was bought. {"type", "building": StringName, "cost": int (gold), "gold_left": int}
const EVENT_BUILT := &"built"

var built: Array[StringName] = [] ## Building ids, in the order they were built.


## The buildings a new game has.
func setup(buildings: DataCatalog) -> void:
	built.clear()
	for building: BuildingData in buildings.get_all():
		if building.is_free():
			built.append(building.id)


func has_building(building_id: StringName) -> bool:
	return built.has(building_id)


## Buys a building. Fails and changes nothing, checked in this order: no building (ERR_INVALID_TARGET), it stands already
## (ERR_NOT_AVAILABLE), too little gold (ERR_NOT_ENOUGH_GOLD).
func build(building: BuildingData, overworld: OverworldState) -> ActionResult:
	if building == null:
		return ActionResult.failure(ActionResult.ERR_INVALID_TARGET)
	if has_building(building.id):
		return ActionResult.failure(ActionResult.ERR_NOT_AVAILABLE)
	if building.price > overworld.get_resource(Ids.RESOURCE_GOLD):
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_GOLD)
	overworld.add_resource(Ids.RESOURCE_GOLD, -building.price)
	built.append(building.id)
	return ActionResult.success([{"type": EVENT_BUILT, "building": building.id, "cost": building.price,
		"gold_left": overworld.get_resource(Ids.RESOURCE_GOLD)}])
