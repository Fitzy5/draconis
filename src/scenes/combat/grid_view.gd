class_name GridView
extends Node3D
## Draws a CombatState's battle grid and units with placeholder primitives. It only displays state:
## it reads CombatState and never changes it.
## Tile (x, y) is drawn on the ground at world (x + 0.5, 0, y + 0.5): +x is east (enemy side), +y is south.
## One node per tile ("Tile_x_y" under "Tiles") and one node per unit ("Unit_<id>" under "Units").
## A unit node holds a capsule (blue hero, red enemy) and a name label. A unit that is down or off the
## grid keeps its node but is hidden.
## A unit node always stands on its unit's tile in the state. A move is animated by walking the node's
## Body and NameLabel along the path as an offset from that tile (animate_move), so the node itself
## follows the state at once and the walk is only a look.
## Overlays (M4-T3): "Highlights" (active unit, reachable tiles, attackable enemies, hovered path) and
## "Effects" (floating damage numbers).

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
## Overlay look and timing [PLACEHOLDER].
const HIGHLIGHT_SIZE := 0.9
const HIGHLIGHT_HEIGHT := 0.02 ## Overlays float just above the floor.
const ACTIVE_COLOR := Color(1.0, 0.85, 0.2, 0.75)
const REACHABLE_COLOR := Color(0.25, 0.6, 1.0, 0.45)
const ATTACKABLE_COLOR := Color(1.0, 0.15, 0.1, 0.65)
const PATH_COLOR := Color(0.95, 0.95, 1.0, 0.8)
const CARD_TARGET_COLOR := Color(0.75, 0.3, 1.0, 0.65) ## Units the selected card can be played on.
const PATH_MARKER_SIZE := 0.35
const STEP_SECONDS := 0.16 ## How long a unit takes to walk one tile.
const DAMAGE_COLOR := Color(1.0, 0.3, 0.25)
const HEAL_COLOR := Color(0.35, 1.0, 0.4)
const MISS_COLOR := Color(0.85, 0.85, 0.85)
const FLOAT_START_HEIGHT := 1.9
const FLOAT_RISE := 0.9
const FLOAT_SECONDS := 0.9
const PICK_MARGIN := 1.15 ## A click this close (in capsule radii) to a unit's capsule picks the unit.
const NO_UNIT := -1

signal animations_finished ## The last running move animation ended.

var state: CombatState
var tile_nodes: Dictionary[Vector2i, MeshInstance3D] = {}
var unit_nodes: Dictionary[int, Node3D] = {}

var animate := true ## Off: moves snap at once (no tweens). Floating numbers still appear.

var _tiles_root: Node3D
var _units_root: Node3D
var _highlights_root: Node3D
var _effects_root: Node3D
var _moves: Dictionary[int, Tween] = {} ## Running move animations by unit id.
var _highlight_materials: Dictionary[Color, StandardMaterial3D] = {}


## Ground position of a tile's centre.
static func tile_to_world(tile: Vector2i) -> Vector3:
	return Vector3(tile.x + 0.5, 0.0, tile.y + 0.5)


static func world_to_tile(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x), floori(position.z))


## Rebuilds every tile and unit node for this state.
func build(new_state: CombatState) -> void:
	state = new_state
	var was_animating := is_animating()
	for tween: Tween in _moves.values():
		tween.kill()
	_moves.clear()
	if was_animating:
		animations_finished.emit()
	for root in [_tiles_root, _units_root, _highlights_root, _effects_root]:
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
	_highlights_root = Node3D.new()
	_highlights_root.name = "Highlights"
	add_child(_highlights_root)
	_effects_root = Node3D.new()
	_effects_root.name = "Effects"
	add_child(_effects_root)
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


## True while any unit is walking.
func is_animating() -> bool:
	return not _moves.is_empty()


## Walks a unit's look along a path (start tile first, as in the moved event). The unit node is already
## on the last tile (sync_units); its Body and NameLabel start at the first tile and step to the node.
## Emits animations_finished when no walk is left running.
func animate_move(unit_id: int, path: Array) -> void:
	var node: Node3D = unit_nodes.get(unit_id)
	if node == null or path.size() < 2:
		return
	if _moves.has(unit_id):
		_moves[unit_id].kill()
		_moves.erase(unit_id)
	var goal := tile_to_world(path[path.size() - 1])
	if not animate:
		_set_walk_offset(Vector3.ZERO, node)
		return
	_set_walk_offset(tile_to_world(path[0]) - goal, node)
	var tween := create_tween()
	for i in range(1, path.size()):
		var from := tile_to_world(path[i - 1]) - goal
		var to := tile_to_world(path[i]) - goal
		tween.tween_method(_set_walk_offset.bind(node), from, to, STEP_SECONDS)
	_moves[unit_id] = tween
	tween.finished.connect(_on_move_finished.bind(unit_id, tween))


## Where a unit looks to be right now (its node, plus the walk offset while it is moving).
func unit_visual_position(unit_id: int) -> Vector3:
	var node := unit_nodes[unit_id]
	var body := node.get_node("Body") as Node3D
	return node.position + body.position - Vector3(0.0, CAPSULE_HEIGHT * 0.5, 0.0)


## Draws the turn overlays: a ring tile under the active unit, a tile per reachable tile, a red tile under
## each attackable unit's tile, and a small marker per step of `path` after its start. Replaces earlier
## ones. `active` = CombatState.OFF_GRID draws no active marker.
func show_highlights(active: Vector2i, reachable: Array[Vector2i], attackable: Array[Vector2i],
		path: Array[Vector2i] = []) -> void:
	clear_highlights()
	if active != CombatState.OFF_GRID:
		_add_highlight("Active", active, ACTIVE_COLOR, HIGHLIGHT_SIZE)
	for tile in reachable:
		_add_highlight("Reach_%d_%d" % [tile.x, tile.y], tile, REACHABLE_COLOR, HIGHLIGHT_SIZE)
	for tile in attackable:
		_add_highlight("Target_%d_%d" % [tile.x, tile.y], tile, ATTACKABLE_COLOR, HIGHLIGHT_SIZE)
	for i in range(1, path.size()):
		_add_highlight("Path_%d" % i, path[i], PATH_COLOR, PATH_MARKER_SIZE, 0.01)


## Draws the overlays while a card waits for its target: the active marker and a purple tile under
## each unit the card can be played on. Replaces earlier ones.
func show_card_targets(active: Vector2i, targets: Array[Vector2i]) -> void:
	clear_highlights()
	if active != CombatState.OFF_GRID:
		_add_highlight("Active", active, ACTIVE_COLOR, HIGHLIGHT_SIZE)
	for tile in targets:
		_add_highlight("CardTarget_%d_%d" % [tile.x, tile.y], tile, CARD_TARGET_COLOR, HIGHLIGHT_SIZE)


func clear_highlights() -> void:
	if _highlights_root == null:
		return
	for child in _highlights_root.get_children():
		child.free() # plain meshes nothing else refers to; freed now so redraws leave no orphans


## Shows a number (or word) rising and fading above a unit, then frees it.
func show_floating_text(unit_id: int, text: String, color: Color) -> Label3D:
	var label := Label3D.new()
	label.name = "Float_%d_%d" % [unit_id, _effects_root.get_child_count()]
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 96
	label.pixel_size = 0.01
	label.outline_size = 20
	label.modulate = color
	_effects_root.add_child(label)
	var start := unit_visual_position(unit_id) + Vector3(0.0, FLOAT_START_HEIGHT, 0.0)
	label.position = start
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "position", start + Vector3(0.0, FLOAT_RISE, 0.0), FLOAT_SECONDS)
	tween.tween_property(label, "modulate:a", 0.0, FLOAT_SECONDS).set_ease(Tween.EASE_IN)
	tween.tween_property(label, "outline_modulate:a", 0.0, FLOAT_SECONDS).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)
	return label


## The visible unit whose capsule a ray passes closest to (within PICK_MARGIN radii), nearest to the ray
## origin first; NO_UNIT when the ray passes no unit.
func unit_at_ray(origin: Vector3, direction: Vector3) -> int:
	var best := NO_UNIT
	var best_along := INF
	var ray_end := origin + direction.normalized() * 1000.0
	for unit_id: int in unit_nodes:
		var node := unit_nodes[unit_id]
		if not node.visible:
			continue
		var base := unit_visual_position(unit_id)
		var bottom := base + Vector3(0.0, CAPSULE_RADIUS, 0.0)
		var top := base + Vector3(0.0, CAPSULE_HEIGHT - CAPSULE_RADIUS, 0.0)
		var closest := Geometry3D.get_closest_points_between_segments(origin, ray_end, bottom, top)
		if closest[0].distance_to(closest[1]) > CAPSULE_RADIUS * PICK_MARGIN:
			continue
		var along := origin.distance_to(closest[0])
		if along < best_along:
			best_along = along
			best = unit_id
	return best


func _add_highlight(node_name: String, tile: Vector2i, color: Color, size: float, lift: float = 0.0) -> void:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, HIGHLIGHT_HEIGHT, size)
	node.mesh = mesh
	if not _highlight_materials.has(color):
		var material := _material(color)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_highlight_materials[color] = material
	node.material_override = _highlight_materials[color]
	node.position = tile_to_world(tile) + Vector3(0.0, HIGHLIGHT_HEIGHT * 0.5 + 0.005 + lift, 0.0)
	_highlights_root.add_child(node)


func _set_walk_offset(offset: Vector3, node: Node3D) -> void:
	(node.get_node("Body") as Node3D).position = Vector3(0.0, CAPSULE_HEIGHT * 0.5, 0.0) + offset
	(node.get_node("NameLabel") as Node3D).position = Vector3(0.0, LABEL_HEIGHT, 0.0) + offset


func _on_move_finished(unit_id: int, tween: Tween) -> void:
	if _moves.get(unit_id) == tween:
		_moves.erase(unit_id)
	if _moves.is_empty():
		animations_finished.emit()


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
