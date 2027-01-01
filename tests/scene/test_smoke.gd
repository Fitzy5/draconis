extends GutTest
## M14-T2 end-to-end smoke test (first written in M8-T2): one run through the whole game loop, the way a player
## gets there, through the real scenes (GameManager, SceneRouter, PauseMenu, LevelUpMenu; scenes go under a
## test node):
##   main menu New Game -> move the party (two clicks) -> walk to the base -> buy Bowmen with the gold a new game has
##   -> walk onto the nearest encounter, days ending on the HUD button as needed ->
##   Step in -> deploy and Fight -> the battle is auto-played (on the commander's turn the
##   card BattleAI would play is clicked in the hand, on the Cleric's turn its ability, otherwise
##   BattleAI's choice for the active unit is sent as the player's clicks and keys; enemy turns are the view's
##   own AI) -> Continue -> level up, pick a card -> the next encounter is settled with Auto -> more recruits (given) -> walk onto the dungeon
##   entrance -> walk (real physics) down the corridor into the Pillar Room enemies -> dungeon battle auto-played
##   -> Continue -> walk back onto the exit -> overworld -> Esc, Save to slot 1 -> move and end the day -> Esc,
##   Load slot 1 -> the game equals what was saved, field by field (SaveSystem.to_dict) and on screen.
## No battle is forced: all are decided by the rules. Seeded, so every run is the same.
## Saves go to a test folder, never the real one.

const SEED := 20261234
const TEST_SAVE_DIR := "user://test_saves_smoke"
const PILLAR := &"pillar_skeletons"
const MAX_DAYS := 12 ## Travel gives up after this many End Days.
const MAX_ROADBLOCKS := 4 ## Enemy groups the walk to the dungeon may run into.
const MAX_PLAYER_TURNS := 600
const CHAMPION := &"cleric" ## Deployed in every battle.
const RECRUIT := &"bowman"

const ForceBattle := preload("res://tests/fixtures/force_battle_v2.gd")
const PickLevelUp := preload("res://tests/fixtures/pick_level_up.gd")

var _host: Node
var _cards_played := 0
var _hero_actions := 0
var _champion_abilities := 0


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
	StoryMenu.pause_tree = false # the test waits while an encounter's panel is open
	PauseMenu.close()


func after_each() -> void:
	PauseMenu.close()
	PauseMenu.pause_tree = true
	StoryMenu.pause_tree = true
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


## The encounter with the cheapest path from the party.
func _nearest_encounter() -> int:
	return _nearest(func(_id: int, entry: Dictionary, zone_id: int) -> bool:
		return entry["type"] == Ids.OBJECT_ENCOUNTER and zone_id == -1) # no guard on the way


## Walks onto an encounter and steps in from its panel. Returns when the deployment screen is up.
func _step_into(object_id: int) -> void:
	assert_true(await _travel_to(GameManager.game.overworld.objects[object_id]["tile"]), "walked to the encounter")
	await wait_until(func() -> bool: return StoryMenu.encounter_panel.visible, 30.0, "its story opens")
	StoryMenu.encounter_panel.step_in_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current is DeploymentView, 6.0, "the battle opens")


## The object with the cheapest path from the party for which `wanted(id, entry, enemy zone the path ends in)`.
func _nearest(wanted: Callable) -> int:
	var world := GameManager.game.overworld
	var best := -1
	var best_cost := INF
	for object_id: int in world.objects:
		var preview := world.preview_path_to(world.get_object_pos(object_id))
		if wanted.call(object_id, world.objects[object_id], preview["zone_object_id"]) and preview["cost"] < best_cost:
			best = object_id
			best_cost = preview["cost"]
	return best


func _dungeon_entrance() -> int:
	var game := GameManager.game
	for object_id: int in game.overworld.objects:
		if game.get_dungeon_entrance(object_id) != &"":
			return object_id
	return -1


# --- the base and the army --------------------------------------------------------------------------------

## Walks to the base and buys as many RECRUIT as some gold pays for.
func _recruit_at_base() -> void:
	var game := GameManager.game
	var view := SceneRouter.current as OverworldView
	game.overworld.add_resource(Ids.RESOURCE_GOLD, 400) # a new game has none
	var amount := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	var base := _nearest(func(_id: int, entry: Dictionary, _zone_id: int) -> bool:
		return entry["type"] == Ids.OBJECT_TOWN)
	assert_true(await _travel_to(game.overworld.objects[base]["tile"]), "walked home")
	var recruit := view.hud.base_screen
	await wait_until(func() -> bool: return recruit.visible, 5.0, "Recruit opens at the base")
	var count := game.army.find_stack(RECRUIT).count
	var row := recruit.rows[RECRUIT]
	(row.find_child("Max", true, false) as Button).pressed.emit()
	var bought := recruit.get_amount(RECRUIT)
	assert_gt(bought, 1)
	(row.find_child("Buy", true, false) as Button).pressed.emit()
	assert_eq(game.army.find_stack(RECRUIT).count, count + bought, "recruits joined the army")
	assert_lt(game.overworld.get_resource(Ids.RESOURCE_GOLD), amount, "and were paid for")
	recruit.close()


# --- battles -----------------------------------------------------------------------------------------------

## Waits until the player can give orders or the battle is over (the view plays enemy turns itself).
func _wait_for_player_or_end(view: BattleView) -> void:
	await wait_until(func() -> bool:
		return view.state.is_battle_over or view.battle_input.ready_unit() != null, 10.0, "player turn or battle end")


## CHAMPION first, then every unit there is room for.
func _deploy() -> DeploymentView:
	var view := SceneRouter.current as DeploymentView
	await _settle()
	assert_true(view.place(GameManager.game.army.get_champion(CHAMPION), Vector2i(0, 0)), "champion deployed")
	ForceBattle.deploy(view)
	return view


## Deploys, fights and plays the battle to its end the way a player would. Returns when the result shows.
func _auto_play() -> BattleView:
	var deployment := await _deploy()
	assert_not_null(deployment.confirm(), "Fight begins the battle")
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
		if _use_champion_ability(view):
			await _settle()
			continue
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
				view.battle_input.unit_picked.emit(card["target_id"] if card["target_id"] != BattleCards.NO_TARGET \
					else BattleCards.click_targets(state, state.deck.get_card(instance_id))[0])
		assert_false(state.deck.hand.has(instance_id), "the card was played")
		_cards_played += 1


## On the Cleric's turn: clicks its ability and a target for it when it can be paid. True when it was used: once a turn,
## the Cleric's other action is BattleAI's choice.
func _use_champion_ability(view: BattleView) -> bool:
	var state := view.state
	var unit := state.get_active_stack()
	if unit.type.id != CHAMPION:
		return false
	var ability := unit.type.abilities[0]
	var target := unit.unit_id
	if state.check_action(CombatAction.ability(unit.unit_id, ability.id, target)) != ActionResult.ERR_NONE:
		return false
	var mana := state.deck.mana
	view.abilities.refresh()
	view.abilities.get_ability_button(ability.id).pressed.emit()
	view.battle_input.unit_picked.emit(target)
	assert_eq(state.deck.mana, mana - ability.mana_cost, "the Cleric paid for it")
	_champion_abilities += 1
	return true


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
					input.unit_picked.emit(action.target_id if action.target_id != BattleCards.NO_TARGET \
						else BattleCards.click_targets(view.state, view.state.get_active_stack().type.get_ability(action.ability_id),
							view.state.get_active_stack().side)[0])
			return view.state.is_battle_over or view.state.active_unit_id != turn \
				or view.state.active_uses.has(CombatAction.ABILITY)
	return input.end_turn_with(action.type)


## Auto-plays the battle on screen, checks the player won, presses Continue, and returns the gold won.
func _win_battle() -> int:
	var view := await _auto_play()
	var result := view.state.get_result()
	assert_eq(result.outcome, Ids.SIDE_HERO, "the player wins (seed %d)" % SEED)
	var gold := GameState.victory_gold(result, GameManager.get_content().rules)
	view.auto_panel.ok_button.pressed.emit()
	_pick_level_ups()
	await _settle()
	return gold


## The same with the Auto button of the deployment screen: odds, Resolve, losses, Continue. This is one real roll
## (about 60% to win), so a rule change that shifts the dice can lose it: then pick another SEED. Returns -1 then.
func _win_with_auto() -> int:
	var view := await _deploy()
	view.army_panel.auto_button.pressed.emit()
	assert_string_starts_with(view.auto_panel.headline.plain, Glyph.WIN + " ")
	watch_signals(GameManager)
	view.auto_panel.ok_button.pressed.emit()
	if view.auto_panel.headline.plain != AutoPanel.WIN_TEXT:
		fail_test("auto combat was lost on an unlucky roll with seed %d: pick another SEED" % SEED)
		return -1
	view.auto_panel.ok_button.pressed.emit()
	assert_signal_emitted(GameManager, "battle_finished")
	var battle: BattleState = get_signal_parameters(GameManager, "battle_finished")[0]
	_pick_level_ups()
	await _settle()
	return GameState.victory_gold(battle.get_result(), GameManager.get_content().rules)


## Picks a card for every level just reached; the choice must be on screen whenever one is pending.
func _pick_level_ups() -> int:
	var game := GameManager.game
	var pending := game.commander.pending_offers.size()
	assert_true(StoryMenu.reward_panel.visible, "the reward comes first")
	PickLevelUp.close_story_panel()
	assert_eq(LevelUpMenu.is_open(), pending > 0, "the level-up choice shows when there is one")
	var cards := game.collection.size()
	var known := game.commander.skills.learned.size()
	var picked := PickLevelUp.pick_all()
	assert_eq(picked, pending)
	var gained := picked
	for skill: SkillData in game.commander.skills.learned.slice(known): # an ability of the skill tree (4e) is no card
		gained += skill.card_copies - 1
	assert_eq(game.collection.size(), cards + gained, "each pick adds its card or its ability")
	assert_true(game.commander.pending_offers.is_empty())
	return picked


# --- the run -----------------------------------------------------------------------------------------------

func test_new_game_to_save_and_load_end_to_end() -> void:
	# New game from the main menu.
	var menu := SceneRouter.go_to_main_menu() as Control
	await _settle()
	menu.new_game_seed = SEED
	(menu.get_node("%NewGameButton") as Button).pressed.emit()
	(menu.get_node("%ClassPanel") as ClassPanel).get_button(&"commander").pressed.emit()
	await _settle()
	var overworld := SceneRouter.current as OverworldView
	assert_not_null(overworld, "New Game opens the overworld")
	assert_true(StoryMenu.story_panel.visible, "the story begins")
	for i in 3: # the night at the castle, the hiding, the Company
		assert_true(StoryMenu.story_panel.visible)
		PickLevelUp.close_story_panel()
	assert_false(StoryMenu.is_open(), "each read once")
	var game := GameManager.game
	assert_eq([game.army.stacks.size(), game.army.champions.size()], [2, 1])
	var full_day := OverworldNav.daily_stamina(GameManager.get_content().rules, game.commander)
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

	# Recruits, and a card for the Cleric.
	await _recruit_at_base()

	# Overworld battle.
	var encounter := _nearest_encounter()
	assert_ne(encounter, -1, "an encounter can be reached")
	var encounter_pos := game.overworld.get_object_pos(encounter)
	await _step_into(encounter)
	var gold_before := game.overworld.get_resource(Ids.RESOURCE_GOLD) # after the walk: a new day brings gold too
	var gold := await _win_battle()
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back on the overworld")
	assert_false(game.overworld.objects.has(encounter), "the encounter is gone")
	assert_eq(game.overworld.party_pos, encounter_pos, "the party stands where it was")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold_before + gold, "gold looted")
	assert_false(game.is_defeated())
	assert_gt(game.commander.xp, 0, "the first victory is worth XP")
	assert_gt(_cards_played, 0, "the commander cast spells")
	assert_gt(_champion_abilities, 0, "the Cleric cast its own")

	# The next encounter, settled with Auto.
	encounter = _nearest_encounter()
	assert_ne(encounter, -1, "a second encounter can be reached")
	await _step_into(encounter)
	gold_before = game.overworld.get_resource(Ids.RESOURCE_GOLD)
	gold = await _win_with_auto()
	if gold == -1:
		return
	await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back after Auto")
	assert_false(game.overworld.objects.has(encounter), "the second encounter is gone")
	assert_eq(game.overworld.get_resource(Ids.RESOURCE_GOLD), gold_before + gold, "its gold looted")

	# A run goes home once more before the guard on the way to the dungeon (docs/balance.md). Its recruits, without the
	# days of walking and waiting for them; some more than a run has, since this test is about the way, not the odds.
	for recruits: Array in [[&"swordsman", 30], [&"bowman", 15]]:
		game.army.add_creatures(GameManager.get_content().units.get_by_id(recruits[0]) as UnitTypeData, recruits[1],
			GameManager.get_content().rules)

	# Into the dungeon.
	var entrance := _dungeon_entrance()
	var entrance_tile: Vector2i = game.overworld.objects[entrance]["tile"]
	# Free paths do not detour around enemy zones, so groups on the way are fought first (M13-T2).
	for i in MAX_ROADBLOCKS:
		assert_true(await _travel_to(entrance_tile), "walked toward the dungeon entrance")
		await wait_until(func() -> bool:
			return SceneRouter.current is DeploymentView or StoryMenu.encounter_panel.visible, 30.0, "arrived")
		if not SceneRouter.current is DeploymentView:
			break
		await _win_battle()
		await wait_until(func() -> bool: return SceneRouter.current is OverworldView, 3.0, "back on the road")
	StoryMenu.encounter_panel.step_in_button.pressed.emit()
	await wait_until(func() -> bool: return SceneRouter.current is DungeonView, 3.0, "stepped in")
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
	gut.p("smoke run: %d hero actions, %d cards and %d champion cards played, level %d, day %d, gold %d, %d cards owned" % [_hero_actions,
		_cards_played, _champion_abilities, loaded.commander.level, loaded.overworld.day, loaded.overworld.get_resource(Ids.RESOURCE_GOLD),
		loaded.collection.size()])
