class_name GearDrag
extends RefCounted
## A piece of equipment on its way between the inventory and the units of the army screen: the data of a drag.

const ITEM := &"gear_item" ## The GearData.
const WEARER := &"gear_wearer" ## The id of the unit that wears it (GameState.get_worn), or BAG.
const BAG := &"" ## Nobody wears it.


## Starts a drag from a control, with the picture of the item under the mouse.
static func start(from: Control, item: GearData, wearer: StringName) -> Dictionary:
	var picture := ListRow.make_icon(InventoryScreen.item_icon(item.icon), ListRow.ICON_SIZE * 2.0)
	picture.size = picture.custom_minimum_size
	from.set_drag_preview(picture)
	return {ITEM: item, WEARER: wearer}


static func is_gear(data: Variant) -> bool:
	return data is Dictionary and data.has(ITEM)


## True for an item that a unit wears, false for one from the bag.
static func is_worn(data: Variant) -> bool:
	return is_gear(data) and data[WEARER] != BAG
