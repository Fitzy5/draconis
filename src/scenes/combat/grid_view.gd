class_name GridView
extends Node3D
## Draws a CombatState's battle grid and units with placeholder primitives. It only displays state:
## it reads CombatState and never changes it.
## Tile (x, y) is drawn on the ground at world (x + 0.5, 0, y + 0.5): +x is east (enemy side), +y is south.
## One node per tile ("Tile_x_y" under "Tiles") and one node per unit ("Unit_<id>" under "Units").
## A unit node holds a capsule (blue hero, red enemy) and a name label. A unit that is down or off the
## grid keeps its node but is hidden.

const TILE_SIZE := 0.96 ## Slightly under 1 so a thin gap shows the grid lines.
const TILE_THICKNESS := 0.1
const BLOCKED_HEIGHT := 0.6 ## Obstacles are raised blocks.
## Look [PLACEHOLDER].
const TILE_COLOR_LIGHT := Color(0.42, 0.55, 0.36)
const TILE_COLOR_DARK := Color(0.36, 0.48, 0.31)
const BLOCKED_COLOR := Color(0.3, 0.28, 0.27)
const HERO_COLOR := Color(0.2, 0.4, 0.95)
const ENEMY_COLOR := Color(0.9, 0.18, 0.15)
const CAPSULE_RADIUS := 0.3
const CAPSULE_HEIGHT := 1.2
const LABEL_HEIGHT := 1.55 ## Name label above the capsule.

var state: CombatState
var tile_nodes: Dictionary[Vector2i, MeshInstance3D] = {}
var unit_nodes: Dictionary[int, Node3D] = {}

var _tiles_root: Node3D
var _units_root: Node3D


## Ground position of a tile's centre.
static func tile_to_world(tile: Vector2i) -> Vector3:
	return Vector3(tile.x + 0.5, 0.0, tile.y + 0.5)


static func world_to_tile(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x), floori(position.z))


## Rebuilds every tile and unit node for this state.
func build(new_state: CombatState) -> void:
	state = new_state
	for root in [_tiles_root, _units_root]:
		if root != null:
			remove_child(root)
			root.queue_free()
	tile_nodes.clear()
	unit_nodes.clear()
	_tiles_root = Node3D.new()
	_tiles_root.name = "Tiles"
	add_child(_tiles_root)
	_units_root = Node3D.new()
	_units_root.name = "Units"
	add_child(_units_root)
	_build_tiles()
	_build_units()
	sync_units()


## Moves every unit node to its unit's tile and hides units that are down or off the grid.
func sync_units() -> void:
	for unit_id: int in unit_nodes:
		var unit: UnitState = state.units[unit_id]
		var node := unit_nodes[unit_id]
		var on_grid := unit.grid_pos != CombatState.OFF_GRID
		node.visible = on_grid and not unit.is_down
		if on_grid:
			node.position = tile_to_world(unit.grid_pos)


func _build_tiles() -> void:
	var light := _material(TILE_COLOR_LIGHT)
	var dark := _material(TILE_COLOR_DARK)
	var blocked := _material(BLOCKED_COLOR)
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(TILE_SIZE, TILE_THICKNESS, TILE_SIZE)
	var block_mesh := BoxMesh.new()
	block_mesh.size = Vector3(TILE_SIZE, BLOCKED_HEIGHT, TILE_SIZE)
	for y in state.grid.height:
		for x in state.grid.width:
			var tile := Vector2i(x, y)
			var node := MeshInstance3D.new()
			node.name = "Tile_%d_%d" % [x, y]
			var height := TILE_THICKNESS
			if state.grid.is_blocked(tile):
				node.mesh = block_mesh
				node.material_override = blocked
				height = BLOCKED_HEIGHT
			else:
				node.mesh = floor_mesh
				node.material_override = light if (x + y) % 2 == 0 else dark
			# Floor tiles have their top at y = 0, so units stand on y = 0; blocks rise above it.
			var bottom := -TILE_THICKNESS
			node.position = tile_to_world(tile) + Vector3(0.0, bottom + height * 0.5, 0.0)
			_tiles_root.add_child(node)
			tile_nodes[tile] = node


func _build_units() -> void:
	var hero := _material(HERO_COLOR)
	var enemy := _material(ENEMY_COLOR)
	var capsule := CapsuleMesh.new()
	capsule.radius = CAPSULE_RADIUS
	capsule.height = CAPSULE_HEIGHT
	var ids := state.units.keys()
	ids.sort()
	for unit_id: int in ids:
		var unit: UnitState = state.units[unit_id]
		var node := Node3D.new()
		node.name = "Unit_%d" % unit_id
		var body := MeshInstance3D.new()
		body.name = "Body"
		body.mesh = capsule
		body.material_override = hero if unit.is_hero() else enemy
		body.position = Vector3(0.0, CAPSULE_HEIGHT * 0.5, 0.0)
		node.add_child(body)
		var label := Label3D.new()
		label.name = "NameLabel"
		label.text = unit.data.display_name
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 48
		label.pixel_size = 0.01
		label.outline_size = 12
		label.position = Vector3(0.0, LABEL_HEIGHT, 0.0)
		node.add_child(label)
		_units_root.add_child(node)
		unit_nodes[unit_id] = node


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
