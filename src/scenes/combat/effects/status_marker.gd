class_name StatusMarker
extends Node3D
## What stays on a unit while a buff or debuff lasts (M18-T7, ROADMAP 4c.9). One script for every `status_*.tscn`,
## which only pick the style and colour. It lives under the unit's "Visual", so it walks and hides with the unit.
## Buffs come up from below and move upwards; debuffs drop from above and sink. Each kind has its own icon over the unit,
## so they differ without colour. The icon is drawn over WorldFilter and stays sharp; the rest is large glowing shapes
## that the filter smears (M27-T5).
## BattleGridView adds and frees it. Display only.

enum Style {
	GLOW, SHIELDS, SHIELD_FRONT, WIND, FEET_WIND, RING_UP, RING_DOWN, BLADE, CRACKED, FROST, SPARKS, HOURGLASS,
}

const DEBUFFS: Array[Style] = [
	Style.RING_DOWN, Style.BLADE, Style.CRACKED, Style.FROST, Style.SPARKS, Style.HOURGLASS,
]
const LAND_SECONDS := 0.35
const LAND_DROP := 0.8 ## A buff starts this far below its place, a debuff this far above.
const ICON_GAP := 0.95
const ICON_PIXEL := 0.1 ## Side of one square of the icon.
const LABEL_PIXEL := 0.01 ## World units per pixel of the unit's labels.
const OVER_HP := 74.0 ## Label pixels the icons sit above the HP line, and above the name when it shows.
const OVER_NAME := 152.0

const ICONS: Dictionary[Style, Array] = {
	Style.GLOW: ["...#...", "..###..", "..###..", "..###..", "..###..", ".#####.", "...#..."], # a blade held up
	Style.SHIELDS: ["#######", "#######", "#######", "#######", ".#####.", "..###..", "...#..."],
	Style.SHIELD_FRONT: ["#######", "#.....#", "#.....#", "#.....#", ".#...#.", "..#.#..", "...#..."],
	Style.WIND: ["#..#...", "##.##..", ".##.##.", "..##.##", ".##.##.", "##.##..", "#..#..."], # fast forward
	Style.FEET_WIND: [".###...", ".###...", ".###...", ".####..", ".######", ".######", "......."], # a boot
	Style.RING_UP: ["...#...", "..###..", ".#####.", "#######", "..###..", "..###..", "..###.."],
	Style.RING_DOWN: ["..###..", "..###..", "..###..", "#######", ".#####.", "..###..", "...#..."],
	Style.BLADE: ["...#...", ".#####.", "..###..", "..###..", "...##..", "....##.", ".....#."], # point down, bent
	Style.CRACKED: ["###.###", "##.####", "###.###", "####.##", ".##.##.", "..#.#..", "......."],
	Style.FROST: ["#..#..#", ".#.#.#.", "..###..", "#######", "..###..", ".#.#.#.", "#..#..#"],
	Style.SPARKS: ["...###.", "..###..", ".###...", ".#####.", "...##..", "..##...", "..#...."], # a bolt
	Style.HOURGLASS: ["#######", ".#####.", "..###..", "...#...", "..#.#..", ".#.#.#.", "#######"],
}

@export var style: Style = Style.GLOW
@export var color_name: StringName = &"magic_buff" ## Name of a color in data/visuals/palette.tres.

var radius := 0.6 ## Around the unit. Set before adding to the tree, like the two below.
var height := 1.6 ## The unit's height.
var facing := 1.0 ## +1 looks east (the player's army), -1 west.
var hp_label: Label3D ## The unit's HP line: the icon rides just above it, wherever the labels are moved to.
var name_label: Label3D

var color := Color.WHITE

var _icon := Node3D.new() ## Over the HP line, in a row with the other effects.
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
	color = Palette.color(color_name)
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
			_squares(5, 0.7)
		Style.SHIELDS:
			_parts(3, _shield(0.9), color)
		Style.SHIELD_FRONT:
			var shield := _part(_shield(height * 0.6), color)
			shield.position = Vector3(facing * radius * 0.95, height * 0.45, 0.0)
			shield.rotation.y = PI * 0.5
		Style.WIND:
			_parts(4, _box(Vector3(1.4, 0.4, 0.4)), color)
		Style.FEET_WIND:
			_squares(5, 0.6)
		Style.RING_UP, Style.RING_DOWN:
			var ring := _part(_torus(radius * 0.8, radius * 1.25), color)
			ring.position.y = 0.08
			ring.scale.y = 0.2
			_squares(5, 0.6)
		Style.BLADE:
			_squares(5, 0.8)
		Style.CRACKED:
			_parts(5, _box(Vector3(0.6, 0.6, 0.25)), color)
		Style.FROST:
			for i in 5:
				var spike := PrismMesh.new()
				spike.size = Vector3(0.7, 1.4 if i % 2 == 0 else 0.9, 0.7)
				var node := _part(spike, color if i % 2 == 0 else GlowShapes.core(color))
				node.position = _around(TAU * i / 5.0, radius * 0.9) + Vector3(0.0, spike.size.y * 0.5, 0.0)
		Style.SPARKS:
			_parts(5, _box(Vector3(0.35, 0.9, 0.35)), GlowShapes.core(color))
		Style.HOURGLASS:
			_squares(3, 0.6)


func _move(time: float) -> void:
	for i in _moving.size():
		var node := _moving[i]
		var share := float(i) / _moving.size()
		match style:
			Style.GLOW: # rising in front of the unit
				var t := fposmod(time * 0.8 + share, 1.0)
				node.position = Vector3((fposmod(share * 2.0, 1.0) - 0.4) * radius * 1.8, height * (0.15 + t), radius * 0.75)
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
				node.position = _around(angle, radius) + Vector3(0.0, 0.2 + 0.45 * t, 0.0)
				node.scale = Vector3.ONE * (1.0 - t * 0.6)
			Style.RING_UP, Style.RING_DOWN:
				var t := fposmod(time * 0.6 + share, 1.0)
				var up := t if style == Style.RING_UP else 1.0 - t
				node.position = _around(TAU * share, radius) + Vector3(0.0, 0.1 + up * 0.8, 0.0)
				node.scale = Vector3.ONE * (1.0 - t * 0.6)
			Style.BLADE, Style.HOURGLASS: # sinking
				var t := fposmod(time * 0.45 + share, 1.0)
				node.position = _around(TAU * share * 3.0, radius) + Vector3(0.0, height * (1.0 - t), 0.0)
				node.scale = Vector3.ONE * (1.0 - t * 0.6)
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


## Glowing squares that face the camera; every other one is pale.
func _squares(count: int, side: float) -> void:
	for i in count:
		var node := GlowShapes.square(side, color if i % 2 == 0 else GlowShapes.core(color))
		add_child(node)
		_moving.append(node)


func _part(mesh: Mesh, mesh_color: Color) -> MeshInstance3D:
	var node := GlowShapes.node(mesh, mesh_color)
	add_child(node)
	return node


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
	var rows: Array[String] = []
	rows.assign(ICONS[style])
	for outline: bool in [true, false]:
		var node := GlowShapes.node(GlowShapes.picture(rows, ICON_PIXEL, shift, outline),
			Palette.shared().menu_back if outline else color, true)
		var material := node.material_override as StandardMaterial3D
		material.no_depth_test = true
		material.render_priority = GlowShapes.UNDER_LABELS + (5 if outline else 6)
		node.layers = WorldFilter.TEXT_LAYER
		_icon.add_child(node)


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _torus(inner: float, outer: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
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
