class_name DungeonSwitch
extends DungeonUsable
## A lever on a dungeon wall (M28-T4). Up with a red lamp = off, down with a green lamp = on, for good. It faces +z.

const HEIGHT := 1.4 ## Of the lever above the floor.
const OFF_WALL := 0.15 ## The model's middle stands off the wall, so that the wall does not count as hiding it.
const LEVER_TILT := 0.8 ## Radians up or down from pointing straight out of the wall.
const PULL_TIME := 0.35

var switch_id: StringName = &""
var is_on := false

var _model := Node3D.new()
var _lever := Node3D.new()
var _lamp: MeshInstance3D
var _light := OmniLight3D.new()


func setup(new_id: StringName, on: bool) -> void:
	switch_id = new_id
	is_on = on
	name = "Switch_%s" % new_id
	var palette := Palette.shared()
	_model.position = Vector3(0.0, 0.0, OFF_WALL)
	add_child(_model)
	var plate := Node3D.new()
	plate.position = Vector3(0.0, HEIGHT, -OFF_WALL)
	_model.add_child(plate)
	_add_box(plate, Vector3(0.6, 1.0, 0.12), Vector3(0.0, 0.0, 0.06), PlaceMaterials.near(PlaceMesh.BLOCKS, palette.stone_pale))
	_lever.position.z = 0.12
	plate.add_child(_lever)
	_add_box(_lever, Vector3(0.14, 0.14, 0.6), Vector3(0.0, 0.0, 0.3), PlaceMaterials.near(PlaceMesh.WOOD, palette.wood))
	_add_box(_lever, Vector3(0.24, 0.24, 0.24), Vector3(0.0, 0.0, 0.6), PrimitiveModels.matte(palette.gold))
	_lamp = _add_box(plate, Vector3(0.24, 0.24, 0.12), Vector3(0.0, 0.7, 0.06), null)
	_light.position = Vector3(0.0, 0.7, 0.5)
	_light.omni_range = 4.5
	_light.light_energy = 3.0
	plate.add_child(_light)
	_add_shape(Vector3(1.0, 1.9, 0.3), Vector3(0.0, HEIGHT + 0.1, 0.15))
	_lever.rotation.x = LEVER_TILT if on else -LEVER_TILT
	_show_lamp()


func _ready() -> void:
	if not is_on:
		_mark(_model)


func get_prompt() -> String:
	return "" if is_on else "E: pull the lever"


## Pulls the lever down.
func turn_on() -> void:
	is_on = true
	_unmark(_model)
	_show_lamp()
	create_tween().tween_property(_lever, "rotation:x", LEVER_TILT, PULL_TIME).set_trans(Tween.TRANS_BACK)


func _show_lamp() -> void:
	var color := Palette.shared().allowed if is_on else Palette.shared().refused
	_lamp.material_override = PrimitiveModels.glowing(color)
	_light.light_color = color
