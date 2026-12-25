class_name DungeonView
extends Node3D
## Draws a dungeon (DungeonData) in 3D and lets the first-person player (FpController) walk it. What is seen
## comes from DungeonLook (stone pieces, doors, props); walls and the floor are unseen StaticBody3D boxes, so
## the player collides with them. An exit cell has a door in its wall; stepping onto the cell emits
## exit_reached once, and GameManager takes the party back to the overworld entrance. While walking, the player's position and facing are written into the DungeonState every physics
## frame (so a battle or a save can put the player back). It holds no rules: what entering and leaving do is
## in GameState.enter_dungeon / leave_dungeon.
## Enemies (M6-T2) are EncounterTrigger zones, built for every encounter of the layout that the state does not
## mark defeated. Walking into one freezes the player, records the exact pose in the state, plays the
## battle transition (src/scenes/ui/transition.tscn) and then emits encounter_started; GameManager opens the
## battle and, after a victory, opens this scene again at that pose without the beaten enemies.
## I or G opens the inventory screen: the player stands still with a free mouse until it closes.
## Opened without a state (F6, or by SceneRouter), it asks GameManager for the running game's dungeon (a game
## on the overworld is first walked into the first dungeon entrance on its map).

## The player stepped onto an exit cell.
signal exit_reached
## The player walked into an encounter and the transition has finished: time to open the battle.
signal encounter_started(encounter_id: StringName)

const EXIT_COLOR := Color(0.55, 1.0, 0.6)
const FLOOR_THICKNESS := 0.5
const STEP_SOUND_EVERY := 2.0 ## Metres walked from one step sound to the next.
const CORRIDOR_TORCH_EVERY := 4 ## One corridor cell in this many has a torch.

var layout: DungeonData
var state: DungeonState

var _built: Array[Node] = []
var _on_exit := false
var _since_step := 0.0 ## Metres walked since the last step sound.
var _stepped_from := Vector3.ZERO
var _left := false
var _message := ""
var _fighting := false ## An encounter was touched: the player is frozen and the transition plays.
var inventory_screen: InventoryScreen

@onready var player: FpController = $Player
@onready var hud_title: Label = %TitleLabel
@onready var hud_room: Label = %RoomLabel
@onready var hud_message: Label = %MessageLabel
@onready var transition: BattleTransition = $Transition


func _ready() -> void:
	show_message(_message)
	_add_inventory_screen()
	if state == null:
		GameManager.attach_dungeon(self)
	elif layout != null:
		show_dungeon(layout, state)


func toggle_inventory() -> void:
	if inventory_screen.visible:
		inventory_screen.close()
	elif GameManager.game != null and not GameManager.is_fighting() and not _fighting and not _left:
		player.frozen = true
		player.velocity = Vector3.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		inventory_screen.open(GameManager.game, GameManager.get_content())


func _add_inventory_screen() -> void:
	var panels := PanelLayer.new()
	panels.name = "Panels"
	$Hud.add_child(panels)
	inventory_screen = (load("res://src/scenes/ui/inventory_screen.tscn") as PackedScene).instantiate()
	panels.add_child(inventory_screen)
	inventory_screen.closed.connect(_on_inventory_closed)


func _on_inventory_closed() -> void:
	player.frozen = _fighting
	if player.capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode in [KEY_I, KEY_G]:
		toggle_inventory()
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
	_add_built(DungeonLook.build_stonework(layout))
	_add_built(DungeonLook.build_props(layout))
	_build_exits()
	_build_lights()
	_build_encounters()
	player.place(state.player_position, state.player_yaw)
	_stepped_from = player.position
	_on_exit = layout.is_exit(layout.world_to_cell(state.player_position))
	_left = false
	_fighting = false
	player.frozen = false
	hud_title.text = layout.display_name
	_update_room_label()
	PlaceSound.explore(layout.id)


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
	_since_step += Vector2(player.position.x - _stepped_from.x, player.position.z - _stepped_from.z).length()
	_stepped_from = player.position
	if _since_step >= STEP_SOUND_EVERY:
		_since_step = 0.0
		Audio.play(&"step_stone")
	var on_exit := layout.is_exit(get_player_cell())
	if on_exit and not _on_exit:
		_left = true
		Audio.play(&"door_exit")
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
	Audio.play(&"encounter_start")
	Audio.play(&"enemy_growl")


## The battle could not be opened: hide the transition and let the player walk again. The touched enemies
## stay but do not fire again on this visit of the scene.
func cancel_encounter() -> void:
	_fighting = false
	player.frozen = false
	transition.stop()


func _update_room_label() -> void:
	var room := layout.room_at(get_player_cell())
	hud_room.text = layout.rooms[room]["name"] if room != -1 else "Corridor"


func _add_built(node: Node) -> void:
	add_child(node)
	_built.append(node)


func _build_floor_and_ceiling() -> void:
	var size := Vector3(layout.width * layout.cell_size, FLOOR_THICKNESS, layout.height * layout.cell_size)
	var middle := Vector3(size.x / 2.0, -FLOOR_THICKNESS / 2.0, size.z / 2.0)
	var floor_body := _static_box("Floor", size)
	floor_body.position = middle
	_add_built(floor_body)
	var ceiling := _box_mesh(size, DungeonLook.theme(layout.id)["ceiling"])
	ceiling.name = "Ceiling"
	ceiling.position = Vector3(middle.x, layout.wall_height + FLOOR_THICKNESS / 2.0, middle.z)
	_add_built(ceiling)


## One unseen box per wall cell that touches floor (walls deep inside rock can never be seen or reached).
func _build_walls() -> void:
	var root := Node3D.new()
	root.name = "Walls"
	_add_built(root)
	var size := Vector3(layout.cell_size, layout.wall_height, layout.cell_size)
	for cell: Vector2i in layout.walls:
		if not _touches_floor(cell):
			continue
		var wall := _static_box("Wall_%d_%d" % [cell.x, cell.y], size)
		wall.position = layout.cell_to_world(cell) + Vector3(0.0, layout.wall_height / 2.0, 0.0)
		root.add_child(wall)


func _build_exits() -> void:
	var root := Node3D.new()
	root.name = "Exits"
	_add_built(root)
	for cell in layout.exits:
		var exit := Node3D.new()
		exit.name = "Exit_%d_%d" % [cell.x, cell.y]
		root.add_child(exit)
		var door := DungeonLook.door(layout, cell)
		exit.add_child(door)
		var side := DungeonLook.door_side(layout, cell)
		var inward := -Vector3(side.x, 0.0, side.y)
		var label := Label3D.new()
		label.text = "Exit"
		label.modulate = EXIT_COLOR
		label.pixel_size = 0.006
		label.position = door.position + inward * 0.5 + Vector3(0.0, layout.wall_height - 0.55, 0.0)
		label.rotation.y = door.rotation.y
		exit.add_child(label)
		var light := OmniLight3D.new()
		light.light_color = EXIT_COLOR
		light.light_energy = 0.8
		light.omni_range = layout.cell_size
		light.position = door.position + inward * 1.0 + Vector3(0.0, 2.0, 0.0)
		exit.add_child(light)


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
		trigger.setup(encounter["id"], names, encounter["radius"], layout.wall_height, encounter["enemies"])
		trigger.position = layout.cell_to_world(encounter["cell"])
		trigger.touched.connect(_on_encounter_touched)
		root.add_child(trigger)


func _enemy_name(enemy_id: StringName) -> String:
	var enemy := GameManager.get_content().units.get_by_id(enemy_id) as UnitTypeData
	return enemy.display_name if enemy != null else String(enemy_id)


## A dim light in the middle of each room, torches on its walls and a few along the corridors.
func _build_lights() -> void:
	var root := Node3D.new()
	root.name = "Lights"
	_add_built(root)
	var look := DungeonLook.theme(layout.id)
	for room in layout.rooms:
		var rect: Rect2i = room["rect"]
		var light := OmniLight3D.new()
		light.light_color = look["light"]
		light.omni_range = maxf(rect.size.x, rect.size.y) * layout.cell_size
		light.light_energy = 1.1
		light.shadow_enabled = true
		var centre := (Vector2(rect.position) + Vector2(rect.size) / 2.0) * layout.cell_size
		light.position = Vector3(centre.x, layout.wall_height - 0.4, centre.y)
		root.add_child(light)
		_build_room_torches(root, rect)
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			if layout.is_wall(cell) or layout.is_exit(cell) or layout.room_at(cell) != -1 \
					or (x + y) % CORRIDOR_TORCH_EVERY != 0:
				continue
			for side in DungeonLook.SIDES:
				if layout.is_wall(cell + side):
					_add_torch(root, cell, side)
					break


## A torch on the middle of each wall of a room, where that wall is solid (not a doorway).
func _build_room_torches(root: Node3D, rect: Rect2i) -> void:
	var middle := rect.position + rect.size / 2
	var spots: Array = [
		[Vector2i(middle.x, rect.position.y), Vector2i.UP], [Vector2i(middle.x, rect.end.y - 1), Vector2i.DOWN],
		[Vector2i(rect.position.x, middle.y), Vector2i.LEFT], [Vector2i(rect.end.x - 1, middle.y), Vector2i.RIGHT],
	]
	for spot: Array in spots:
		var cell: Vector2i = spot[0]
		var side: Vector2i = spot[1]
		if layout.is_wall(cell + side) and not layout.is_wall(cell) and not layout.is_exit(cell):
			_add_torch(root, cell, side)


func _add_torch(root: Node3D, cell: Vector2i, side: Vector2i) -> void:
	var color: Color = DungeonLook.theme(layout.id)["torch"]
	var inward := -Vector3(side.x, 0.0, side.y)
	var torch := DungeonLook.piece("torch_mounted", 0.8)
	torch.position = layout.cell_to_world(cell) - inward * (layout.cell_size * 0.5 - 0.05) \
			+ Vector3(0.0, layout.wall_height * 0.55, 0.0)
	torch.rotation.y = DungeonLook.yaw_from_wall(side)
	root.add_child(torch)
	var flame_at := torch.position + inward * 0.38 + Vector3(0.0, 0.62, 0.0)
	var fire := SphereMesh.new()
	fire.radius = 0.09
	fire.height = 0.28
	fire.radial_segments = 6
	fire.rings = 3
	var flame := MeshInstance3D.new()
	flame.mesh = fire
	flame.material_override = _material(color)
	(flame.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.position = flame_at
	root.add_child(flame)
	Audio.attach_loop(&"torch_loop", flame)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.8
	light.omni_range = layout.cell_size * 2.5
	light.position = flame_at + inward * 0.2
	root.add_child(light)


func _touches_floor(cell: Vector2i) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var next := cell + Vector2i(dx, dy)
			if layout.in_bounds(next) and not layout.is_wall(next):
				return true
	return false


func _static_box(node_name: String, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	return body


func _box_mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(color)
	return instance


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
