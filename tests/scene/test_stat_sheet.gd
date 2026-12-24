extends GutTest
## Scene test: HP over every unit in battle.tscn, and the stat sheet on Alt + right click.

var _content: Content
var _view: BattleView
var _state: BattleState
var _old_size: Vector2i


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_old_size = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	FloatingPanel.forget_places()
	_state = BattleView.make_demo_state(Ids.ARENA_OVERWORLD, BattleView.DEMO_SEED, _content)
	assert_true(_state.start().ok)
	_view = (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate()
	_view.animate = false
	_view.state = _state
	add_child_autofree(_view)
	await wait_process_frames(2)


func after_each() -> void:
	get_tree().root.size = _old_size


func _find(unit_id: StringName) -> StackState:
	for stack: StackState in _state.stacks.values():
		if stack.type.id == unit_id:
			return stack
	return null


func _hp_label(stack: StackState) -> Label3D:
	return _view.grid_view.unit_nodes[stack.unit_id].get_node("Visual/HP") as Label3D


## A right click on the unit's body, with or without Alt, as the input system would deliver it.
func _right_click(stack: StackState, alt: bool) -> void:
	var body := _view.grid_view.unit_nodes[stack.unit_id].get_node("Visual/Body") as Node3D
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.alt_pressed = alt
	click.position = _view.camera.unproject_position(body.global_position)
	_view.battle_input._unhandled_input(click)


func test_every_unit_shows_its_hp() -> void:
	for stack: StackState in _state.stacks.values():
		assert_eq(_hp_label(stack).text, "%d/%d HP" % [stack.top_hp, stack.type.hp], str(stack.type.id))


func test_hp_follows_damage() -> void:
	var goblins := _find(&"goblin")
	goblins.take_damage(2)
	_view.grid_view.sync_units()
	assert_eq(_hp_label(goblins).text, "%d/%d HP" % [goblins.type.hp - 2, goblins.type.hp])
	assert_eq(_hp_label(goblins).modulate, BattleGridView.HURT_COLOR)


func test_alt_right_click_opens_the_sheet_of_any_unit() -> void:
	for unit_id: StringName in [&"commander", &"knight", &"swordsman", &"dragon"]:
		var stack := _find(unit_id)
		_right_click(stack, true)
		assert_true(_view.stat_sheet.visible, str(unit_id))
		assert_eq(_view.stat_sheet.unit_id, stack.unit_id, str(unit_id))
		assert_eq(_view.stat_sheet.title, stack.type.display_name)


func test_right_click_without_alt_opens_nothing() -> void:
	_right_click(_find(&"swordsman"), false)
	assert_false(_view.stat_sheet.visible)


func test_alt_right_click_keeps_a_card_aim() -> void:
	watch_signals(_view.battle_input)
	_view.battle_input.picking = true
	_right_click(_find(&"goblin"), true)
	assert_true(_view.stat_sheet.visible)
	assert_signal_not_emitted(_view.battle_input, "pick_cancelled")
	assert_true(_view.battle_input.picking)


func test_the_open_sheet_follows_the_battle() -> void:
	var active := _state.get_active_stack()
	_view.open_stat_sheet(active.unit_id)
	assert_eq(_view.stat_sheet.effects_box.get_child(0).text, StatSheet.NO_EFFECTS)
	assert_true(_view.battle_input.end_turn_with(CombatAction.DEFEND))
	await wait_process_frames(2)
	assert_string_contains(_view.stat_sheet.effects_box.get_child(0).text, "Defend")


func test_escape_closes_the_sheet() -> void:
	_view.open_stat_sheet(_find(&"knight").unit_id)
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	(_view.get_node("Hud/Panels") as PanelLayer)._unhandled_input(key)
	assert_false(_view.stat_sheet.visible)
