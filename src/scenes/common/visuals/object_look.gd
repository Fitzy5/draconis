class_name ObjectLook
extends Resource
## The model of one kind of map object. One file per kind in `data/visuals/objects/<id>.tres`; the id is
## Visuals.object_look_id(): the object type (Ids.MAP_OBJECT_TYPES), or "<type>_<detail>" for one resource or dungeon.
## An enemy_group has none: it shows its strongest unit's UnitLook.

@export var id: StringName
@export_file var model: String = "" ## Scene standing on y = 0 and facing +z. Empty or missing = the primitive model.
@export var scale: float = 1.0
@export_range(-180.0, 180.0) var turn_degrees: float = 0.0
@export var tint: Color = Color.WHITE
@export var display_name: String = "" ## What the screens call this place [PLACEHOLDER]. Empty for kinds named elsewhere.


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if scale <= 0.0:
		problems.append("scale must be above 0 (got %s)" % scale)
	return problems
