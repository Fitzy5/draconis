extends GutTest
## M5-T4 scene test: the whole overworld -> combat -> overworld handoff through GameManager and
## SceneRouter (scenes go under a test node instead of replacing the running scene).
## The party is put next to an enemy group, walks into it with the overworld's own two clicks, the combat
## scene opens with that group and the party's HP, the battle is forced to an end
## (tests/fixtures/force_battle.gd), Continue is pressed on the result screen, and the game is checked.

const ForceBattle := preload("res://tests/fixtures/force_battle.gd")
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
					and world.get_tile_cost(tile) <= world.stamina:
				assert_true(world.place_party(next_to))
				view.show_state(world)
				return object_id
	fail_test("no enemy group with a free tile next to it")
	return -1


## Opens the overworld, walks into a group, waits for the battle. Returns [group id, group tile, combat view].
func _walk_into_battle() -> Array:
	GameManager.new_game(SEED)
	var overworld := SceneRouter.go_to_overworld()
	assert_same(overworld.state, GameManager.game.overworld, "overworld shows the game")
	var group := _stand_next_to_a_group(overworld)
	var group_tile: Vector2i = GameManager.game.overworld.objects[group]["tile"]
	overworld.mouse_input.click_tile(group_tile) # preview
	overworld.mouse_input.click_tile(group_tile) # move
	assert_eq(GameManager.game.overworld.party_tile, group_tile, "party walked onto the group")
	await wait_until(func() -> bool: return SceneRouter.current is CombatView, 3.0, "combat opens")
	return [group, group_tile, SceneRouter.current]


func test_walking_into_a_group_opens_combat_with_that_group_and_party_hp() -> void:
	GameManager.new_game(SEED)
	GameManager.game.party[0].take_damage(11)
	GameManager.game.party[3].take_damage(GameManager.game.party[3].current_hp) # down before the battle
	var game := GameManager.game
	var overworld := SceneRouter.go_to_overworld()
	var group := _stand_next_to_a_group(overworld)
	var enemies := game.get_enemy_group(group)
	var tile: Vector2i = game.overworld.objects[group]["tile"]
	overworld.mouse_input.click_tile(tile)
	overworld.mouse_input.click_tile(tile)
	assert_eq(SceneRouter.current, overworld, "the battle waits for the walk")
	await wait_until(func() -> bool: return SceneRouter.current is CombatView, 3.0, "combat opens")
	var view := SceneRouter.current as CombatView
	assert_not_null(view)
	assert_false(is_instance_valid(overworld) and overworld.is_inside_tree(), "overworld left the tree")
	var combat := view.state
	assert_same(combat, GameManager.combat)
	assert_eq(combat.arena, Ids.ARENA_OVERWORLD)
	assert_eq(Vector2i(combat.grid.width, combat.grid.height), Vector2i(10, 8), "overworld arena 10x8")
	var enemy_ids: Array[StringName] = []
	for unit in combat.get_units_on_side(Ids.SIDE_ENEMY, true):
		enemy_ids.append(unit.data.id)
	assert_eq(enemy_ids, enemies, "the group's enemies")
	assert_eq(combat.get_units_on_side(Ids.SIDE_HERO, true).size(), 6)
	assert_eq(game.pending_encounter, {"source": GameState.SOURCE_OVERWORLD, "id": group})
	# HP at the start of the battle (read from the log-free copy: no hero has been hit before round 1)
	assert_true(combat.units[4].is_down, "down hero stays down")
	assert_true(combat.units[1].current_hp <= game.party[0].get_max_hp() - 11, "hurt hero comes in hurt")


func test_forced_victory_returns_to_the_same_spot_without_the_group() -> void:
	var walked: Array = await _walk_into_battle()
	var group: int = walked[0]
	var group_tile: Vector2i = walked[1]
	var view: CombatView = walked[2]
	var game := GameManager.game
	var gold_before := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var objects_before := game.overworld.objects.size()
	var combat := view.state
	ForceBattle.win(combat, {2: 4})
	await wait_until(func() -> bool: return view.result_panel.visible, 3.0, "result screen opens")
	var end_hp: Dictionary[int, int] = combat.get_result().hero_hp.duplicate()
	var rewards := view.result_panel.rewards
	view.result_panel.continue_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back to the overworld")
	var overworld := SceneRouter.current as OverworldView
	assert_same(overworld.state, game.overworld)
	assert_null(GameManager.combat, "battle over")
	assert_true(game.pending_encounter.is_empty())
	assert_eq(game.overworld.party_tile, group_tile, "same spot")
	assert_false(game.overworld.objects.has(group), "group gone")
	assert_eq(game.overworld.objects.size(), objects_before - 1)
	assert_eq(overworld.get_node("Objects").get_child_count(), game.overworld.objects.size(), "no box drawn for it")
	for hero in game.party:
		assert_eq(hero.current_hp, end_hp[hero.unit_id], "hero %d HP carried over" % hero.unit_id)
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold_before + rewards.gold, "gold added")
	assert_gt(rewards.gold, 0)
	assert_between(game.collection.size(), 11, 12, "1 to 2 loot cards")
	var message: String = overworld.hud.message_label.text
	assert_string_starts_with(message, "Victory: +%d gold, new cards: " % rewards.gold)
	assert_string_contains(overworld.hud.party_label.text, "%d / %d" % [game.party[1].current_hp, game.party[1].get_max_hp()])


func test_forced_defeat_goes_to_game_over_then_main_menu() -> void:
	var walked: Array = await _walk_into_battle()
	var group: int = walked[0]
	var view: CombatView = walked[2]
	var game := GameManager.game
	ForceBattle.lose(view.state)
	await wait_until(func() -> bool: return view.result_panel.visible, 3.0, "result screen opens")
	view.result_panel.continue_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current != null and SceneRouter.current.name == &"GameOver",
		3.0, "game over screen")
	assert_true(game.is_party_wiped())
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
	assert_same(overworld.party, GameManager.game.party)
	assert_eq(overworld.hud.party_label.text.split("\n").size(), 6, "one HP line per hero")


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
