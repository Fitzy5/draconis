extends GutTest
## Scene test for M11-T5: the Auto button on the deployment screen and in the battle HUD shows the odds, then
## the result with the losses of every unit. Clicks go through the viewport.

var _content: Content
var _viewport: SubViewport


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	FloatingPanel.forget_places()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	_viewport.handle_input_locally = true
	add_child_autofree(_viewport)


func _click(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		_viewport.push_input(event)
	await wait_physics_frames(2) # a panel that just opened or changed is laid out before the next click


func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	_viewport.push_input(event)


func _open_deployment(game: GameState) -> DeploymentView:
	var group := game.overworld.get_object_at(DeploymentView.DEMO_GROUP_TILE)
	var view := (load("res://src/scenes/combat/deployment.tscn") as PackedScene).instantiate() as DeploymentView
	view.open(game, group, EnemyArmy.ids_from(game.overworld.objects[group]), _content)
	_viewport.add_child(view)
	await wait_physics_frames(2)
	return view


func _new_game() -> GameState:
	return GameState.new_game(_content, GameState.default_hero_ids(_content),
		GameState.default_starter_cards(_content), 7)


func _open_battle() -> BattleView:
	var state := BattleView.make_demo_state(Ids.ARENA_OVERWORLD, BattleView.DEMO_SEED, _content, true)
	state.start()
	var view := (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate() as BattleView
	view.animate = false
	view.state = state
	_viewport.add_child(view)
	await wait_physics_frames(2)
	return view


## Every unit of the army has a line that agrees with what it has left.
func _assert_losses_shown(panel: AutoPanel, battle: BattleState, counts_before: Dictionary) -> void:
	for unit_id: int in counts_before:
		var unit := battle.stacks[unit_id]
		var text := panel.get_loss_text(unit_id)
		assert_ne(text, "", "%s has a line" % unit.type.display_name)
		var lost: int = counts_before[unit_id] - unit.count
		if unit.type.kind == Ids.UNIT_KIND_CREATURE:
			var expected := "lost %d of %d" % [lost, counts_before[unit_id]] if lost > 0 \
				else "no losses (%d)" % counts_before[unit_id]
			assert_eq(text, expected, unit.type.display_name)


func _counts(battle: BattleState) -> Dictionary:
	var counts := {}
	for unit in battle.get_stacks_on_side(Ids.SIDE_HERO):
		counts[unit.unit_id] = unit.count
	return counts


func test_deployment_auto_needs_a_deployed_unit_and_cancel_changes_nothing() -> void:
	var game := _new_game()
	var view: DeploymentView = await _open_deployment(game)
	assert_true(view.army_panel.auto_button.disabled, "nothing deployed yet")
	view.place(game.army.find_stack(&"swordsman"), Vector2i(2, 4))
	assert_false(view.army_panel.auto_button.disabled)
	var dice := game.rng.get_state()
	await _click(view.army_panel.auto_button)
	assert_true(view.auto_panel.visible)
	assert_string_starts_with(view.auto_panel.headline_label.text, "Chance to win: ")
	await _click(view.auto_panel.cancel_button)
	assert_false(view.auto_panel.visible)
	assert_false(game.is_battle_pending())
	assert_eq(game.rng.get_state(), dice, "looking at the odds rolls nothing")


func test_deployment_auto_shows_the_odds_then_the_losses() -> void:
	var game := _new_game()
	var view: DeploymentView = await _open_deployment(game)
	view.place(game.army.find_stack(&"swordsman"), Vector2i(2, 4))
	view.place(game.army.find_stack(&"bowman"), Vector2i(0, 3))
	await _click(view.army_panel.auto_button)
	var odds := view.auto_panel.headline_label.text.trim_prefix("Chance to win: ")
	watch_signals(view)
	await _click(view.auto_panel.ok_button)
	assert_signal_not_emitted(view, "battle_ready")
	assert_true(game.is_battle_pending(), "the result is for the game to apply")
	assert_true(view.auto_panel.visible)
	assert_has([AutoPanel.WIN_TEXT, AutoPanel.DEFEAT_TEXT], view.auto_panel.headline_label.text)
	assert_string_contains(view.auto_panel.note_label.text, odds)
	_key(KEY_ESCAPE)
	assert_true(view.auto_panel.visible, "the result cannot be skipped")
	await _click(view.auto_panel.ok_button)
	assert_signal_emitted(view, "auto_finished")
	var battle: BattleState = get_signal_parameters(view, "auto_finished")[0]
	assert_true(battle.is_battle_over)
	var before := {}
	for placement in view.deployment.get_placements():
		for unit in battle.get_stacks_on_side(Ids.SIDE_HERO, true):
			if unit.type.id == placement.source.type.id:
				before[unit.unit_id] = placement.source.count
	assert_eq(before.size(), 2)
	_assert_losses_shown(view.auto_panel, battle, before)
	assert_not_null(game.apply_battle_result(battle.get_result(), _content))


func test_battle_auto_settles_the_rest_of_the_battle() -> void:
	var view: BattleView = await _open_battle()
	var state := view.state
	view.battle_input.end_turn_with(CombatAction.DEFEND)
	var before := _counts(state)
	var p_win := AutoCombat.preview(state)
	await _click(view.auto_button)
	assert_eq(view.auto_panel.headline_label.text, "Chance to win: %s" % AutoPanel.odds_text(p_win))
	var active := state.active_unit_id
	_key(KEY_SPACE)
	_key(KEY_F)
	assert_eq(state.active_unit_id, active, "keys give no orders behind the panel")
	watch_signals(view)
	await _click(view.auto_panel.ok_button)
	assert_true(state.is_battle_over)
	assert_eq(view.auto_panel.headline_label.text,
		AutoPanel.WIN_TEXT if state.outcome == Ids.SIDE_HERO else AutoPanel.DEFEAT_TEXT)
	_assert_losses_shown(view.auto_panel, state, before)
	await _click(view.auto_panel.ok_button)
	assert_signal_emitted(view, "auto_finished")
	assert_false(view.auto_panel.visible)
	assert_false(view.auto_button.visible, "nothing left to settle")
	assert_false(view.timeline_bar.visible, "no turns are left")


func test_escape_cancels_the_odds_in_battle() -> void:
	var view: BattleView = await _open_battle()
	await _click(view.auto_button)
	_key(KEY_ESCAPE)
	assert_false(view.auto_panel.visible)
	assert_false(view.state.is_battle_over)


func test_odds_never_read_certain_while_both_outcomes_are_possible() -> void:
	assert_eq(AutoPanel.odds_text(0.999), "99%")
	assert_eq(AutoPanel.odds_text(0.001), "1%")
	assert_eq(AutoPanel.odds_text(1.0), "100%")
	assert_eq(AutoPanel.odds_text(0.0), "0%")
