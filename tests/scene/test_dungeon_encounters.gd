extends GutTest
## M6-T2 scene test: dungeon enemies -> transition -> combat (arena dungeon, 6x5) -> back to the dungeon,
## through GameManager and SceneRouter (scenes go under a test node instead of replacing the running scene).
## The player is driven by real physics frames into the Pillar Room enemies; the battle is forced to an end
## (tests/fixtures/force_battle.gd) and Continue is pressed on the result screen.

const ForceBattle := preload("res://tests/fixtures/force_battle.gd")
const TRANSITION_SCENE := "res://src/scenes/ui/transition.tscn"
const SEED := 88
const PILLAR := &"pillar_skeletons"
const VAULT := &"vault_cultists"

var _host: Node


func before_each() -> void:
	GameManager.end_game()
	_host = Node.new()
	add_child_autofree(_host)
	SceneRouter.host = _host
	SceneRouter.animate_combat = false
	SceneRouter.capture_mouse = false
	SceneRouter.current = null


func after_each() -> void:
	SceneRouter.host = null
	SceneRouter.animate_combat = true
	SceneRouter.capture_mouse = true
	SceneRouter.current = null
	GameManager.end_game()


## Starts a game inside dungeon_01 through GameManager and returns the dungeon view.
func _open_dungeon() -> DungeonView:
	GameManager.new_game(SEED)
	var game := GameManager.game
	var entrance := -1
	for object_id: int in game.overworld.objects:
		if game.get_dungeon_entrance(object_id) != &"":
			entrance = object_id
	game.overworld.place_party(game.overworld.objects[entrance]["tile"])
	assert_true(GameManager.enter_dungeon(entrance), "entered the dungeon")
	var view := SceneRouter.current as DungeonView
	await wait_physics_frames(2)
	return view


## Puts the player at the Pillar Room door facing east and walks forward into the skeletons.
## Returns the combat view once it is open.
func _walk_into_the_pillar_room(view: DungeonView) -> CombatView:
	view.player.place(view.layout.cell_to_world(Vector2i(13, 10)), DungeonData.FACING_YAW["east"])
	await wait_physics_frames(2)
	view.player.scripted_move = Vector2(0.0, 1.0)
	await wait_until(func() -> bool: return view.is_fighting(), 4.0, "enemies touched")
	await wait_until(func() -> bool: return SceneRouter.current is CombatView, 3.0, "combat opens")
	return SceneRouter.current as CombatView


func test_enemies_stand_in_the_dungeon() -> void:
	var view := await _open_dungeon()
	for encounter in view.layout.encounters:
		var trigger := view.get_encounter_trigger(encounter["id"])
		assert_not_null(trigger, "%s is drawn" % encounter["id"])
		assert_true(trigger is Area3D and trigger.monitoring)
		assert_eq(trigger.position, view.layout.cell_to_world(encounter["cell"]))
		var zone := trigger.get_node("Zone") as CollisionShape3D
		assert_almost_eq((zone.shape as CylinderShape3D).radius, float(encounter["radius"]), 0.0001)
		assert_eq(trigger.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Enemy_")).size(),
			(encounter["enemies"] as Array).size(), "one figure per enemy")
	var names := view.get_encounter_trigger(PILLAR).get_node("Names") as Label3D
	assert_eq(names.text, "Skeleton, Skeleton")
	assert_false(view.transition.visible, "no transition before a fight")


func test_touching_enemies_plays_the_transition_then_opens_a_6x5_dungeon_battle() -> void:
	var view := await _open_dungeon()
	var game := GameManager.game
	game.party[0].take_damage(7)
	var transition_finished := [false]
	view.transition.finished.connect(func() -> void: transition_finished[0] = true)
	view.player.place(view.layout.cell_to_world(Vector2i(13, 10)), DungeonData.FACING_YAW["east"])
	await wait_physics_frames(2)
	view.player.scripted_move = Vector2(0.0, 1.0)
	await wait_until(func() -> bool: return view.is_fighting(), 4.0, "enemies touched")
	# The transition plays in the dungeon before the battle opens; the player stands still.
	assert_eq(SceneRouter.current, view, "still in the dungeon while the transition plays")
	assert_true(view.transition.visible and view.transition.playing, "transition playing")
	assert_true(view.player.frozen)
	var touched_at := view.player.position
	assert_eq(game.dungeon.player_position, touched_at, "pose recorded where the enemies were touched")
	var distance := Vector2(touched_at.x, touched_at.z).distance_to(
		Vector2(view.layout.encounter_position(PILLAR).x, view.layout.encounter_position(PILLAR).z))
	assert_lt(distance, 1.6 + 0.5, "touched at the edge of the zone")
	await wait_physics_frames(10)
	assert_eq(view.player.position, touched_at, "frozen during the transition")
	await wait_until(func() -> bool: return SceneRouter.current is CombatView, 3.0, "combat opens")
	assert_true(transition_finished[0], "the transition finished before the battle")
	var combat := (SceneRouter.current as CombatView).state
	assert_same(combat, GameManager.combat)
	assert_eq(combat.arena, Ids.ARENA_DUNGEON)
	assert_eq(Vector2i(combat.grid.width, combat.grid.height), Vector2i(6, 5), "dungeon arena 6x5")
	var enemy_ids: Array[StringName] = []
	for unit in combat.get_units_on_side(Ids.SIDE_ENEMY, true):
		enemy_ids.append(unit.data.id)
	assert_eq(enemy_ids, [&"skeleton", &"skeleton"] as Array[StringName])
	assert_eq(combat.get_units_on_side(Ids.SIDE_HERO).size(), 6)
	assert_eq(combat.units[1].current_hp, game.party[0].current_hp, "party HP carried in")
	assert_eq(game.pending_encounter, {"source": GameState.SOURCE_DUNGEON, "id": PILLAR})


func test_victory_returns_to_the_exact_spot_and_the_enemies_are_gone() -> void:
	var view := await _open_dungeon()
	var game := GameManager.game
	var combat_view := await _walk_into_the_pillar_room(view)
	var pose := game.dungeon.player_position
	var yaw := game.dungeon.player_yaw
	var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	ForceBattle.win(combat_view.state, {2: 6})
	await wait_until(func() -> bool: return combat_view.result_panel.visible, 3.0, "result screen opens")
	var end_hp: Dictionary[int, int] = combat_view.state.get_result().hero_hp.duplicate()
	var rewards := combat_view.result_panel.rewards
	combat_view.result_panel.continue_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "back to the dungeon")
	var back := SceneRouter.current as DungeonView
	await wait_physics_frames(2)
	assert_null(GameManager.combat)
	assert_eq(game.location, GameState.Location.DUNGEON)
	assert_same(back.state, game.dungeon)
	assert_true(back.player.position.distance_to(pose) < 0.01, "exact position: %s vs %s" % [back.player.position, pose])
	assert_almost_eq(back.player.get_yaw(), yaw, 0.0001, "same facing")
	assert_true(game.dungeon.is_encounter_defeated(PILLAR))
	assert_null(back.get_encounter_trigger(PILLAR), "the skeletons are gone")
	assert_not_null(back.get_encounter_trigger(VAULT), "the vault enemies still stand")
	assert_false(back.player.frozen, "can walk again")
	assert_false(back.transition.visible)
	for hero in game.party:
		assert_eq(hero.current_hp, end_hp[hero.unit_id], "hero %d HP carried over" % hero.unit_id)
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold + rewards.gold)
	assert_string_starts_with(back.hud_message.text, "Victory: +%d gold" % rewards.gold)
	assert_true(back.hud_message.visible)
	# Walking on through where the skeletons stood starts no battle.
	back.player.scripted_move = Vector2(0.0, 1.0)
	await wait_seconds(0.8)
	back.player.scripted_move = Vector2.ZERO
	await wait_physics_frames(2)
	assert_gt(back.player.position.x, back.layout.encounter_position(PILLAR).x, "walked past their spot")
	assert_eq(SceneRouter.current, back, "no battle")
	assert_false(back.is_fighting())
	assert_true(game.pending_encounter.is_empty())


func test_defeat_in_the_dungeon_goes_to_game_over() -> void:
	var view := await _open_dungeon()
	var combat_view := await _walk_into_the_pillar_room(view)
	ForceBattle.lose(combat_view.state)
	await wait_until(func() -> bool: return combat_view.result_panel.visible, 3.0, "result screen opens")
	combat_view.result_panel.continue_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current != null and SceneRouter.current.name == &"GameOver",
		3.0, "game over screen")
	assert_true(GameManager.game.is_party_wiped())
	assert_false(GameManager.game.dungeon.is_encounter_defeated(PILLAR))


func test_both_encounters_one_after_the_other() -> void:
	var view := await _open_dungeon()
	var combat_view := await _walk_into_the_pillar_room(view)
	ForceBattle.win(combat_view.state)
	await wait_until(func() -> bool: return combat_view.result_panel.visible, 3.0, "result screen opens")
	combat_view.result_panel.continue_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "back to the dungeon")
	var back := SceneRouter.current as DungeonView
	await wait_physics_frames(2)
	# Up the corridor into the Inner Vault, facing north.
	back.player.place(back.layout.cell_to_world(Vector2i(16, 7)), DungeonData.FACING_YAW["north"])
	await wait_physics_frames(2)
	back.player.scripted_move = Vector2(0.0, 1.0)
	await wait_until(func() -> bool: return SceneRouter.current is CombatView, 5.0, "second battle opens")
	var second := (SceneRouter.current as CombatView).state
	assert_eq(second.arena, Ids.ARENA_DUNGEON)
	assert_eq(GameManager.game.pending_encounter["id"], VAULT)
	assert_eq(second.get_units_on_side(Ids.SIDE_ENEMY).size(), 3)


func test_leaving_and_coming_back_brings_the_enemies_back() -> void:
	var view := await _open_dungeon()
	var game := GameManager.game
	var combat_view := await _walk_into_the_pillar_room(view)
	ForceBattle.win(combat_view.state)
	await wait_until(func() -> bool: return combat_view.result_panel.visible, 3.0, "result screen opens")
	combat_view.result_panel.continue_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "back to the dungeon")
	var entrance_tile := game.dungeon.entrance_tile
	assert_true(GameManager.leave_dungeon())
	var entrance := -1
	for object_id: int in game.overworld.objects:
		if game.get_dungeon_entrance(object_id) != &"":
			entrance = object_id
	assert_eq(game.overworld.party_tile, entrance_tile)
	assert_true(GameManager.enter_dungeon(entrance))
	var again := SceneRouter.current as DungeonView
	await wait_physics_frames(2)
	assert_not_null(again.get_encounter_trigger(PILLAR), "[PLACEHOLDER] a new visit starts fresh")


func test_only_the_player_sets_off_a_trigger_and_only_once() -> void:
	var trigger := EncounterTrigger.new()
	trigger.setup(&"rats", PackedStringArray(["Goblin"]), 1.0, 3.0)
	add_child_autofree(trigger)
	watch_signals(trigger)
	trigger._on_body_entered(StaticBody3D.new())
	assert_signal_not_emitted(trigger, "touched")
	var player := FpController.new()
	trigger._on_body_entered(player)
	trigger._on_body_entered(player)
	assert_signal_emit_count(trigger, "touched", 1)
	assert_signal_emitted_with_parameters(trigger, "touched", [&"rats"])
	player.free()


func test_transition_closes_the_screen_then_finishes_once() -> void:
	var transition := (load(TRANSITION_SCENE) as PackedScene).instantiate() as BattleTransition
	add_child_autofree(transition)
	watch_signals(transition)
	assert_false(transition.visible)
	transition.play()
	transition.play() # ignored
	assert_true(transition.visible and transition.playing)
	assert_lt(transition.duration(), 1.5, "short")
	await wait_seconds(transition.duration() + 0.2)
	assert_signal_emit_count(transition, "finished", 1)
	assert_true(transition.done)
	assert_almost_eq(transition.top_bar.anchor_bottom, 0.5, 0.001, "top bar closed to the middle")
	assert_almost_eq(transition.bottom_bar.anchor_top, 0.5, 0.001, "bottom bar closed to the middle")
	assert_almost_eq(transition.title.modulate.a, 1.0, 0.001, "title shown")
	transition.stop()
	assert_false(transition.visible, "stop hides it")


func test_message_set_before_the_scene_is_ready_shows_once_it_is() -> void:
	# In the game SceneRouter swaps scenes at the end of the frame, so GameManager sets the loot line on a
	# view that is not in the tree yet.
	GameManager.new_game(SEED)
	var view := (load("res://src/scenes/dungeon/dungeon.tscn") as PackedScene).instantiate() as DungeonView
	view.get_node("Player").capture_mouse = false
	view.show_message("Victory: +12 gold")
	add_child_autofree(view)
	await wait_physics_frames(1)
	assert_eq(view.hud_message.text, "Victory: +12 gold")
	assert_true(view.hud_message.visible)
	view.show_message("")
	assert_false(view.hud_message.visible)
