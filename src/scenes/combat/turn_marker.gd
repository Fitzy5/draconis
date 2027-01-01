class_name TurnMarker
extends Node3D
## Shows whose turn it is on the field: a gold plate and ring under the unit that pulse, and a solid arrow
## turning and bobbing over its name.
## It lives under the unit's "Visual", so it walks with the unit. Display only.

const ARROW_LIFT := 0.75 ## From the health bar to the point of the arrow, upwards on the screen: over the name.
const ARROW_SIZE := Vector2(0.55, 0.6) ## Width and height.
const ARROW_PRIORITY := 125 ## In front of the markers of all units.
const ARROW_LIFT_ABOVE := 0.25 ## Added when it is seen from straight above, where its middle and not its point is nearest to the name.
const TURN_SPEED := 1.6
const BOB := 0.08
const RING_WIDTH := 0.2
const RING_FILL := 1.06 ## A little wider than the footprint, to stand out from the lines around it.
const PLATE_ALPHA := 0.35
const PULSE_SPEED := 4.5
const HEIGHT := 0.06 ## Over the other marks on the ground.

var _name_label: Label3D
var _arrow := SolidMarker.node("Arrow")
var _ring: MeshInstance3D
var _plate: MeshInstance3D
var _time := 0.0


## `size`: of the unit's footprint. `name_label`: the arrow stays over it.
static func create(size: int, name_label: Label3D) -> TurnMarker:
	var marker := TurnMarker.new()
	marker.name = "TurnMarker"
	marker._name_label = name_label
	var tile := BattleGridView.TILE * RING_FILL
	marker._plate = marker._add_mark(HexMesh.footprint(size, tile))
	marker._ring = marker._add_mark(HexMesh.outline(Grid.new().footprint_tiles(Vector2i.ZERO, size), tile, RING_WIDTH,
		Grid.footprint_center(Vector2i.ZERO, size) * tile))
	var tool := SolidMarker.begin()
	SolidMarker.add_arrow(tool, ARROW_SIZE.x, ARROW_SIZE.y, Palette.shared().active)
	marker._arrow.mesh = tool.commit()
	marker._arrow.material_override.render_priority = ARROW_PRIORITY
	marker.add_child(marker._arrow)
	marker._process(0.0)
	return marker


func _process(delta: float) -> void:
	_time += delta
	var pulse := 0.5 + 0.5 * cos(_time * PULSE_SPEED)
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var up := camera.global_basis.y if camera != null else Vector3.UP
	_arrow.position = _name_label.position + up * (ARROW_LIFT + ARROW_LIFT_ABOVE * (1.0 - up.y) + BOB * pulse)
	_arrow.rotation.y = _time * TURN_SPEED
	_ring.material_override.albedo_color.a = lerpf(0.6, 1.0, pulse)
	_plate.material_override.albedo_color.a = PLATE_ALPHA * lerpf(0.5, 1.0, pulse)


func _add_mark(mesh: Mesh) -> MeshInstance3D:
	var mark := GlowShapes.node(mesh, Palette.shared().active)
	mark.position.y = HEIGHT
	WorldFilter.draw_over(mark)
	add_child(mark)
	return mark
