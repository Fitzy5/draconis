class_name FormationData
extends Resource
## A ready-made formation: where an army lines up before a battle, whatever is in it. One file per formation in
## `data/formations/<id>.tres`. ArmyTactics turns it into places for the units. Read-only at runtime.
## The melee stacks make the front line, the ranged ones and the heroes the back line; the commander stands on its own.

const ROWS_CLOSE := &"close" ## Side by side around the middle.
const ROWS_SPREAD := &"spread" ## Evenly over the whole height of the field.
const ROWS_WINGS := &"wings" ## Half at the top edge and half at the bottom edge.
const ROWS_TOP := &"top" ## Side by side from the top edge down.
const ROWS: Array[StringName] = [ROWS_CLOSE, ROWS_SPREAD, ROWS_WINGS, ROWS_TOP]

@export var id: StringName ## Unique across data/formations, the file name. Saves refer to it.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var description: String = "" ## What it is good for, for the player.
@export var order: int = 0 ## Place in the list, lowest first.
## Columns of the deployment zone, 0 = the one farthest from the enemy.
@export var front_column: int = 0
@export var front_rows: StringName = ROWS_CLOSE ## One of ROWS.
@export var back_column: int = 0
@export var back_rows: StringName = ROWS_CLOSE ## One of ROWS.
@export var commander_column: int = 0
@export_range(0.0, 1.0) var commander_height: float = 0.5 ## 0 = the top edge of the field, 1 = the bottom edge.


## How far down the field (0 to 1) unit `index` of a line of `count` wants to stand.
static func get_height(rows: StringName, index: int, count: int) -> float:
	match rows:
		ROWS_SPREAD:
			return (index + 0.5) / count
		ROWS_WINGS:
			return float(index % 2)
		ROWS_TOP:
			return 0.0
	return 0.5


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	for field in ["display_name", "description"]:
		if (get(field) as String).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	for field in ["front_column", "back_column", "commander_column"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %d)" % [field, get(field)])
	for field in ["front_rows", "back_rows"]:
		if not ROWS.has(get(field)):
			problems.append("%s '%s' is not one of %s" % [field, get(field), ROWS])
	if commander_height < 0.0 or commander_height > 1.0:
		problems.append("commander_height must be 0 to 1 (got %s)" % commander_height)
	return problems
