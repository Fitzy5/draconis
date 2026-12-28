class_name TurnMarker
extends Node3D
## Shows whose turn it is on the field: a gold plate and ring under the unit that pulse, and an arrow bobbing over its name.
## It lives under the unit's "Visual", so it walks with the unit. Display only.

const ROOM := 110.0 ## Label pixels the arrow takes over the name.
const ARROW_LIFT := 62.0 ## Label pixels from the name to the arrow.
const ARROW_FONT_SIZE := 220
const BOB := 8.0
const RING_WIDTH := 0.2
const RING_FILL := 1.06 ## A little wider than the footprint, to stand out from the lines around it.
const PLATE_ALPHA := 0.35
const PULSE_SPEED := 4.5
const HEIGHT := 0.06 ## Over the other marks on the ground.

var _name_label: Label3D
var _arrow := Label3D.new()
var _ring: MeshInstance3D
var _plate: MeshInstance3D
var _time := 0.0


## `size`: of the unit's footprint. `name_label`: the arrow stays over it, wherever the labels are moved to.
static func create(size: int, name_label: Label3D) -> TurnMarker:
	var marker := TurnMarker.new()
	marker.name = "TurnMarker"
	marker._name_label = name_label
	var tile := BattleGridView.TILE * RING_FILL
	marker._plate = marker._add_mark(HexMesh.footprint(size, tile))
	marker._ring = marker._add_mark(HexMesh.outline(Grid.new().footprint_tiles(Vector2i.ZERO, size), tile, RING_WIDTH,
		Grid.footprint_center(Vector2i.ZERO, size) * tile))
	var arrow := marker._arrow
	arrow.name = "Arrow"
	arrow.text = "▼"
	arrow.font_size = ARROW_FONT_SIZE
	arrow.outline_size = 36
	arrow.pixel_size = name_label.pixel_size
	arrow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	arrow.no_depth_test = true
	arrow.modulate = Palette.shared().active
	arrow.position = name_label.position
	marker.add_child(arrow)
	marker._process(0.0)
	return marker


func _process(delta: float) -> void:
	_time += delta
	var pulse := 0.5 + 0.5 * cos(_time * PULSE_SPEED)
	_arrow.offset = _name_label.offset + Vector2(0.0, ARROW_LIFT + BOB * pulse)
	_ring.material_override.albedo_color.a = lerpf(0.6, 1.0, pulse)
	_plate.material_override.albedo_color.a = PLATE_ALPHA * lerpf(0.5, 1.0, pulse)


func _add_mark(mesh: Mesh) -> MeshInstance3D:
	var mark := GlowShapes.node(mesh, Palette.shared().active)
	mark.position.y = HEIGHT
	WorldFilter.draw_over(mark)
	add_child(mark)
	return mark
