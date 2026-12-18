class_name OverworldView
extends Node3D
## Draws an OverworldState in 3D with placeholder boxes: one coloured tile per terrain, a box per map
## object and a marker for the party. It only displays state; all rules stay in OverworldState.
## Tile (x, y) is drawn on the ground at world (x + 0.5, 0, y + 0.5): +x is east, +y is south.
## Clicks are handled by OverworldInput (path preview, second click moves); the HUD (OverworldHud)
## shows stamina, day, resources and party HP and has the End Day button.
## Opened without a state (F6, or by SceneRouter), it asks GameManager for the running game (starting one if
## there is none); then stopping on an enemy group emits enemy_group_reached once the walk has ended, and
## GameManager opens the battle (M5-T4); stopping on a dungeon entrance emits dungeon_entrance_reached and
## GameManager opens the dungeon (M6-T1).

## Sent after the state changed (a move, End Day, a new state shown) so the HUD can refresh.
signal state_changed
## The party stopped on an enemy group (sent when the walk animation ends).
signal enemy_group_reached(object_id: int)
## The party stopped on a dungeon entrance (sent when the walk animation ends).
signal dungeon_entrance_reached(object_id: int)

const NO_TILE := Vector2i(-1, -1) ## Returned by tile_at_screen when no tile is hit.
const STEP_SECONDS := 0.18 ## How long the party marker takes for one tile.

## Terrain look [PLACEHOLDER]: colour and block height.
const TERRAIN_LOOK: Dictionary[StringName, Dictionary] = {
	Ids.TERRAIN_GRASS: {"color": Color(0.36, 0.62, 0.28), "height": 0.1},
	Ids.TERRAIN_FOREST: {"color": Color(0.13, 0.38, 0.18), "height": 0.3},
	Ids.TERRAIN_SWAMP: {"color": Color(0.38, 0.42, 0.25), "height": 0.05},
	Ids.TERRAIN_WATER: {"color": Color(0.2, 0.4, 0.8), "height": 0.02},
	Ids.TERRAIN_MOUNTAIN: {"color": Color(0.5, 0.48, 0.46), "height": 1.0},
	Ids.TERRAIN_ROAD: {"color": Color(0.62, 0.52, 0.36), "height": 0.08},
}
## Map object look [PLACEHOLDER]: colour and box size.
const OBJECT_LOOK: Dictionary[StringName, Dictionary] = {
	Ids.OBJECT_RESOURCE_PILE: {"color": Color(0.95, 0.8, 0.2), "size": Vector3(0.4, 0.4, 0.4)},
	Ids.OBJECT_ENEMY_GROUP: {"color": Color(0.8, 0.12, 0.12), "size": Vector3(0.6, 0.8, 0.6)},
	Ids.OBJECT_DUNGEON_ENTRANCE: {"color": Color(0.15, 0.1, 0.2), "size": Vector3(0.8, 0.9, 0.8)},
	Ids.OBJECT_CARD_PICKUP: {"color": Color(0.7, 0.4, 0.9), "size": Vector3(0.3, 0.5, 0.3)},
	Ids.OBJECT_TOWN: {"color": Color(0.9, 0.9, 0.85), "size": Vector3(0.9, 0.7, 0.9)},
}
const RESOURCE_COLORS: Dictionary[StringName, Color] = {
	Ids.RESOURCE_GOLD: Color(0.95, 0.8, 0.2), Ids.RESOURCE_FOOD: Color(0.85, 0.35, 0.3),
	Ids.RESOURCE_WOOD: Color(0.55, 0.35, 0.18),
}
const PARTY_COLOR := Color(0.1, 0.9, 0.95)
const PARTY_SIZE := Vector3(0.5, 1.0, 0.5)
const PREVIEW_REACHABLE := Color(0.2, 0.9, 0.3, 0.8) ## Path step paid for by today's stamina.
const PREVIEW_UNREACHABLE := Color(0.95, 0.2, 0.2, 0.8) ## Path step beyond today's stamina.

var state: OverworldState
var rules: RulesConfig
var party: Array[UnitState] = [] ## Heroes, for End Day food and the HUD. The game's party when attached to GameManager.

var _terrain_root: Node3D
var _objects_root: Node3D
var _object_nodes: Dictionary[int, Node3D] = {}
var _party_marker: MeshInstance3D
var _move_tween: Tween
var _preview_root: Node3D

@onready var camera_rig: OverworldCamera = $OverworldCamera
@onready var mouse_input: OverworldInput = $OverworldInput
@onready var hud: OverworldHud = $OverworldHud


func _ready() -> void:
	mouse_input.view = self
	mouse_input.preview_changed.connect(show_preview)
	hud.bind(self)
	if state == null:
		GameManager.attach_overworld(self)


## Ground position of a tile's centre.
static func tile_to_world(tile: Vector2i) -> Vector3:
	return Vector3(tile.x + 0.5, 0.0, tile.y + 0.5)


static func world_to_tile(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x), floori(position.z))


## Draws a state. Rebuilds everything, puts the party marker on its tile and centres the camera on it.
func show_state(new_state: OverworldState) -> void:
	state = new_state
	for child in get_children():
		if child == _terrain_root or child == _objects_root or child == _party_marker or child == _preview_root:
			child.queue_free()
	mouse_input.clear_preview()
	_build_terrain()
	_objects_root = Node3D.new()
	_objects_root.name = "Objects"
	add_child(_objects_root)
	_party_marker = _make_box(PARTY_SIZE, PARTY_COLOR)
	_party_marker.name = "Party"
	add_child(_party_marker)
	_party_marker.position = _stand_position(state.party_tile, PARTY_SIZE.y)
	refresh_objects()
	camera_rig.bounds = Rect2(0.0, 0.0, state.grid.width, state.grid.height)
	camera_rig.focus_on(_party_marker.position)
	state_changed.emit()


## Redraws the map objects (call after a pile is collected or an enemy group removed).
func refresh_objects() -> void:
	for node in _object_nodes.values():
		node.queue_free()
	_object_nodes.clear()
	for object_id: int in state.objects:
		var entry: Dictionary = state.objects[object_id]
		var look: Dictionary = OBJECT_LOOK[entry["type"]]
		var color: Color = look["color"]
		if entry["type"] == Ids.OBJECT_RESOURCE_PILE:
			color = RESOURCE_COLORS[entry["resource"]]
		var size: Vector3 = look["size"]
		var box := _make_box(size, color)
		_objects_root.add_child(box)
		box.position = _stand_position(entry["tile"], size.y)
		_object_nodes[object_id] = box


## Walks the party marker along the party_step events of a move and makes the camera follow it.
## Events of other types are ignored. The state is already final; this only animates.
func play_events(events: Array[Dictionary]) -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = create_tween()
	var any_step := false
	var reached_group := -1
	var reached_entrance := -1
	for event in events:
		if event["type"] == OverworldState.EVENT_OBJECT_REACHED and event["object_type"] == Ids.OBJECT_ENEMY_GROUP:
			reached_group = event["object_id"]
		if event["type"] == OverworldState.EVENT_OBJECT_REACHED and event["object_type"] == Ids.OBJECT_DUNGEON_ENTRANCE:
			reached_entrance = event["object_id"]
		if event["type"] == OverworldState.EVENT_PARTY_STEP:
			var tile: Vector2i = event["to"]
			var goal := _stand_position(tile, PARTY_SIZE.y)
			_move_tween.tween_property(_party_marker, "position", goal, STEP_SECONDS)
			any_step = true
	if any_step:
		camera_rig.follow(_party_marker)
	if reached_group != -1:
		_move_tween.finished.connect(func() -> void: enemy_group_reached.emit(reached_group))
	if reached_entrance != -1:
		_move_tween.finished.connect(func() -> void: dungeon_entrance_reached.emit(reached_entrance))
	refresh_objects()
	state_changed.emit()


## Ends the day (food, new day, full stamina) and refreshes the HUD. Fails like OverworldState.end_day.
func end_day() -> ActionResult:
	var result := state.end_day(party, rules)
	if result.ok:
		mouse_input.clear_preview()
		state_changed.emit()
	return result


## Draws the path preview of an OverworldInput preview: a flat marker per step after the party tile,
## green while stamina pays for it and red beyond, and the total cost over the target tile.
## An empty preview removes the drawing.
func show_preview(preview: Dictionary) -> void:
	if _preview_root != null:
		remove_child(_preview_root)
		_preview_root.queue_free()
		_preview_root = null
	if preview.is_empty():
		return
	_preview_root = Node3D.new()
	_preview_root.name = "PathPreview"
	add_child(_preview_root)
	var path: Array[Vector2i] = preview["path"]
	var affordable: int = preview["affordable_steps"]
	for i in range(1, path.size()):
		var color := PREVIEW_REACHABLE if i <= affordable else PREVIEW_UNREACHABLE
		var marker := _make_box(Vector3(0.6, 0.04, 0.6), color)
		(marker.mesh.material as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		(marker.mesh.material as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_preview_root.add_child(marker)
		marker.position = _stand_position(path[i], 0.04) + Vector3(0.0, 0.02, 0.0)
	var label := Label3D.new()
	label.text = "Cost %d" % preview["cost"]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 64
	label.pixel_size = 0.01
	label.outline_size = 16
	label.modulate = PREVIEW_REACHABLE if preview["reachable"] else PREVIEW_UNREACHABLE
	_preview_root.add_child(label)
	label.position = _stand_position(preview["tile"], 0.0) + Vector3(0.0, 1.6, 0.0)


## Tile under a screen position, or (-1, -1) when the ray misses the ground or the map.
func tile_at_screen(screen_position: Vector2) -> Vector2i:
	var camera := camera_rig.camera
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	if direction.y >= -0.0001:
		return NO_TILE
	var hit := origin + direction * (-origin.y / direction.y)
	var tile := world_to_tile(hit)
	return tile if state != null and state.grid.in_bounds(tile) else NO_TILE


func _build_terrain() -> void:
	_terrain_root = Node3D.new()
	_terrain_root.name = "Terrain"
	add_child(_terrain_root)
	var by_terrain: Dictionary[StringName, Array] = {}
	for tile: Vector2i in state.terrain:
		var kind := state.terrain[tile]
		if not by_terrain.has(kind):
			by_terrain[kind] = []
		by_terrain[kind].append(tile)
	for kind: StringName in by_terrain:
		var tiles: Array = by_terrain[kind]
		var height: float = TERRAIN_LOOK[kind]["height"]
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.98, height, 0.98) # a thin gap shows the tile grid
		mesh.material = _material(TERRAIN_LOOK[kind]["color"])
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = tiles.size()
		for i in tiles.size():
			multi.set_instance_transform(i, Transform3D(Basis.IDENTITY,
				tile_to_world(tiles[i]) + Vector3(0.0, height * 0.5, 0.0))) # block sits on y = 0
		var holder := MultiMeshInstance3D.new()
		holder.name = String(kind).capitalize()
		holder.multimesh = multi
		_terrain_root.add_child(holder)


## Centre of a box of the given height standing on a tile.
func _stand_position(tile: Vector2i, box_height: float) -> Vector3:
	return tile_to_world(tile) + Vector3(0.0, _tile_height(tile) + box_height * 0.5, 0.0)


## Top of the terrain block on a tile (objects stand on it).
func _tile_height(tile: Vector2i) -> float:
	return TERRAIN_LOOK[state.terrain[tile]]["height"]


func _make_box(size: Vector3, color: Color) -> MeshInstance3D:
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color)
	box.mesh = mesh
	return box


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
