class_name HitEffect
extends Node3D
## What appears where a blow lands (M18-T6, ROADMAP 4c.9): a slash, claw marks, a puff of dust, ... made of simple
## shapes. One script for every `hit_*.tscn` and `spell_*.tscn` (M18-T3), which only pick the style and colour (a
## spell's colour comes from its SpellLook). It plays once when it enters the
## tree and frees itself. Display only.

enum Style { SLASH, THUD, CLAWS, BITE, FIRE, SPARKS, CRIT, SWEEP, RISE, SINK, STREAK, FLASH }

@export var style: Style = Style.SLASH
@export var color: Color = Color.WHITE
@export var seconds: float = 0.35
## Sound id (data/audio) of a blow that shows this effect. The view plays it; a spell or a projectile
## burst sounds from its look.
@export var sound: StringName = &""

## Turns a slash the other way, for the second of two quick ones.
var mirrored := false


func _ready() -> void:
	match style:
		Style.SLASH:
			_slash()
		Style.THUD:
			_burst(7, 0.22, 0.6, 0.25)
		Style.CLAWS:
			_claws()
		Style.BITE:
			_bite()
		Style.FIRE:
			_burst(12, 0.3, 1.0, 0.9)
		Style.SPARKS:
			_sparks(10, 0.9)
		Style.CRIT:
			_star()
		Style.SWEEP:
			_sweep()
		Style.RISE:
			_motes(1.0)
		Style.SINK:
			_motes(-1.0)
		Style.STREAK:
			_streak()
		Style.FLASH:
			_star()
	var life := create_tween()
	life.tween_interval(seconds)
	life.tween_callback(queue_free)


## A crescent that sweeps across the target, with a few sparks.
func _slash() -> void:
	var blade := _flat(_crescent(0.95, 0.3, 2.4), color)
	var side := -1.0 if mirrored else 1.0
	blade.rotation.z = 1.4 * side
	_turn_to_camera(blade)
	var tween := blade.create_tween().set_parallel(true)
	tween.tween_property(blade, "rotation:z", -0.6 * side, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_fade(tween, blade)
	_sparks(5, 0.6)


## Three parallel scratches that open downwards.
func _claws() -> void:
	var marks := Node3D.new()
	add_child(marks)
	for i in 3:
		var mark := _flat(_crescent(1.0, 0.16, 1.5), color, marks)
		mark.position = Vector3((i - 1) * 0.38, 0.0, 0.0)
		mark.rotation.z = 0.5
	_turn_to_camera(marks)
	marks.scale = Vector3(1.0, 0.1, 1.0)
	var tween := marks.create_tween()
	tween.tween_property(marks, "scale", Vector3.ONE, seconds * 0.35)
	for mark: MeshInstance3D in marks.get_children():
		_fade(mark.create_tween(), mark)


## Two rows of teeth that snap shut.
func _bite() -> void:
	var jaws := Node3D.new()
	add_child(jaws)
	for row: float in [1.0, -1.0]:
		for i in 4:
			var tooth := PrismMesh.new()
			tooth.size = Vector3(0.26, 0.4, 0.05)
			var node := _flat(tooth, color, jaws)
			node.position = Vector3((i - 1.5) * 0.3, 0.6 * row, 0.0)
			node.rotation.z = PI if row > 0.0 else 0.0
			var tween := node.create_tween()
			tween.tween_property(node, "position:y", 0.14 * row, seconds * 0.35).set_ease(Tween.EASE_IN)
			_fade(tween, node, seconds * 0.6)
	_turn_to_camera(jaws)


## Balls thrown out from the middle that grow and fade: dust, or fire.
func _burst(count: int, radius: float, reach: float, rise: float) -> void:
	for i in count:
		var ball := SphereMesh.new()
		ball.radius = radius
		ball.height = radius * 2.0
		ball.radial_segments = 8
		ball.rings = 4
		var node := _flat(ball, color.lightened(0.35) if i % 3 == 0 else color)
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / count)
		var tween := node.create_tween().set_parallel(true)
		tween.tween_property(node, "position", direction * reach + Vector3(0.0, rise * (0.4 + (i % 3) * 0.3), 0.0),
			seconds).set_ease(Tween.EASE_OUT)
		tween.tween_property(node, "scale", Vector3.ONE * 1.5, seconds)
		_fade(tween, node)


func _sparks(count: int, reach: float) -> void:
	for i in count:
		var box := BoxMesh.new()
		box.size = Vector3(0.05, 0.28, 0.05)
		var node := _flat(box, Color(1.0, 0.9, 0.5) if style == Style.SLASH else color)
		var direction := Vector3(cos(TAU * i / count), 0.7 * sin(i * 2.4) + 0.4, sin(TAU * i / count)).normalized()
		node.quaternion = Quaternion(Vector3.UP, direction)
		var tween := node.create_tween().set_parallel(true)
		tween.tween_property(node, "position", direction * reach, seconds).set_ease(Tween.EASE_OUT)
		_fade(tween, node)


## A star of long spikes: a critical hit.
func _star() -> void:
	var star := Node3D.new()
	add_child(star)
	for i in 8:
		var spike := PrismMesh.new()
		spike.size = Vector3(0.3, 1.2 if i % 2 == 0 else 0.7, 0.04)
		var node := _flat(spike, color, star)
		node.rotation.z = TAU * i / 8.0
		node.position = node.basis.y * (spike.size.y * 0.5 + 0.25)
		_fade(node.create_tween(), node)
	_turn_to_camera(star)
	star.scale = Vector3.ONE * 0.3
	star.create_tween().tween_property(star, "scale", Vector3.ONE * 1.3, seconds * 0.5) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## A ring running out along the ground: a blow at everything around the attacker.
func _sweep() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.82
	ring.outer_radius = 1.0
	var node := _flat(ring, color)
	node.scale = Vector3(0.4, 0.2, 0.4)
	var tween := node.create_tween().set_parallel(true)
	tween.tween_property(node, "scale", Vector3(3.6, 0.2, 3.6), seconds).set_ease(Tween.EASE_OUT)
	_fade(tween, node)


## Small lights going up around a unit (healing, a buff), or dark drops sinking onto it (a debuff).
func _motes(direction: float) -> void:
	for i in 14:
		var ball := SphereMesh.new()
		ball.radius = 0.11
		ball.height = 0.22
		ball.radial_segments = 6
		ball.rings = 3
		var node := _flat(ball, color.lightened(0.4) if i % 3 == 0 and direction > 0.0 else color)
		var around := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 7.0) * (0.45 + 0.2 * (i % 2))
		var start := around + Vector3(0.0, (-0.9 if direction > 0.0 else 0.9) + 0.1 * (i % 5), 0.0)
		node.position = start
		var delay := seconds * 0.03 * (i % 7)
		var tween := node.create_tween().set_parallel(true)
		tween.tween_property(node, "position", start + Vector3(0.0, 1.5 * direction, 0.0), seconds - delay) \
			.set_delay(delay)
		_fade(tween, node, delay)


## A band of light that winds up around a unit.
func _streak() -> void:
	for i in 16:
		var box := BoxMesh.new()
		box.size = Vector3(0.36, 0.09, 0.09)
		var node := _flat(box, color)
		var angle := TAU * i / 8.0
		node.position = Vector3(cos(angle) * 0.8, -0.9 + i * 0.11, sin(angle) * 0.8)
		node.rotation.y = -angle - PI * 0.5
		node.visible = false
		var tween := node.create_tween()
		tween.tween_interval(seconds * 0.03 * i)
		tween.tween_callback(node.show)
		tween.tween_property(node.material_override, "albedo_color:a", 0.0, seconds * 0.5)


func _flat(mesh: Mesh, mesh_color: Color, parent: Node3D = self) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = mesh_color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = style != Style.SWEEP # in front of the model it hits
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _fade(tween: Tween, node: MeshInstance3D, delay := 0.0) -> void:
	tween.tween_property(node.material_override, "albedo_color:a", 0.0, maxf(seconds - delay, 0.05)) \
		.set_ease(Tween.EASE_IN).set_delay(delay)


## Turns a flat shape in the XY plane to face the camera, keeping its roll.
func _turn_to_camera(node: Node3D) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var roll := node.rotation.z
	node.global_basis = camera.global_basis.orthonormalized()
	node.rotate_object_local(Vector3.BACK, roll)


## A curved blade shape in the XY plane, pointed at both ends.
static func _crescent(radius: float, width: float, angle: float) -> ArrayMesh:
	var points := PackedVector3Array()
	const STEPS := 12
	for i in STEPS:
		var edges: Array[Vector3] = []
		for t: float in [float(i) / STEPS, float(i + 1) / STEPS]:
			var at := Vector3(cos(angle * (t - 0.5)), sin(angle * (t - 0.5)), 0.0)
			var half := width * 0.5 * sin(t * PI)
			edges.append(at * (radius + half) - Vector3(radius, 0.0, 0.0))
			edges.append(at * (radius - half) - Vector3(radius, 0.0, 0.0))
		points.append_array([edges[0], edges[1], edges[2], edges[2], edges[1], edges[3]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
