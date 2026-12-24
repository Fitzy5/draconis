extends GutTest
## M5-T4 scene test: the whole overworld -> combat -> overworld handoff through GameManager and
## SceneRouter (scenes go under a test node instead of replacing the running scene).
## The party is put next to an enemy group, walks into it with the overworld's own two clicks, the combat
## The deployment screen opens with that group's army; Fight opens the v2 battle (M11-T4), which is forced to
## an end (tests/fixtures/force_battle_v2.gd), Continue is pressed on the result, and the game is checked.

const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const PickLevelUp := preload("res://tests/fixtures/pick_level_up.gd")
const SEED := 99
const TEST_SAVE_DIR := "user://test_saves_m5_t4_empty" ## Never written: "no save yet" on game over.

var _host: Node


func before_each() -> void:
	GameManager.end_game()
	GameManager.save_dir = TEST_SAVE_DIR
	_host = Node.new()
	add_child_autofree(_host)
	SceneRouter.host = _host
	SceneRouter.animate_combat = false
	SceneRouter.current = null


func after_each() -> void:
	GameManager.save_dir = SaveSystem.SAVE_DIR
	SceneRouter.host = null
	SceneRouter.animate_combat = true
	SceneRouter.current = null
	GameManager.end_game()


## Puts the party on a free passable tile next to an enemy group and redraws; returns the group id.
func _stand_next_to_a_group(view: OverworldView) -> int:
	var world := GameManager.game.overworld
	var ids := world.objects.keys()
	ids.sort()
	for object_id: int in ids:
		if world.objects[object_id]["type"] != Ids.OBJECT_ENEMY_GROUP:
			continue
		var tile: Vector2i = world.objects[object_id]["tile"]
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next_to := tile + step
			if world.is_passable(next_to) and world.get_object_at(next_to) == -1 \
					and world.nav.cost_at(OverworldState.tile_centre(tile)) <= world.stamina:
				assert_true(world.place_party(next_to))
				view.show_state(world)
				return object_id
	fail_test("no enemy group with a free tile next to it")
	return -1


## Opens the overworld, walks into a group, waits for the deployment screen.
## Returns [group id, group tile, deployment view].
func _walk_into_a_group() -> Array:
	GameManager.new_game(SEED)
	var overworld := SceneRouter.go_to_overworld()
	assert_same(overworld.state, GameManager.game.overworld, "overworld shows the game")
	var group := _stand_next_to_a_group(overworld)
	var group_tile: Vector2i = GameManager.game.overworld.objects[group]["tile"]
	overworld.mouse_input.click_tile(group_tile) # preview
	overworld.mouse_input.click_tile(group_tile) # move
	assert_eq(GameManager.game.overworld.get_party_tile(), group_tile, "party walked onto the group")
	await wait_until(func() -> bool: return SceneRouter.current is DeploymentView, 3.0, "deployment opens")
	return [group, group_tile, SceneRouter.current]


## Presses Fight and returns the battle screen, with the computer's turns left to the test.
func _fight(deployment: DeploymentView) -> BattleView:
	assert_not_null(ForceBattle.fight(deployment), "battle starts")
	await wait_process_frames(2)
	var view := SceneRouter.current as BattleView
	assert_not_null(view, "battle opens")
	assert_true(view.play_enemies, "the game's battles have the enemy AI")
	view.play_enemies = false
	return view


func _continue_after_result(view: BattleView) -> void:
	await wait_until(func() -> bool: return view.auto_panel.visible, 3.0, "result screen opens")
	view.auto_panel.ok_button.pressed.emit()
	PickLevelUp.pick_all()


func test_walking_into_a_group_deploys_against_that_group_then_fights_it() -> void:
	var walked: Array = await _walk_into_a_group()
	var group: int = walked[0]
	var deployment: DeploymentView = walked[2]
	var game := GameManager.game
	var expected := game.get_enemy_army(group)
	assert_eq(deployment.enemy_ids, expected, "the group's army")
	assert_gt(expected.size(), (game.overworld.objects[group]["enemies"] as Array).size(), "the real army, not the figures")
	assert_true(GameManager.is_fighting())
	assert_null(GameManager.battle, "nothing begun yet")
	assert_true(game.pending_encounter.is_empty())
	var view := await _fight(deployment)
	var battle := view.state
	assert_same(battle, GameManager.battle)
	assert_eq(battle.arena, Ids.ARENA_OVERWORLD)
	assert_eq(Vector2i(battle.grid.width, battle.grid.height), Vector2i(16, 13))
	var enemies := 0
	for stack in battle.get_stacks_on_side(Ids.SIDE_ENEMY, true):
		enemies += stack.start_count
	assert_eq(enemies, expected.size())
	assert_not_null(battle.deck, "the commander's cards are in the battle")
	assert_eq(game.pending_encounter, {"source": GameState.SOURCE_OVERWORLD, "id": group})


func test_forced_victory_returns_to_the_same_spot_without_the_group() -> void:
	var walked: Array = await _walk_into_a_group()
	var group: int = walked[0]
	var group_tile: Vector2i = walked[1]
	var game := GameManager.game
	var gold_before := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var objects_before := game.overworld.objects.size()
	var view := await _fight(walked[2])
	var battle := view.state
	ForceBattle.win(battle)
	var result := battle.get_result()
	var gold := GameState.victory_gold(result, GameManager.get_content().rules)
	await wait_until(func() -> bool: return view.auto_panel.visible, 3.0, "result screen opens")
	assert_eq(view.auto_panel.headline_label.text, AutoPanel.WIN_TEXT)
	assert_string_contains(view.auto_panel.note_label.text, "Gold +%d" % gold)
	var loots: Array[GameState.Loot] = []
	GameManager.battle_finished.connect(func(_battle: BattleState, loot: GameState.Loot) -> void: loots.append(loot),
		CONNECT_ONE_SHOT)
	view.auto_panel.ok_button.pressed.emit()
	PickLevelUp.pick_all()
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back to the overworld")
	var overworld := SceneRouter.current as OverworldView
	assert_same(overworld.state, game.overworld)
	assert_false(GameManager.is_fighting(), "battle over")
	assert_true(game.pending_encounter.is_empty())
	assert_eq(game.overworld.get_party_tile(), group_tile, "same spot")
	assert_false(game.overworld.objects.has(group), "group gone")
	assert_eq(game.overworld.objects.size(), objects_before - 1)
	assert_eq(overworld.get_node("Objects").get_child_count(), game.overworld.objects.size(), "no box drawn for it")
	for type_id: StringName in result.counts_left:
		var stack: StackState = game.army.find_stack(type_id)
		assert_eq(stack.count if stack != null else 0, result.counts_left[type_id], "%s losses kept" % type_id)
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold_before + gold, "gold added")
	assert_gt(gold, 0)
	assert_eq(loots.size(), 1)
	var loot: GameState.Loot = loots[0]
	assert_eq(loot.card_ids.size() + loot.gear_ids.size() + loot.passive_ids.size(), 1, "one reward")
	var message: String = overworld.hud.message_label.text
	assert_string_starts_with(message, "Victory: +%d gold, " % gold)
	assert_string_contains(message, "XP")


func test_auto_on_the_deployment_screen_settles_the_battle_in_the_game() -> void:
	var walked: Array = await _walk_into_a_group()
	var group: int = walked[0]
	var deployment: DeploymentView = walked[2]
	ForceBattle.deploy(deployment)
	deployment.open_auto()
	deployment.resolve_auto()
	assert_true(GameManager.is_fighting(), "until the result is read")
	assert_false(GameManager.can_save())
	var won := deployment.auto_panel.headline_label.text == AutoPanel.WIN_TEXT
	deployment.auto_panel.ok_button.pressed.emit()
	PickLevelUp.pick_all()
	await wait_until(func() -> bool: return not SceneRouter.current is DeploymentView, 3.0, "leaves")
	assert_false(GameManager.is_fighting())
	assert_true(GameManager.game.pending_encounter.is_empty())
	assert_eq(GameManager.game.overworld.objects.has(group), not won)


func test_forced_defeat_goes_to_game_over_then_main_menu() -> void:
	var walked: Array = await _walk_into_a_group()
	var group: int = walked[0]
	var game := GameManager.game
	var view := await _fight(walked[2])
	ForceBattle.lose(view.state)
	await _continue_after_result(view)
	await wait_until(func() -> bool: return SceneRouter.current != null and SceneRouter.current.name == &"GameOver",
		3.0, "game over screen")
	assert_true(game.is_defeated())
	assert_true(game.overworld.objects.has(group), "group still on the map")
	var screen := SceneRouter.current
	var load_button := screen.get_node("%LoadButton") as Button
	assert_true(load_button.disabled, "no save in the (empty) save folder")
	(screen.get_node("%MenuButton") as Button).pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current != null and SceneRouter.current.name == &"MainMenu",
		3.0, "main menu")
	assert_null(GameManager.game, "game ended")


func test_overworld_opened_alone_starts_a_game() -> void:
	assert_null(GameManager.game)
	var overworld := SceneRouter.go_to_overworld()
	assert_not_null(GameManager.game, "a game was started")
	assert_same(overworld.state, GameManager.game.overworld)
	assert_same(overworld.army, GameManager.game.army)


func test_battle_needs_the_party_on_the_group() -> void:
	GameManager.new_game(SEED)
	var world := GameManager.game.overworld
	var group := -1
	for object_id: int in world.objects:
		if world.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			group = object_id
	assert_null(GameManager.start_overworld_battle(group))
	assert_push_error("party is not on enemy group")
	assert_true(GameManager.game.pending_encounter.is_empty())
	assert_null(SceneRouter.current, "no scene opened")
