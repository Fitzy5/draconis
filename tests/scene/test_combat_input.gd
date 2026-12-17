extends GutTest
## Scene test for M4-T3: loads combat.tscn headless with a fixed battle and drives the active hero with
## the mouse (real InputEventMouseButton events at the screen position of a tile or unit, sent through the
## viewport) and keys, then checks CombatState and the overlays.
##
## Overworld arena 10 x 8. Knight (unit 1, MOV 3, reach 1) at (2, 3), Mage (unit 2) at (0, 6),
## Goblin (unit 3) at (3, 3) next to the Knight, Wolf (unit 4) far away at (8, 6). Wall at (2, 2).
## Enemy auto-play is off unless a test turns it on, so the test decides whose turn it is.

const KNIGHT := 1
const MAGE := 2
const GOBLIN := 3
const WOLF := 4
const WALL := Vector2i(2, 2)
const PLACES: Dictionary[int, Vector2i] = {
	KNIGHT: Vector2i(2, 3), MAGE: Vector2i(0, 6), GOBLIN: Vector2i(3, 3), WOLF: Vector2i(8, 6),
}
const MOVE_GOAL := Vector2i(2, 5) ## Reachable for the Knight, with no unit in front of it on screen.
const SCREEN_SIZE := Vector2i(1280, 720)

var _content: Content
var _state: CombatState
var _view: CombatView


func before_each() -> void:
	_content = Content.load_default()
	assert_true(_content.is_valid(), "content loads: %s" % [_content.errors])
	assert_eq(_content.heroes.get_by_id(&"knight").stats.mov, 3, "Knight MOV 3")
	assert_eq(_content.heroes.get_by_id(&"knight").stats.attack_range, 1, "Knight reach 1")
	_state = _make_state()
	_view = _make_view(_state, false)


func _make_state() -> CombatState:
	var config := CombatState.Setup.new()
	config.arena = Ids.ARENA_OVERWORLD
	config.heroes.append(UnitState.from_data(KNIGHT, _content.heroes.get_by_id(&"knight"), Ids.SIDE_HERO))
	config.heroes.append(UnitState.from_data(MAGE, _content.heroes.get_by_id(&"mage"), Ids.SIDE_HERO))
	config.enemies.append(_content.enemies.get_by_id(&"goblin") as EnemyData)
	config.enemies.append(_content.enemies.get_by_id(&"wolf") as EnemyData)
	config.blocked_tiles = [WALL]
	config.rng = Rng.new()
	config.rng.set_seed(7)
	config.rules = _content.rules
	var state := CombatState.new()
	assert_true(state.setup(config), "setup succeeds")
	for unit_id: int in PLACES:
		state.units[unit_id].grid_pos = PLACES[unit_id]
	assert_true(state.start().ok, "battle starts")
	return state


## The scene runs inside a 1280 x 720 SubViewport: the headless window is tiny, and a real-size screen
## makes the clicks land where a player would click.
func _make_view(state: CombatState, animate: bool) -> CombatView:
	var screen := SubViewport.new()
	screen.size = SCREEN_SIZE
	add_child_autofree(screen)
	var view: CombatView = (load("res://src/scenes/combat/combat.tscn") as PackedScene).instantiate()
	view.state = state
	view.animate = animate
	view.auto_play_enemies = false
	screen.add_child(view)
	return view


## Ends turns with WAIT (straight on the state) until `unit_id` is active, then redraws the overlays.
func _turn_of(view: CombatView, unit_id: int) -> void:
	var state := view.state
	for i in 20:
		if state.active_unit_id == unit_id:
			break
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok)
	assert_eq(state.active_unit_id, unit_id, "unit %d gets a turn" % unit_id)
	view.mouse_input.refresh()


## Left click (press and release) at a screen position, sent through the scene's viewport like a real click.
func _click_at(view: CombatView, screen_position: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = screen_position
		event.global_position = screen_position
		view.get_viewport().push_input(event)


func _tile_on_screen(view: CombatView, tile: Vector2i) -> Vector2:
	return view.camera.unproject_position(GridView.tile_to_world(tile))


## Middle of a unit's capsule on screen.
func _unit_on_screen(view: CombatView, unit_id: int) -> Vector2:
	var body := view.grid_view.unit_nodes[unit_id].get_node("Body") as Node3D
	return view.camera.unproject_position(body.global_position)


func _press_key(view: CombatView, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	view.get_viewport().push_input(event)


## Everything a click could change.
func _snapshot(state: CombatState) -> Dictionary:
	var units := {}
	for unit_id: int in state.units:
		var unit: UnitState = state.units[unit_id]
		units[unit_id] = [unit.grid_pos, unit.current_hp, unit.is_down]
	return {"units": units, "active": state.active_unit_id, "moved": state.active_has_moved,
		"phase": state.phase, "events": state.event_log.size()}


func _highlight_names(view: CombatView, prefix: String) -> Array[String]:
	var names: Array[String] = []
	for child in view.get_node("GridView/Highlights").get_children():
		if String(child.name).begins_with(prefix):
			names.append(String(child.name))
	names.sort()
	return names


func test_active_hero_reachable_tiles_and_attackable_enemies_are_highlighted():
	_turn_of(_view, KNIGHT)
	var reachable := _state.get_reachable_tiles(KNIGHT)
	assert_true(reachable.has(MOVE_GOAL), "the move goal is reachable")
	var expected: Array[String] = []
	for tile: Vector2i in reachable:
		expected.append("Reach_%d_%d" % [tile.x, tile.y])
	expected.sort()
	assert_eq(_highlight_names(_view, "Reach_"), expected, "one blue tile per reachable tile")
	assert_eq(_highlight_names(_view, "Target_"), ["Target_3_3"], "only the adjacent Goblin is attackable")
	var active := _view.get_node("GridView/Highlights/Active") as Node3D
	assert_eq(GridView.world_to_tile(active.position), PLACES[KNIGHT], "active marker under the Knight")
	var reach_node := _view.get_node("GridView/Highlights/Reach_%d_%d" % [MOVE_GOAL.x, MOVE_GOAL.y]) as MeshInstance3D
	assert_eq((reach_node.material_override as StandardMaterial3D).albedo_color, GridView.REACHABLE_COLOR)
	var target_node := _view.get_node("GridView/Highlights/Target_3_3") as MeshInstance3D
	assert_eq((target_node.material_override as StandardMaterial3D).albedo_color, GridView.ATTACKABLE_COLOR)


func test_click_on_a_reachable_tile_moves_the_hero_in_the_state():
	_turn_of(_view, KNIGHT)
	var screen := _tile_on_screen(_view, MOVE_GOAL)
	assert_eq(_view.pick_tile(screen), MOVE_GOAL, "the click lands on the goal tile")
	var log_size := _state.event_log.size()
	_click_at(_view, screen)
	assert_eq(_state.units[KNIGHT].grid_pos, MOVE_GOAL, "Knight moved in CombatState")
	assert_true(_state.active_has_moved)
	assert_eq(_state.active_unit_id, KNIGHT, "a move does not end the turn")
	var moved := _state.event_log[log_size]
	assert_eq(moved["type"], CombatState.EVENT_MOVED)
	assert_eq(moved["path"], [Vector2i(2, 3), Vector2i(2, 4), Vector2i(2, 5)])
	assert_eq(GridView.world_to_tile(_view.grid_view.unit_nodes[KNIGHT].position), MOVE_GOAL, "node on the goal")
	assert_eq(_highlight_names(_view, "Reach_"), [], "nothing left to reach after the move")
	assert_eq(_highlight_names(_view, "Target_"), [], "no enemy next to the new tile")


func test_hovering_a_reachable_tile_previews_the_path():
	_turn_of(_view, KNIGHT)
	_view.mouse_input.hover_tile(MOVE_GOAL)
	assert_eq(_highlight_names(_view, "Path_"), ["Path_1", "Path_2"], "a marker per step after the start")
	var step := _view.get_node("GridView/Highlights/Path_1") as Node3D
	assert_eq(GridView.world_to_tile(step.position), Vector2i(2, 4))
	_view.mouse_input.hover_tile(Vector2i(9, 0))
	assert_eq(_highlight_names(_view, "Path_"), [], "no preview out of reach")
	assert_eq(_state.units[KNIGHT].grid_pos, PLACES[KNIGHT], "hovering moves nothing")


func test_move_is_animated_along_the_path_and_clicks_wait_for_it():
	var state := _make_state()
	var view := _make_view(state, true)
	_turn_of(view, KNIGHT)
	var log_size := state.event_log.size()
	_click_at(view, _tile_on_screen(view, MOVE_GOAL))
	assert_eq(state.units[KNIGHT].grid_pos, MOVE_GOAL, "the state moves at once")
	assert_true(view.grid_view.is_animating(), "the Knight is walking")
	assert_true(view.is_busy())
	assert_eq(GridView.world_to_tile(view.grid_view.unit_visual_position(KNIGHT)), PLACES[KNIGHT],
		"the walk starts on the old tile")
	var before := _snapshot(state)
	assert_false(view.mouse_input.click_tile(Vector2i(3, 5)), "clicks are ignored while walking")
	assert_eq(_snapshot(state), before)
	var seen: Array[Vector2i] = [PLACES[KNIGHT]]
	var done := func() -> bool:
		var tile := GridView.world_to_tile(view.grid_view.unit_visual_position(KNIGHT))
		if seen[-1] != tile:
			seen.append(tile)
		return not view.grid_view.is_animating()
	await wait_until(done, 3.0, "walk ends")
	assert_eq(seen, state.event_log[log_size]["path"], "the walk passes every tile of the path in order")
	assert_eq(view.grid_view.unit_visual_position(KNIGHT), GridView.tile_to_world(MOVE_GOAL), "ends on the goal")
	assert_false(view.is_busy())


func test_click_on_an_attackable_enemy_attacks_shows_a_floating_number_and_ends_the_turn():
	_turn_of(_view, KNIGHT)
	var goblin_hp := _state.units[GOBLIN].current_hp
	var screen := _unit_on_screen(_view, GOBLIN)
	assert_eq(_view.pick_tile(screen), PLACES[GOBLIN], "the click on the capsule picks the Goblin")
	var log_size := _state.event_log.size()
	_click_at(_view, screen)
	var attacked := _state.event_log[log_size]
	assert_eq(attacked["type"], CombatState.EVENT_ATTACKED, "the click attacked")
	assert_eq(attacked["unit_id"], KNIGHT)
	assert_eq(attacked["target_id"], GOBLIN)
	assert_ne(_state.active_unit_id, KNIGHT, "an attack ends the turn")
	var floats := _view.get_node("GridView/Effects").get_children()
	assert_eq(floats.size(), 1, "one floating number")
	var label := floats[0] as Label3D
	if attacked["hit"]:
		var lost := goblin_hp - _state.units[GOBLIN].current_hp
		assert_gt(lost, 0, "the hit cost HP")
		assert_eq(label.text, str(lost) + ("!" if attacked["crit"] else ""), "the number is the HP lost")
		assert_eq(label.modulate, GridView.DAMAGE_COLOR)
	else:
		assert_eq(label.text, "Miss")
	assert_eq(GridView.world_to_tile(label.position), PLACES[GOBLIN], "over the Goblin")


func test_illegal_clicks_do_nothing():
	_turn_of(_view, KNIGHT)
	var before := _snapshot(_state)
	var clicks: Array[Vector2i] = [
		Vector2i(9, 0), # empty, out of MOV
		PLACES[WOLF], # enemy out of reach
		WALL,
		PLACES[MAGE], # an ally
		PLACES[KNIGHT], # itself
	]
	for tile in clicks:
		assert_false(_view.mouse_input.click_tile(tile), "click on %s is refused" % tile)
		assert_eq(_snapshot(_state), before, "click on %s changed nothing" % tile)
	_click_at(_view, Vector2(2.0, 2.0)) # the sky / off the grid
	assert_eq(_snapshot(_state), before, "click on nothing changed nothing")


func test_clicks_on_an_enemy_turn_and_after_the_battle_do_nothing():
	_turn_of(_view, GOBLIN)
	var before := _snapshot(_state)
	assert_null(_view.mouse_input.active_hero(), "no hero takes orders on the Goblin's turn")
	for tile: Vector2i in [Vector2i(3, 4), PLACES[KNIGHT], Vector2i(4, 3)]:
		assert_false(_view.mouse_input.click_tile(tile))
	_press_key(_view, KEY_SPACE)
	assert_eq(_snapshot(_state), before, "nothing changed on the enemy's turn")
	assert_eq(_highlight_names(_view, "Reach_"), [], "no blue tiles on an enemy turn")
	var active := _view.get_node("GridView/Highlights/Active") as Node3D
	assert_eq(GridView.world_to_tile(active.position), PLACES[GOBLIN], "the acting enemy is marked")

	# Shorten the battle: the Wolf is down and the Goblin has 1 HP left; the Knight clicks it until a hit.
	_state.units[WOLF].take_damage(999)
	_state.units[GOBLIN].take_damage(_state.units[GOBLIN].current_hp - 1)
	for i in 20:
		if _state.is_over():
			break
		_turn_of(_view, KNIGHT)
		_click_at(_view, _unit_on_screen(_view, GOBLIN))
	assert_true(_state.is_over(), "victory")
	assert_eq(_state.phase, CombatState.Phase.VICTORY)
	var after := _snapshot(_state)
	assert_false(_view.mouse_input.click_tile(Vector2i(1, 3)))
	assert_eq(_snapshot(_state), after, "nothing changes once the battle is over")
	assert_eq(_view.get_node("GridView/Highlights").get_child_count(), 0, "overlays cleared")
	assert_eq(_view.hint_label.text, "Victory!")


func test_space_waits_and_f_defends():
	_turn_of(_view, KNIGHT)
	_press_key(_view, KEY_F)
	assert_ne(_state.active_unit_id, KNIGHT, "F ended the Knight's turn")
	assert_true(_state.units[KNIGHT].statuses.has_effect(StatusEffects.DEFEND), "the Knight defends")
	_turn_of(_view, MAGE)
	var log_size := _state.event_log.size()
	_press_key(_view, KEY_SPACE)
	assert_eq(_state.event_log[log_size], {"type": CombatState.EVENT_WAITED, "unit_id": MAGE}, "Space waited")


func test_enemy_turns_play_by_themselves_until_a_hero_can_act():
	_view.auto_play_enemies = true
	_turn_of(_view, GOBLIN)
	var log_size := _state.event_log.size()
	_view.advance()
	var active := _state.get_active_unit()
	assert_not_null(active)
	assert_true(active.is_hero(), "stopped on a hero's turn")
	assert_false(_view.is_busy())
	var enemy_turns_ended := 0
	for i in range(log_size, _state.event_log.size()):
		var event := _state.event_log[i]
		if event["type"] == CombatState.EVENT_TURN_ENDED:
			assert_false(_state.units[event["unit_id"]].is_hero(), "only enemies acted")
			enemy_turns_ended += 1
	assert_gt(enemy_turns_ended, 0, "the Goblin took its turn")
	assert_gt(_highlight_names(_view, "Reach_").size() + _highlight_names(_view, "Target_").size(), 0,
		"the hero's options are drawn")
