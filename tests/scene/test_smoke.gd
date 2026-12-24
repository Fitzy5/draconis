extends GutTest
## M8-T2 end-to-end smoke test: one run through the whole game loop, the way a player gets there, through
## the real scenes (GameManager, SceneRouter, PauseMenu; scenes go under a test node):
##   main menu New Game -> move the party (two clicks) -> walk into the nearest enemy group, days ending on
##   the HUD button as needed -> deploy and Fight -> the battle is auto-played (on the commander's turn every
##   card BattleAI would play is clicked in the hand, then BattleAI's choice for the active unit is sent as the
##   player's clicks and keys; enemy turns are the view's own AI)
##   -> Continue -> walk onto the dungeon entrance -> walk (real physics) down the corridor into the Pillar
##   Room enemies -> transition -> dungeon battle auto-played -> Continue -> walk back onto the exit ->
##   overworld -> Esc, Save to slot 1 -> move and end the day -> Esc, Load slot 1 -> the game equals what
##   was saved, field by field (SaveSystem.to_dict) and on screen.
## No battle is forced: both are played to the end by the rules. Seeded, so every run is the same.
## Saves go to a test folder, never the real one.

const SEED := 20261218
const TEST_SAVE_DIR := "user://test_saves_m8_t2"
const PILLAR := &"pillar_skeletons"
const MAX_DAYS := 12 ## Travel gives up after this many End Days (food runs out long before).
const MAX_ROADBLOCKS := 4 ## Enemy groups the walk to the dungeon may run into.
const MAX_PLAYER_TURNS := 600

const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const PickLevelUp := preload("res://tests/fixtures/pick_level_up.gd")

var _host: Node
var _cards_played := 0
var _hero_actions := 0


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


# --- overworld travel --------------------------------------------------------------------------------------

## Walks the party to a tile with the overworld's own clicks (preview, then move), pressing End Day on the
## HUD whenever today's stamina runs out. Returns true once the party stands on the tile, or once it walked
## into an enemy zone on the way (free movement, M13-T2: the battle then starts when the walk ends).
func _travel_to(target: Vector2i) -> bool:
	var view := SceneRouter.current as OverworldView
	var world := GameManager.game.overworld
	for day in MAX_DAYS:
		view.mouse_input.click_tile(target) # preview
		view.mouse_input.click_tile(target) # move as far as today's stamina pays for
		if world.get_party_tile() == target or view.is_arriving():
			return true
		view.hud.end_day_button.pressed.emit() # out of stamina for today
		await _settle()
	return world.get_party_tile() == target


## The enemy group with the cheapest path from the party.
func _nearest_group() -> int:
	var world := GameManager.game.overworld
	var best := -1
	var best_cost := INF
	for object_id: int in world.objects:
		if world.objects[object_id]["type"] != Ids.OBJECT_ENEMY_GROUP:
			continue
		var preview := world.preview_path_to(world.get_object_pos(object_id))
		if preview["zone_object_id"] == object_id and preview["cost"] < best_cost: # no other group on the way
			best = object_id
			best_cost = preview["cost"]
	return best


func _dungeon_entrance() -> int:
	var game := GameManager.game
	for object_id: int in game.overworld.objects:
		if game.get_dungeon_entrance(object_id) != &"":
			return object_id
	return -1


# --- battles -----------------------------------------------------------------------------------------------

## Waits until the player can give orders or the battle is over (the view plays enemy turns itself).
func _wait_for_player_or_end(view: BattleView) -> void:
	await wait_until(func() -> bool:
		return view.state.is_battle_over or view.battle_input.ready_unit() != null, 10.0, "player turn or battle end")


## Deploys, fights and plays the battle to its end the way a player would. Returns when the result shows.
func _auto_play() -> BattleView:
	var deployment := SceneRouter.current as DeploymentView
	await _settle()
	assert_not_null(ForceBattle.fight(deployment), "Fight begins the battle")
	await _settle()
	var view := SceneRouter.current as BattleView
	var state := view.state
	var guard := 0
	while not state.is_battle_over:
		guard += 1
		assert_lt(guard, MAX_PLAYER_TURNS, "battle should end")
		if guard >= MAX_PLAYER_TURNS:
			return view
		await _wait_for_player_or_end(view)
		if state.is_battle_over:
			break
		_play_cards(view)
		if state.is_battle_over:
			break
		var unit := state.get_active_stack()
		for action in BattleAI.choose_actions(state, unit.unit_id):
			await wait_until(func() -> bool: return not view.grid_view.is_animating(), 5.0, "walk done")
			assert_true(_send(view, action), "%s: %s accepted" % [unit.type.display_name, action.type])
			_hero_actions += 1
		await _settle()
	await wait_until(func() -> bool: return view.auto_panel.visible, 5.0, "result screen opens")
	return view


func _play_cards(view: BattleView) -> void:
	var state := view.state
	for i in 20:
		var card := BattleAI.choose_card(state)
		if card.is_empty():
			return
		var instance_id: int = card["instance_id"]
		var button := view.battle_hand.get_card_button(instance_id)
		if button == null:
			view.battle_hand.refresh()
			button = view.battle_hand.get_card_button(instance_id)
		button.pressed.emit()
		if view.battle_hand.selected == instance_id:
			if state.deck.get_card(instance_id).needs_tile_choice():
				view.battle_input.tile_picked.emit(card["target_tile"])
			else:
				view.battle_input.unit_picked.emit(card["target_id"])
		assert_false(state.deck.hand.has(instance_id), "the card was played")
		_cards_played += 1


## One order, given the way the player gives it.
func _send(view: BattleView, action: CombatAction) -> bool:
	var input := view.battle_input
	match action.type:
		CombatAction.MOVE:
			var size := view.state.get_active_stack().type.size
			return input.click_point(BattleGridView.footprint_center(action.tile, size))
		CombatAction.ATTACK:
			return input.click_unit(action.target_id)
		CombatAction.ABILITY:
			var turn := view.state.active_unit_id
			view.abilities.press(action.ability_id)
			if view.abilities.selected == action.ability_id:
				if input.picking_tile:
					input.tile_picked.emit(action.tile)
				else:
					input.unit_picked.emit(action.target_id)
			return view.state.is_battle_over or view.state.active_unit_id != turn
	return input.end_turn_with(action.type)


## Auto-plays the battle on screen, checks the player won, presses Continue, and returns the gold won.
func _win_battle() -> int:
	var view := await _auto_play()
	var result := view.state.get_result()
	assert_eq(result.outcome, Ids.SIDE_HERO, "the player wins (seed %d)" % SEED)
	var gold := GameState.victory_gold(result, GameManager.get_content().rules)
	view.auto_panel.ok_button.pressed.emit()
	PickLevelUp.pick_all()
	await _settle()
	return gold


# --- the run -----------------------------------------------------------------------------------------------

func test_new_game_to_save_and_load_end_to_end() -> void:
	# New game from the main menu.
	var menu := SceneRouter.go_to_main_menu() as Control
	await _settle()
	menu.new_game_seed = SEED
	(menu.get_node("%NewGameButton") as Button).pressed.emit()
	await _settle()
	var overworld := SceneRouter.current as OverworldView
	assert_not_null(overworld, "New Game opens the overworld")
	var game := GameManager.game
	assert_eq([game.army.stacks.size(), game.army.champions.size()], [3, 6])
	var full_day := OverworldNav.daily_stamina(game.army, GameManager.get_content().rules)
	assert_eq(game.collection.size(), 10)
	assert_eq(game.rng.get_seed(), SEED)
	var start_tile := game.overworld.get_party_tile()

	# Move the party one step (two clicks).
	var step := start_tile
	for offset: Vector2i in [Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN]:
		var tile := start_tile + offset
		if game.overworld.is_passable(tile) and game.overworld.get_object_at(tile) == -1:
			step = tile
			break
	assert_ne(step, start_tile, "a free tile next to the start")
	overworld.mouse_input.click_tile(step)
	assert_false(overworld.mouse_input.preview.is_empty(), "first click previews")
	overworld.mouse_input.click_tile(step)
	assert_eq(game.overworld.get_party_tile(), step, "second click moves")
	assert_lt(game.overworld.stamina, float(full_day), "stamina spent")

	# Overworld battle.
	var group := _nearest_group()
	assert_ne(group, -1, "an enemy group can be reached")
	var group_tile: Vector2i = game.overworld.objects[group]["tile"]
	var group_pos := game.overworld.get_object_pos(group)
	var gold_before := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	assert_true(await _travel_to(group_tile), "walked to the enemy group")
	await wait_until(func() -> bool: return SceneRouter.current is DeploymentView, 6.0, "overworld battle opens")
	var gold := await _win_battle()
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back on the overworld")
	PickLevelUp.pick_all()
	assert_false(game.overworld.objects.has(group), "the group is gone")
	assert_almost_eq(game.overworld.party_pos.distance_to(group_pos),
		GameManager.get_content().rules.enemy_zone_radius, 0.01, "stopped at the edge of the group's zone")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold_before + gold, "gold looted")
	assert_gt(game.collection.size(), 10, "cards looted")
	assert_false(game.is_defeated())

	# Into the dungeon.
	var entrance := _dungeon_entrance()
	var entrance_tile: Vector2i = game.overworld.objects[entrance]["tile"]
	# Free paths do not detour around enemy zones, so groups on the way are fought first (M13-T2).
	for i in MAX_ROADBLOCKS:
		assert_true(await _travel_to(entrance_tile), "walked toward the dungeon entrance")
		await wait_until(func() -> bool:
			return SceneRouter.current is DeploymentView or SceneRouter.current is DungeonView, 30.0, "arrived")
		if not SceneRouter.current is DeploymentView:
			break
		await _win_battle()
		await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back on the road")
		PickLevelUp.pick_all()
	var dungeon := SceneRouter.current as DungeonView
	assert_eq(game.location, GameState.Location.DUNGEON)
	await wait_physics_frames(2)

	# Down the corridor (start faces east) into the Pillar Room enemies.
	dungeon.player.scripted_move = Vector2(0.0, 1.0)
	await wait_until(func() -> bool: return dungeon.is_fighting(), 15.0, "enemies touched")
	dungeon.player.scripted_move = Vector2.ZERO
	await wait_until(func() -> bool: return SceneRouter.current is DeploymentView, 3.0, "dungeon battle opens")
	assert_eq(game.pending_encounter, {}, "not begun before Fight")
	await _win_battle()
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "back in the dungeon")
	PickLevelUp.pick_all()
	dungeon = SceneRouter.current as DungeonView
	assert_true(game.dungeon.is_encounter_defeated(PILLAR), "Pillar Room cleared")
	assert_null(dungeon.get_encounter_trigger(PILLAR))
	await wait_physics_frames(2)

	# Back west along the corridor onto the exit.
	dungeon.player.scripted_move = Vector2(0.0, -1.0)
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 15.0, "exit reached")
	overworld = SceneRouter.current as OverworldView
	assert_eq(game.location, GameState.Location.OVERWORLD)
	assert_eq(game.overworld.get_party_tile(), entrance_tile, "out on the entrance tile")

	# Save to slot 1 through the pause menu.
	await _press_escape()
	assert_true(PauseMenu.is_open(), "Esc opens the pause menu")
	assert_false(PauseMenu.save_button.disabled)
	PauseMenu.save_button.pressed.emit()
	PauseMenu.slots.get_slot_button(1).pressed.emit()
	assert_eq(PauseMenu.slots.status_label.text, "Saved to slot 1.")
	await _press_escape()
	await _press_escape()
	assert_false(PauseMenu.is_open())
	var saved := SaveSystem.to_dict(game)

	# Change things: walk off and end the day.
	var away := entrance_tile
	for offset: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		var tile := entrance_tile + offset
		if game.overworld.is_passable(tile) and game.overworld.get_object_at(tile) == -1:
			away = tile
			break
	overworld.mouse_input.click_tile(away)
	overworld.mouse_input.click_tile(away)
	overworld.hud.end_day_button.pressed.emit()
	assert_ne(SaveSystem.to_dict(game), saved, "the game moved on")

	# Load slot 1 through the pause menu.
	await _press_escape()
	PauseMenu.load_button.pressed.emit()
	PauseMenu.slots.get_slot_button(1).pressed.emit()
	await _settle()
	assert_false(PauseMenu.is_open(), "the menu closes on load")
	var loaded := GameManager.game
	assert_not_same(loaded, game, "a new game object from the file")
	var loaded_dict := SaveSystem.to_dict(loaded)
	for key: String in saved:
		assert_eq(JSON.stringify(loaded_dict[key]), JSON.stringify(saved[key]), "'%s' matches the save" % key)
	assert_eq(loaded_dict.keys().size(), saved.keys().size())
	assert_eq(loaded.overworld.get_party_tile(), entrance_tile)
	for i in loaded.army.champions.size():
		var champion := loaded.army.champions[i]
		assert_eq(champion.type.id, game.army.champions[i].type.id)
		assert_eq(champion.top_hp, int(saved["army"]["champions"][i]["hp"]), "%s HP as saved" % champion.type.id)
	assert_eq(loaded.rng.get_state(), int(saved["rng"]["state"]), "dice continue where the save left them")
	assert_eq(loaded.collection.size(), game.collection.size())
	var view := SceneRouter.current as OverworldView
	assert_not_null(view, "the overworld is on screen")
	assert_same(view.state, loaded.overworld)
	assert_eq(OverworldView.world_to_tile(view.get_node("Party").position), entrance_tile, "marker where saved")
	gut.p("smoke run: %d hero actions, %d cards played, day %d, gold %d, %d cards owned" % [_hero_actions,
		_cards_played, loaded.overworld.day, loaded.overworld.get_resource(Ids.RESOURCE_GOLD),
		loaded.collection.size()])
	assert_gt(_cards_played, 0, "cards were played in the battles")
