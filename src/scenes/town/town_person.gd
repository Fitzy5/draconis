class_name TownPerson
extends DungeonUsable
## A hero or a soldier of the player's army, or Leo, standing in the town, facing +z. Looking at them says who they are.

var _line := ""


## `look_id`: a file in `data/visuals/units`; `size`: tiles of the unit's footprint in battle.
func setup(look_id: StringName, line: String, size := 1) -> void:
	_line = line
	name = String(look_id).to_pascal_case()
	collision_layer = SMALL_THINGS_LAYER
	var model := ModelLibrary.unit(look_id)
	model.scale = Vector3.ONE * (EncounterTrigger.LARGE_MODEL_SCALE if size > 1 else EncounterTrigger.MODEL_SCALE)
	ModelLibrary.rest_off_screen(model)
	add_child(model)
	var width := 1.6 if size > 1 else 0.7
	_add_shape(Vector3(width, 1.9, width), Vector3(0.0, 0.95, 0.0)) # as tall as the player's eyes, so a level look finds it


func get_prompt() -> String:
	return _line
