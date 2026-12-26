class_name ViewCulling
extends Node
## Hides what stands on the map while neither it nor its shadow can be on screen. The engine leaves out what is off screen
## by itself, but not from the sun's shadows: under a low sun everything on the map up to its edge was drawn for those.

const OBJECT_REACH := 12.0 ## Radius around a map object that holds it and its shadow. The city is the largest.
const BATCH_REACH := 6.0 ## Added around a batch of scenery (TerrainDressing) for its shadows.

var camera: Camera3D
var objects: Node3D ## Its children are the map objects.

var _batches: Dictionary[GeometryInstance3D, Vector4] = {} ## Batch -> middle and radius.


## After the camera has moved.
func _init(map_camera: Camera3D, map_objects: Node3D, scenery: Node3D) -> void:
	name = "ViewCulling"
	process_priority = 10
	camera = map_camera
	objects = map_objects
	for batch: GeometryInstance3D in scenery.find_children("*", "GeometryInstance3D", true, false):
		var box := batch.get_aabb()
		var middle := box.get_center()
		_batches[batch] = Vector4(middle.x, middle.y, middle.z, box.size.length() * 0.5 + BATCH_REACH)


func _process(_delta: float) -> void:
	var planes := camera.get_frustum()
	for object: Node3D in objects.get_children():
		object.visible = _is_near(planes, object.position, OBJECT_REACH)
	for batch in _batches:
		var ball := _batches[batch]
		batch.visible = _is_near(planes, Vector3(ball.x, ball.y, ball.z), ball.w)


## The planes look outwards.
static func _is_near(planes: Array[Plane], middle: Vector3, radius: float) -> bool:
	for plane in planes:
		if plane.distance_to(middle) > radius:
			return false
	return true
