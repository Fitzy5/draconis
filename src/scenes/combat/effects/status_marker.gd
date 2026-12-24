class_name StatusMarker
extends Node3D
## What stays on a unit while a buff or debuff lasts (M18-T7, ROADMAP 4c.9). One script for every `status_*.tscn`,
## which only pick the style and colour. It lives under the unit's "Visual", so it walks and hides with the unit.
## Buffs come up from below, move upwards and carry an arrow pointing up; debuffs drop from above, sink and carry
## one pointing down (or a drooping blade, a cracked shield, an hourglass), so they differ without colour.
## BattleGridView adds and frees it. Display only.

enum Style {
	GLOW, SHIELDS, SHIELD_FRONT, WIND, FEET_WIND, RING_UP, RING_DOWN, BLADE, CRACKED, FROST, SPARKS, HOURGLASS,
}

const DEBUFFS: Array[Style] = [
	Style.RING_DOWN, Style.BLADE, Style.CRACKED, Style.FROST, Style.SPARKS, Style.HOURGLASS,
]
const LAND_SECONDS := 0.35
const LAND_DROP := 0.8 ## A buff starts this far below its place, a debuff this far above.
const ICON_GAP := 0.66
const ICON_SCALE := 1.6
const LABEL_PIXEL := 0.01 ## World units per pixel of the unit's labels.
const OVER_HP := 68.0 ## Label pixels the icons sit above the HP line, and above the name when it shows.
const OVER_NAME := 146.0

@export var style: Style = Style.GLOW
@export var color: Color = Color.WHITE

var radius := 0.6 ## Around the unit. Set before adding to the tree, like the two below.
var height := 1.6 ## The unit's height.
var facing := 1.0 ## +1 looks east (the player's army), -1 west.
var hp_label: Label3D ## The unit's HP line: the icon rides just above it, wherever the labels are moved to.
var name_label: Label3D

var _icon := Node3D.new() ## Over the HP line, in a row with the other effects.
var _icon_shapes: Array = [] ## [corners, colour] of the icon.
var _icon_shift := Vector2.INF
var _slot := 0.0
var _moving: Array[Node3D] = []
var _time := 0.0


func is_debuff() -> bool:
	return DEBUFFS.has(style)


## Puts the icon on place `index` of a row of `count`.
func set_icon_slot(index: int, count: int) -> void:
	_slot = (index - (count - 1) * 0.5) * ICON_GAP


func _ready() -> void:
	_icon.name = "Icon"
	_icon.position = hp_label.position if hp_label != null else Vector3(0.0, height + 0.9, 0.0)
	add_child(_icon)
	_build()
	_move(0.0)
	_place_icon()
	var rest := position.y
	position.y = rest + (LAND_DROP if is_debuff() else -LAND_DROP)
	scale = Vector3.ONE * 0.4
	var land := create_tween().set_parallel(true)
	land.tween_property(self, "position:y", rest, LAND_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	land.tween_property(self, "scale", Vector3.ONE, LAND_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func _process(delta: float) -> void:
	_time += delta
	_move(_time)
	_place_icon()


func _build() -> void:
	match style:
		Style.GLOW:
			var glow := _part(_ball(radius * 0.6), Color(color, 0.45))
			glow.position = Vector3(0.0, height * 0.5, radius * 0.75)
			_parts(6, _box(Vector3(0.14, 0.36, 0.14)), color.lerp(Color(1.0, 0.85, 0.2), 0.6))
		Style.SHIELDS:
			_parts(3, _shield(0.62), Color(color, 0.85))
		Style.SHIELD_FRONT:
			var shield := _part(_shield(height * 0.55), Color(color, 0.75))
			shield.position = Vector3(facing * radius * 0.95, height * 0.45, 0.0)
			shield.rotation.y = PI * 0.5
		Style.WIND:
			_parts(6, _box(Vector3(0.85, 0.11, 0.11)), color)
		Style.FEET_WIND:
			_parts(7, _box(Vector3(0.5, 0.14, 0.14)), color)
		Style.RING_UP, Style.RING_DOWN:
			var ring := _part(_torus(radius * 0.8, radius * 1.2), color)
			ring.position.y = 0.08
			ring.scale.y = 0.2
			_parts(6, _ball(0.16), color.lightened(0.3) if style == Style.RING_UP else color)
		Style.BLADE:
			_parts(8, _ball(0.3), Color(color, 0.55))
		Style.CRACKED:
			_parts(7, _box(Vector3(0.22, 0.22, 0.08)), color)
		Style.FROST:
			var ice := _part(_disc(radius * 0.95), Color(color, 0.4))
			ice.position.y = 0.05
			for i in 7:
				var spike := PrismMesh.new()
				spike.size = Vector3(0.3, 0.7 if i % 2 == 0 else 0.45, 0.3)
				var node := _part(spike, color.lightened(0.45))
				node.position = _around(TAU * i / 7.0, radius * 0.8) + Vector3(0.0, spike.size.y * 0.5, 0.0)
		Style.SPARKS:
			_parts(8, _box(Vector3(0.11, 0.48, 0.11)), color.lightened(0.5))
		Style.HOURGLASS:
			pass # only its icon
	_build_icon()


func _build_icon() -> void:
	match style:
		Style.BLADE: # a blade hanging point down, bent
			_icon_shape([Vector2(-0.07, 0.1), Vector2(0.07, 0.1), Vector2(0.09, -0.12), Vector2(-0.05, -0.1)], color.lightened(0.35))
			_icon_shape([Vector2(-0.05, -0.1), Vector2(0.09, -0.12), Vector2(0.17, -0.3)], color.lightened(0.35))
			_icon_shape([Vector2(-0.17, 0.16), Vector2(0.17, 0.16), Vector2(0.17, 0.1), Vector2(-0.17, 0.1)], color)
			_icon_shape([Vector2(-0.04, 0.28), Vector2(0.04, 0.28), Vector2(0.04, 0.16), Vector2(-0.04, 0.16)], color)
		Style.CRACKED: # two halves of a shield with a gap between
			_icon_shape([Vector2(-0.22, 0.2), Vector2(-0.03, 0.2), Vector2(-0.09, 0.02), Vector2(-0.01, -0.08),
				Vector2(-0.05, -0.27), Vector2(-0.19, -0.08)], color)
			_icon_shape([Vector2(0.05, 0.2), Vector2(0.22, 0.2), Vector2(0.19, -0.08), Vector2(0.02, -0.27),
				Vector2(0.06, -0.08), Vector2(-0.02, 0.02)], color)
		Style.HOURGLASS:
			_icon_shape([Vector2(-0.2, 0.3), Vector2(0.2, 0.3), Vector2(0.0, 0.0)], color)
			_icon_shape([Vector2(0.0, 0.0), Vector2(0.2, -0.3), Vector2(-0.2, -0.3)], color)
			for y: float in [0.33, -0.33]:
				_icon_shape([Vector2(-0.24, y - 0.04), Vector2(0.24, y - 0.04), Vector2(0.24, y + 0.04),
					Vector2(-0.24, y + 0.04)], Color.WHITE)
		_:
			var way := -1.0 if is_debuff() else 1.0
			_icon_shape([Vector2(-0.2, -0.05 * way), Vector2(0.0, 0.22 * way), Vector2(0.2, -0.05 * way)], color)
			_icon_shape([Vector2(-0.07, -0.05 * way), Vector2(0.07, -0.05 * way), Vector2(0.07, -0.22 * way),
				Vector2(-0.07, -0.22 * way)], color)


func _move(time: float) -> void:
	for i in _moving.size():
		var node := _moving[i]
		var share := float(i) / _moving.size()
		match style:
			Style.GLOW: # sparks rising beside the weapon
				var t := fposmod(time * 0.8 + share, 1.0)
				node.position = Vector3((share - 0.5) * radius, height * (0.15 + t), radius * 0.75)
				node.scale = Vector3.ONE * (1.0 - t * 0.7)
			Style.SHIELDS:
				var angle := time * 1.6 + TAU * share
				node.position = _around(angle, radius) + Vector3(0.0, height * 0.45, 0.0)
				node.rotation.y = -angle + PI * 0.5
			Style.WIND: # lines rushing past, back to front, a little upwards
				var t := fposmod(time * 1.5 + share, 1.0)
				var side := radius * (0.85 if i % 2 == 0 else -0.85)
				node.position = Vector3(facing * radius * (1.3 - 2.6 * t), height * (0.2 + share * 0.7) + 0.2 * t, side)
			Style.FEET_WIND:
				var angle := time * 5.0 + TAU * share
				var t := fposmod(time * 1.2 + share, 1.0)
				node.position = _around(angle, radius * 0.9) + Vector3(0.0, 0.08 + 0.45 * t, 0.0)
				node.rotation.y = -angle + PI * 0.5
			Style.RING_UP, Style.RING_DOWN:
				var t := fposmod(time * 0.6 + share, 1.0)
				var up := t if style == Style.RING_UP else 1.0 - t
				node.position = _around(TAU * share, radius) + Vector3(0.0, 0.1 + up * 0.8, 0.0)
				node.scale = Vector3.ONE * (1.0 - t * 0.6)
			Style.BLADE: # smoke sinking
				var t := fposmod(time * 0.45 + share, 1.0)
				node.position = _around(TAU * share * 3.0, radius * 0.7) + Vector3(0.0, height * (1.0 - t), 0.0)
				node.scale = Vector3.ONE * (0.5 + t * 0.8)
			Style.CRACKED: # chips falling
				var t := fposmod(time * 0.9 + share, 1.0)
				node.position = _around(TAU * share * 2.0, radius * 0.8) + Vector3(0.0, height * 0.8 * (1.0 - t * t), 0.0)
				node.rotation = Vector3(t * 7.0, t * 4.0, share * TAU)
			Style.SPARKS: # jumping about over the body
				var step := floorf(time * 9.0) + i * 7.0
				node.position = _around(step * 2.4, radius * 0.7) + Vector3(0.0, height * fposmod(step * 0.37, 1.0), 0.0)
				node.rotation = Vector3(step, 0.0, step * 1.7)
				node.visible = fposmod(step * 0.61, 1.0) < 0.7


func _around(angle: float, reach: float) -> Vector3:
	return Vector3(cos(angle) * reach, 0.0, sin(angle) * reach)


func _parts(count: int, mesh: Mesh, mesh_color: Color) -> void:
	for i in count:
		_moving.append(_part(mesh, mesh_color))


func _part(mesh: Mesh, mesh_color: Color) -> MeshInstance3D:
	return _mesh_node(mesh, _material(mesh_color), self)


## A flat shape of the icon. It faces the camera and is drawn by _place_icon().
func _icon_shape(corners: Array[Vector2], shape_color: Color) -> void:
	_icon_shapes.append([corners, shape_color])


## Draws the icon over everything but the labels, with a dark outline. Its place on the screen is baked into the
## shapes, as they turn to the camera around the HP line's own point; redrawn only when that place changes.
func _place_icon() -> void:
	var lift := OVER_HP
	if hp_label != null:
		lift = hp_label.offset.y + (OVER_NAME if name_label.visible else OVER_HP)
	var shift := Vector2(_slot, lift * LABEL_PIXEL)
	if shift.is_equal_approx(_icon_shift):
		return
	_icon_shift = shift
	for child in _icon.get_children():
		_icon.remove_child(child)
		child.queue_free()
	for outline: bool in [true, false]:
		for shape: Array in _icon_shapes:
			var corners: Array[Vector2] = []
			for corner: Vector2 in shape[0]:
				var point := corner * ICON_SCALE * (1.0 if not outline else 1.3)
				corners.append(point + shift)
			var material := _material(Color(0.05, 0.03, 0.08) if outline else shape[1])
			material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			material.billboard_keep_scale = true
			material.no_depth_test = true
			material.render_priority = -3 if outline else -2
			_mesh_node(_polygon(corners), material, _icon)


## Drawn before the labels, so the name, HP and count stay readable whatever is on the unit.
func _material(mesh_color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = mesh_color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = -4
	return material


func _mesh_node(mesh: Mesh, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func _ball(size: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _torus(inner: float, outer: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	return mesh


static func _disc(size: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = size
	mesh.bottom_radius = size
	mesh.height = 0.02
	return mesh


## A shield `tall` high in the XY plane.
static func _shield(tall: float) -> ArrayMesh:
	var w := tall * 0.4
	var h := tall * 0.5
	return _polygon([Vector2(-w, h), Vector2(w, h), Vector2(w * 0.85, -h * 0.25), Vector2(0.0, -h),
		Vector2(-w * 0.85, -h * 0.25)])


static func _polygon(corners: Array[Vector2]) -> ArrayMesh:
	var points := PackedVector3Array()
	var flat := PackedVector2Array(corners)
	for index in Geometry2D.triangulate_polygon(flat):
		points.append(Vector3(flat[index].x, flat[index].y, 0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
