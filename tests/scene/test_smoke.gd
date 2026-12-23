extends GutTest
## M8-T2 end-to-end smoke test: one run through the whole game loop, the way a player gets there, through
## the real scenes (GameManager, SceneRouter, PauseMenu; scenes go under a test node):
##   main menu New Game -> move the party (two clicks) -> walk into the nearest enemy group, days ending on
##   the HUD button as needed -> the battle is auto-played (every hero turn: one card if one can be played,
##   then the EnemyAI's choice for that hero sent as the player's clicks; enemy turns are the view's own AI)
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
const MAX_BATTLE_ROUNDS := 50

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
		if world.party_tile == target or view.is_arriving():
			return true
		view.hud.end_day_button.pressed.emit() # out of stamina for today
		await _settle()
	return world.party_tile == target


## The enemy group with the cheapest path from the party.
func _nearest_group() -> int:
	var world := GameManager.game.overworld
	var best := -1
	var best_cost := 1 << 30
	for object_id: int in world.objects:
		if world.objects[object_id]["type"] != Ids.OBJECT_ENEMY_GROUP:
			continue
		var preview := world.preview_path(world.objects[object_id]["tile"])
		if not preview["path"].is_empty() and preview["cost"] < best_cost:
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

## Waits until a hero can take orders or the battle is over (the view plays enemy turns itself).
func _wait_for_hero_or_end(view: CombatView) -> void:
	await wait_until(func() -> bool:
		return view.state.is_over() or view.mouse_input.active_hero() != null, 5.0, "hero turn or battle end")


## Plays a battle to its end the way a player would: on each hero turn, one playable card (first card,
## first target the input offers), then the EnemyAI's plan for that hero sent as clicks and keys through
## CombatInput. Returns when the result screen shows.
func _auto_play(view: CombatView) -> void:
	var state := view.state
	var guard := 0
	while not state.is_over():
		guard += 1
		assert_lt(guard, MAX_BATTLE_ROUNDS * 12, "battle should end")
		if guard >= MAX_BATTLE_ROUNDS * 12:
			return
		await _wait_for_hero_or_end(view)
		if state.is_over():
			break
		var hero := view.mouse_input.active_hero()
		_play_one_card(view)
		if state.is_over() or state.get_active_unit() != hero:
			continue # the card won the battle
		var actions := EnemyAI.choose_actions(state, hero.unit_id)
		assert_false(actions.is_empty(), "the AI has a plan for %s" % hero.data.display_name)
		for action in actions:
			var sent := false
			match action.type:
				CombatAction.MOVE:
					sent = view.mouse_input.click_tile(action.tile)
				CombatAction.ATTACK:
					sent = view.mouse_input.click_tile(state.units[action.target_id].grid_pos)
				CombatAction.DEFEND, CombatAction.WAIT:
					sent = view.mouse_input.end_turn_with(action.type)
			assert_true(sent, "%s: %s accepted" % [hero.data.display_name, action.type])
			if not sent:
				return
			_hero_actions += 1
			await _settle()
			await wait_until(func() -> bool: return not view.is_busy(), 5.0, "walk done")
		if not state.is_over() and state.get_active_unit() == hero:
			# A plan of only a move leaves the turn open: end it as the player would.
			view.mouse_input.end_turn_with(CombatAction.WAIT)
			await _settle()
	await wait_until(func() -> bool: return view.result_panel.visible, 5.0, "result screen opens")


func _play_one_card(view: CombatView) -> void:
	var state := view.state
	if state.deck == null:
		return
	var playable := state.get_playable_cards()
	if playable.is_empty():
		return
	var before := state.deck.hand.size()
	var instance_id: int = playable[0]
	view.mouse_input.select_card(instance_id)
	if view.mouse_input.selected_card == instance_id:
		var targets := view.mouse_input.card_targets()
		assert_false(targets.is_empty(), "a playable card has a target")
		if targets.is_empty() or not view.mouse_input.target_card(targets[0]):
			view.mouse_input.cancel_card()
			return
	if not state.deck.hand.has(instance_id) or state.deck.hand.size() != before:
		_cards_played += 1


## Auto-plays the battle on screen, checks the heroes won, presses Continue, and returns the rewards.
func _win_battle(view: CombatView) -> BattleRewards:
	await _auto_play(view)
	var result := view.state.get_result()
	assert_eq(result.outcome, Ids.SIDE_HERO, "the heroes win (seed %d)" % SEED)
	var rewards := view.result_panel.rewards
	view.result_panel.continue_button.pressed.emit()
	await _settle()
	return rewards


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
	assert_eq(game.party.size(), 6)
	assert_eq(game.collection.size(), 10)
	assert_eq(game.rng.get_seed(), SEED)
	var start_tile := game.overworld.party_tile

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
	assert_eq(game.overworld.party_tile, step, "second click moves")
	assert_lt(game.overworld.stamina, GameManager.get_content().rules.stamina_per_day, "stamina spent")

	# Overworld battle.
	var group := _nearest_group()
	assert_ne(group, -1, "an enemy group can be reached")
	var group_tile: Vector2i = game.overworld.objects[group]["tile"]
	var group_pos := game.overworld.get_object_pos(group)
	var gold_before := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	assert_true(await _travel_to(group_tile), "walked to the enemy group")
	await wait_until(func() -> bool: return SceneRouter.current is CombatView, 6.0, "overworld battle opens")
	var battle := SceneRouter.current as CombatView
	assert_eq(battle.state.arena, Ids.ARENA_OVERWORLD)
	var rewards := await _win_battle(battle)
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back on the overworld")
	assert_false(game.overworld.objects.has(group), "the group is gone")
	assert_almost_eq(game.overworld.party_pos.distance_to(group_pos),
		GameManager.get_content().rules.enemy_zone_radius, 0.01, "stopped at the edge of the group's zone")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold_before + rewards.gold, "gold looted")
	assert_gt(game.collection.size(), 10, "cards looted")
	assert_false(game.is_party_wiped())

	# Into the dungeon.
	var entrance := _dungeon_entrance()
	var entrance_tile: Vector2i = game.overworld.objects[entrance]["tile"]
	# Free paths do not detour around enemy zones, so groups on the way are fought first (M13-T2).
	for i in MAX_ROADBLOCKS:
		assert_true(await _travel_to(entrance_tile), "walked toward the dungeon entrance")
		await wait_until(func() -> bool:
			return SceneRouter.current is CombatView or SceneRouter.current is DungeonView, 30.0, "arrived")
		if not SceneRouter.current is CombatView:
			break
		await _win_battle(SceneRouter.current as CombatView)
		await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back on the road")
	var dungeon := SceneRouter.current as DungeonView
	assert_eq(game.location, GameState.Location.DUNGEON)
	await wait_physics_frames(2)

	# Down the corridor (start faces east) into the Pillar Room enemies.
	dungeon.player.scripted_move = Vector2(0.0, 1.0)
	await wait_until(func() -> bool: return dungeon.is_fighting(), 15.0, "enemies touched")
	dungeon.player.scripted_move = Vector2.ZERO
	await wait_until(func() -> bool: return SceneRouter.current is CombatView, 3.0, "dungeon battle opens")
	battle = SceneRouter.current as CombatView
	assert_eq(battle.state.arena, Ids.ARENA_DUNGEON)
	assert_eq(Vector2i(battle.state.grid.width, battle.state.grid.height), Vector2i(6, 5))
	await _win_battle(battle)
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "back in the dungeon")
	dungeon = SceneRouter.current as DungeonView
	assert_true(game.dungeon.is_encounter_defeated(PILLAR), "Pillar Room cleared")
	assert_null(dungeon.get_encounter_trigger(PILLAR))
	await wait_physics_frames(2)

	# Back west along the corridor onto the exit.
	dungeon.player.scripted_move = Vector2(0.0, -1.0)
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 15.0, "exit reached")
	overworld = SceneRouter.current as OverworldView
	assert_eq(game.location, GameState.Location.OVERWORLD)
	assert_eq(game.overworld.party_tile, entrance_tile, "out on the entrance tile")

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
	assert_eq(loaded.overworld.party_tile, entrance_tile)
	for i in loaded.party.size():
		assert_eq(loaded.party[i].data.id, game.party[i].data.id)
		assert_eq(loaded.party[i].current_hp, int(saved["party"][i]["hp"]), "%s HP as saved" % loaded.party[i].data.id)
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
