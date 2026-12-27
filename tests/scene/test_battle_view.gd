extends GutTest
## Scene test for M11-T1: battle.tscn draws a v2 BattleState on the big grid, sizes every unit to its
## footprint, badges every creature stack with its count, and can be played with the mouse.

const TILE := BattleGridView.TILE

var _content: Content
var _view: BattleView
var _state: BattleState


func before_all() -> void:
	_content = Content.load_default()


func _open(arena: StringName = Ids.ARENA_OVERWORLD, host: Node = null) -> void:
	_state = BattleView.make_demo_state(arena, BattleView.DEMO_SEED, _content)
	assert_not_null(_state, "the preview battle sets up")
	assert_true(_state.start().ok)
	_view = (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate()
	_view.animate = false
	_view.state = _state
	if host == null:
		add_child_autofree(_view)
	else:
		host.add_child(_view)


func _find(unit_id: StringName, side: StringName = Ids.SIDE_HERO) -> StackState:
	for stack in _state.get_stacks_on_side(side):
		if stack.type.id == unit_id:
			return stack
	return null


## Defends until this unit is the one to act.
func _pass_to(stack: StackState) -> void:
	for i in 60:
		if _state.get_active_stack() == stack:
			return
		assert_true(_view.battle_input.end_turn_with(CombatAction.DEFEND))
	fail_test("%s never got a turn" % stack.type.id)


func _node(stack: StackState) -> Node3D:
	return _view.grid_view.unit_nodes[stack.unit_id]


func test_every_unit_node_matches_its_footprint() -> void:
	_open()
	var sizes: Dictionary[int, bool] = {}
	assert_eq(_view.grid_view.unit_nodes.size(), _state.stacks.size())
	for stack: StackState in _state.stacks.values():
		var size := stack.type.size
		sizes[size] = true
		var node := _node(stack)
		var middle := Vector3.ZERO
		var tiles := _state.grid.footprint_tiles(stack.anchor, size)
		for tile in tiles:
			middle += BattleGridView.tile_to_world(tile) / tiles.size()
		assert_almost_eq(node.position, middle, Vector3.ONE * 0.001,
			"%s stands on the centre of its footprint" % stack.type.id)
		var model := node.get_node("Visual/Body/Unit") as ModelLibrary.UnitModel
		assert_eq(model.get_meta("unit_id"), stack.type.id)
		assert_almost_eq(model.scale.x, BattleGridView.model_scale(size), 0.0001, "%s is scaled to its footprint" % stack.type.id)
		var plate := (node.get_node("Visual/Base") as MeshInstance3D).mesh.get_aabb()
		assert_between(plate.size.x, 0.85 * size * TILE, size * TILE)
	assert_eq(sizes.size(), 3, "the preview battle shows units of every size")


func test_anchor_for_point_picks_the_footprint_centred_nearest_the_click() -> void:
	var anchors: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	# Tile (1, 1) is under the footprints of (1, 0), (0, 1) and (1, 1); the click decides.
	var tile := BattleGridView.tile_to_world(Vector2i(1, 1))
	assert_eq(BattleGridView.anchor_for_point(tile + Vector3(0, 0, -0.8), anchors, 2), Vector2i(1, 0))
	assert_eq(BattleGridView.anchor_for_point(tile + Vector3(-0.7, 0, 0.3), anchors, 2), Vector2i(0, 1))
	assert_eq(BattleGridView.anchor_for_point(tile + Vector3(0.7, 0, 0.3), anchors, 2), Vector2i(1, 1))
	assert_eq(BattleGridView.anchor_for_point(Vector3(9.0, 0, 9.0), anchors, 2), Vector2i(-1, -1))
	assert_eq(BattleGridView.anchor_for_point(Vector3(1.0, 0, 1.0), anchors, 1), Vector2i(0, 0))


func test_clicking_the_ground_moves_a_big_unit_there() -> void:
	_open()
	var bear := _find(&"cave_bear")
	_pass_to(bear)
	var target := bear.anchor + Vector2i(2, 0)
	assert_true(_state.get_reachable_anchors(bear.unit_id).has(target))
	assert_true(_view.battle_input.click_point(BattleGridView.footprint_center(target, 2)))
	assert_eq(bear.anchor, target)
	assert_eq(_node(bear).position, BattleGridView.footprint_center(target, 2))


func test_hovering_previews_the_whole_footprint() -> void:
	_open()
	var bear := _find(&"cave_bear")
	_pass_to(bear)
	var target := bear.anchor + Vector2i(2, 0)
	_view.battle_input.hover_point(BattleGridView.footprint_center(target, 2))
	var preview := _view.grid_view.get_node("Highlights/Preview") as MeshInstance3D
	assert_between(preview.mesh.get_aabb().size.x, 1.8 * TILE, 2.0 * TILE)
	assert_almost_eq(preview.position.x, BattleGridView.footprint_center(target, 2).x, 0.0001)


func test_an_enemy_out_of_reach_is_refused() -> void:
	_open()
	var swords := _find(&"swordsman")
	_pass_to(swords)
	watch_signals(_view.battle_input)
	var events := _state.event_log.size()
	assert_false(_view.battle_input.click_unit(_find(&"dragon", Ids.SIDE_ENEMY).unit_id))
	assert_eq(_state.event_log.size(), events, "nothing happened")
	assert_signal_emitted_with_parameters(_view.battle_input, "message", ["Dragon is out of range"])


func test_real_mouse_click_moves_the_unit() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.handle_input_locally = true
	add_child_autofree(viewport)
	_open(Ids.ARENA_OVERWORLD, viewport)
	var swords := _find(&"swordsman")
	_pass_to(swords)
	await wait_physics_frames(2)
	var target := swords.anchor + Vector2i(2, 0)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = _view.camera.unproject_position(BattleGridView.tile_to_world(target))
	viewport.push_input(click)
	assert_eq(swords.anchor, target)


## In the battle for Veyra an enemy mage starts behind the hydra (found in the full playthrough, M19-T2).
func test_a_small_unit_hidden_behind_a_big_one_can_be_pointed_at() -> void:
	_open()
	var hydra := _find(&"hydra", Ids.SIDE_ENEMY)
	var goblin := _find(&"goblin", Ids.SIDE_ENEMY)
	hydra.anchor = Vector2i(11, 5)
	goblin.anchor = Vector2i(12, 4)
	_view.grid_view.build(_state)
	await wait_process_frames(2)
	var at := _view.camera.unproject_position(BattleGridView.footprint_center(goblin.anchor, 1))
	var in_front := _view.grid_view.unit_at_ray(_view.camera.project_ray_origin(at), _view.camera.project_ray_normal(at))
	assert_eq(in_front, hydra.unit_id, "the hydra covers the goblin's tile")
	assert_eq(_view.battle_input.pointed_unit(at), goblin.unit_id)
	var on_hydra := _view.camera.unproject_position(BattleGridView.footprint_center(hydra.anchor, 3))
	assert_eq(_view.battle_input.pointed_unit(on_hydra), hydra.unit_id)


func test_walk_animation_ends_on_the_new_footprint() -> void:
	_open()
	_view.grid_view.animate = true
	var bear := _find(&"cave_bear")
	_pass_to(bear)
	assert_true(_view.battle_input.click_point(BattleGridView.footprint_center(bear.anchor + Vector2i(2, 0), 2)))
	var visual := _node(bear).get_node("Visual") as Node3D
	assert_true(_view.grid_view.is_animating())
	assert_null(_view.battle_input.ready_unit(), "orders wait for the walk")
	assert_ne(visual.position, Vector3.ZERO)
	await wait_for_signal(_view.grid_view.animations_finished, 3.0)
	assert_eq(visual.position, Vector3.ZERO)


func test_scene_opened_alone_shows_a_preview_battle() -> void:
	var view: BattleView = (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate()
	add_child_autofree(view)
	assert_not_null(view.state)
	assert_not_null(view.state.get_active_stack())
	assert_string_contains(view.turn_label.tooltip_text, "turn")


func test_a_wolf_stack_that_splits_shows_a_second_unit() -> void:
	_open()
	var wolves := _find(&"wolf", Ids.SIDE_ENEMY)
	var bow := _find(&"bowman")
	wolves.anchor = bow.anchor + Vector2i(6, 0)
	_view.grid_view.sync_units()
	_pass_to(bow)
	var before := _view.grid_view.unit_nodes.size()
	assert_true(_view.battle_input.click_unit(wolves.unit_id))
	assert_eq(_view.grid_view.unit_nodes.size(), before + 1)
	var half := _state.stacks[_state.stacks.size()]
	assert_eq([half.type.id, half.split_from], [&"wolf", wolves.unit_id])
	assert_eq(_node(half).position, BattleGridView.tile_to_world(half.anchor))
	assert_eq((_node(half).get_node("Visual/Badge") as Label3D).text, str(half.count))
	assert_eq((_node(wolves).get_node("Visual/Badge") as Label3D).text, str(wolves.count))
	assert_eq(_view.grid_view.unit_at_ray(_node(half).position + Vector3(0, 20, 0), Vector3.DOWN), half.unit_id,
		"it can be clicked")
	_view.grid_view.add_unit(half.unit_id)
	assert_push_error("already on the grid")


func test_losses_count_a_split_stack_once() -> void:
	_open()
	var swords := _find(&"swordsman")
	swords.type = swords.type.duplicate()
	swords.type.traits = [Ids.TRAIT_SPLIT] as Array[StringName]
	_state.deal_damage(swords, swords.type.hp * 4)
	_state.deal_damage(swords, swords.type.hp * 6)
	var losses := _view.get_losses().losses
	assert_eq([swords.count, _state.stacks[_state.stacks.size()].count], [7, 13], "24 - 4 = 20 -> 13 and 13")
	assert_eq(losses[swords.unit_id], 4, "20 of the 24 are left")
	assert_false(losses.has(_state.stacks.size()))
