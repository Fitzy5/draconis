extends GutTest
## M7-T2 scene test: the pause menu (autoload PauseMenu) and the save/load slot list, through GameManager and
## SceneRouter (scenes go under a test node). Esc is sent as a real key event through the viewport; menu
## buttons are pressed by emitting their `pressed` signal. Saves go to a test folder, never the real one.

const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const SEED := 4242
const TEST_SAVE_DIR := "user://test_saves_m7_t2"

var _host: Node


func before_each() -> void:
	GameManager.end_game()
	_clear_saves()
	GameManager.save_dir = TEST_SAVE_DIR
	_host = Node.new()
	add_child_autofree(_host)
	SceneRouter.host = _host
	SceneRouter.animate_combat = false
	SceneRouter.capture_mouse = false
	SceneRouter.current = null
	PauseMenu.pause_tree = false
	PauseMenu.close()


func after_each() -> void:
	PauseMenu.close()
	PauseMenu.pause_tree = true
	SceneRouter.host = null
	SceneRouter.animate_combat = true
	SceneRouter.capture_mouse = true
	SceneRouter.current = null
	GameManager.end_game()
	GameManager.save_dir = SaveSystem.SAVE_DIR
	_clear_saves()


func _clear_saves() -> void:
	var dir := DirAccess.open(TEST_SAVE_DIR)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(TEST_SAVE_DIR)


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _press_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	get_viewport().push_input(event)
	await _settle()


func _start_overworld() -> OverworldView:
	GameManager.new_game(SEED).progress.mark_beat_seen(&"the_company") # its panel is not what is tested here
	var view := SceneRouter.go_to_overworld()
	await _settle()
	return view


func _slots() -> SaveLoadMenu:
	return PauseMenu.slots


## Esc -> Save -> slot (a filled slot needs two clicks) -> Esc twice to close.
func _save_through_menu(slot: int) -> void:
	await _press_escape()
	assert_true(PauseMenu.is_open(), "Esc opens the pause menu")
	PauseMenu.save_button.pressed.emit()
	var button := _slots().get_slot_button(slot)
	button.pressed.emit()
	if GameManager.slot_exists(slot) and _slots().status_label.text.contains("overwrite"):
		button.pressed.emit()
	assert_eq(_slots().status_label.text, "Saved to slot %d." % slot)
	await _press_escape() # back to the buttons
	await _press_escape() # closed
	assert_false(PauseMenu.is_open())


## A free passable tile the party can reach today, a few steps away.
func _reachable_tile(world: OverworldState) -> Vector2i:
	for distance in range(2, 6):
		for dx in range(-distance, distance + 1):
			for dy: int in [distance - absi(dx), -(distance - absi(dx))]:
				var tile := world.get_party_tile() + Vector2i(dx, dy)
				if not world.is_passable(tile) or world.get_object_at(tile) != -1:
					continue
				var preview := world.preview_path_to(OverworldState.tile_centre(tile))
				if not preview["path"].is_empty() and preview["zone_object_id"] == -1 and preview["cost"] <= world.stamina:
					return tile
	fail_test("no reachable free tile near the party")
	return world.get_party_tile()


func test_rules_data_has_three_save_slots() -> void:
	assert_eq(GameManager.get_content().rules.save_slot_count, 3)
	assert_eq(GameManager.get_save_slot_count(), 3)


func test_esc_opens_pause_menu_with_save_load_quit() -> void:
	await _start_overworld()
	assert_false(PauseMenu.is_open())
	await _press_escape()
	assert_true(PauseMenu.is_open(), "Esc opens it")
	assert_true(PauseMenu.buttons_panel.visible)
	assert_eq(PauseMenu.save_button.text, "Save")
	assert_eq(PauseMenu.load_button.text, "Load")
	assert_eq(PauseMenu.quit_button.text, "Quit to Main Menu")
	assert_false(PauseMenu.save_button.disabled, "saving allowed on the overworld")
	assert_false(PauseMenu.save_note.visible)
	await _press_escape()
	assert_false(PauseMenu.is_open(), "Esc again closes it")


func test_pause_menu_pauses_the_tree_when_asked() -> void:
	await _start_overworld()
	PauseMenu.pause_tree = true
	PauseMenu.open()
	assert_true(get_tree().paused)
	assert_eq(PauseMenu.process_mode, Node.PROCESS_MODE_ALWAYS, "the menu keeps working while paused")
	PauseMenu.close()
	assert_false(get_tree().paused)


func test_esc_does_nothing_without_a_game_scene() -> void:
	await _press_escape()
	assert_false(PauseMenu.is_open(), "no game")
	GameManager.new_game(SEED).progress.mark_beat_seen(&"the_company") # its panel is not what is tested here
	SceneRouter.go_to_main_menu()
	await _settle()
	await _press_escape()
	assert_false(PauseMenu.is_open(), "main menu has no pause menu")


func test_esc_with_a_path_preview_only_cancels_the_preview() -> void:
	var view := await _start_overworld()
	var tile := _reachable_tile(GameManager.game.overworld)
	view.mouse_input.click_tile(tile)
	assert_false(view.mouse_input.preview.is_empty())
	await _press_escape()
	assert_true(view.mouse_input.preview.is_empty(), "preview cancelled")
	assert_false(PauseMenu.is_open(), "menu stays closed")
	await _press_escape()
	assert_true(PauseMenu.is_open(), "the next Esc opens it")


func test_slot_list_shows_three_slots_empty_then_day_and_timestamp() -> void:
	await _start_overworld()
	await _press_escape()
	PauseMenu.load_button.pressed.emit()
	assert_true(_slots().visible)
	assert_false(PauseMenu.buttons_panel.visible)
	assert_eq(_slots().title_label.text, "Load Game")
	assert_eq(_slots().slot_list.get_child_count(), 3)
	for slot in range(1, 4):
		var button := _slots().get_slot_button(slot)
		assert_eq(button.text, "Slot %d    Empty" % slot)
		assert_true(button.disabled, "an empty slot cannot be loaded")
	_slots().back_pressed.emit()
	assert_true(PauseMenu.buttons_panel.visible)
	PauseMenu.save_button.pressed.emit()
	assert_eq(_slots().title_label.text, "Save Game")
	GameManager.game.overworld.day = 4
	_slots().get_slot_button(2).pressed.emit()
	var saved := GameManager.read_slot(2)
	assert_true(saved.ok)
	assert_gt(saved.saved_at, 0)
	assert_eq(_slots().get_slot_button(2).text,
		"Slot 2    Day 4    %s" % SaveLoadMenu.format_timestamp(saved.saved_at))
	assert_eq(_slots().get_slot_button(1).text, "Slot 1    Empty")
	var now := int(Time.get_unix_time_from_system())
	assert_almost_eq(saved.saved_at, now, 5, "timestamp is the save time")


## A slot with a save from version 1 says so in both lists, cannot be loaded, and can be saved over.
func test_a_version_1_slot_says_old_save() -> void:
	await _start_overworld()
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)
	assert_eq(DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/fixtures/saves/old_save_v1.json"),
		ProjectSettings.globalize_path(SaveSystem.slot_path(1, TEST_SAVE_DIR))), OK)
	var damaged := FileAccess.open(SaveSystem.slot_path(2, TEST_SAVE_DIR), FileAccess.WRITE)
	damaged.store_string("not json")
	damaged.close()
	await _press_escape()
	PauseMenu.load_button.pressed.emit()
	assert_eq(_slots().get_slot_button(1).text, "Slot 1    Old save, from an earlier version")
	assert_true(_slots().get_slot_button(1).disabled, "it cannot be loaded")
	assert_eq(_slots().get_slot_button(2).text, "Slot 2    Damaged save", "a broken file is something else")
	assert_eq(_slots().status_label.text, "Old saves can no longer be loaded.")
	assert_eq(GameManager.load_game(1).error, "slot 1: " + SaveSystem.OLD_SAVE_ERROR, "the load itself says why")
	_slots().back_pressed.emit()
	PauseMenu.save_button.pressed.emit()
	assert_false(_slots().get_slot_button(1).disabled, "it can be saved over")
	_slots().get_slot_button(1).pressed.emit()
	_slots().get_slot_button(1).pressed.emit()
	assert_true(GameManager.read_slot(1).ok, "now a save of this version")


func test_format_timestamp() -> void:
	assert_eq(SaveLoadMenu.format_timestamp(0, 0), "1970-01-01 00:00")
	assert_eq(SaveLoadMenu.format_timestamp(1797541200, 0), "2026-12-17 21:00")
	assert_eq(SaveLoadMenu.format_timestamp(1797541200, -180), "2026-12-17 18:00", "UTC-3")
	assert_eq(SaveLoadMenu.format_timestamp(1797541200, 60), "2026-12-17 22:00", "UTC+1")


func test_save_move_load_puts_party_back_with_same_resources() -> void:
	await _start_overworld()
	var game := GameManager.game
	game.overworld.add_resource(Ids.RESOURCE_WOOD, 7)
	game.army.get_champion(&"cleric").take_damage(5)
	var tile_before := game.overworld.get_party_tile()
	var resources_before := {}
	for resource in [Ids.RESOURCE_GOLD, Ids.RESOURCE_FOOD, Ids.RESOURCE_WOOD]:
		resources_before[resource] = game.overworld.get_resource(resource)
	var stamina_before := game.overworld.stamina
	var hp_before: Array[int] = []
	for champion in game.army.champions:
		hp_before.append(champion.top_hp)
	var cards_before := game.collection.get_equipped_ids()
	await _save_through_menu(1)

	# Move with the overworld's own two clicks, then change resources and end the day.
	var view := SceneRouter.current as OverworldView
	var target := _reachable_tile(game.overworld)
	view.mouse_input.click_tile(target)
	view.mouse_input.click_tile(target)
	assert_eq(game.overworld.get_party_tile(), target, "party moved")
	assert_ne(game.overworld.get_party_tile(), tile_before)
	game.overworld.add_resource(Ids.RESOURCE_GOLD, 50)
	view.end_day()
	assert_eq(game.overworld.day, 2)

	# Load slot 1 through the menu.
	await _press_escape()
	PauseMenu.load_button.pressed.emit()
	var load_button := _slots().get_slot_button(1)
	assert_false(load_button.disabled, "a good save can be loaded")
	assert_true(load_button.text.begins_with("Slot 1    Day 1    "))
	load_button.pressed.emit()
	assert_false(PauseMenu.is_open(), "loading closes the menu")
	var old_view_id := view.get_instance_id()
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView \
		and SceneRouter.current.get_instance_id() != old_view_id, 3.0, "a fresh overworld opens")
	var loaded := GameManager.game
	assert_ne(loaded, game, "a new game state")
	assert_eq(loaded.overworld.get_party_tile(), tile_before, "party is back where it was saved")
	for resource: StringName in resources_before:
		assert_eq(loaded.overworld.get_resource(resource), resources_before[resource], "%s restored" % resource)
	assert_eq(loaded.overworld.stamina, stamina_before)
	assert_eq(loaded.overworld.day, 1)
	for i in loaded.army.champions.size():
		assert_eq(loaded.army.champions[i].top_hp, hp_before[i], "champion %d HP" % (i + 1))
	assert_eq(loaded.collection.get_equipped_ids(), cards_before)
	var overworld := SceneRouter.current as OverworldView
	assert_same(overworld.state, loaded.overworld, "the overworld shows the loaded game")
	assert_eq(overworld.hud.message_label.text, "Loaded slot 1", "the HUD says what was loaded")


func test_saving_over_a_slot_asks_for_a_second_click() -> void:
	await _start_overworld()
	assert_eq(GameManager.save_game(3), OK)
	var first := GameManager.read_slot(3)
	GameManager.game.overworld.day = 9
	await _press_escape()
	PauseMenu.save_button.pressed.emit()
	_slots().get_slot_button(3).pressed.emit()
	assert_string_contains(_slots().status_label.text, "Click it again to overwrite")
	assert_eq(GameManager.read_slot(3).state.overworld.day, first.state.overworld.day, "not written yet")
	_slots().get_slot_button(3).pressed.emit()
	assert_eq(_slots().status_label.text, "Saved to slot 3.")
	assert_eq(GameManager.read_slot(3).state.overworld.day, 9, "overwritten")


func test_damaged_slot_is_shown_and_cannot_be_loaded() -> void:
	await _start_overworld()
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)
	var file := FileAccess.open(SaveSystem.slot_path(2, TEST_SAVE_DIR), FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	var game := GameManager.game
	await _press_escape()
	PauseMenu.load_button.pressed.emit()
	var button := _slots().get_slot_button(2)
	assert_eq(button.text, "Slot 2    Damaged save")
	assert_true(button.disabled)
	var result := GameManager.load_game(2)
	assert_false(result.ok)
	assert_same(GameManager.game, game, "a bad load leaves the running game alone")


func test_saving_is_disabled_during_combat() -> void:
	var view := await _start_overworld()
	var world := GameManager.game.overworld
	var group := -1
	for object_id: int in world.objects:
		if world.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			group = object_id
			break
	world.place_party(world.objects[group]["tile"])
	view.show_state(world)
	var deployment := GameManager.start_overworld_battle(group)
	assert_not_null(deployment)
	await _settle()
	assert_false(GameManager.can_save(), "no saving on the deployment screen")
	assert_not_null(ForceBattle.fight(deployment))
	await wait_until(func() -> bool: return SceneRouter.current is BattleView, 3.0, "combat opens")
	await _settle()
	assert_false(GameManager.can_save())
	assert_eq(GameManager.save_game(1), ERR_BUSY, "GameManager refuses too")
	assert_false(GameManager.slot_exists(1))
	await _press_escape()
	assert_true(PauseMenu.is_open(), "Esc opens the menu in battle")
	assert_true(PauseMenu.save_button.disabled, "Save is greyed out")
	assert_true(PauseMenu.save_note.visible, "with a note")
	assert_false(PauseMenu.load_button.disabled, "Load still works")
	# Even if the slot list is opened in save mode, every slot is disabled.
	_slots().open(SaveLoadMenu.Mode.SAVE)
	for slot in range(1, 4):
		assert_true(_slots().get_slot_button(slot).disabled)
	assert_string_contains(_slots().status_label.text, "disabled during battles")
	PauseMenu.close()


func test_loading_during_combat_drops_the_battle() -> void:
	var view := await _start_overworld()
	var saved_tile := GameManager.game.overworld.get_party_tile()
	assert_eq(GameManager.save_game(1), OK)
	var world := GameManager.game.overworld
	var group := -1
	for object_id: int in world.objects:
		if world.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			group = object_id
			break
	world.place_party(world.objects[group]["tile"])
	view.show_state(world)
	ForceBattle.fight(GameManager.start_overworld_battle(group))
	await wait_until(func() -> bool: return SceneRouter.current is BattleView, 3.0, "combat opens")
	await _settle()
	await _press_escape()
	PauseMenu.load_button.pressed.emit()
	_slots().get_slot_button(1).pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back on the overworld")
	assert_null(GameManager.battle, "battle dropped")
	assert_false(GameManager.game.is_battle_pending())
	assert_eq(GameManager.game.overworld.get_party_tile(), saved_tile)
	assert_true(GameManager.game.overworld.objects.has(group), "the group is still on the map")
	assert_true(GameManager.can_save())


func test_save_and_load_in_a_dungeon_returns_to_the_same_spot() -> void:
	await _start_overworld()
	var game := GameManager.game
	var entrance := -1
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_DUNGEON_ENTRANCE:
			entrance = object_id
			break # the one in the first region, where no story moment waits
	game.overworld.place_party(game.overworld.objects[entrance]["tile"])
	assert_true(GameManager.enter_dungeon(entrance))
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "dungeon opens")
	var dungeon_view := SceneRouter.current as DungeonView
	var spot := Vector3(dungeon_view.player.position.x, dungeon_view.player.position.y, dungeon_view.player.position.z)
	game.dungeon.set_player_pose(spot, 0.75)
	dungeon_view.player.place(spot, 0.75)
	await _save_through_menu(2)
	assert_eq(GameManager.read_slot(2).state.location, GameState.Location.DUNGEON)
	assert_string_contains(PauseMenu.slots.describe_slot(2)["text"], "(dungeon)")
	assert_true(GameManager.leave_dungeon())
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "left the dungeon")
	var result := GameManager.load_game(2)
	assert_true(result.ok, result.error)
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "dungeon opens again")
	var view := SceneRouter.current as DungeonView
	assert_eq(GameManager.game.location, GameState.Location.DUNGEON)
	assert_eq(GameManager.dungeon_layout.id, GameManager.game.dungeon.dungeon_id)
	assert_almost_eq(view.player.position.x, spot.x, 0.01)
	assert_almost_eq(view.player.position.z, spot.z, 0.01)
	assert_almost_eq(view.player.get_yaw(), 0.75, 0.001)


func test_quit_goes_to_the_main_menu() -> void:
	await _start_overworld()
	await _press_escape()
	PauseMenu.quit_button.pressed.emit()
	assert_false(PauseMenu.is_open())
	assert_null(GameManager.game, "game ended")
	await _settle()
	assert_eq(SceneRouter.current.scene_file_path, SceneRouter.MAIN_MENU_SCENE)
