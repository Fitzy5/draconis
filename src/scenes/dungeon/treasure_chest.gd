class_name TreasureChest
extends DungeonUsable
## The chest of a treasure room (M28-T4), facing +z. Open and dark once its spell is taken.

const SCALE := 0.9
const LID_OPEN := -1.9 ## Radians.
const OPEN_TIME := 0.5

var is_taken := false

var _model: Node3D
var _lid: Node3D
var _light := OmniLight3D.new()


func setup(look: Dictionary, taken: bool) -> void:
	name = "TreasureChest"
	_model = DungeonLook.piece(look, "chest", SCALE)
	add_child(_model)
	_lid = _model.find_child("chest_lid", true, false) as Node3D
	_light.light_color = Palette.shared().gold
	_light.light_energy = 4.0
	_light.omni_range = 5.0
	_light.position = Vector3(0.0, 1.6, 0.8)
	add_child(_light)
	_add_shape(Vector3(1.6, 1.9, 1.2), Vector3(0.0, 0.95, 0.0)) # as tall as the player's eyes, so a level look finds it
	if taken:
		is_taken = true
		_lid.rotation.x = LID_OPEN
		_light.hide()


func _ready() -> void:
	if not is_taken:
		_mark(_model)


func get_prompt() -> String:
	return "" if is_taken else "E: open the chest"


func open() -> void:
	is_taken = true
	_unmark(_model)
	_light.hide()
	create_tween().tween_property(_lid, "rotation:x", LID_OPEN, OPEN_TIME)
