extends GutTest
## Scene test for M11-T3: the turn order bar of battle.tscn and its card previews.

const COMMANDER := BattleState.COMMANDER_UNIT_ID
const TURNS := TimelineBar.TURNS

var _content: Content
var _view: BattleView
var _state: BattleState
var _bar: TimelineBar
var _cards: BattleHand


func before_all() -> void:
	_content = Content.load_default()
	_content.rules = _content.rules.duplicate()
	_content.rules.commander_start_hand_size = 5 # the demo's first 5 cards, Haste and Forced March among them


func _open(animate := false) -> void:
	_state = BattleView.make_demo_state(Ids.ARENA_OVERWORLD, BattleView.DEMO_SEED, _content, true)
	assert_true(_state.start().ok)
	_view = (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate()
	_view.animate = animate
	_view.state = _state
	add_child_autofree(_view)
	_bar = _view.timeline_bar
	_cards = _view.battle_hand


## Defends until it is the commander's turn.
func _pass_to_commander() -> void:
	for i in 60:
		if _state.active_unit_id == COMMANDER:
			await wait_process_frames(2)
			return
		assert_true(_view.battle_input.end_turn_with(CombatAction.DEFEND))
	fail_test("the commander never got a turn")


func _card(card_id: StringName) -> int:
	for instance_id in _state.deck.hand:
		if _state.deck.get_card(instance_id).id == card_id:
			return instance_id
	fail_test("%s is not in hand" % card_id)
	return -1


## An ally (not the commander) whose turns Haste would move, so the test cannot pass by nothing changing.
func _ally_haste_moves(haste: int) -> int:
	for stack in _state.get_stacks_on_side(Ids.SIDE_HERO):
		if stack.unit_id != COMMANDER \
				and BattleCards.preview_timeline(_state, haste, stack.unit_id, TURNS) != _state.preview_turns(TURNS):
			return stack.unit_id
	fail_test("Haste moves nobody")
	return -1


func test_bar_shows_the_next_12_turns_with_portraits_counts_and_side_frames() -> void:
	_open()
	var order := _state.preview_turns(TURNS)
	assert_eq(order.size(), 12)
	assert_eq(_bar.get_shown_ids(), order)
	for index in order.size():
		var stack: StackState = _state.stacks[order[index]]
		var chip := _bar.get_chip(index)
		assert_eq((chip.get_node("Frame/Portrait") as TextureRect).texture, Portraits.load_for(stack.type.portrait))
		var badge := chip.get_node("Frame/Badge") as Label
		assert_eq(badge.visible, stack.type.kind == Ids.UNIT_KIND_CREATURE)
		if badge.visible:
			assert_eq(badge.text, str(stack.count))
		assert_eq((chip.get_node("Frame") as Control).theme_type_variation,
			&"TurnHero" if stack.side == Ids.SIDE_HERO else &"TurnEnemy")
	assert_eq(_bar.get_mark(0), "now")


func test_bar_follows_the_turns() -> void:
	_open()
	for i in 15:
		assert_true(_view.battle_input.end_turn_with(CombatAction.DEFEND if i % 3 else CombatAction.WAIT))
		await wait_process_frames(2)
		assert_eq(_bar.get_shown_ids(), _state.preview_turns(TURNS))


func test_playing_haste_reorders_the_bar_like_the_timeline() -> void:
	_open(true)
	await _pass_to_commander()
	await wait_seconds(0.5)
	var haste := _card(&"haste")
	var target := _ally_haste_moves(haste)
	var before := _bar.get_shown_ids()
	_cards.press_card(haste)
	_cards.pick_unit(target)
	await wait_process_frames(1)
	assert_false(_state.deck.hand.has(haste), "the card was played")
	assert_ne(_bar.get_shown_ids(), before)
	assert_eq(_bar.get_shown_ids(), _state.timeline.preview_turns(TURNS, _state.rules))
	assert_true(_bar.is_animating(), "chips slide to the new order")
	await wait_seconds(0.5)
	assert_false(_bar.is_animating())
	for index in TURNS:
		assert_almost_eq(_bar.get_chip(index).position.x, index * (TimelineBar.CHIP.x + TimelineBar.GAP), 0.5)


func test_aiming_haste_previews_the_new_order_without_playing_it() -> void:
	_open()
	await _pass_to_commander()
	var haste := _card(&"haste")
	var target := _ally_haste_moves(haste)
	var current := _state.preview_turns(TURNS)
	var events := _state.event_log.size()
	_cards.press_card(haste)
	assert_eq(_cards.selected, haste)
	_bar.unit_hovered.emit(target)
	var shown := _bar.get_shown_ids()
	assert_eq(shown, BattleCards.preview_timeline(_state, haste, target, TURNS))
	var sooner := 0
	for index in shown.size():
		if _bar.get_mark(index) == "«":
			assert_eq(shown[index], target, "only the hasted unit is marked")
			sooner += 1
	assert_gt(sooner, 0, "the hasted unit has an arrow")
	_bar.unit_hovered.emit(TimelineBar.NO_UNIT)
	assert_eq(_bar.get_shown_ids(), current)
	_cards.cancel()
	assert_false(_view.battle_input.picking)
	assert_eq(_state.event_log.size(), events, "nothing was played")


func test_hovering_a_card_for_a_whole_side_previews_it() -> void:
	_open()
	await _pass_to_commander()
	var march := _card(&"forced_march")
	var current := _state.preview_turns(TURNS)
	_cards.get_card_button(march).mouse_entered.emit()
	assert_true(_bar.is_previewing())
	assert_eq(_bar.get_shown_ids(), BattleCards.preview_timeline(_state, march, BattleCards.NO_TARGET, TURNS))
	_cards.get_card_button(march).mouse_exited.emit()
	assert_eq(_bar.get_shown_ids(), current)


func test_cards_are_disabled_outside_the_commanders_turn() -> void:
	_open()
	await _pass_to_commander()
	assert_false(_cards.get_card_button(_card(&"haste")).disabled)
	# Waiting keeps the hand, but it is somebody else's turn.
	assert_true(_view.battle_input.end_turn_with(CombatAction.WAIT))
	await wait_process_frames(2)
	assert_ne(_state.active_unit_id, COMMANDER)
	assert_true(_cards.visible)
	assert_true(_cards.get_card_button(_card(&"haste")).disabled)
	assert_string_contains(_cards.get_card_button(_card(&"haste")).tooltip_text, "only on the commander's turn")


func test_real_mouse_aims_and_plays_a_card_on_the_field() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.handle_input_locally = true
	add_child_autofree(viewport)
	_state = BattleView.make_demo_state(Ids.ARENA_OVERWORLD, BattleView.DEMO_SEED, _content, true)
	assert_true(_state.start().ok)
	_view = (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate()
	_view.animate = false
	_view.state = _state
	viewport.add_child(_view)
	_bar = _view.timeline_bar
	_cards = _view.battle_hand
	await _pass_to_commander()
	var haste := _card(&"haste")
	var target: StackState = _state.stacks[_ally_haste_moves(haste)]
	await wait_physics_frames(2)
	_cards.get_card_button(haste).pressed.emit()
	var at := _view.camera.unproject_position(
		BattleGridView.footprint_center(target.anchor, target.type.size) + Vector3(0.0, 0.5, 0.0))
	var motion := InputEventMouseMotion.new()
	motion.position = at
	viewport.push_input(motion)
	assert_true(_bar.is_previewing(), "pointing at the unit previews")
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	right.position = at
	viewport.push_input(right)
	assert_false(_bar.is_previewing())
	assert_eq(_cards.selected, -1)
	_cards.get_card_button(haste).pressed.emit()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = at
	viewport.push_input(click)
	assert_false(_state.deck.hand.has(haste), "the click played Haste")


func test_moved_marks() -> void:
	var a: Array[int] = [1, 2, 3, 4]
	assert_eq(TimelineBar.moved_marks(a, a), [0, 0, 0, 0] as Array[int])
	# 4 jumps ahead: only 4 is marked, not the two it passed.
	assert_eq(TimelineBar.moved_marks(a, [1, 4, 2, 3] as Array[int], [4] as Array[int]), [0, -1, 0, 0] as Array[int])
	# 2 is delayed to the end.
	assert_eq(TimelineBar.moved_marks(a, [1, 3, 4, 2] as Array[int], [2] as Array[int]), [0, 0, 0, 1] as Array[int])
	# A swap marks the target.
	assert_eq(TimelineBar.moved_marks(a, [1, 3, 2, 4] as Array[int], [3] as Array[int]), [0, -1, 0, 0] as Array[int])
	assert_eq(TimelineBar.moved_marks(a, [1, 3, 2, 4] as Array[int], [2] as Array[int]), [0, 0, 1, 0] as Array[int])
