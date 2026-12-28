extends GutTest
## Scene tests for M12-T2: the level-up screen after a played or auto-resolved victory, the picked card reaching
## the collection and the Cards screen, several levels at once, and a choice left pending in a save.

const SAVE_DIR := "user://test_level_up"

const PickLevelUp := preload("res://tests/fixtures/pick_level_up.gd")

var _content: Content
var _host: Node


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_host = Node.new()
	add_child_autofree(_host)
	SceneRouter.host = _host
	SceneRouter.animate_combat = false
	SceneRouter.capture_mouse = false
	GameManager.save_dir = SAVE_DIR
	get_tree().root.size = Vector2i(1280, 720)
	GameManager.end_game()
	GameManager.new_game(2) # a seed that does not roll the 1% defeat


func after_each() -> void:
	GameManager.end_game()
	SceneRouter.host = null
	SceneRouter.current = null
	SceneRouter.animate_combat = true
	SceneRouter.capture_mouse = true
	GameManager.save_dir = SaveSystem.SAVE_DIR
	DirAccess.remove_absolute(SaveSystem.slot_path(1, SAVE_DIR))


func _screen() -> LevelUpScreen:
	return LevelUpMenu.screen


## Fights the first enemy group of the map and auto-resolves it on the deployment screen, then reads the result.
func _win_by_auto(xp_before: int) -> void:
	var game := GameManager.game
	game.commander.xp = xp_before
	game.army.set_creature_count(&"swordsman", 500) # too many to lose
	var group := -1
	for object_id: int in game.overworld.objects:
		if game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
			group = object_id
			break
	game.overworld.party_pos = game.overworld.get_object_pos(group)
	var view := GameManager.start_overworld_battle(group)
	view.place(game.army.find_stack(&"swordsman"), Vector2i(2, 4))
	view.place(game.army.find_stack(&"bowman"), Vector2i(0, 3))
	view.open_auto()
	view.auto_panel.confirmed.emit()
	assert_true(view._auto_battle.is_battle_over and view._auto_battle.get_result().outcome == Ids.SIDE_HERO,
		"the seeded auto battle is a victory")
	view.auto_panel.continued.emit()
	await wait_process_frames(3)
	assert_true(StoryMenu.reward_panel.visible, "the reward comes first")
	PickLevelUp.close_story_panel()


func _click(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		get_tree().root.push_input(event)
	await wait_process_frames(2)


func _give_levels(amount: int) -> void:
	var game := GameManager.game
	HeroProgression.add_xp(game.commander, amount, _content.cards, game.rng, _content.rules)


func test_a_click_on_a_card_adds_it_to_the_collection_and_closes_the_screen() -> void:
	var game := GameManager.game
	_give_levels(700)
	GameManager.show_next_panel()
	await wait_process_frames(2)
	assert_true(LevelUpMenu.is_open())
	assert_true(get_tree().paused, "nothing moves behind the choice")
	assert_eq(_screen().title, "Level 2!")
	assert_eq(_screen().gains_line.hint, "+40 HP, +2 Knowledge")
	var offer := game.commander.get_offer()
	assert_eq(_screen().cards.get_child_count(), 3)
	assert_false(_screen().close_button.visible, "the choice cannot be skipped")
	var copies := _copies(offer[1])
	await _click(_screen().get_card_button(offer[1]))
	assert_eq(_copies(offer[1]), copies + 1)
	assert_true(game.commander.pending_offers.is_empty())
	assert_false(LevelUpMenu.is_open())
	assert_false(get_tree().paused)
	var character_screen := (load("res://src/scenes/ui/character_screen.tscn") as PackedScene).instantiate() as CharacterScreen
	add_child_autofree(character_screen)
	character_screen.open(game, _content)
	var rows := CharacterScreen.describe_pool(game.collection, _content).filter(
		func(entry: Dictionary) -> bool: return entry["card_id"] == offer[1])
	assert_eq(rows[0]["count"], copies + 1)
	assert_not_null(character_screen.tiles.get_node_or_null("Card_%s" % offer[1]))


func _copies(card_id: StringName) -> int:
	var collection := GameManager.game.collection
	return collection.get_instance_ids().filter(
		func(instance_id: int) -> bool: return collection.get_card_id(instance_id) == card_id).size()


func test_two_levels_are_picked_one_after_the_other() -> void:
	var game := GameManager.game
	_give_levels(2800)
	GameManager.show_next_panel()
	assert_eq(_screen().title, "Level 2!")
	_screen().get_card_button(game.commander.get_offer()[0]).pressed.emit()
	assert_true(LevelUpMenu.is_open())
	assert_eq(_screen().title, "Level 3!")
	assert_eq(_screen().gains_line.hint, "+40 HP, +2 Ability Power, room for one more hero in battle")
	_screen().get_card_button(game.commander.get_offer()[0]).pressed.emit()
	assert_false(LevelUpMenu.is_open())


func test_an_auto_combat_victory_that_levels_up_opens_the_screen_over_the_overworld() -> void:
	await _win_by_auto(699)
	assert_true(SceneRouter.current is OverworldView)
	var commander := GameManager.game.commander
	assert_gt(commander.level, 1)
	assert_eq(commander.pending_offers.size(), commander.level - 1)
	assert_true(LevelUpMenu.is_open())
	assert_eq(_screen().title, "Level 2!")
	assert_eq(_screen().cards.get_child_count(), 4, "one skill of the class of the commander and three others")


func test_a_victory_without_a_level_up_opens_nothing() -> void:
	GameManager.game.commander.level = 20 # the next level is far out of reach
	await _win_by_auto(0)
	assert_eq(GameManager.game.commander.level, 20)
	assert_false(LevelUpMenu.is_open())


func test_a_victory_in_the_dungeon_opens_the_screen_over_the_dungeon() -> void:
	var game := GameManager.game
	var dungeon_view := (load("res://src/scenes/dungeon/dungeon.tscn") as PackedScene).instantiate() as DungeonView
	dungeon_view.get_node("Player").capture_mouse = false
	SceneRouter.current = dungeon_view
	_host.add_child(dungeon_view) # opened alone: it takes the game into the first dungeon
	await wait_process_frames(2)
	game.commander.xp = 699
	game.army.set_creature_count(&"swordsman", 500)
	var encounter: StringName = GameManager.dungeon_layout.encounters[0]["id"]
	var view := GameManager.start_dungeon_battle(encounter)
	var swords := game.army.find_stack(&"swordsman")
	for x in 12:
		for y in 12:
			if not view.deployment.is_deployed(swords) and view.deployment.check_place(swords, Vector2i(x, y)) == "":
				view.place(swords, Vector2i(x, y))
	view.open_auto()
	view.auto_panel.confirmed.emit()
	view.auto_panel.continued.emit()
	await wait_process_frames(3)
	assert_true(StoryMenu.reward_panel.visible, "the reward comes first")
	PickLevelUp.close_story_panel()
	assert_true(SceneRouter.current is DungeonView)
	assert_true(LevelUpMenu.is_open())


func test_esc_neither_skips_the_choice_nor_opens_the_pause_menu() -> void:
	_give_levels(700)
	SceneRouter.go_to_overworld()
	GameManager.show_next_panel()
	await wait_process_frames(2)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	get_tree().root.push_input(esc)
	await wait_process_frames(2)
	assert_true(LevelUpMenu.is_open())
	assert_false(PauseMenu.is_open())


func test_a_saved_pending_choice_comes_back_on_load_with_the_same_cards() -> void:
	_give_levels(700)
	var offer := GameManager.game.commander.get_offer()
	assert_eq(GameManager.save_game(1), OK)
	GameManager.end_game()
	assert_false(LevelUpMenu.is_open())
	assert_true(GameManager.load_game(1).ok)
	await wait_process_frames(2)
	assert_true(LevelUpMenu.is_open())
	assert_eq(GameManager.game.commander.get_offer(), offer)
	GameManager.end_game()
	assert_false(LevelUpMenu.is_open())
	assert_false(get_tree().paused)
