class_name BuildingData
extends Resource
## A building of the player's settlement, the base. One file per building in `data/buildings/<id>.tres`. Read-only at runtime;
## which ones stand is Settlement. What a building lets the player do is in GameState, by its id.

@export var id: StringName ## One of Ids.BUILDINGS. Saves refer to it, so a new name changes only display_name.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var description: String = "" ## What it is for, for the player.
@export var order: int = 0 ## Place on the base screen, lowest first.
@export var price: int = 0 ## Gold to build it. 0 = a new game starts with it.


func is_free() -> bool:
	return price == 0


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if not Ids.BUILDINGS.has(id):
		problems.append("id '%s' is not one of %s" % [id, Ids.BUILDINGS])
	for field: String in ["display_name", "description"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	if price < 0:
		problems.append("price must not be negative (got %d)" % price)
	return problems
