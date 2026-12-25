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
## The groups look out for the player in real time (EnemyWatch, M28-T5): a full meter starts the same battle as a touch.
## A left click swings the sword; when it reaches a group, strike_landed asks GameManager to take its losses
## (GameState.strike_dungeon_group), and show_strike shows them. While the player stands frozen the enemies stand still too.
## Switches, doors, the shortcut and the chest (M28-T4) are DungeonUsable bodies: the one the player looks at from
## close by shows its line under the crosshair, and E uses it. What is on, open and taken comes from the DungeonState.
## I or G opens the inventory screen: the player stands still with a free mouse until it closes.
## Opened without a state (F6, or by SceneRouter), it asks GameManager for the running game's dungeon (a game
## on the overworld is first walked into the first dungeon entrance on its map).

## The player stepped onto an exit cell.
signal exit_reached
## The player walked into an encounter and the transition has finished: time to open the battle.
signal encounter_started(encounter_id: StringName)
## The player opened the treasure chest: GameManager gives what is in it.
signal chest_opened
## The sword hit a group: GameManager takes the losses and calls show_strike.
signal strike_landed(encounter_id: StringName)

const ROOM_LIGHT := 3.0 ## Strong enough that the dark filter leaves the floor between the torches in sight.
const ROOM_LIGHT_AREA := 25.0 ## Cells of a room that ROOM_LIGHT is enough for: a larger one gets a stronger light.
const TORCH_LIGHT := 8.0
const FLOOR_THICKNESS := 0.5
const USE_RANGE := 3.0 ## Metres from the eyes to what E can use.
const STEP_SOUND_EVERY := 2.0 ## Metres walked from one step sound to the next.
const DAY_FACTOR := 0.35 ## Of the lamps' light under an open sky.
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
var watches: Dictionary[StringName, EnemyWatch] = {} ## The groups still standing, by encounter id.
var sword := DungeonSword.new()
var looked_at: DungeonUsable ## What E would use now, or null.

@onready var player: FpController = $Player
@onready var hud_title: Label = %TitleLabel
@onready var hud_room: Label = %RoomLabel
@onready var hud_switches: Label = %SwitchLabel
@onready var hud_stealth: Label = %StealthLabel
@onready var hud_message: Label = %MessageLabel
@onready var hud_prompt: Label = %PromptLabel
@onready var transition: BattleTransition = $Transition


func _ready() -> void:
	show_message(_message)
	_add_inventory_screen()
	player.camera.add_child(sword)
	player.strike_pressed.connect(strike)
	player.sneak_speed_factor = GameManager.get_content().rules.sneak_speed_factor
	var bars := NoticeBars.new()
	bars.view = self
	$Hud.add_child(bars)
	$Hud.move_child(bars, 0)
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
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_E:
		use_looked_at()
		get_viewport().set_input_as_handled()


## Uses the switch, door or chest the player looks at (E).
func use_looked_at() -> void:
	if player.frozen or _left or not is_instance_valid(looked_at):
		return
	if looked_at is DungeonSwitch:
		_use_switch(looked_at as DungeonSwitch)
	elif looked_at is TreasureChest and not state.place.chest_taken:
		chest_opened.emit()
		if state.place.chest_taken:
			(looked_at as TreasureChest).open()
			_update_switch_label()
	elif looked_at is DungeonDoor and state.open_shortcut(player.position, layout):
		(looked_at as DungeonDoor).open()
		Audio.play(&"door_exit")
		show_message("The way back to the entrance is open.")


func _use_switch(lever: DungeonSwitch) -> void:
	if not state.press_switch(lever.switch_id, layout):
		return
	lever.turn_on()
	Audio.play(&"toggle")
	_update_switch_label()
	show_message("")
	for entry in layout.doors:
		var door := get_node_or_null("Puzzle/Door_%s" % entry["id"]) as DungeonDoor
		if door == null or door.is_open:
			continue
		door.show_switches(state.place.switches)
		if state.is_door_open(entry):
			door.open()
			Audio.play(&"door_exit")
			show_message("Somewhere a door grinds open.")


## Swings the sword (left click) and hits the nearest group in front that it reaches.
func strike() -> void:
	var rules := GameManager.get_content().rules
	if player.frozen or _left or _fighting or layout == null or not sword.swing(rules.strike_interval):
		return
	Audio.play(&"swing_sword")
	var closed := state.get_closed_cells(layout)
	var target := &""
	for encounter_id in watches:
		var watch := watches[encounter_id]
		if watch.is_in_reach(player.position, player.get_yaw(), closed, rules) and (target == &""
				or player.position.distance_to(watch.pos) < player.position.distance_to(watches[target].pos)):
			target = encounter_id
	if target != &"":
		strike_landed.emit(target)


## Shows what a strike did (the events of GameState.strike_dungeon_group). A group that is left has heard it.
func show_strike(event: Dictionary) -> void:
	var encounter_id: StringName = event["encounter_id"]
	var trigger := get_encounter_trigger(encounter_id)
	var killed: Dictionary[StringName, int] = event["killed"]
	var fallen := 0
	for unit_id in killed:
		fallen += killed[unit_id]
	Audio.play(&"hit_slash")
	if fallen > 0:
		var look := Visuals.shared().units.get_by_id(killed.keys()[0]) as UnitLook
		if look != null and look.death_sound != &"":
			Audio.play(look.death_sound)
		show_message("You strike: %d fall, %d left" % [fallen, event["left"]])
	var encounter := layout.get_encounter(encounter_id)
	if event["left"] == 0:
		trigger.show_losses(EnemyArmy.ids_from(encounter), [], true)
		trigger.queue_free()
		watches.erase(encounter_id)
		return
	trigger.show_losses(EnemyArmy.ids_from(encounter), state.get_army(encounter), true)
	watches[encounter_id].take_hit(player.position, GameManager.get_content().rules)
	_start_if_noticed(encounter_id)


## Moves the enemies on and starts the battle with a group whose meter is full.
func _advance_watches(delta: float) -> void:
	var rules := GameManager.get_content().rules
	var game := GameManager.game
	var stealth := game.army.get_stealth(game.commander, Ids.ARENA_DUNGEON, rules) if game != null else 0.0
	var closed := state.get_closed_cells(layout)
	var highest := 0.0
	for encounter_id in watches:
		var trigger := get_encounter_trigger(encounter_id)
		if trigger.fired:
			continue # its battle could not be opened
		var watch := watches[encounter_id]
		var was_chasing := watch.mode == EnemyWatch.Mode.CHASING
		watch.advance(delta, player.position, stealth, player.is_sneaking(), closed, rules)
		var is_chasing := watch.mode == EnemyWatch.Mode.CHASING
		trigger.follow(watch, rules.watch_chase_speed if is_chasing else rules.watch_walk_speed)
		if is_chasing and not was_chasing:
			Audio.play(&"enemy_growl")
		highest = maxf(highest, watch.meter.value)
		if _start_if_noticed(encounter_id):
			break
	hud_stealth.text = "Stealth %d" % roundi(stealth)
	if player.is_sneaking():
		hud_stealth.text += ", sneaking"
	if highest > 0.0:
		hud_stealth.text += ", noticed %d%%" % roundi(highest * 100.0)


func _start_if_noticed(encounter_id: StringName) -> bool:
	if not watches[encounter_id].meter.is_full():
		return false
	get_encounter_trigger(encounter_id).fired = true
	_on_encounter_touched(encounter_id)
	return true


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
	_build_puzzle()
	player.place(state.player_position, state.player_yaw)
	_stepped_from = player.position
	_on_exit = layout.is_exit(layout.world_to_cell(state.player_position))
	_left = false
	_fighting = false
	player.frozen = false
	hud_title.text = layout.display_name
	_update_room_label()
	_update_switch_label()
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


func _physics_process(delta: float) -> void:
	if layout == null or state == null or _left or _fighting:
		return
	state.set_player_pose(player.position, player.get_yaw())
	_update_room_label()
	_look_for_usable()
	if not player.frozen:
		_advance_watches(delta)
		if _fighting:
			return
	_since_step += Vector2(player.position.x - _stepped_from.x, player.position.z - _stepped_from.z).length()
	_stepped_from = player.position
	if _since_step >= STEP_SOUND_EVERY:
		_since_step = 0.0
		if not player.is_sneaking():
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


## "2 of 3 switches", in places that have any.
func _update_switch_label() -> void:
	hud_switches.visible = not layout.switches.is_empty()
	hud_switches.text = "%d of %d switches" % [state.place.switches.size(), layout.switches.size()]
	if state.place.chest_taken:
		hud_switches.text = "The treasure is yours"


## Finds what the player looks at from close by, and shows its line.
func _look_for_usable() -> void:
	var eyes := player.camera.global_transform
	var ray := PhysicsRayQueryParameters3D.create(eyes.origin, eyes.origin - eyes.basis.z * USE_RANGE)
	ray.exclude = [player.get_rid()]
	looked_at = get_world_3d().direct_space_state.intersect_ray(ray).get("collider") as DungeonUsable
	if looked_at is DungeonDoor and (looked_at as DungeonDoor).door_id == &"":
		(looked_at as DungeonDoor).barred_from = not layout.is_inside_shortcut(player.position)
	hud_prompt.text = looked_at.get_prompt() if looked_at != null else ""


## Levers, the doors that are still closed, and the chest.
func _build_puzzle() -> void:
	var root := Node3D.new()
	root.name = "Puzzle"
	add_child(root)
	_built.append(root)
	for entry in layout.switches:
		var side: Vector2i = entry["side"]
		var lever := DungeonSwitch.new()
		lever.setup(entry["id"], state.place.switches.has(entry["id"]))
		lever.position = layout.cell_to_world(entry["cell"]) + Vector3(side.x, 0.0, side.y) * layout.cell_size * 0.5
		lever.rotation.y = DungeonLook.yaw_from_wall(side)
		root.add_child(lever)
	for entry in layout.doors:
		if state.is_door_open(entry):
			continue
		var door := DungeonDoor.new()
		door.setup(entry["id"], entry["switches"], layout.cell_size, layout.wall_height)
		door.show_switches(state.place.switches)
		door.position = layout.cell_to_world(entry["cell"])
		door.rotation.y = 0.0 if layout.is_wall(entry["cell"] + Vector2i.LEFT) else PI / 2.0
		root.add_child(door)
	if not layout.shortcut.is_empty() and not state.place.shortcut_open:
		var cell: Vector2i = layout.shortcut["cell"]
		var door := DungeonDoor.new()
		door.setup(&"", [], layout.cell_size, layout.wall_height)
		door.position = layout.cell_to_world(cell)
		door.rotation.y = DungeonLook.yaw_from_wall(cell - (layout.shortcut["inside"] as Vector2i))
		root.add_child(door)
	if not layout.chest.is_empty():
		var chest := TreasureChest.new()
		chest.setup(DungeonLook.theme(layout.look), state.place.chest_taken)
		chest.position = layout.cell_to_world(layout.chest["cell"])
		chest.rotation.y = DungeonLook.yaw_from_wall(DungeonLook.door_side(layout, layout.chest["cell"]))
		root.add_child(chest)


func _add_built(node: Node) -> void:
	add_child(node)
	_built.append(node)


func _build_floor_and_ceiling() -> void:
	var size := Vector3(layout.width * layout.cell_size, FLOOR_THICKNESS, layout.height * layout.cell_size)
	var middle := Vector3(size.x / 2.0, -FLOOR_THICKNESS / 2.0, size.z / 2.0)
	var floor_body := _static_box("Floor", size)
	floor_body.position = middle
	_add_built(floor_body)
	var look := DungeonLook.theme(layout.look)
	if DungeonLook.is_outdoors(look):
		($WorldLight as WorldLight).open_sky(look["sky"])
		return
	if look["ceiling"] == &"":
		return
	var ceiling := _box_mesh(size, Palette.color(look["ceiling"]))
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
		label.modulate = Palette.shared().allowed
		label.pixel_size = 0.006
		label.position = door.position + inward * 0.5 + Vector3(0.0, layout.wall_height - 0.55, 0.0)
		label.rotation.y = door.rotation.y
		exit.add_child(label)
		var light := OmniLight3D.new()
		light.light_color = Palette.shared().allowed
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
	watches.clear()
	for encounter in layout.encounters:
		if state.is_encounter_defeated(encounter["id"]):
			continue
		var names := PackedStringArray()
		for enemy_id: StringName in encounter["enemies"]:
			names.append(_enemy_name(enemy_id))
		var trigger := EncounterTrigger.new()
		trigger.setup(encounter["id"], names, encounter["radius"], layout.wall_height, encounter["enemies"])
		trigger.show_losses(EnemyArmy.ids_from(encounter), state.get_army(encounter), false)
		trigger.touched.connect(_on_encounter_touched)
		root.add_child(trigger)
		watches[encounter["id"]] = EnemyWatch.create(encounter, layout)
		trigger.follow(watches[encounter["id"]], 0.0)


func _enemy_name(enemy_id: StringName) -> String:
	var enemy := GameManager.get_content().units.get_by_id(enemy_id) as UnitTypeData
	return enemy.display_name if enemy != null else String(enemy_id)


## A dim light in the middle of each room, torches on its walls and a few along the corridors.
func _build_lights() -> void:
	var root := Node3D.new()
	root.name = "Lights"
	_add_built(root)
	var look := DungeonLook.theme(layout.look)
	for room in layout.rooms:
		var rect: Rect2i = room["rect"]
		var light := OmniLight3D.new()
		light.light_color = Palette.color(look["light"])
		light.omni_range = maxf(rect.size.x, rect.size.y) * layout.cell_size
		light.light_energy = ROOM_LIGHT * look["power"] * _lamp_factor() * maxf(1.0, rect.get_area() / ROOM_LIGHT_AREA)
		light.shadow_enabled = not DungeonLook.is_outdoors(look) # the sun casts them there
		var centre := (Vector2(rect.position) + Vector2(rect.size) / 2.0) * layout.cell_size
		light.position = Vector3(centre.x, layout.wall_height - look["light_drop"], centre.y)
		root.add_child(light)
		_build_room_torches(root, rect)
		if look["campfires"] and layout.rooms.find(room) % 2 == 0:
			_add_campfire(root, rect)
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			if layout.is_wall(cell) or layout.is_exit(cell) or layout.is_filled(cell) or layout.room_at(cell) != -1 \
					or (x + y) % CORRIDOR_TORCH_EVERY != 0:
				continue
			for side in DungeonLook.SIDES:
				if layout.is_wall(cell + side) and not layout.has_switch_on(cell, side):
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
		if layout.is_wall(cell + side) and not layout.is_wall(cell) and not layout.is_exit(cell) \
				and not layout.has_switch_on(cell, side):
			_add_torch(root, cell, side)


## A fire beside the middle of a room, where nothing stands. Only to look at: the player walks through it.
func _add_campfire(root: Node3D, rect: Rect2i) -> void:
	var cell := rect.position + rect.size / 2 + Vector2i(1, 1)
	var taken := layout.encounters.any(func(encounter: Dictionary) -> bool: return encounter["cell"] == cell)
	if layout.is_wall(cell) or layout.is_filled(cell) or layout.is_exit(cell) or cell == layout.start_cell or taken:
		return
	var fire := (load("res://src/scenes/overworld/places/flame.tscn") as PackedScene).instantiate() as Node3D
	fire.position = layout.cell_to_world(cell)
	fire.scale = Vector3.ONE * 2.6
	root.add_child(fire)
	var stones := DungeonLook.piece(DungeonLook.theme(layout.look), "nature/campfire_stones.glb", 3.0)
	stones.position = fire.position
	root.add_child(stones)


func _add_torch(root: Node3D, cell: Vector2i, side: Vector2i) -> void:
	var look := DungeonLook.theme(layout.look)
	var color := Palette.color(look["torch"])
	var inward := -Vector3(side.x, 0.0, side.y)
	var torch := DungeonLook.piece(look, "torch_mounted", 0.8)
	torch.position = layout.cell_to_world(cell) - inward * (layout.cell_size * 0.5 - 0.05) \
			+ Vector3(0.0, layout.wall_height * 0.55, 0.0)
	torch.rotation.y = DungeonLook.yaw_from_wall(side)
	root.add_child(torch)
	var flame_at := torch.position + inward * 0.38 + Vector3(0.0, 0.62, 0.0)
	var flame := PlaceMaterials.flame(color)
	flame.position = flame_at
	root.add_child(flame)
	Audio.attach_loop(&"torch_loop", flame)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = TORCH_LIGHT * _lamp_factor()
	light.omni_range = layout.cell_size * 2.2
	light.position = flame_at + inward * 0.2
	root.add_child(light)


func _lamp_factor() -> float:
	return DAY_FACTOR if DungeonLook.is_outdoors(DungeonLook.theme(layout.look)) else 1.0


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
	instance.material_override = PrimitiveModels.matte(color)
	return instance
