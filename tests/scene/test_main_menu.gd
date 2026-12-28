extends GutTest
## M8-T1 scene test: main menu (New Game, Continue, Quit), the game over screen (Load Last Save, Main Menu)
## and the overworld Cards panel, through GameManager and SceneRouter (scenes go under a test node).
## Buttons are pressed by emitting `pressed`; keys and clicks on and beside the cards panel are sent as
## real input events through the viewport. Saves go to a test folder, never the real one.

const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const SEED := 8181
const TEST_SAVE_DIR := "user://test_saves_m8_t1"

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


func _click(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
	await get_tree().process_frame


func _main_menu() -> Control:
	var menu := SceneRouter.go_to_main_menu() as Control
	await _settle()
	return menu


func _button(scene: Node, unique_name: String) -> Button:
	return scene.get_node("%" + unique_name) as Button


## Writes a game to a slot file with a chosen save time (seconds), as save_to_slot would.
func _write_save(state: GameState, slot: int, saved_at: int) -> void:
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)
	var file := FileAccess.open(SaveSystem.slot_path(slot, TEST_SAVE_DIR), FileAccess.WRITE)
	file.store_string(SaveSystem.to_json(state, saved_at))
	file.close()


func _game(day: int, tile: Vector2i) -> GameState:
	var data := GameManager.get_content()
	var state := GameState.new_game(data, GameState.default_starter_cards(data),
		SEED)
	state.overworld.day = day
	assert_true(state.overworld.place_party(tile), "test tile %s is free" % tile)
	return state


func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	get_viewport().push_input(event)
	await _settle()


# --- new game ---------------------------------------------------------------------------------------------

func test_new_game_opens_overworld_with_the_starter_army_and_cards() -> void:
	var menu := await _main_menu()
	assert_eq(menu.name, &"MainMenu")
	_button(menu, "NewGameButton").pressed.emit()
	(menu.get_node("%ClassPanel") as ClassPanel).get_button(&"commander").pressed.emit()
	await _settle()
	assert_true(SceneRouter.current is OverworldView, "overworld opened")
	var game := GameManager.game
	assert_not_null(game)
	var rules := GameManager.get_content().rules
	var view := SceneRouter.current as OverworldView
	assert_same(view.state, game.overworld, "the overworld shows the new game")
	assert_eq(game.location, GameState.Location.OVERWORLD)
	assert_eq(game.overworld.day, 1)
	assert_eq(game.army.champions.size(), rules.starter_champions.size(), "one champion")
	for i in game.army.champions.size():
		assert_eq(game.army.champions[i].type.id, rules.starter_champions[i], "champions in the rules' order")
		assert_eq(game.army.champions[i].top_hp, game.army.champions[i].type.hp, "full HP")
	for stack in game.army.stacks:
		assert_eq(stack.count, rules.starter_army[stack.type.id], "%s count from the rules" % stack.type.id)
	assert_eq(game.collection.size(), 10, "10 starter cards")
	assert_eq(game.collection.get_equipped_ids().size(), 10, "all in the pool")
	var owned: Array[StringName] = []
	for instance_id in game.collection.get_instance_ids():
		owned.append(game.collection.get_card_id(instance_id))
	var expected := rules.starter_cards.duplicate()
	owned.sort()
	expected.sort()
	assert_eq(owned, expected, "the starter cards from the rules data")


func test_two_new_games_differ_in_seed_but_not_in_army() -> void:
	var menu := await _main_menu()
	_button(menu, "NewGameButton").pressed.emit()
	(menu.get_node("%ClassPanel") as ClassPanel).get_button(&"commander").pressed.emit()
	await _settle()
	var first := GameManager.game
	assert_gt(first.rng.get_seed(), 0, "seed picked from the clock")
	GameManager.quit_to_main_menu()
	await _settle()
	assert_null(GameManager.game)
	_button(SceneRouter.current, "NewGameButton").pressed.emit()
	(SceneRouter.current.get_node("%ClassPanel") as ClassPanel).get_button(&"commander").pressed.emit()
	await _settle()
	assert_not_same(GameManager.game, first, "a fresh game")
	assert_eq(GameManager.game.collection.size(), 10)
	assert_eq(GameManager.game.army.champions.size(), 1)


# --- continue ---------------------------------------------------------------------------------------------

func test_continue_is_hidden_without_a_save() -> void:
	var menu := await _main_menu()
	assert_false(_button(menu, "ContinueButton").visible, "no save, no Continue")
	assert_false((menu.get_node("%ContinueInfo") as Label).visible)
	assert_true(_button(menu, "NewGameButton").visible)
	assert_eq(GameManager.newest_save_slot(), 0)


func test_continue_is_hidden_when_the_only_save_is_damaged() -> void:
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)
	var file := FileAccess.open(SaveSystem.slot_path(2, TEST_SAVE_DIR), FileAccess.WRITE)
	file.store_string("{\"version\": 3, \"army\": ")
	file.close()
	var menu := await _main_menu()
	assert_true(GameManager.slot_exists(2))
	assert_false(_button(menu, "ContinueButton").visible, "a damaged save cannot be continued")


func test_continue_says_when_the_only_saves_are_from_an_older_version() -> void:
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)
	assert_eq(DirAccess.copy_absolute(ProjectSettings.globalize_path("res://tests/fixtures/saves/old_save_v1.json"),
		ProjectSettings.globalize_path(SaveSystem.slot_path(1, TEST_SAVE_DIR))), OK)
	var menu := await _main_menu()
	assert_false(_button(menu, "ContinueButton").visible, "an old save cannot be continued")
	var info := menu.get_node("%ContinueInfo") as Label
	assert_true(info.visible)
	assert_string_contains(info.text, "older version")
	assert_eq(GameManager.newest_save_slot(), 0)
	# A save of this version wins over the note.
	_write_save(_game(2, Vector2i(6, 34)), 2, 1797000000)
	menu = await _main_menu()
	assert_true(_button(menu, "ContinueButton").visible)
	assert_string_starts_with((menu.get_node("%ContinueInfo") as Label).text, "Slot 2")


func test_continue_loads_the_newest_save_not_the_last_slot() -> void:
	var older := _game(2, Vector2i(6, 34))
	var newest := _game(5, Vector2i(5, 33))
	newest.overworld.add_resource(Ids.RESOURCE_GOLD, 9)
	_write_save(older, 3, 1797000000)
	_write_save(newest, 1, 1797500000)
	var damaged := FileAccess.open(SaveSystem.slot_path(2, TEST_SAVE_DIR), FileAccess.WRITE)
	damaged.store_string("not json")
	damaged.close()
	assert_eq(GameManager.newest_save_slot(), 1, "slot 1 has the latest saved_at; slot 2 is damaged")
	var menu := await _main_menu()
	var continue_button := _button(menu, "ContinueButton")
	assert_true(continue_button.visible, "Continue shown")
	assert_eq((menu.get_node("%ContinueInfo") as Label).text,
		"Slot 1 · Day 5 · %s" % SaveLoadMenu.format_timestamp(1797500000))
	continue_button.pressed.emit()
	await _settle()
	assert_true(SceneRouter.current is OverworldView, "overworld opened")
	var game := GameManager.game
	assert_eq(game.overworld.day, 5)
	assert_eq(game.overworld.get_party_tile(), Vector2i(5, 33))
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), newest.overworld.get_resource(Ids.RESOURCE_GOLD))
	assert_same((SceneRouter.current as OverworldView).state, game.overworld)


func test_continue_into_a_dungeon_save_opens_the_dungeon() -> void:
	var state := _game(3, Vector2i(5, 34))
	var entrance := -1
	for object_id: int in state.overworld.objects:
		if state.get_dungeon_entrance(object_id) != &"":
			entrance = object_id
	state.overworld.place_party(state.overworld.objects[entrance]["tile"])
	var layout := DungeonData.load_file(DungeonData.path_for(state.get_dungeon_entrance(entrance)))
	assert_true(state.enter_dungeon(entrance, layout))
	_write_save(state, 2, 1797400000)
	var menu := await _main_menu()
	assert_string_contains((menu.get_node("%ContinueInfo") as Label).text, "Slot 2 · Day 3 (dungeon)")
	_button(menu, "ContinueButton").pressed.emit()
	await _settle()
	assert_true(SceneRouter.current is DungeonView, "dungeon opened")
	assert_eq(GameManager.game.location, GameState.Location.DUNGEON)
	assert_eq(GameManager.game.overworld.day, 3)


func test_newest_save_tie_picks_the_lower_slot() -> void:
	_write_save(_game(2, Vector2i(6, 34)), 3, 1797000000)
	_write_save(_game(4, Vector2i(5, 33)), 2, 1797000000)
	assert_eq(GameManager.newest_save_slot(), 2)
	assert_true(GameManager.load_newest_save().ok)
	await _settle()
	assert_eq(GameManager.game.overworld.day, 4)


func test_load_newest_save_without_saves_changes_nothing() -> void:
	var result := GameManager.load_newest_save()
	assert_false(result.ok)
	assert_eq(result.error, "no save to load")
	assert_null(GameManager.game)
	assert_null(SceneRouter.current, "no scene opened")


func test_quit_button_asks_to_quit() -> void:
	var menu := await _main_menu()
	menu.quit_on_request = false
	watch_signals(menu)
	_button(menu, "QuitButton").pressed.emit()
	assert_signal_emitted(menu, "quit_requested")


# --- game over --------------------------------------------------------------------------------------------

## Starts a game, saves it (through GameManager) where the party stands, walks away, then wipes the party
## in a real overworld battle opened through GameManager. Returns the saved party tile.
func _save_then_wipe() -> Vector2i:
	GameManager.new_game(SEED)
	SceneRouter.go_to_overworld()
	await _settle()
	var game := GameManager.game
	var saved_tile := game.overworld.get_party_tile()
	assert_eq(GameManager.save_game(2), OK)
	var group := -1
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			group = object_id
	game.overworld.place_party(game.overworld.objects[group]["tile"])
	var deployment := GameManager.start_overworld_battle(group)
	assert_not_null(deployment, "battle started")
	await _settle()
	var battle := ForceBattle.fight(deployment)
	await _settle()
	var view := SceneRouter.current as BattleView
	view.play_enemies = false
	ForceBattle.lose(battle)
	await wait_until(func() -> bool: return view.auto_panel.visible, 3.0, "result screen")
	view.auto_panel.ok_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current != null and SceneRouter.current.name == &"GameOver",
		3.0, "game over screen")
	assert_true(GameManager.game.is_defeated())
	return saved_tile


func test_game_over_load_last_save_restores_the_saved_game() -> void:
	var saved_tile: Vector2i = await _save_then_wipe()
	var screen := SceneRouter.current
	var load_button := _button(screen, "LoadButton")
	assert_false(load_button.disabled, "a save exists")
	assert_string_starts_with((screen.get_node("%LoadInfo") as Label).text, "Slot 2 · Day 1")
	load_button.pressed.emit()
	await _settle()
	assert_true(SceneRouter.current is OverworldView, "back on the overworld")
	var game := GameManager.game
	assert_false(game.is_defeated(), "the saved commander is alive")
	assert_eq(game.overworld.get_party_tile(), saved_tile, "where it was saved")
	assert_eq(game.commander.current_hp, game.commander.get_max_hp(GameManager.get_content().rules))
	assert_eq(game.army.find_stack(&"swordsman").count, 10, "the lost creatures are back")
	assert_null(GameManager.battle)


func test_game_over_without_a_save_offers_only_main_menu() -> void:
	GameManager.new_game(SEED)
	SceneRouter.go_to_game_over()
	await _settle()
	var screen := SceneRouter.current
	assert_true(_button(screen, "LoadButton").disabled)
	assert_eq((screen.get_node("%LoadInfo") as Label).text, "No saved game yet.")
	_button(screen, "LoadButton").pressed.emit() # a disabled button's signal still fires: must change nothing
	await _settle()
	assert_eq(SceneRouter.current, screen, "still on game over")
	_button(screen, "MenuButton").pressed.emit()
	await _settle()
	assert_eq(SceneRouter.current.name, &"MainMenu")
	assert_null(GameManager.game, "game ended")


# --- cards screen -----------------------------------------------------------------------------------------

func test_character_screen_lists_the_collection() -> void:
	GameManager.new_game(SEED)
	var view := SceneRouter.go_to_overworld()
	await _settle()
	var hud := view.hud
	assert_false(hud.character_screen.visible)
	hud.character_button.pressed.emit()
	assert_true(hud.character_screen.visible, "Spells opens the screen")
	var game := GameManager.game
	var entries := CharacterScreen.describe_pool(game.collection, GameManager.get_content())
	var total := 0
	var kinds := {}
	for card_id: StringName in GameManager.get_content().rules.starter_cards:
		kinds[card_id] = int(kinds.get(card_id, 0)) + 1
	assert_eq(entries.size(), kinds.size(), "one row per kind of card")
	for entry in entries:
		total += int(entry["count"])
		assert_eq(entry["count"], kinds[entry["card_id"]], "%s copies" % entry["card_id"])
		assert_eq(entry["drawn"], entry["count"])
		var data := GameManager.get_content().cards.get_by_id(entry["card_id"]) as CardData
		assert_eq(entry["name"], data.display_name)
		assert_eq(entry["cost"], data.cost)
	assert_eq(total, 10)
	assert_eq(hud.character_screen.tiles.get_child_count(), kinds.size())
	assert_eq(hud.character_screen.summary_line.hint, "10 ability cards. You draw 5 each turn in battle.")
	var spark := hud.character_screen.tiles.get_node("Card_spark")
	assert_eq((spark.find_child("Count", true, false) as Label).text, "5")
	assert_string_starts_with(spark.tooltip_text, "Spark\n")
	game.collection.add_card(&"battle_cry")
	hud.character_screen.refresh()
	var battle_cry := hud.character_screen.tiles.get_node("Card_battle_cry")
	var cry_text: String = battle_cry.tooltip_text.replace("\n", " ")
	assert_string_contains(cry_text, "Overworld only")
	assert_eq(cry_text.count("Overworld only"), 1, "said once, not repeated after the rules text")


func test_character_screen_shows_loot_and_unequipped_cards() -> void:
	GameManager.new_game(SEED)
	var view := SceneRouter.go_to_overworld()
	await _settle()
	var collection := GameManager.game.collection
	collection.add_card(&"soothe")
	var first_spark := -1
	for instance_id in collection.get_instance_ids():
		if collection.get_card_id(instance_id) == &"spark":
			first_spark = instance_id
			break
	assert_true(collection.unequip(first_spark))
	view.hud.toggle_party(view.hud.character_screen)
	assert_eq(view.hud.character_screen.summary_line.hint, "10 ability cards. You draw 5 each turn in battle.")
	var soothe := view.hud.character_screen.tiles.get_node("Card_soothe")
	assert_eq((soothe.find_child("Count", true, false) as Label).text, "6")
	var spark := view.hud.character_screen.tiles.get_node("Card_spark")
	assert_string_contains(spark.tooltip_text, "1 not drawn")
	assert_eq((spark.find_child("Count", true, false) as Label).text, "4/5")


func test_character_screen_keys_and_it_blocks_clicks_on_itself() -> void:
	var headless_size := get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720) # headless windows are tiny; the panel would cover it all
	GameManager.new_game(SEED)
	var view := SceneRouter.go_to_overworld()
	await _settle()
	var hud := view.hud
	await _key(KEY_C)
	assert_true(hud.character_screen.visible, "C opens it")
	await _click(hud.character_screen.get_global_rect().get_center())
	assert_true(view.mouse_input.preview.is_empty(), "a click on the panel does not reach the map")
	hud.character_screen.position.x = 700 # off the ground the party can walk to
	await _click(Vector2(600, 360)) # ground left of the panel
	assert_false(view.mouse_input.preview.is_empty(), "the map beside the floating panel still takes clicks")
	view.mouse_input.clear_preview()
	await _key(KEY_ESCAPE)
	assert_false(hud.character_screen.visible, "Esc closes it")
	assert_false(PauseMenu.is_open(), "and does not open the pause menu")
	await _key(KEY_C)
	assert_true(hud.character_screen.visible)
	await _key(KEY_C)
	assert_false(hud.character_screen.visible, "C again closes it")
	hud.character_button.pressed.emit()
	hud.character_screen.close_button.pressed.emit()
	assert_false(hud.character_screen.visible, "Close closes it")
	get_tree().root.size = headless_size


func test_describe_arenas() -> void:
	assert_eq(CharacterScreen.describe_arenas([Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON] as Array[StringName]), "")
	assert_eq(CharacterScreen.describe_arenas([Ids.ARENA_OVERWORLD] as Array[StringName]), "Overworld only")
	assert_eq(CharacterScreen.describe_arenas([Ids.ARENA_DUNGEON] as Array[StringName]), "Dungeon only")
