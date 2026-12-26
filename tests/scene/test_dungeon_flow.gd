extends GutTest
## M6-T1 scene test: overworld dungeon entrance -> first-person dungeon -> exit -> overworld, through
## GameManager and SceneRouter (scenes go under a test node instead of replacing the running scene).
## The party walks onto the entrance with the overworld's own two clicks; in the dungeon the player is driven
## by real physics frames (scripted walk input or real W key events), and collides with the wall bodies.

const PickLevelUp := preload("res://tests/fixtures/pick_level_up.gd")
const SEED := 77
const DUNGEON_SCENE := "res://src/scenes/dungeon/dungeon.tscn"

var _host: Node


func before_each() -> void:
	StoryMenu.pause_tree = false # the test waits while the panel of the entrance is open
	GameManager.end_game()
	_host = Node.new()
	add_child_autofree(_host)
	SceneRouter.host = _host
	SceneRouter.animate_combat = false
	SceneRouter.capture_mouse = false
	SceneRouter.current = null


func after_each() -> void:
	StoryMenu.pause_tree = true
	SceneRouter.host = null
	SceneRouter.animate_combat = true
	SceneRouter.capture_mouse = true
	SceneRouter.current = null
	GameManager.end_game()


func _entrance() -> int:
	var world := GameManager.game.overworld
	for object_id: int in world.objects:
		if world.objects[object_id]["type"] == Ids.OBJECT_DUNGEON_ENTRANCE:
			return object_id
	fail_test("no dungeon entrance on the map")
	return -1


## Opens the overworld, puts the party next to the dungeon entrance and walks onto it with two clicks.
## Returns [entrance id, entrance tile, dungeon view].
func _walk_into_dungeon() -> Array:
	PickLevelUp.skip_opening(GameManager.new_game(SEED))
	var overworld := SceneRouter.go_to_overworld()
	var world := GameManager.game.overworld
	var entrance := _entrance()
	var tile: Vector2i = world.objects[entrance]["tile"]
	var placed := false
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var next_to := tile + step
		if world.is_passable(next_to) and world.get_object_at(next_to) == -1:
			placed = world.place_party(next_to)
			break
	assert_true(placed, "a free tile next to the entrance")
	overworld.show_state(world)
	overworld.mouse_input.click_tile(tile) # preview
	overworld.mouse_input.click_tile(tile) # move
	assert_eq(world.get_party_tile(), tile, "party walked onto the entrance")
	await wait_until(func() -> bool: return StoryMenu.encounter_panel.visible, 3.0, "its story opens")
	StoryMenu.encounter_panel.step_in_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "dungeon opens")
	var view := SceneRouter.current as DungeonView
	await wait_physics_frames(2)
	return [entrance, tile, view]


## Holds a scripted walk direction for `seconds` of real physics, then stops.
func _walk(player: FpController, move: Vector2, seconds: float) -> void:
	player.scripted_move = move
	await wait_seconds(seconds)
	player.scripted_move = Vector2.ZERO
	await wait_physics_frames(2)


func test_walking_onto_the_entrance_opens_the_dungeon_at_its_start() -> void:
	var got := await _walk_into_dungeon()
	var view: DungeonView = got[2]
	assert_not_null(view)
	assert_true(view.is_inside_tree())
	var game := GameManager.game
	assert_eq(game.location, GameState.Location.DUNGEON)
	assert_eq(game.dungeon.dungeon_id, &"dungeon_01")
	assert_eq(game.dungeon.entrance_tile, got[1])
	assert_same(view.state, game.dungeon, "the scene shows the game's dungeon")
	assert_eq(view.layout.rooms.size(), 10)
	assert_eq(view.get_player_cell(), view.layout.start_cell, "player stands on the start")
	assert_almost_eq(view.player.get_yaw(), view.layout.start_yaw, 0.001, "facing the start direction")
	assert_true(view.player.camera.current, "first-person camera is the active one")
	assert_eq(view.hud_title.text, "Old Crypt")
	assert_eq(view.hud_room.text, "Entry Hall")


func test_dungeon_has_a_floor_and_solid_walls() -> void:
	var view: DungeonView = (await _walk_into_dungeon())[2]
	var floor_body := view.get_node("Floor") as StaticBody3D
	assert_not_null(floor_body, "floor body")
	var walls := view.get_node("Walls")
	assert_gt(walls.get_child_count(), 20, "walls around three rooms")
	for wall in walls.get_children():
		assert_true(wall is StaticBody3D, "%s is a static body" % wall.name)
		var shape := wall.get_child(0) as CollisionShape3D
		assert_true(shape != null and shape.shape is BoxShape3D, "%s has a box collision shape" % wall.name)
	for cell in view.layout.exits:
		assert_not_null(view.get_node("Exits/Exit_%d_%d" % [cell.x, cell.y]), "exit marker")


func test_wasd_walks_forward_and_the_state_follows() -> void:
	var view: DungeonView = (await _walk_into_dungeon())[2]
	var player := view.player
	var start := player.position
	# A real key press: W held for half a second.
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	await wait_seconds(0.5)
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await wait_physics_frames(2)
	var moved := player.position - start
	assert_gt(moved.x, 1.0, "walked east (the start faces east): %s" % moved)
	assert_almost_eq(moved.z, 0.0, 0.05, "straight ahead")
	assert_almost_eq(player.position.y, 0.0, 0.05, "on the floor")
	assert_eq(view.state.player_position, player.position, "state follows the player")
	# Strafe right (D) = south when facing east.
	start = player.position
	await _walk(player, Vector2(1.0, 0.0), 0.3)
	assert_gt(player.position.z - start.z, 0.5, "strafed south")


func test_walls_stop_the_player() -> void:
	var view: DungeonView = (await _walk_into_dungeon())[2]
	var player := view.player
	var layout := view.layout
	# From the start cell, face north: the Entry Hall's north wall is a few cells away.
	player.place(layout.start_position(), 0.0)
	await _walk(player, Vector2(0.0, 1.0), 2.5)
	var cell := view.get_player_cell()
	assert_false(layout.is_wall(cell), "never inside a wall cell (at %s)" % cell)
	var room: Rect2i = layout.rooms[layout.room_at(layout.start_cell)]["rect"]
	var wall_face := room.position.y * layout.cell_size # z of the north wall's face
	assert_gt(player.position.z, wall_face, "stopped before the wall face")
	assert_lt(player.position.z, wall_face + 0.6, "pressed up against it")
	# Walking into the west wall from the exit side.
	player.place(layout.cell_to_world(Vector2i(2, 9)), PI / 2.0) # facing west
	await _walk(player, Vector2(0.0, 1.0), 1.5)
	assert_gt(player.position.x, layout.cell_size, "stopped at the west wall")
	assert_false(layout.is_wall(view.get_player_cell()))


func test_mouse_look_turns_and_tilts_with_a_limit() -> void:
	var view: DungeonView = (await _walk_into_dungeon())[2]
	var player := view.player
	player.look_needs_capture = false
	var yaw := player.get_yaw()
	var motion := InputEventMouseMotion.new()
	motion.screen_relative = Vector2(100.0, 0.0)
	player._unhandled_input(motion)
	assert_almost_eq(player.get_yaw(), wrapf(yaw - 100.0 * player.mouse_sensitivity, -PI, PI), 0.0001,
		"mouse right turns right")
	motion = InputEventMouseMotion.new()
	motion.screen_relative = Vector2(0.0, -100000.0)
	player._unhandled_input(motion)
	assert_almost_eq(player.get_pitch(), deg_to_rad(player.max_pitch_degrees), 0.0001, "looking up stops at the limit")
	motion.screen_relative = Vector2(0.0, 100000.0)
	player._unhandled_input(motion)
	assert_almost_eq(player.get_pitch(), -deg_to_rad(player.max_pitch_degrees), 0.0001, "looking down too")
	# Mouse look needs the mouse captured in the real game.
	player.look_needs_capture = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	yaw = player.get_yaw()
	motion.screen_relative = Vector2(300.0, 0.0)
	player._unhandled_input(motion)
	assert_eq(player.get_yaw(), yaw, "no look with a free mouse")
	await wait_physics_frames(2)
	assert_almost_eq(view.state.player_yaw, player.get_yaw(), 0.0001, "state keeps the facing")


func test_exit_tile_returns_to_the_overworld_at_the_entrance() -> void:
	var got := await _walk_into_dungeon()
	var entrance_tile: Vector2i = got[1]
	var view: DungeonView = got[2]
	var game := GameManager.game
	var stamina := game.overworld.stamina
	# The exit is behind the player (west of the start): walk backwards onto it.
	view.player.scripted_move = Vector2(0.0, -1.0)
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 4.0, "overworld opens")
	var overworld := SceneRouter.current as OverworldView
	assert_not_null(overworld)
	assert_false(is_instance_valid(view) and view.is_inside_tree(), "dungeon left the tree")
	assert_eq(game.location, GameState.Location.OVERWORLD)
	assert_null(game.dungeon)
	assert_eq(game.overworld.get_party_tile(), entrance_tile, "party is back on the entrance")
	assert_eq(game.overworld.stamina, stamina, "no stamina spent")
	assert_same(overworld.state, game.overworld)
	assert_eq(OverworldView.world_to_tile(overworld.get_node("Party").position), entrance_tile, "marker on the entrance")
	assert_eq(overworld.hud.message_label.text, "Left Old Crypt")


func test_enter_and_leave_twice() -> void:
	var got := await _walk_into_dungeon()
	var view: DungeonView = got[2]
	view.player.scripted_move = Vector2(0.0, -1.0)
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 4.0, "overworld opens")
	# Step off the entrance and back on.
	var world := GameManager.game.overworld
	var tile: Vector2i = got[1]
	var overworld := SceneRouter.current as OverworldView
	var off := Vector2i(-1, -1)
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if world.is_passable(tile + step) and world.get_object_at(tile + step) == -1:
			off = tile + step
			break
	overworld.mouse_input.click_tile(off)
	overworld.mouse_input.click_tile(off)
	assert_eq(world.get_party_tile(), off)
	await wait_seconds(0.4)
	overworld.mouse_input.click_tile(tile)
	overworld.mouse_input.click_tile(tile)
	await wait_until(func() -> bool: return StoryMenu.encounter_panel.visible, 3.0, "its story opens again")
	StoryMenu.encounter_panel.step_in_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "dungeon opens again")
	var again := SceneRouter.current as DungeonView
	await wait_physics_frames(2)
	assert_eq(again.get_player_cell(), again.layout.start_cell, "a new visit starts at the start")


func test_dungeon_scene_opened_alone_enters_the_first_dungeon() -> void:
	var view := (load(DUNGEON_SCENE) as PackedScene).instantiate() as DungeonView
	view.get_node("Player").capture_mouse = false
	add_child_autofree(view)
	await wait_physics_frames(2)
	assert_not_null(GameManager.game, "a game was started")
	assert_eq(GameManager.game.location, GameState.Location.DUNGEON)
	assert_same(view.state, GameManager.game.dungeon)
	assert_eq(view.layout.id, &"dungeon_01")
	assert_eq(view.get_player_cell(), view.layout.start_cell)
