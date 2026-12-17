extends GutTest
## Scene test for M4-T5: enemy turns with visible walks, the victory and defeat screens on combat.tscn,
## and the combat sandbox scene (combat_sandbox.tscn, F6 in the editor).
##
## Fixed battle (overworld 10 x 8): Knight (unit 1) at (2, 3), Mage (unit 2) at (0, 6), Goblin (unit 3)
## at (3, 3) next to the Knight, Wolf (unit 4) at (8, 6). Goblin 5 gold 10 XP, Wolf 4 gold 8 XP.

const KNIGHT := 1
const MAGE := 2
const GOBLIN := 3
const WOLF := 4
const PLACES: Dictionary[int, Vector2i] = {
	KNIGHT: Vector2i(2, 3), MAGE: Vector2i(0, 6), GOBLIN: Vector2i(3, 3), WOLF: Vector2i(8, 6),
}
const SCREEN_SIZE := Vector2i(1280, 720)

var _content: Content


func before_each() -> void:
	_content = Content.load_default()
	assert_true(_content.is_valid(), "content loads: %s" % [_content.errors])


func _make_state() -> CombatState:
	var battle := QuickBattle.new()
	battle.hero_ids = [&"knight", &"mage"]
	battle.enemy_ids = [&"goblin", &"wolf"]
	battle.rng_seed = 7
	var state := battle.build(_content)
	assert_not_null(state, "built: %s" % [battle.errors])
	for unit_id: int in PLACES:
		state.units[unit_id].grid_pos = PLACES[unit_id]
	assert_true(state.start().ok, "battle starts")
	return state


func _make_view(state: CombatState, animate: bool, auto_play: bool) -> CombatView:
	var screen := SubViewport.new()
	screen.size = SCREEN_SIZE
	add_child_autofree(screen)
	var view: CombatView = (load("res://src/scenes/combat/combat.tscn") as PackedScene).instantiate()
	view.state = state
	view.animate = animate
	view.auto_play_enemies = auto_play
	screen.add_child(view)
	return view


## Ends turns with WAIT until `unit_id` is active.
func _turn_of(state: CombatState, unit_id: int) -> void:
	for i in 20:
		if state.active_unit_id == unit_id:
			return
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok)
	fail_test("unit %d never got a turn" % unit_id)


func _click_button(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		button.get_viewport().push_input(event)


## The Wolf is down and the Goblin has 1 HP; the Knight attacks it (real click on its capsule) until a hit.
func _win(view: CombatView) -> void:
	var state := view.state
	state.units[WOLF].take_damage(999)
	state.units[GOBLIN].take_damage(state.units[GOBLIN].current_hp - 1)
	for i in 20:
		if state.is_over():
			return
		_turn_of(state, KNIGHT)
		view.mouse_input.refresh()
		var body := view.grid_view.unit_nodes[GOBLIN].get_node("Body") as Node3D
		var at := view.camera.unproject_position(body.global_position)
		for pressed in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = pressed
			event.position = at
			event.global_position = at
			view.get_viewport().push_input(event)


func test_no_result_screen_while_the_battle_is_on():
	var view := _make_view(_make_state(), false, false)
	await wait_physics_frames(2)
	assert_false(view.result_panel.visible)
	assert_false(view.state.is_over())


func test_victory_shows_the_panel_with_gold_and_xp():
	var view := _make_view(_make_state(), false, false)
	watch_signals(view)
	_win(view)
	assert_eq(view.state.phase, CombatState.Phase.VICTORY, "won with a click")
	await wait_until(func() -> bool: return view.result_panel.visible, 2.0, "result screen opens")
	var panel := view.result_panel
	assert_true(panel.visible)
	assert_eq(panel.title_label.text, "Victory!")
	assert_eq(panel.summary_label.text, "2 enemies defeated")
	assert_eq(panel.gold_label.text, "Gold +9", "Goblin 5 + Wolf 4")
	assert_eq(panel.xp_label.text, "XP +18", "Goblin 10 + Wolf 8")
	assert_true(panel.gold_label.visible and panel.xp_label.visible)
	assert_string_contains(panel.details_label.text, "2 of 2 heroes standing")
	assert_false(panel.retry_button.visible, "no Fight again outside the sandbox")
	assert_signal_emitted(view, "battle_finished")
	var rewards: BattleRewards = get_signal_parameters(view, "battle_finished")[0]
	assert_true(rewards.won)
	assert_eq(rewards.gold, 9)


func test_the_result_screen_catches_clicks_and_continue_closes_it():
	var state := _make_state()
	var view := _make_view(state, false, false)
	watch_signals(view)
	_win(view)
	await wait_until(func() -> bool: return view.result_panel.visible, 2.0, "result screen opens")
	var backdrop := view.result_panel.get_node("Backdrop") as Control
	assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "clicks do not reach the battlefield")
	assert_signal_not_emitted(view, "result_closed")
	_click_button(view.result_panel.continue_button)
	assert_false(view.result_panel.visible, "Continue closes the screen")
	assert_signal_emitted(view, "result_closed")
	var rewards: BattleRewards = get_signal_parameters(view, "result_closed")[0]
	assert_eq(rewards.xp, 18, "result_closed carries the rewards")


func test_party_wipe_shows_defeat_without_rewards():
	var state := _make_state()
	# One hero left with 1 HP; enemies play every turn until it falls.
	state.units[MAGE].take_damage(999)
	state.units[KNIGHT].take_damage(state.units[KNIGHT].current_hp - 1)
	var view := _make_view(state, false, true)
	for i in 30:
		if state.is_over():
			break
		var active := state.get_active_unit()
		if active.is_hero():
			assert_true(state.apply_action(CombatAction.wait(active.unit_id)).ok)
		view.advance()
	assert_eq(state.phase, CombatState.Phase.DEFEAT, "the enemies won on their own")
	var enemy_attacks := state.event_log.filter(func(event: Dictionary) -> bool:
		return event["type"] == CombatState.EVENT_ATTACKED and not state.units[event["unit_id"]].is_hero())
	assert_gt(enemy_attacks.size(), 0, "enemies attacked")
	await wait_until(func() -> bool: return view.result_panel.visible, 2.0, "result screen opens")
	var panel := view.result_panel
	assert_eq(panel.title_label.text, "Defeat")
	assert_eq(panel.summary_label.text, "Your party has fallen.")
	assert_false(panel.gold_label.visible, "no gold on defeat")
	assert_false(panel.xp_label.visible, "no XP on defeat")
	assert_eq(panel.rewards.gold, 0)
	assert_eq(view.hint_label.text, "Defeat...")


func test_enemy_turn_walk_is_visible():
	var state := _make_state()
	var view := _make_view(state, true, true)
	# The Wolf is far from every hero, so on its turn it walks. Hand it the turn; the view plays it.
	view.auto_play_enemies = false
	_turn_of(state, WOLF)
	view.auto_play_enemies = true
	var log_size := state.event_log.size()
	view.advance()
	var seen: Array[Vector2i] = []
	var walked := func() -> bool:
		var tile := GridView.world_to_tile(view.grid_view.unit_visual_position(WOLF))
		if seen.is_empty() or seen[-1] != tile:
			seen.append(tile)
		return state.units[WOLF].grid_pos != PLACES[WOLF] and not view.grid_view.is_animating()
	await wait_until(walked, 5.0, "the Wolf walks")
	var moves := []
	for i in range(log_size, state.event_log.size()):
		var event := state.event_log[i]
		if event["type"] == CombatState.EVENT_MOVED and event["unit_id"] == WOLF:
			moves.append(event)
	assert_eq(moves.size(), 1, "the Wolf moved on its turn")
	if moves.size() == 1:
		assert_eq(seen, moves[0]["path"], "every tile of the walk was shown in order")
	assert_eq(view.grid_view.unit_visual_position(WOLF), GridView.tile_to_world(state.units[WOLF].grid_pos))


# --- Sandbox -----------------------------------------------------------------------------------

func _make_sandbox(settings: Dictionary = {}) -> CombatSandbox:
	var screen := SubViewport.new()
	screen.size = SCREEN_SIZE
	add_child_autofree(screen)
	var sandbox: CombatSandbox = (load("res://src/scenes/combat/combat_sandbox.tscn") as PackedScene).instantiate()
	sandbox.animate = false
	for key: String in settings:
		sandbox.set(key, settings[key])
	screen.add_child(sandbox)
	return sandbox


func test_sandbox_starts_a_battle_from_its_settings():
	var sandbox := _make_sandbox({"heroes": [&"rogue", &"cleric"] as Array[StringName],
		"enemies": [&"skeleton"] as Array[StringName], "rng_seed": 3})
	var view := sandbox.view
	assert_not_null(view, "a battle scene was added")
	assert_eq(view.get_parent(), sandbox)
	assert_ne(view.state.phase, CombatState.Phase.SETUP, "the battle has started")
	assert_eq(view.state.get_units_on_side(Ids.SIDE_HERO).size(), 2)
	assert_eq(view.state.units[1].data.id, &"rogue")
	assert_eq(view.state.get_units_on_side(Ids.SIDE_ENEMY).size(), 1)
	assert_not_null(view.state.deck, "the default sandbox battle has cards")
	assert_true(view.result_panel.retry_button.visible, "the sandbox offers Fight again")
	await wait_physics_frames(2)
	assert_true(view.state.get_active_unit().is_hero() or view.state.is_over(),
		"enemy turns were played until a hero can act")


func test_sandbox_dungeon_arena_drops_walls_outside_the_grid():
	var sandbox := _make_sandbox({"arena": "dungeon"})
	assert_eq(sandbox.view.state.arena, Ids.ARENA_DUNGEON)
	assert_eq(Vector2i(sandbox.view.state.grid.width, sandbox.view.state.grid.height),
		_content.rules.combat_grid_dungeon)


func test_sandbox_with_an_unknown_id_reports_it_and_keeps_the_old_battle():
	var sandbox := _make_sandbox()
	var old_view := sandbox.view
	sandbox.enemies = [&"dragon"]
	assert_false(sandbox.start_battle())
	assert_push_error("unknown enemy 'dragon'")
	assert_eq(sandbox.view, old_view)
	assert_true(" ".join(sandbox.errors).contains("dragon"))


func test_sandbox_continue_and_fight_again_start_new_battles():
	var sandbox := _make_sandbox({"rng_seed": 5, "hero_hp_percent": 1,
		"heroes": [&"mage"] as Array[StringName], "enemies": [&"goblin", &"wolf"] as Array[StringName]})
	watch_signals(sandbox)
	var first := sandbox.view
	var start_log := first.state.event_log.duplicate(true)
	# Play it out: the Mage only waits, the enemies win.
	for i in 30:
		if first.state.is_over():
			break
		var active := first.state.get_active_unit()
		if active.is_hero():
			first.state.apply_action(CombatAction.wait(active.unit_id))
		first.advance()
	assert_eq(first.state.phase, CombatState.Phase.DEFEAT, "a 1 HP Mage alone loses")
	await wait_until(func() -> bool: return first.result_panel.visible, 2.0, "result screen opens")

	_click_button(first.result_panel.retry_button)
	var again := sandbox.view
	assert_ne(again, first, "Fight again built a new battle scene")
	assert_eq(sandbox.rng_seed, 5, "with the same seed")
	assert_eq(again.state.event_log.slice(0, start_log.size()), start_log, "the same battle again")
	assert_false(again.result_panel.visible)
	assert_true(first.is_queued_for_deletion(), "the old battle is freed")

	for i in 30:
		if again.state.is_over():
			break
		var active := again.state.get_active_unit()
		if active.is_hero():
			again.state.apply_action(CombatAction.wait(active.unit_id))
		again.advance()
	await wait_until(func() -> bool: return again.result_panel.visible, 2.0, "result screen opens")
	_click_button(again.result_panel.continue_button)
	assert_ne(sandbox.view, again, "Continue built a new battle scene")
	assert_eq(sandbox.rng_seed, 6, "with the next seed")
	assert_signal_emit_count(sandbox, "battle_started", 2)
