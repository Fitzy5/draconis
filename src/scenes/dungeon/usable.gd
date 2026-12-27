class_name DungeonUsable
extends StaticBody3D
## Something the player looks at in first person and uses with E (M28-T4): a switch, a door or the treasure chest of a dungeon,
## a building or a soldier of the town. It shows itself and says what E does; whether using it does anything is decided by
## DungeonView or TownView and the rules.

## Collision layer of the levers and the chest: the player bumps into them, but they hide no outline (WorldFilter).
const SMALL_THINGS_LAYER := 2


## The line shown while the player looks at it. Empty = nothing to say.
func get_prompt() -> String:
	return ""


## Outlines `model` over the dark filter, so that it is found, until _unmark().
func _mark(model: Node3D) -> void:
	collision_layer = SMALL_THINGS_LAYER
	WorldFilter.outline_unit(model, false, false)
	WorldFilter.hide_outline_behind_walls(model)


func _unmark(model: Node3D) -> void:
	for copy in model.find_children("Silhouette*", "MeshInstance3D", true, false):
		copy.queue_free()


## Adds the box the player bumps into and looks at.
func _add_shape(size: Vector3, at: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	add_child(shape)
	return shape


## Adds a plain box in a palette color to `parent`.
static func _add_box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	parent.add_child(part)
	return part
