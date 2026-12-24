class_name DungeonView
extends Node3D
## Draws a dungeon (DungeonData) in 3D with placeholder boxes and lets the first-person player (FpController)
## walk it. Walls and the floor are StaticBody3D boxes, so the player collides with them. Exit cells are green
## slabs; stepping onto one emits exit_reached once, and GameManager takes the party back to the overworld
## entrance. While walking, the player's position and facing are written into the DungeonState every physics
## frame (so a battle or a save can put the player back). It holds no rules: what entering and leaving do is
## in GameState.enter_dungeon / leave_dungeon.
## Enemies (M6-T2) are EncounterTrigger zones, built for every encounter of the layout that the state does not
## mark defeated. Walking into one freezes the player, records the exact pose in the state, plays the
## battle transition (src/scenes/ui/transition.tscn) and then emits encounter_started; GameManager opens the
## battle and, after a victory, opens this scene again at that pose without the beaten enemies.
## G opens the gear screen (M17-T4): the player stands still with a free mouse until it closes.
## Opened without a state (F6, or by SceneRouter), it asks GameManager for the running game's dungeon (a game
## on the overworld is first walked into the first dungeon entrance on its map).

## The player stepped onto an exit cell.
signal exit_reached
## The player walked into an encounter and the transition has finished: time to open the battle.
signal encounter_started(encounter_id: StringName)

const WALL_COLOR := Color(0.35, 0.33, 0.38)
const FLOOR_COLOR := Color(0.22, 0.2, 0.19)
const CEILING_COLOR := Color(0.12, 0.11, 0.13)
const EXIT_COLOR := Color(0.2, 0.95, 0.35)
const FLOOR_THICKNESS := 0.5
const LIGHT_COLOR := Color(1.0, 0.72, 0.45)

var layout: DungeonData
var state: DungeonState

var _built: Array[Node] = []
var _on_exit := false
var _left := false
var _message := ""
var _fighting := false ## An encounter was touched: the player is frozen and the transition plays.
var gear_screen: GearScreen

@onready var player: FpController = $Player
@onready var hud_title: Label = %TitleLabel
@onready var hud_room: Label = %RoomLabel
@onready var hud_message: Label = %MessageLabel
@onready var transition: BattleTransition = $Transition


func _ready() -> void:
	show_message(_message)
	_add_gear_screen()
	if state == null:
		GameManager.attach_dungeon(self)
	elif layout != null:
		show_dungeon(layout, state)


func toggle_gear() -> void:
	if gear_screen.visible:
		gear_screen.close()
	elif GameManager.game != null and not GameManager.is_fighting() and not _fighting and not _left:
		player.frozen = true
		player.velocity = Vector3.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		gear_screen.open(GameManager.game, GameManager.get_content())


func _add_gear_screen() -> void:
	var panels := PanelLayer.new()
	panels.name = "Panels"
	$Hud.add_child(panels)
	gear_screen = (load("res://src/scenes/ui/gear_screen.tscn") as PackedScene).instantiate()
	panels.add_child(gear_screen)
	gear_screen.closed.connect(_on_gear_closed)


func _on_gear_closed() -> void:
	player.frozen = _fighting
	if player.capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_G:
		toggle_gear()
		get_viewport().set_input_as_handled()


## Builds the dungeon and puts the player where the state says.
func show_dungeon(new_layout: DungeonData, new_state: DungeonState) -> void:
	layout = new_layout
	state = new_state
	if not is_node_ready():
		return
	for node in _built:
		node.queue_free()
	_built.clear()
	_build_floor_and_ceiling()
	_build_walls()
	_build_exits()
	_build_lights()
	_build_encounters()
	player.place(state.player_position, state.player_yaw)
	_on_exit = layout.is_exit(layout.world_to_cell(state.player_position))
	_left = false
	_fighting = false
	player.frozen = false
	hud_title.text = layout.display_name
	_update_room_label()


## The cell the player stands in.
func get_player_cell() -> Vector2i:
	return layout.world_to_cell(player.position)


## Shows one line in the HUD (the loot after a battle); empty hides it. Works before the scene is in the
## tree too (SceneRouter swaps scenes at the end of the frame): the line is shown once it is ready.
func show_message(text: String) -> void:
	_message = text
	if is_node_ready():
		hud_message.text = text
		hud_message.visible = text != ""


## The trigger of an encounter still standing, or null.
func get_encounter_trigger(encounter_id: StringName) -> EncounterTrigger:
	return get_node_or_null("Encounters/Encounter_%s" % encounter_id) as EncounterTrigger


## True from touching an encounter until the scene is left.
func is_fighting() -> bool:
	return _fighting


func _physics_process(_delta: float) -> void:
	if layout == null or state == null or _left or _fighting:
		return
	state.set_player_pose(player.position, player.get_yaw())
	_update_room_label()
	var on_exit := layout.is_exit(get_player_cell())
	if on_exit and not _on_exit:
		_left = true
		exit_reached.emit()
	_on_exit = on_exit


func _on_encounter_touched(encounter_id: StringName) -> void:
	if _left or _fighting or state.is_encounter_defeated(encounter_id):
		return
	_fighting = true
	state.set_player_pose(player.position, player.get_yaw()) # the exact spot to come back to
	player.frozen = true
	player.velocity = Vector3.ZERO
	transition.finished.connect(func() -> void: encounter_started.emit(encounter_id), CONNECT_ONE_SHOT)
	transition.play()


## The battle could not be opened: hide the transition and let the player walk again. The touched enemies
## stay but do not fire again on this visit of the scene.
func cancel_encounter() -> void:
	_fighting = false
	player.frozen = false
	transition.stop()


func _update_room_label() -> void:
	var room := layout.room_at(get_player_cell())
	hud_room.text = layout.rooms[room]["name"] if room != -1 else "Corridor"


func _build_floor_and_ceiling() -> void:
	var size := Vector3(layout.width * layout.cell_size, FLOOR_THICKNESS, layout.height * layout.cell_size)
	var middle := Vector3(size.x / 2.0, -FLOOR_THICKNESS / 2.0, size.z / 2.0)
	var floor_body := _static_box("Floor", size, FLOOR_COLOR)
	floor_body.position = middle
	add_child(floor_body)
	_built.append(floor_body)
	var ceiling := _box_mesh(size, CEILING_COLOR)
	ceiling.name = "Ceiling"
	ceiling.position = Vector3(middle.x, layout.wall_height + FLOOR_THICKNESS / 2.0, middle.z)
	add_child(ceiling)
	_built.append(ceiling)


## One box per wall cell that touches floor (walls deep inside rock can never be seen or reached).
func _build_walls() -> void:
	var root := Node3D.new()
	root.name = "Walls"
	add_child(root)
	_built.append(root)
	var size := Vector3(layout.cell_size, layout.wall_height, layout.cell_size)
	for cell: Vector2i in layout.walls:
		if not _touches_floor(cell):
			continue
		var wall := _static_box("Wall_%d_%d" % [cell.x, cell.y], size, WALL_COLOR)
		wall.position = layout.cell_to_world(cell) + Vector3(0.0, layout.wall_height / 2.0, 0.0)
		root.add_child(wall)


func _build_exits() -> void:
	var root := Node3D.new()
	root.name = "Exits"
	add_child(root)
	_built.append(root)
	for cell in layout.exits:
		var slab := _box_mesh(Vector3(layout.cell_size * 0.9, 0.05, layout.cell_size * 0.9), EXIT_COLOR, true)
		slab.name = "Exit_%d_%d" % [cell.x, cell.y]
		slab.position = layout.cell_to_world(cell) + Vector3(0.0, 0.03, 0.0)
		root.add_child(slab)
		var label := Label3D.new()
		label.text = "Exit"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = EXIT_COLOR
		label.pixel_size = 0.01
		label.position = Vector3(0.0, 1.6, 0.0)
		slab.add_child(label)


## One EncounterTrigger per encounter that is not defeated, at its cell, named Encounter_<id>.
func _build_encounters() -> void:
	var root := Node3D.new()
	root.name = "Encounters"
	add_child(root)
	_built.append(root)
	for encounter in layout.encounters:
		if state.is_encounter_defeated(encounter["id"]):
			continue
		var names := PackedStringArray()
		for enemy_id: StringName in encounter["enemies"]:
			names.append(_enemy_name(enemy_id))
		var trigger := EncounterTrigger.new()
		trigger.setup(encounter["id"], names, encounter["radius"], layout.wall_height)
		trigger.position = layout.cell_to_world(encounter["cell"])
		trigger.touched.connect(_on_encounter_touched)
		root.add_child(trigger)


func _enemy_name(enemy_id: StringName) -> String:
	var enemy := GameManager.get_content().units.get_by_id(enemy_id) as UnitTypeData
	return enemy.display_name if enemy != null else String(enemy_id)


## One warm light in the middle of each room.
func _build_lights() -> void:
	var root := Node3D.new()
	root.name = "Lights"
	add_child(root)
	_built.append(root)
	for room in layout.rooms:
		var rect: Rect2i = room["rect"]
		var light := OmniLight3D.new()
		light.light_color = LIGHT_COLOR
		light.omni_range = maxf(rect.size.x, rect.size.y) * layout.cell_size
		light.light_energy = 1.6
		light.shadow_enabled = true
		var centre := (Vector2(rect.position) + Vector2(rect.size) / 2.0) * layout.cell_size
		light.position = Vector3(centre.x, layout.wall_height - 0.4, centre.y)
		root.add_child(light)
		_build_torches(root, rect)


## A torch on the middle of each wall of a room, where that wall is solid (not a doorway).
func _build_torches(root: Node3D, rect: Rect2i) -> void:
	var middle := rect.position + rect.size / 2
	var sides := {
		Vector2i(middle.x, rect.position.y): Vector2i.UP, Vector2i(middle.x, rect.end.y - 1): Vector2i.DOWN,
		Vector2i(rect.position.x, middle.y): Vector2i.LEFT, Vector2i(rect.end.x - 1, middle.y): Vector2i.RIGHT,
	}
	for cell: Vector2i in sides:
		var side: Vector2i = sides[cell]
		if not layout.is_wall(cell + side):
			continue
		var torch := WorldLight.make_torch(layout.cell_size * 3.0)
		torch.position = layout.cell_to_world(cell) \
				+ Vector3(side.x, 0.0, side.y) * (layout.cell_size * 0.5 - 0.15) \
				+ Vector3(0.0, layout.wall_height * 0.6, 0.0)
		root.add_child(torch)


func _touches_floor(cell: Vector2i) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var next := cell + Vector2i(dx, dy)
			if layout.in_bounds(next) and not layout.is_wall(next):
				return true
	return false


func _static_box(node_name: String, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.add_child(_box_mesh(size, color))
	return body


func _box_mesh(size: Vector3, color: Color, glow := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if glow:
		material.emission_enabled = true
		material.emission = color
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	return instance
