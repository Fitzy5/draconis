class_name BattleGridView
extends Node3D
## Draws a battle (BattleState): the big grid and one sized node per unit (M11-T1). It only displays
## state.
##
## One tile is TILE world units. Tile (x, y) has its centre at
## ((x + 0.5) * TILE, 0, (y + 0.5) * TILE): +x is east (enemy side), +y is south.
## One node per tile ("Tile_x_y" under "Tiles") and one per unit ("Unit_<id>" under "Units"), standing on
## the centre of the unit's footprint. A unit node has a "Visual" child (walk animations move only this)
## holding "Base" (a plate over the footprint in the side's colour), "Body" (a capsule UNIT_FILL of the
## footprint wide), "NameLabel", "HP" (the top creature's HP) and, for creature stacks, "Badge" (the creature count). A dead unit keeps
## its node but is hidden.

const TILE := 2.0 ## World units per grid tile.
const TILE_SIZE := 0.96 * TILE ## Slightly under a tile so a thin gap shows the grid lines.
const TILE_THICKNESS := 0.1
const BLOCKED_HEIGHT := 0.6 * TILE ## Obstacles are raised blocks.
const UNIT_FILL := 0.6 ## Capsule width as a share of the footprint's width.
const CAPSULE_ASPECT := 1.35 ## Capsule height / width.
const BASE_FILL := 0.92 ## Footprint plate width as a share of the footprint's width.
const PICK_MARGIN := 1.15 ## A click this close (in capsule radii) to a capsule picks the unit.
const NO_UNIT := -1
## Look [PLACEHOLDER].
const TILE_COLOR_LIGHT := Color(0.42, 0.55, 0.36)
const TILE_COLOR_DARK := Color(0.36, 0.48, 0.31)
const BLOCKED_COLOR := Color(0.3, 0.28, 0.27)
const PLAYER_COLOR := Color(0.2, 0.4, 0.95)
const ENEMY_COLOR := Color(0.9, 0.18, 0.15)
const CHAMPION_COLOR := Color(0.35, 0.75, 0.95)
const COMMANDER_COLOR := Color(0.95, 0.75, 0.2)
const BADGE_COLOR := Color(1.0, 0.95, 0.75)
const ACTIVE_COLOR := Color(1.0, 0.85, 0.2, 0.75)
const REACHABLE_COLOR := Color(0.25, 0.6, 1.0, 0.45)
const ATTACKABLE_COLOR := Color(1.0, 0.15, 0.1, 0.65)
const PATH_COLOR := Color(0.95, 0.95, 1.0, 0.8)
const PREVIEW_COLOR := Color(0.95, 0.95, 1.0, 0.45) ## Where the unit would stand.
const DAMAGE_COLOR := Color(1.0, 0.3, 0.25)
const HEAL_COLOR := Color(0.4, 1.0, 0.45)
const HP_COLOR := Color(0.75, 1.0, 0.7)
const NAME_LIFT := 76.0 ## Label pixels the name sits above the HP line.
const HURT_COLOR := Color(1.0, 0.6, 0.35) ## The HP line of a wounded unit.
const LABEL_GAP := 2.0 ## Screen pixels kept between two labels.
const AREA_COLOR := Color(1.0, 0.55, 0.1, 0.55) ## The square an area card covers.
const HIT_COLOR := Color(0.8, 0.3, 1.0, 0.65) ## Units a card would hit.
const VALID_COLOR := Color(0.8, 0.3, 1.0, 0.3) ## Units that may be picked.
const PROJECTILE_COLOR := Color(1.0, 0.92, 0.55)
const PROJECTILE_SECONDS := 0.35
const STEP_SECONDS := 0.14 ## How long a unit takes to walk one tile.
const FLOAT_RISE := 1.5
const FLOAT_SECONDS := 1.1
const HIGHLIGHT_HEIGHT := 0.02

signal animations_finished ## The last running move animation ended.

var state: BattleState
var tile_nodes: Dictionary[Vector2i, MeshInstance3D] = {}
var unit_nodes: Dictionary[int, Node3D] = {}
var animate := true ## Off: moves snap at once. Floating numbers still appear.
var compact_labels := false ## Names and shots only on the units in `named`, and HP lines moved apart (the battle).
var named: Array[int] = []: ## Units whose name shows when compact_labels is on.
	set(value):
		named = value
		_show_names()

var _tiles_root: Node3D
var _units_root: Node3D
var _highlights_root: Node3D
var _effects_root: Node3D
var _moves: Dictionary[int, Tween] = {}
var _highlight_materials: Dictionary[Color, StandardMaterial3D] = {}


## Ground position of a tile's centre.
static func tile_to_world(tile: Vector2i) -> Vector3:
	return footprint_center(tile, 1)


static func world_to_tile(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / TILE), floori(point.z / TILE))


## Ground position of the centre of a size x size footprint whose top-left tile is `anchor`.
static func footprint_center(anchor: Vector2i, size: int) -> Vector3:
	return Vector3((anchor.x + size * 0.5) * TILE, 0.0, (anchor.y + size * 0.5) * TILE)


static func capsule_diameter(size: int) -> float:
	return UNIT_FILL * size * TILE


## Which anchor a click on the ground at `point` means for a unit of this size: among `anchors` whose
## footprint covers the clicked tile, the one centred closest to the click (ties: the first listed).
## Vector2i(-1, -1) when none covers it.
static func anchor_for_point(point: Vector3, anchors: Array[Vector2i], size: int) -> Vector2i:
	var tile := world_to_tile(point)
	var best := Vector2i(-1, -1)
	var best_distance := INF
	for anchor in anchors:
		if not Rect2i(anchor, Vector2i.ONE * size).has_point(tile):
			continue
		var distance := footprint_center(anchor, size).distance_squared_to(point)
		if distance < best_distance:
			best = anchor
			best_distance = distance
	return best


## Rebuilds every tile and unit node for this state.
func build(new_state: BattleState) -> void:
	state = new_state
	for tween: Tween in _moves.values():
		tween.kill()
	var was_animating := is_animating()
	_moves.clear()
	if was_animating:
		animations_finished.emit()
	for root in [_tiles_root, _units_root, _highlights_root, _effects_root]:
		if root != null:
			remove_child(root)
			root.queue_free()
	tile_nodes.clear()
	unit_nodes.clear()
	_tiles_root = _add_root("Tiles")
	_units_root = _add_root("Units")
	_highlights_root = _add_root("Highlights")
	_effects_root = _add_root("Effects")
	_build_tiles()
	_build_units()
	_show_names()
	sync_units()


## Adds the node of a unit that joined the battle after build() (a stack that split).
func add_unit(unit_id: int) -> void:
	if unit_nodes.has(unit_id):
		push_error("BattleGridView.add_unit: unit %d is already on the grid" % unit_id)
		return
	_add_unit_node(unit_id)
	_show_names()
	sync_units()


## Puts every unit node on its footprint, refreshes the count badges and hides the dead.
func sync_units() -> void:
	for unit_id: int in unit_nodes:
		var stack: StackState = state.stacks[unit_id]
		var node := unit_nodes[unit_id]
		node.visible = not stack.is_dead()
		node.position = footprint_center(stack.anchor, stack.type.size)
		var badge := node.get_node_or_null("Visual/Badge") as Label3D
		if badge != null:
			badge.text = str(stack.count)
		var hp := node.get_node_or_null("Visual/HP") as Label3D
		if hp != null:
			hp.text = UnitSheet.hp_line(stack)
			hp.modulate = HURT_COLOR if stack.top_hp < stack.type.hp else HP_COLOR
		var shots := node.get_node_or_null("Visual/Shots") as Label3D
		if shots != null:
			shots.text = shots_text(stack)


static func shots_text(stack: StackState) -> String:
	return "%d shots" % stack.shots_left if stack.shots_left > 0 else "no shots"


func _show_names() -> void:
	for unit_id: int in unit_nodes:
		var shown := not compact_labels or named.has(unit_id)
		(unit_nodes[unit_id].get_node("Visual/NameLabel") as Label3D).visible = shown
		var shots := unit_nodes[unit_id].get_node_or_null("Visual/Shots") as Label3D
		if shots != null:
			shots.visible = shown


## Lifts HP lines (and the names over them) so that none covers another label on screen. Units in front keep
## their place; the badges with the counts never move. Call after the camera or the units have moved.
func declutter_labels(camera: Camera3D) -> void:
	if not compact_labels:
		return
	var screen_height := camera.get_viewport().get_visible_rect().size.y
	var focal := screen_height * 0.5 / tan(deg_to_rad(camera.fov) * 0.5)
	var taken: Array[Rect2] = []
	var entries: Array = []
	for unit_id: int in unit_nodes:
		var node := unit_nodes[unit_id]
		if not node.visible:
			continue
		var badge := node.get_node_or_null("Visual/Badge") as Label3D
		if badge != null:
			taken.append(_label_rect(camera, badge, focal, 0.0))
		var hp := node.get_node("Visual/HP") as Label3D
		entries.append([unit_id, hp, _label_rect(camera, hp, focal, 0.0)])
	# Named units first, then the ones nearest the bottom of the screen.
	entries.sort_custom(func(a: Array, b: Array) -> bool:
		if named.has(a[0]) != named.has(b[0]):
			return named.has(a[0])
		return (a[2] as Rect2).end.y > (b[2] as Rect2).end.y)
	for entry: Array in entries:
		var hp: Label3D = entry[1]
		var rect: Rect2 = entry[2]
		var name_label := hp.get_parent().get_node("NameLabel") as Label3D
		if named.has(entry[0]):
			var name_rect := _label_rect(camera, name_label, focal, NAME_LIFT)
			rect = rect.merge(Rect2(name_rect.position, Vector2(name_rect.size.x, 1.0)))
		var start := rect.position.y
		var moved := true
		while moved:
			moved = false
			for other in taken:
				if rect.intersects(other):
					rect.position.y = other.position.y - rect.size.y - LABEL_GAP
					moved = true
		taken.append(rect)
		var scale_at := _label_scale(camera, hp, focal)
		var lift := (start - rect.position.y) / scale_at if scale_at > 0.0 else 0.0
		hp.offset = Vector2(0.0, lift)
		name_label.offset = Vector2(0.0, lift + NAME_LIFT)


## Screen pixels per label pixel.
func _label_scale(camera: Camera3D, label: Label3D, focal: float) -> float:
	var depth := -(camera.global_transform.affine_inverse() * label.global_position).z
	return label.pixel_size * focal / depth if depth > 0.0 else 0.0


## The screen rectangle of a billboard label drawn `lift` label pixels above its position.
func _label_rect(camera: Camera3D, label: Label3D, focal: float, lift: float) -> Rect2:
	var scale_at := _label_scale(camera, label, focal)
	var text_size := ThemeDB.fallback_font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.font_size) * scale_at
	var centre := camera.unproject_position(label.global_position) - Vector2(0.0, lift * scale_at)
	return Rect2(centre - text_size * 0.5, text_size)


## Overlays while a card or ability is aimed: the units that may be picked, the square of an area (`centre`,
## `area_size`; none when centre is off the grid) and the units it would hit. Replaces earlier overlays.
func show_aim(valid: Array[int], hit: Array[int], centre := BattleCards.NO_TILE, area_size := 0) -> void:
	clear_highlights()
	for unit_id in valid:
		if not hit.has(unit_id):
			_add_unit_highlight("Valid_%d" % unit_id, state.stacks[unit_id], VALID_COLOR)
	if centre != BattleCards.NO_TILE:
		@warning_ignore("integer_division")
		var corner := centre - Vector2i.ONE * (area_size / 2)
		for y in area_size:
			for x in area_size:
				var tile := corner + Vector2i(x, y)
				if state.grid.in_bounds(tile):
					_add_highlight("Area_%d_%d" % [tile.x, tile.y], tile_to_world(tile), 0.9 * TILE, AREA_COLOR, 0.02)
	for unit_id in hit:
		_add_unit_highlight("Hit_%d" % unit_id, state.stacks[unit_id], HIT_COLOR)


## A shot flying from one unit to another. It only shows: the damage is already dealt.
func fire_projectile(from_id: int, to_id: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Projectile_%d_%d" % [from_id, _effects_root.get_child_count()]
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.44
	node.mesh = mesh
	var material := _flat_material(PROJECTILE_COLOR)
	node.material_override = material
	_effects_root.add_child(node)
	var from := _chest(from_id)
	var to := _chest(to_id)
	node.position = from
	var rise := 0.18 * from.distance_to(to)
	var tween := node.create_tween()
	tween.tween_method(func(t: float) -> void:
		node.position = from.lerp(to, t) + Vector3(0.0, sin(t * PI) * rise, 0.0), 0.0, 1.0, PROJECTILE_SECONDS)
	tween.tween_callback(node.queue_free)
	return node


func _chest(unit_id: int) -> Vector3:
	var stack: StackState = state.stacks[unit_id]
	return footprint_center(stack.anchor, stack.type.size) \
		+ Vector3(0.0, capsule_diameter(stack.type.size) * CAPSULE_ASPECT * 0.65, 0.0)


func _add_unit_highlight(node_name: String, stack: StackState, color: Color) -> void:
	_add_highlight(node_name, footprint_center(stack.anchor, stack.type.size), 0.96 * stack.type.size * TILE,
		color, 0.04)


func is_animating() -> bool:
	return not _moves.is_empty()


## Walks a unit's look along a path of anchors (start first, as in the moved event). The node is already on
## the last anchor (sync_units); its Visual starts at the first and steps to the node.
func animate_move(unit_id: int, path: Array) -> void:
	var node: Node3D = unit_nodes.get(unit_id)
	if node == null or path.size() < 2:
		return
	if _moves.has(unit_id):
		_moves[unit_id].kill()
		_moves.erase(unit_id)
	var visual := node.get_node("Visual") as Node3D
	if not animate:
		visual.position = Vector3.ZERO
		return
	var size: int = state.stacks[unit_id].type.size
	var goal := footprint_center(path[path.size() - 1], size)
	visual.position = footprint_center(path[0], size) - goal
	var tween := create_tween()
	for i in range(1, path.size()):
		tween.tween_property(visual, "position", footprint_center(path[i], size) - goal, STEP_SECONDS)
	_moves[unit_id] = tween
	tween.finished.connect(_on_move_finished.bind(unit_id, tween))


## Overlays for a turn: a plate under the active unit, one per tile in `reachable`, one under each
## attackable footprint, and the hovered move (a marker per step plus the footprint it would end on).
## Replaces earlier overlays. `active` may be null.
func show_highlights(active: StackState, reachable: Array[Vector2i], attackable: Array[StackState],
		path: Array[Vector2i] = []) -> void:
	clear_highlights()
	if active != null:
		for tile in state.grid.footprint_tiles(active.anchor, active.type.size):
			_add_highlight("Active_%d_%d" % [tile.x, tile.y], tile_to_world(tile), 0.9 * TILE, ACTIVE_COLOR)
	for tile in reachable:
		_add_highlight("Reach_%d_%d" % [tile.x, tile.y], tile_to_world(tile), 0.9 * TILE, REACHABLE_COLOR)
	for target in attackable:
		_add_highlight("Target_%d" % target.unit_id, footprint_center(target.anchor, target.type.size),
			0.96 * target.type.size * TILE, ATTACKABLE_COLOR)
	if active != null and path.size() > 1:
		var size := active.type.size
		_add_highlight("Preview", footprint_center(path[path.size() - 1], size), 0.9 * size * TILE,
			PREVIEW_COLOR, 0.01)
		for i in range(1, path.size()):
			_add_highlight("Path_%d" % i, footprint_center(path[i], size), 0.3 * TILE, PATH_COLOR, 0.02)


func clear_highlights() -> void:
	if _highlights_root == null:
		return
	for child in _highlights_root.get_children():
		child.free()


## Shows a number rising and fading above a unit, then frees it.
func show_floating_text(unit_id: int, text: String, color: Color) -> Label3D:
	var stack: StackState = state.stacks[unit_id]
	var label := _label("Float_%d_%d" % [unit_id, _effects_root.get_child_count()], text, 128, color)
	_effects_root.add_child(label)
	var height := capsule_diameter(stack.type.size) * CAPSULE_ASPECT + 1.2
	var start := footprint_center(stack.anchor, stack.type.size) + Vector3(0.0, height, 0.0)
	label.position = start
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "position", start + Vector3(0.0, FLOAT_RISE, 0.0), FLOAT_SECONDS)
	tween.tween_property(label, "modulate:a", 0.0, FLOAT_SECONDS).set_ease(Tween.EASE_IN)
	tween.tween_property(label, "outline_modulate:a", 0.0, FLOAT_SECONDS).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)
	return label


## The living unit whose capsule a ray passes closest to (within PICK_MARGIN radii), nearest to the ray
## origin first; NO_UNIT when the ray passes none.
func unit_at_ray(origin: Vector3, direction: Vector3) -> int:
	var best := NO_UNIT
	var best_along := INF
	var ray_end := origin + direction.normalized() * 1000.0
	for unit_id: int in unit_nodes:
		var node := unit_nodes[unit_id]
		if not node.visible:
			continue
		var diameter := capsule_diameter(state.stacks[unit_id].type.size)
		var radius := diameter * 0.5
		var base := node.position + (node.get_node("Visual") as Node3D).position
		var closest := Geometry3D.get_closest_points_between_segments(origin, ray_end,
			base + Vector3(0.0, radius, 0.0), base + Vector3(0.0, diameter * CAPSULE_ASPECT - radius, 0.0))
		if closest[0].distance_to(closest[1]) > radius * PICK_MARGIN:
			continue
		var along := origin.distance_to(closest[0])
		if along < best_along:
			best_along = along
			best = unit_id
	return best


func _add_root(root_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = root_name
	add_child(root)
	return root


func _add_highlight(node_name: String, at: Vector3, width: float, color: Color, lift: float = 0.0) -> void:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, HIGHLIGHT_HEIGHT, width)
	node.mesh = mesh
	if not _highlight_materials.has(color):
		_highlight_materials[color] = _flat_material(color)
	node.material_override = _highlight_materials[color]
	node.position = at + Vector3(0.0, HIGHLIGHT_HEIGHT * 0.5 + 0.02 + lift, 0.0)
	_highlights_root.add_child(node)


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
			var is_wall := state.grid.is_blocked(tile)
			node.mesh = block_mesh if is_wall else floor_mesh
			node.material_override = blocked if is_wall else (light if (x + y) % 2 == 0 else dark)
			# Floor tiles have their top at y = 0, so units stand on y = 0; blocks rise above it.
			var height := BLOCKED_HEIGHT if is_wall else TILE_THICKNESS
			node.position = tile_to_world(tile) + Vector3(0.0, height * 0.5 - TILE_THICKNESS, 0.0)
			_tiles_root.add_child(node)
			tile_nodes[tile] = node


func _build_units() -> void:
	var ids := state.stacks.keys()
	ids.sort()
	for unit_id: int in ids:
		_add_unit_node(unit_id)


func _add_unit_node(unit_id: int) -> void:
	var stack: StackState = state.stacks[unit_id]
	var size := stack.type.size
	var diameter := capsule_diameter(size)
	var height := diameter * CAPSULE_ASPECT
	var node := Node3D.new()
	node.name = "Unit_%d" % unit_id
	var visual := Node3D.new()
	visual.name = "Visual"
	node.add_child(visual)
	var color := _unit_color(stack)

	var plate := MeshInstance3D.new()
	plate.name = "Base"
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(BASE_FILL * size * TILE, 0.02, BASE_FILL * size * TILE)
	plate.mesh = plate_mesh
	plate.material_override = _flat_material(Color(color, 0.4))
	plate.position = Vector3(0.0, 0.011, 0.0)
	visual.add_child(plate)

	var body := MeshInstance3D.new()
	body.name = "Body"
	var capsule := CapsuleMesh.new()
	capsule.radius = diameter * 0.5
	capsule.height = height
	body.mesh = capsule
	body.material_override = _material(color)
	body.position = Vector3(0.0, height * 0.5, 0.0)
	visual.add_child(body)

	# Name over HP. The second line is offset in label pixels, not world height, which the steep camera
	# would squash until the two lines overlap.
	var name_label := _label("NameLabel", stack.type.display_name, 72, Color.WHITE)
	name_label.position = Vector3(0.0, height + 0.35, 0.0)
	name_label.offset = Vector2(0.0, NAME_LIFT)
	visual.add_child(name_label)

	var hp := _label("HP", UnitSheet.hp_line(stack), 72, HP_COLOR)
	hp.position = name_label.position
	visual.add_child(hp)

	if stack.type.kind == Ids.UNIT_KIND_CREATURE:
		# Front corner of the footprint on the side facing the other army, so it is not lost behind units.
		var badge := _label("Badge", str(stack.count), 112, BADGE_COLOR)
		badge.outline_size = 40
		badge.outline_modulate = color.darkened(0.65)
		badge.render_priority = 2
		badge.outline_render_priority = 1
		var corner := size * TILE * 0.5 - 0.35
		badge.position = Vector3(corner if stack.side == Ids.SIDE_HERO else -corner, 0.55, corner)
		visual.add_child(badge)

	if stack.type.is_ranged():
		var shots := _label("Shots", shots_text(stack), 56, PROJECTILE_COLOR)
		shots.position = Vector3(0.0, 0.12, size * TILE * 0.5 - 0.15)
		visual.add_child(shots)

	_units_root.add_child(node)
	unit_nodes[unit_id] = node


func _unit_color(stack: StackState) -> Color:
	if stack.side == Ids.SIDE_ENEMY:
		return ENEMY_COLOR
	match stack.type.kind:
		Ids.UNIT_KIND_COMMANDER:
			return COMMANDER_COLOR
		Ids.UNIT_KIND_CHAMPION:
			return CHAMPION_COLOR
	return PLAYER_COLOR


func _label(node_name: String, text: String, font_size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.name = node_name
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = font_size
	label.pixel_size = 0.01
	label.outline_size = 16
	label.modulate = color
	return label


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := _material(color)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
