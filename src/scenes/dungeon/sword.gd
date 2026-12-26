class_name DungeonSword
extends Node3D
## The sword in the player's hand in a dungeon (M28-T5): swing() shows a cut and says whether one was possible, one every
## strike_interval seconds. Whom it hits is up to DungeonView and the rules.

const MODEL := "res://art/models/weapons/sword_1handed.gltf"
const SHINE := 0.35
const SWING_SECONDS := 0.3
const REST_POSITION := Vector3(0.55, -0.45, -0.8)
const REST_ROTATION := Vector3(-0.5, 0.25, -0.35)
const CUT_POSITION := Vector3(-0.4, -0.3, -0.85)
const CUT_ROTATION := Vector3(-1.35, 0.9, 0.5)

var _wait := 0.0 ## Seconds until the next swing.
var _tween: Tween


func _ready() -> void:
	name = "Sword"
	var model := (load(MODEL) as PackedScene).instantiate() as Node3D
	model.scale = Vector3(0.3, 0.5, 0.36) # slim, like the people's
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		# It shines a little by itself, so that it is seen in the dark too.
		var material := mesh.mesh.surface_get_material(0).duplicate() as BaseMaterial3D
		material.emission_enabled = true
		material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		material.emission = Color(SHINE, SHINE, SHINE)
		material.emission_texture = material.albedo_texture
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(model)
	position = REST_POSITION
	rotation = REST_ROTATION


func _physics_process(delta: float) -> void:
	_wait = maxf(0.0, _wait - delta)


## Swings the sword. False (nothing happens) when the last swing was too short ago.
func swing(interval: float) -> bool:
	if _wait > 0.0:
		return false
	_wait = interval
	if _tween != null:
		_tween.kill()
	position = REST_POSITION
	rotation = REST_ROTATION
	_tween = create_tween().set_trans(Tween.TRANS_QUAD)
	_tween.tween_property(self, "position", CUT_POSITION, SWING_SECONDS * 0.4)
	_tween.parallel().tween_property(self, "rotation", CUT_ROTATION, SWING_SECONDS * 0.4)
	_tween.tween_property(self, "position", REST_POSITION, SWING_SECONDS * 0.6)
	_tween.parallel().tween_property(self, "rotation", REST_ROTATION, SWING_SECONDS * 0.6)
	return true
