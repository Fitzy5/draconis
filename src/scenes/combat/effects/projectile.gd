class_name Projectile
extends Node3D
## The one thing that flies (M18-T6): an arrow, a fire ball, a lightning bolt, set up from a ProjectileLook. It points
## along its curve. A look with metres_per_second 0 is a bolt that is there at once. Display only; BattleGridView
## times the flight and frees it.

const SQUARE := 1.0 ## Side of the glowing square, for a look without a scene.
const BOLT_SECONDS := 0.18 ## A bolt stays this long.
const BOLT_WIDTH := 0.4
const BOLT_SEGMENTS := 7
const BOLT_JITTER := 0.35

var look: ProjectileLook
var from := Vector3.ZERO
var to := Vector3.ZERO
var _trail: CPUParticles3D


## `new_look` may be null: a plain square.
func setup(new_look: ProjectileLook, start: Vector3, end: Vector3) -> void:
	look = new_look
	from = start
	to = end
	visible = false
	if _is_bolt():
		return
	position = from
	var color := look.color if look != null else Palette.shared().magic_physical
	if look != null and look.scene != "":
		var model := (load(look.scene) as PackedScene).instantiate()
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mesh.get_active_material(0) == null: # art with its own materials keeps them
				mesh.material_override = GlowShapes.material(color)
				GlowShapes.show_sharp(mesh)
		add_child(model)
	else:
		var square := GlowShapes.square(SQUARE, color)
		GlowShapes.show_sharp(square)
		add_child(square)
		var core := GlowShapes.square(SQUARE * 0.5, look.core_color if look != null else GlowShapes.core(color))
		core.material_override.render_priority += 1
		GlowShapes.show_sharp(core)
		add_child(core)
	if look != null and look.trail != "":
		_trail = (load(look.trail) as PackedScene).instantiate() as CPUParticles3D
		_trail.color = color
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


## A thick jagged line, pale in the middle, from one end to the other.
func _draw_bolt() -> void:
	var side := (to - from).cross(Vector3.UP).normalized()
	var last := from
	for i in range(1, BOLT_SEGMENTS + 1):
		var next := from.lerp(to, float(i) / BOLT_SEGMENTS)
		if i < BOLT_SEGMENTS:
			next += (side * (1.0 if i % 2 == 0 else -1.0) + Vector3.UP * sin(i * 2.3)) * BOLT_JITTER
		for core: bool in [false, true]:
			var box := BoxMesh.new()
			var width := BOLT_WIDTH * (0.45 if core else 1.0)
			box.size = Vector3(width, width, last.distance_to(next) + width)
			var segment := GlowShapes.node(box, look.core_color if core else look.color)
			segment.material_override.render_priority += 1 if core else 0
			GlowShapes.show_sharp(segment)
			add_child(segment)
			segment.position = (last + next) * 0.5
			segment.basis = Basis.looking_at(next - last, Vector3.UP)
		last = next
