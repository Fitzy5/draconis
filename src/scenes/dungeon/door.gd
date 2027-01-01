class_name DungeonDoor
extends DungeonUsable
## A closed door across a dungeon passage (M28-T4), facing +z. It sinks into the floor when it opens. One that switches open
## shows a lamp for each of them; the shortcut's has a bar on its inside (+z) and opens by hand from there.

const THICKNESS := 0.35
const OPEN_TIME := 1.1

var door_id: StringName = &"" ## Empty for the shortcut.
var is_open := false
var barred_from := false ## The shortcut: the player stands on the side it cannot be opened from.

var _slab := Node3D.new()
var _shape: CollisionShape3D
var _lamps: Array[MeshInstance3D] = []
var _needed: Array[StringName] = []
var _on := 0
var _height := 3.0


## `switches` are the ids that open it; none = the shortcut.
func setup(new_id: StringName, switches: Array[StringName], width: float, height: float) -> void:
	door_id = new_id
	_needed = switches
	_height = height
	name = "Door_%s" % new_id if new_id != &"" else "Shortcut"
	var palette := Palette.shared()
	add_child(_slab)
	_add_box(_slab, Vector3(width, height, THICKNESS), Vector3(0.0, height / 2.0, 0.0), PlaceMaterials.near(PlaceMesh.WOOD, palette.wood))
	var iron := PrimitiveModels.matte(palette.steel_dark)
	iron.metallic = 0.6
	iron.roughness = 0.45
	for x: float in [-width * 0.33, 0.0, width * 0.33]:
		_add_box(_slab, Vector3(0.14, height, THICKNESS + 0.08), Vector3(x, height / 2.0, 0.0), iron)
	if switches.is_empty():
		_add_box(_slab, Vector3(width * 0.92, 0.28, 0.2), Vector3(0.0, 1.2, THICKNESS / 2.0 + 0.12),
			PrimitiveModels.matte(palette.gold))
	for i in switches.size():
		var x := (i - (switches.size() - 1) / 2.0) * 0.5
		_lamps.append(_add_box(_slab, Vector3(0.28, 0.28, THICKNESS + 0.2), Vector3(x, 1.9, 0.0), null))
	_shape = _add_shape(Vector3(width, height, THICKNESS), Vector3(0.0, height / 2.0, 0.0))


func get_prompt() -> String:
	if is_open:
		return ""
	if _needed.is_empty():
		return "Barred from the other side" if barred_from else "E: lift the bar"
	return "Locked: %d of %d switches" % [_on, _needed.size()]


## Lights a lamp for each of its switches that is on.
func show_switches(turned_on: Array[StringName]) -> void:
	_on = 0
	for i in _needed.size():
		var on := turned_on.has(_needed[i])
		_on += int(on)
		_lamps[i].material_override = PrimitiveModels.glowing(
			Palette.shared().allowed if on else Palette.shared().refused)


func open() -> void:
	is_open = true
	_shape.disabled = true
	var tween := create_tween()
	tween.tween_property(_slab, "position:y", -_height - 0.1, OPEN_TIME).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(_slab.hide)
