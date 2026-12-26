class_name HitEffect
extends Node3D
## What appears where a blow lands (M18-T6, ROADMAP 4c.9): a slash, claw marks, a puff of dust, ... made of few,
## large glowing squares and shapes (GlowShapes). One script for every `hit_*.tscn` and `spell_*.tscn` (M18-T3), which only pick the style and colour (a
## spell's colour comes from its SpellLook). It plays once when it enters the
## tree and frees itself. Display only.

enum Style { SLASH, THUD, CLAWS, BITE, FIRE, SPARKS, CRIT, SWEEP, RISE, SINK, STREAK, FLASH, FROST, HEAL }

const TRAIL := 2 ## Smaller squares that follow each flying one. The filter smears them.
const TRAIL_DELAY := 0.05
const UP: Array[String] = ["...#...", "..###..", ".#####.", "###.###", "##...##"] ## An arrow head: no shaft, or it looks like the cross.
const DOWN: Array[String] = ["##...##", "###.###", ".#####.", "..###..", "...#..."]
const CROSS: Array[String] = ["..#..", "..#..", "#####", "..#..", "..#.."]

@export var style: Style = Style.SLASH
@export var color_name: StringName = &"" ## Name of a color in data/visuals/palette.tres. Empty = `color`, set by the spell.
@export var seconds: float = 0.35
## Sound id (data/audio) of a blow that shows this effect. The view plays it; a spell or a projectile
## burst sounds from its look.
@export var sound: StringName = &""

## Turns a slash the other way, for the second of two quick ones.
var mirrored := false
var color := Color.WHITE


func _ready() -> void:
	if color_name != &"":
		color = Palette.color(color_name)
	match style:
		Style.SLASH:
			_slash()
		Style.THUD:
			_burst(6, 0.6, 1.3, 0.8, GlowShapes.core(color), color)
		Style.CLAWS:
			_claws()
		Style.BITE:
			_bite()
		Style.FIRE:
			_burst(8, 0.8, 1.6, 2.2, Palette.shared().fire_core, Palette.shared().ember)
		Style.SPARKS:
			_burst(7, 0.5, 1.7, 0.6, GlowShapes.core(color), color)
		Style.CRIT:
			_star()
		Style.SWEEP:
			_sweep()
		Style.RISE:
			_motes(1.0, UP)
		Style.SINK:
			_motes(-1.0, DOWN)
		Style.STREAK:
			_streak()
		Style.FLASH:
			_burst(6, 0.5, 1.4, 0.9, GlowShapes.core(color), color)
		Style.FROST:
			_shards()
		Style.HEAL:
			_motes(1.0, CROSS)
	var life := create_tween()
	life.tween_interval(seconds)
	life.tween_callback(queue_free)


## A crescent that sweeps across the target, with a few sparks.
func _slash() -> void:
	var blade := _flat(_crescent(1.5, 0.7, 2.4), color)
	var side := -1.0 if mirrored else 1.0
	blade.rotation.z = 1.4 * side
	_turn_to_camera(blade)
	var tween := blade.create_tween().set_parallel(true)
	tween.tween_property(blade, "rotation:z", -0.6 * side, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_fade(tween, blade)
	_burst(4, 0.45, 1.4, 0.5, GlowShapes.core(color), color, false)


## Three parallel scratches that open downwards.
func _claws() -> void:
	var marks := Node3D.new()
	add_child(marks)
	for i in 3:
		var mark := _flat(_crescent(1.7, 0.45, 1.5), color, marks)
		mark.position = Vector3((i - 1) * 0.75, 0.0, 0.0)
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
		for i in 3:
			var tooth := PrismMesh.new()
			tooth.size = Vector3(0.6, 0.85, 0.05)
			var node := _flat(tooth, color, jaws)
			node.position = Vector3((i - 1) * 0.65, 1.1 * row, 0.0)
			node.rotation.z = PI if row > 0.0 else 0.0
			var tween := node.create_tween()
			tween.tween_property(node, "position:y", 0.3 * row, seconds * 0.35).set_ease(Tween.EASE_IN)
			_fade(tween, node, seconds * 0.6)
	_turn_to_camera(jaws)


## Squares thrown out from a bright middle, each with a trail: dust, fire, sparks.
func _burst(count: int, side: float, reach: float, rise: float, middle: Color, trail: Color, flash := true) -> void:
	if flash:
		var glow := _square(side * 2.0, middle, 3)
		glow.create_tween().tween_property(glow, "scale", Vector3.ONE * 0.01, seconds * 0.7).set_ease(Tween.EASE_IN)
	for i in count:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 0.25) / count)
		var goal := direction * reach * (1.0 - 0.25 * (i % 2)) + Vector3(0.0, rise * (0.3 + (i % 3) * 0.35), 0.0)
		_fly(Vector3.ZERO, goal, side, color, trail)


## One square on its way from `from` to `to`, shrinking at the end, and its trail.
func _fly(from: Vector3, to: Vector3, side: float, head: Color, trail: Color, delay := 0.0) -> void:
	for i in TRAIL + 1:
		var node := _square(side * (1.0 - 0.2 * i), head if i == 0 else trail, 2 if i == 0 else 1)
		if i > 0:
			node.layers = WorldFilter.WORLD_LAYER
		node.position = from
		node.visible = false
		var wait := delay + TRAIL_DELAY * i
		var time := maxf(seconds - wait, 0.05)
		var tween := node.create_tween()
		tween.tween_interval(wait)
		tween.tween_callback(node.show)
		tween.tween_property(node, "position", to, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(node, "scale", Vector3.ONE * 0.01, time * 0.5).set_delay(time * 0.5)


## A star of long spikes: a critical hit.
func _star() -> void:
	var star := Node3D.new()
	add_child(star)
	for i in 8:
		var spike := PrismMesh.new()
		spike.size = Vector3(0.6, 1.8 if i % 2 == 0 else 1.1, 0.04)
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
	ring.inner_radius = 0.72
	ring.outer_radius = 1.0
	var node := _flat(ring, color)
	node.scale = Vector3(0.4, 0.2, 0.4)
	var tween := node.create_tween().set_parallel(true)
	tween.tween_property(node, "scale", Vector3(3.6, 0.2, 3.6), seconds).set_ease(Tween.EASE_OUT)
	_fade(tween, node)


## Squares going up around a unit (healing, a buff) or sinking onto it (a debuff), and a large sign in front of it that
## says which, so that they differ without color.
func _motes(direction: float, rows: Array[String]) -> void:
	for i in 6:
		var around := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0) * 1.2
		var start := around + Vector3(0.0, -1.1 * direction + 0.1 * (i % 3), 0.0)
		_fly(start, start + Vector3(0.0, 2.6 * direction, 0.0), 0.5, color, color,
			seconds * 0.06 * (i % 3))
	var sign_node := GlowShapes.node(GlowShapes.picture(rows, 1.9 / rows[0].length()), color, true)
	(sign_node.material_override as StandardMaterial3D).no_depth_test = true
	sign_node.material_override.render_priority += 4
	GlowShapes.show_sharp(sign_node)
	add_child(sign_node)
	sign_node.position.y = -0.5 * direction
	sign_node.scale = Vector3.ONE * 0.3
	var tween := sign_node.create_tween()
	tween.tween_property(sign_node, "scale", Vector3.ONE, seconds * 0.25).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(sign_node, "position:y", 0.6 * direction, seconds * 0.7)
	tween.tween_property(sign_node, "scale", Vector3.ONE * 0.01, seconds * 0.3)


## Ice that shoots up out of the ground around a unit.
func _shards() -> void:
	for i in 6:
		var spike := PrismMesh.new()
		spike.size = Vector3(0.7, 2.0 if i % 2 == 0 else 1.4, 0.4)
		var node := _flat(spike, color if i % 2 == 0 else GlowShapes.core(color))
		var around := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0)
		node.position = around * 1.1 + Vector3(0.0, -0.9, 0.0)
		node.quaternion = Quaternion(Vector3.UP, (Vector3.UP + around * 0.5).normalized())
		node.scale = Vector3(1.0, 0.05, 1.0)
		var tween := node.create_tween()
		tween.tween_property(node, "scale:y", 1.0, seconds * 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tween.parallel().tween_property(node, "position:y", -0.4, seconds * 0.25)
		tween.tween_interval(seconds * 0.35)
		tween.tween_property(node, "scale", Vector3.ONE * 0.05, seconds * 0.4)


## A band of light that winds up around a unit.
func _streak() -> void:
	for i in 10:
		var angle := TAU * i / 6.0
		var node := _square(0.6, GlowShapes.core(color) if i % 3 == 0 else color)
		node.position = Vector3(cos(angle) * 1.2, -0.9 + i * 0.22, sin(angle) * 1.2)
		node.visible = false
		var tween := node.create_tween()
		tween.tween_interval(seconds * 0.045 * i)
		tween.tween_callback(node.show)
		tween.tween_property(node, "scale", Vector3.ONE * 0.01, seconds * 0.5)


## `order`: a higher one is drawn over the others.
func _square(side: float, square_color: Color, order := 0) -> MeshInstance3D:
	var node := GlowShapes.square(side, square_color)
	(node.material_override as StandardMaterial3D).no_depth_test = true # in front of the model it hits
	node.material_override.render_priority += order
	GlowShapes.show_sharp(node)
	add_child(node)
	return node


func _flat(mesh: Mesh, mesh_color: Color, parent: Node3D = self) -> MeshInstance3D:
	var node := GlowShapes.node(mesh, mesh_color)
	(node.material_override as StandardMaterial3D).no_depth_test = style != Style.SWEEP and style != Style.FROST
	GlowShapes.show_sharp(node)
	parent.add_child(node)
	return node


func _fade(tween: Tween, node: MeshInstance3D, delay := 0.0) -> void:
	tween.tween_property(node.material_override, "albedo_color:a", 0.0, maxf(seconds - delay, 0.05)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(delay)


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
