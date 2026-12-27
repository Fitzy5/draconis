extends GutTest
## Scene test for M11-T2: deployment.tscn lets the player drag stacks from the army panel into the zone,
## refuses illegal drops, and Fight starts a BattleState with that layout.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const BigArmy := preload("res://tests/fixtures/big_army.gd")
var _content: Content
var _game: GameState
var _viewport: SubViewport
var _view: DeploymentView
var _group: int


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	FloatingPanel.forget_places()
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), 7)
	AllChampions.add_to(_game, _content)
	BigArmy.add_to(_game, _content)
	_group = _game.overworld.get_object_at(DeploymentView.DEMO_GROUP_TILE)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	_viewport.handle_input_locally = true
	add_child_autofree(_viewport)
	_view = (load("res://src/scenes/combat/deployment.tscn") as PackedScene).instantiate()
	_view.open(_game, _group, EnemyArmy.ids_from(_game.overworld.objects[_group]), _content)
	_viewport.add_child(_view)
	await wait_physics_frames(2)


func _unit(type_id: StringName) -> StackState:
	var stack := _game.army.find_stack(type_id)
	return stack if stack != null else _game.army.get_champion(type_id)


## The screen point over the middle of a size x size footprint.
func _screen(anchor: Vector2i, size: int = 1) -> Vector2:
	return _view.camera.unproject_position(BattleGridView.footprint_center(anchor, size))


func _card_point(type_id: StringName) -> Vector2:
	return _view.army_panel.cards[type_id].get_global_rect().get_center()


func _button(at: Vector2, pressed: bool, index := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	event.position = at
	event.global_position = at
	_viewport.push_input(event)


## A real press, move and release.
func _drag(from: Vector2, to: Vector2) -> void:
	_button(from, true)
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.global_position = to
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	_viewport.push_input(motion)
	_button(to, false)


func _find(battle: BattleState, type_id: StringName) -> StackState:
	for stack in battle.get_stacks_on_side(Ids.SIDE_HERO):
		if stack.type.id == type_id:
			return stack
	return null


func test_dragging_three_stacks_in_and_fighting_starts_that_battle() -> void:
	_drag(_card_point(&"swordsman"), _screen(Vector2i(2, 4)))
	_drag(_card_point(&"bowman"), _screen(Vector2i(0, 3)))
	_drag(_card_point(&"acolyte"), _screen(Vector2i(1, 9)))
	assert_eq(_view.deployment.get_deployed_count(), 3)
	assert_eq(_view.army_panel.summary_line.plain, "%s 3/5  %s 0/1" % [Glyph.STACK, Glyph.HERO])
	watch_signals(_view)
	_view.army_panel.fight_button.pressed.emit()
	assert_signal_emitted(_view, "battle_ready")
	var battle: BattleState = get_signal_parameters(_view, "battle_ready")[0]
	assert_eq(_find(battle, &"swordsman").anchor, Vector2i(2, 4))
	assert_eq(_find(battle, &"bowman").anchor, Vector2i(0, 3))
	assert_eq(_find(battle, &"acolyte").anchor, Vector2i(1, 9))
	assert_eq(_find(battle, &"swordsman").count, 30)
	assert_eq(battle.get_stacks_on_side(Ids.SIDE_HERO).size(), 4, "three stacks and the commander")
	assert_eq(battle.get_stacks_on_side(Ids.SIDE_ENEMY)[0].type.id, &"goblin_chief", "the commander of guard g1")
	assert_eq(battle.get_stacks_on_side(Ids.SIDE_ENEMY)[1].count, 24, "the skeletons of guard g1")
	assert_not_null(battle.get_active_stack(), "the battle is started")
	assert_true(_game.is_battle_pending())


func test_illegal_drops_are_refused_and_explained() -> void:
	var swords := _unit(&"swordsman")
	_drag(_card_point(&"swordsman"), _screen(Vector2i(5, 4)))
	assert_false(_view.deployment.is_deployed(swords), "outside the zone")
	assert_string_contains(_view.army_panel.message_label.text, "blue tiles")
	_drag(_card_point(&"swordsman"), _screen(Vector2i(2, 4)))
	_drag(_card_point(&"bowman"), _screen(Vector2i(2, 4)))
	assert_false(_view.deployment.is_deployed(_unit(&"bowman")), "on another unit")
	assert_string_contains(_view.army_panel.message_label.text, "in the way")
	_drag(_card_point(&"bowman"), _screen(_view.deployment.commander_anchor, 2))
	assert_false(_view.deployment.is_deployed(_unit(&"bowman")), "on the commander")
	_drag(_screen(Vector2i(2, 4)), _screen(Vector2i(9, 4)))
	assert_eq(_view.deployment.get_anchor(swords), Vector2i(2, 4), "a refused move leaves it in place")


func test_only_as_many_heroes_as_there_are_places() -> void:
	var ids: Array[StringName] = [&"swordsman", &"bowman", &"acolyte", &"knight"]
	for i in ids.size():
		assert_true(_view.place(_unit(ids[i]), Vector2i(2, i)))
	assert_false(_view.place(_unit(&"mage"), Vector2i(2, 8)))
	assert_string_contains(_view.army_panel.message_label.text, "Only 1 hero can")
	assert_true(_view.place(_unit(&"knight"), Vector2i(2, 9)), "a deployed unit can still move")


func test_units_move_and_come_back_off_the_field() -> void:
	var swords := _unit(&"swordsman")
	_drag(_card_point(&"swordsman"), _screen(Vector2i(2, 4)))
	_drag(_screen(Vector2i(2, 4)), _screen(Vector2i(1, 8)))
	assert_eq(_view.deployment.get_anchor(swords), Vector2i(1, 8), "moved on the field")
	_drag(_screen(Vector2i(1, 8)), _view.army_panel.get_global_rect().get_center())
	assert_false(_view.deployment.is_deployed(swords), "dropped back on the panel")
	_drag(_card_point(&"swordsman"), _screen(Vector2i(2, 4)))
	_button(_screen(Vector2i(2, 4)), true, MOUSE_BUTTON_RIGHT)
	assert_false(_view.deployment.is_deployed(swords), "right click takes it back")


func test_the_commander_can_be_moved_but_not_removed() -> void:
	var from := _view.deployment.commander_anchor
	_drag(_screen(from, 2), _screen(Vector2i(1, 1), 2))
	assert_eq(_view.deployment.commander_anchor, Vector2i(1, 1))
	_drag(_screen(Vector2i(1, 1), 2), _view.army_panel.get_global_rect().get_center())
	assert_eq(_view.deployment.commander_anchor, Vector2i(1, 1))


func test_fight_waits_for_a_unit_and_a_click_on_a_card_does_nothing() -> void:
	assert_true(_view.army_panel.fight_button.disabled)
	assert_null(_view.confirm())
	_button(_card_point(&"swordsman"), true)
	_button(_card_point(&"swordsman"), false)
	assert_eq(_view.deployment.get_deployed_count(), 0)
	assert_false(_view.ghost.visible)
	_view.place(_unit(&"swordsman"), Vector2i(2, 4))
	assert_false(_view.army_panel.fight_button.disabled)
	_view.army_panel.clear_button.pressed.emit()
	assert_eq(_view.deployment.get_deployed_count(), 0)


func test_the_whole_zone_is_clear_of_the_panel() -> void:
	var panel := _view.army_panel.get_global_rect()
	for y in _view.preview.grid.height:
		for x in _content.rules.deploy_columns:
			var point := _screen(Vector2i(x, y))
			assert_false(panel.has_point(point), "tile %d,%d is under the panel" % [x, y])
			assert_true(Rect2(0, 0, 1280, 720).has_point(point), "tile %d,%d is off screen" % [x, y])


func test_scene_opened_alone_shows_the_first_fight_in_both_arenas() -> void:
	for arena: StringName in [Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON]:
		var view: DeploymentView = (load("res://src/scenes/combat/deployment.tscn") as PackedScene).instantiate()
		view.demo_arena = arena
		add_child_autofree(view)
		assert_eq(view.deployment.arena, arena)
		assert_eq(view.deployment.get_stack_places(), _content.rules.get_deploy_slots(arena))
		assert_gt(view.deployment.enemies.size(), 0)
