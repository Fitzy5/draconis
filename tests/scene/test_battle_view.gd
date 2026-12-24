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


func test_overworld_grid_is_16_by_13_with_double_size_tiles() -> void:
	_open()
	assert_eq(_view.grid_view.tile_nodes.size(), 16 * 13)
	assert_eq(TILE, 2.0, "twice the v1 tile")
	assert_almost_eq(BattleGridView.TILE_SIZE, GridView.TILE_SIZE * 2.0, 0.0001)
	var a := _view.grid_view.tile_nodes[Vector2i(0, 0)].position
	var b := _view.grid_view.tile_nodes[Vector2i(1, 0)].position
	assert_almost_eq(b.x - a.x, TILE, 0.0001)
	assert_eq(_view.camera_rig.bounds, Rect2(0, 0, 32, 26), "camera framed on the whole grid")


func test_dungeon_grid_is_10_by_8() -> void:
	_open(Ids.ARENA_DUNGEON)
	assert_eq(_view.grid_view.tile_nodes.size(), 10 * 8)


func test_every_unit_node_matches_its_footprint() -> void:
	_open()
	var sizes: Dictionary[int, bool] = {}
	assert_eq(_view.grid_view.unit_nodes.size(), _state.stacks.size())
	for stack: StackState in _state.stacks.values():
		var size := stack.type.size
		sizes[size] = true
		var node := _node(stack)
		assert_eq(node.position, Vector3((stack.anchor.x + size * 0.5) * TILE, 0.0, (stack.anchor.y + size * 0.5) * TILE),
			"%s stands on the centre of its footprint" % stack.type.id)
		var capsule := (node.get_node("Visual/Body") as MeshInstance3D).mesh as CapsuleMesh
		assert_almost_eq(capsule.radius * 2.0, 0.6 * size * TILE, 0.0001, "%s is 60%% of its footprint" % stack.type.id)
		var plate := (node.get_node("Visual/Base") as MeshInstance3D).mesh as BoxMesh
		assert_between(plate.size.x, 0.85 * size * TILE, size * TILE)
	assert_eq(sizes.size(), 3, "the preview battle shows 1x1, 2x2 and 3x3 units")


func test_every_creature_stack_has_a_count_badge() -> void:
	_open()
	for stack: StackState in _state.stacks.values():
		var badge := _node(stack).get_node_or_null("Visual/Badge") as Label3D
		if stack.type.kind == Ids.UNIT_KIND_CREATURE:
			assert_not_null(badge, "%s has a badge" % stack.type.id)
			assert_eq(badge.text, str(stack.count))
		else:
			assert_null(badge, "%s is a single hero, no count" % stack.type.id)


func test_badge_follows_losses_and_dead_units_are_hidden() -> void:
	_open()
	var swords := _find(&"swordsman")
	var goblins := _find(&"goblin", Ids.SIDE_ENEMY)
	_pass_to(swords)
	# Put the goblins next to the swordsmen so a melee attack is legal.
	goblins.anchor = swords.anchor + Vector2i(1, 0)
	_view.grid_view.sync_units()
	var before := goblins.count
	assert_true(_view.battle_input.click_unit(goblins.unit_id))
	assert_lt(goblins.count, before, "the attack killed some goblins")
	assert_eq((_node(goblins).get_node("Visual/Badge") as Label3D).text, str(goblins.count))
	goblins.take_damage(goblins.get_total_hp())
	_view.grid_view.sync_units()
	assert_false(_node(goblins).visible)


func test_anchor_for_point_picks_the_footprint_centred_nearest_the_click() -> void:
	var anchors: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	# Tile (1, 1) is under all four 2x2 footprints; the click decides.
	assert_eq(BattleGridView.anchor_for_point(Vector3(2.2, 0, 2.2), anchors, 2), Vector2i(0, 0))
	assert_eq(BattleGridView.anchor_for_point(Vector3(3.8, 0, 3.8), anchors, 2), Vector2i(1, 1))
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
	assert_almost_eq((preview.mesh as BoxMesh).size.x, 0.9 * 2 * TILE, 0.0001)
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
	assert_string_contains((view.get_node("Hud/Turn") as Label).text, "turn:")


func test_a_wolf_stack_that_splits_shows_a_second_unit() -> void:
	_open()
	var wolves := _find(&"wolf", Ids.SIDE_ENEMY)
	var bow := _find(&"bowman")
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
