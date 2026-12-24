class_name Projectile
extends Node3D
## The one thing that flies (M18-T6): an arrow, a fire ball, a lightning bolt, set up from a ProjectileLook. It points
## along its curve. A look with metres_per_second 0 is a bolt that is there at once. Display only; BattleGridView
## times the flight and frees it.

const BALL_RADIUS := 0.22
const BOLT_SECONDS := 0.18 ## A bolt stays this long.
const BOLT_SEGMENTS := 7
const BOLT_JITTER := 0.35

var look: ProjectileLook
var from := Vector3.ZERO
var to := Vector3.ZERO
var _trail: CPUParticles3D


## `new_look` may be null: a plain ball.
func setup(new_look: ProjectileLook, start: Vector3, end: Vector3) -> void:
	look = new_look
	from = start
	to = end
	visible = false
	if _is_bolt():
		return
	position = from
	if look != null and look.scene != "":
		add_child((load(look.scene) as PackedScene).instantiate())
	else:
		var ball := SphereMesh.new()
		ball.radius = BALL_RADIUS
		ball.height = BALL_RADIUS * 2.0
		add_child(_glow(ball, look.color if look != null else Color.WHITE))
	if look != null and look.trail != "":
		_trail = (load(look.trail) as PackedScene).instantiate() as CPUParticles3D
		_trail.emitting = false
		add_child(_trail)


## Seconds from leaving to landing, between `shortest` and `longest`.
func flight_seconds(shortest: float, longest: float) -> float:
	if _is_bolt():
		return BOLT_SECONDS
	if look == null or look.metres_per_second <= 0.0:
		return longest
	return clampf(from.distance_to(to) / look.metres_per_second, shortest, longest)


func launch() -> void:
	visible = true
	if _is_bolt():
		_draw_bolt()
		return
	place(0.0)
	if _trail != null:
		_trail.emitting = true


## Puts it `weight` (0..1) of the way along its curve, pointing the way it goes.
func place(weight: float) -> void:
	if _is_bolt():
		return
	position = point(weight)
	var ahead := point(weight + 0.02) - position
	if ahead.length_squared() > 0.000001 and absf(ahead.normalized().y) < 0.999:
		basis = Basis.looking_at(ahead, Vector3.UP, true) # the scenes point along +z


func point(weight: float) -> Vector3:
	var rise := (look.arc if look != null else 0.0) * from.distance_to(to)
	return from.lerp(to, weight) + Vector3(0.0, sin(weight * PI) * rise, 0.0)


func _is_bolt() -> bool:
	return look != null and look.metres_per_second == 0.0


## A jagged line from one end to the other.
func _draw_bolt() -> void:
	var side := (to - from).cross(Vector3.UP).normalized()
	var last := from
	for i in range(1, BOLT_SEGMENTS + 1):
		var next := from.lerp(to, float(i) / BOLT_SEGMENTS)
		if i < BOLT_SEGMENTS:
			next += (side * (1.0 if i % 2 == 0 else -1.0) + Vector3.UP * sin(i * 2.3)) * BOLT_JITTER
		var box := BoxMesh.new()
		box.size = Vector3(0.1, 0.1, last.distance_to(next))
		var segment := _glow(box, look.color)
		add_child(segment)
		segment.position = (last + next) * 0.5
		segment.basis = Basis.looking_at(next - last, Vector3.UP)
		last = next


static func _glow(mesh: Mesh, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	return node
