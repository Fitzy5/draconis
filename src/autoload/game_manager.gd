extends Node
## Autoload "GameManager": holds the one GameState of the running game and the Content it uses,
## and runs the moves between scenes through SceneRouter:
##   overworld enemy group reached -> start_overworld_battle() -> deployment screen -> battle (arena overworld);
##   battle result Continue -> finish_battle() -> overworld (victory) or game over (commander down).
##   red castle reached -> start_castle_battle() -> the final battle; winning it -> victory screen.
##   overworld dungeon entrance reached -> meet_place() -> Step in -> enter_dungeon() -> dungeon scene;
##   dungeon exit cell reached -> leave_dungeon() -> overworld, party on the entrance tile.
##   base reached -> visit_base() -> base screen -> enter_town() -> town scene; its gate -> leave_town() -> overworld.
##   dungeon enemies touched (after the transition) -> start_dungeon_battle() -> deployment -> battle (arena dungeon);
##   battle result Continue -> finish_battle() -> the dungeon at the exact spot (victory) or game over.
##   encounter reached -> meet_encounter() -> Step in -> start_overworld_battle(); it has no zone (4d.4).
##   after a battle, a load, a new game, a dungeon left or a walk into another region -> show_next_panel(): the reward,
##   then the level-up choice, then the story moments that are due.
##   pause menu Save -> save_game() (refused during deployment and battle); Load -> load_game() -> overworld or
##   dungeon.
## Rules stay in GameState and BattleState; this only connects them to the scenes.

signal game_started(game: GameState)
signal battle_started(battle: BattleState)
## A battle was written back into the game. `loot` is empty after a defeat.
signal battle_finished(battle: BattleState, loot: GameState.Loot)
## A save was loaded and its scene opened (M7-T2).
signal game_loaded(game: GameState, slot: int)

var content: Content ## Loaded on first use (get_content()).
var game: GameState ## The running game; null before New Game (the overworld scene starts one when opened alone).
var battle: BattleState ## The battle in progress, null outside battles and during deployment.
var deploying := false ## The deployment screen is up (or its auto combat result).
var dungeon_layout: DungeonData ## Layout of the dungeon the party is in (read-only data), null outside dungeons.
var save_dir := SaveSystem.SAVE_DIR ## Where save slots live (tests point it at a folder of their own).
## One line for the overworld HUD about what just happened (loot after a battle). Read and cleared by
## take_message().
var _message := ""
var _reward: GameState.Loot ## Of the battle just won, until show_next_panel() shows it.


func _ready() -> void:
	StoryMenu.loot_chosen.connect(_on_loot_chosen)


func get_content() -> Content:
	if content == null:
		content = Content.load_default()
		if not content.is_valid():
			push_error("GameManager: content did not load: %s" % [content.errors])
	return content


## Starts a new game with the starter army, champions and cards from the rules data (`starter_*` [PLACEHOLDER]). A seed of 0 picks one from the clock. Returns the game, or null when it
## could not be built. Does not change scenes (start_new_game() does). `commander_id` as in GameState.new_game.
func new_game(seed_value: int = 0, commander_id: StringName = &"") -> GameState:
	var data := get_content()
	if seed_value == 0:
		seed_value = int(Time.get_unix_time_from_system() * 1000.0) % 2147483647 + 1
	var new_game_state := GameState.new_game(data, GameState.default_starter_cards(data), seed_value,
		null, commander_id)
	if new_game_state == null:
		return null
	game = new_game_state
	_drop_panels()
	_drop_battle()
	dungeon_layout = null
	_message = ""
	game_started.emit(game)
	return game


## Main menu New Game: starts a new game and opens the overworld on it. Returns the game, or null (no scene
## change) when it could not be built.
func start_new_game(seed_value: int = 0, commander_id: StringName = &"") -> GameState:
	if new_game(seed_value, commander_id) == null:
		return null
	SceneRouter.go_to_overworld()
	show_next_panel()
	return game


## Drops the running game (back to the main menu).
func end_game() -> void:
	game = null
	_drop_panels()
	_drop_battle()
	dungeon_layout = null
	_message = ""


## True from the deployment screen until the battle's result is written back.
func is_fighting() -> bool:
	return deploying or battle != null


## Called by the overworld view when the party walks into an enemy group's zone: opens the deployment screen
## against that group's army; Fight (or Auto) there begins the battle.
## Returns the screen, or null (nothing changes) when there is no game, a battle is running, the party is
## not within that group's zone and has not been seen by it (OverworldState.is_caught_by), or no battle could be set up.
func start_overworld_battle(object_id: int) -> DeploymentView:
	if game == null or is_fighting():
		push_error("GameManager.start_overworld_battle: no game, or a battle is already running")
		return null
	var enemy_ids := game.get_enemy_army(object_id, get_content())
	var in_reach := not enemy_ids.is_empty()
	if in_reach and game.get_encounter(object_id, get_content()) != null:
		in_reach = game.overworld.get_object_at(game.overworld.get_party_tile()) == object_id # it has no zone (4d.4)
	elif in_reach and not game.is_castle_ready(object_id):
		in_reach = game.overworld.is_caught_by(object_id)
	elif in_reach:
		in_reach = game.overworld.party_pos.distance_to(game.overworld.get_object_pos(object_id)) <= get_content().rules.enemy_zone_radius + 0.001
	if not in_reach:
		push_error("GameManager.start_overworld_battle: the party is not on enemy group %d (or in its zone)" % object_id)
		return null
	return _open_deployment(object_id, enemy_ids)


## Called by the overworld view when strikes killed a whole enemy group: the victory is already in the game
## (GameState.move_party), so only its message and reward are shown.
func show_strike_victory(view: OverworldView, loot: GameState.Loot) -> void:
	view.hud.show_message(describe_loot(loot))
	_reward = loot
	show_next_panel()


## Called by the overworld view when the party stops on an encounter (4d.4): the panel with what it is for, and its battle when
## the player steps in. Walking on leaves it where it is.
func meet_encounter(object_id: int) -> void:
	if game == null or is_fighting():
		return
	var encounter := game.get_encounter(object_id, get_content())
	if encounter == null:
		push_error("GameManager.meet_encounter: %d is not an encounter" % object_id)
		return
	StoryMenu.open_encounter(encounter, game, get_content(), func(stepped_in: bool) -> void:
		if stepped_in:
			start_overworld_battle(object_id)
		else:
			show_next_panel()) # the walk here may have led into a new region


## Called by the overworld view when the party stops on a landmark: what it holds (MapEvent) is taken and shown.
func visit_landmark(view: OverworldView, object_id: int) -> void:
	if game == null or is_fighting():
		return
	var kind := MapEvent.open_kind(game.overworld.objects[object_id])
	_reward = game.take_event(object_id, get_content())
	if _reward != null:
		view.refresh_objects()
		view.state_changed.emit()
	elif kind == MapEvent.RECRUITS:
		view.hud.show_message("No room for more soldiers in the army")
	show_next_panel() # also without a find: the walk here may have led into a new region


## Called by the overworld view when the party stops at the entrance of a dungeon, town or other place: the panel with who
## is inside, and the place itself when the player steps in. One that is cleared has nobody left to tell of and opens at once.
func meet_place(object_id: int) -> void:
	if game == null or is_fighting():
		return
	var layout := DungeonData.load_file(DungeonData.path_for(game.get_dungeon_entrance(object_id)))
	if not layout.is_valid() or layout.encounters.is_empty() or game.progress.is_dungeon_cleared(layout.id):
		enter_dungeon(object_id)
		return
	StoryMenu.open_place(layout, game, get_content(), func(stepped_in: bool) -> void:
		if stepped_in:
			enter_dungeon(object_id)
		else:
			show_next_panel()) # the walk here may have led into a new region


## Called by the overworld view when the party stops on the red castle (M17-T5): the final battle when the castle
## is ready (GameState.is_castle_ready), else only a line on the HUD. Returns the deployment screen or null.
func start_castle_battle(view: OverworldView, object_id: int) -> DeploymentView:
	if game == null or is_fighting():
		return null
	if not game.is_castle_ready(object_id):
		view.hud.show_message("%s is taken" % Visuals.place_name(Ids.OBJECT_RED_CASTLE) if game.progress.won else "The gates are shut")
		return null
	return start_overworld_battle(object_id)


## Called by the dungeon view when the player walked into an encounter and the transition finished (M6-T2):
## opens the deployment screen against the encounter's army (arena dungeon). Returns the screen, or null
## (nothing changes) when there is no game or dungeon, a battle is running, or the encounter is unknown or
## already defeated.
func start_dungeon_battle(encounter_id: StringName) -> DeploymentView:
	if game == null or is_fighting() or dungeon_layout == null:
		push_error("GameManager.start_dungeon_battle: no game or dungeon, or a battle is already running")
		return null
	var encounter := dungeon_layout.get_encounter(encounter_id)
	if encounter.is_empty() or game.dungeon == null or game.dungeon.is_encounter_defeated(encounter_id):
		push_error("GameManager.start_dungeon_battle: no undefeated encounter '%s' here" % encounter_id)
		return null
	return _open_deployment(encounter_id, game.dungeon.get_army(encounter))


func _open_deployment(source_id: Variant, enemy_ids: Array[StringName]) -> DeploymentView:
	if game.is_defeated() or enemy_ids.is_empty():
		push_error("GameManager: no battle can be fought here")
		return null
	var arena := Ids.ARENA_DUNGEON if game.location == GameState.Location.DUNGEON else Ids.ARENA_OVERWORLD
	# Checked before the scene changes, so a battle that cannot be set up leaves the player where they are.
	if Deployment.create(arena, game.army, game.commander,
			GameState.make_enemy_stacks(enemy_ids, get_content()), get_content().rules) == null:
		return null
	if arena == Ids.ARENA_OVERWORLD: # a dungeon sounds it as its transition starts
		Audio.play(&"encounter_start")
	deploying = true
	var view := SceneRouter.go_to_deployment(game, source_id, enemy_ids, get_content())
	view.battle_ready.connect(_fight, CONNECT_ONE_SHOT)
	view.auto_finished.connect(_settle, CONNECT_ONE_SHOT)
	return view


## Fight on the deployment screen: the battle it began takes the screen.
func _fight(new_battle: BattleState) -> void:
	deploying = false
	battle = new_battle
	battle_started.emit(battle)
	var view := SceneRouter.go_to_battle(battle)
	view.battle_closed.connect(_settle, CONNECT_ONE_SHOT)


func _settle(ended: BattleState) -> void:
	deploying = false
	battle = ended
	finish_battle()


func _drop_battle() -> void:
	battle = null
	deploying = false


func _drop_panels() -> void:
	_reward = null
	LevelUpMenu.dismiss()
	StoryMenu.dismiss()


## Shows what the player has to read or choose next, one panel at a time: the reward of the battle just won, then the
## level-up choices, then the story moments that are due. Each panel calls this again when it closes. It waits for the
## scene that is being opened, so the panel comes up over it (and the dungeon does not take the mouse back).
## The victory screen gets none.
func show_next_panel() -> void:
	var scene := SceneRouter.current if is_instance_valid(SceneRouter.current) else null
	if scene != null and not scene.is_node_ready():
		SceneRouter.scene_changed.connect(func(_scene: Node) -> void: show_next_panel(), CONNECT_ONE_SHOT)
		return
	if game == null or is_fighting() or game.is_defeated() or game.is_out_of_time(get_content().rules) or StoryMenu.is_open() or LevelUpMenu.is_open():
		return
	if game.progress.won and not (scene is OverworldView or scene is DungeonView):
		return # nothing covers the victory screen; a level-up choice waits in the save
	if _reward != null:
		var loot := _reward
		_reward = null
		StoryMenu.open_reward(loot, game, get_content(), show_next_panel)
	elif not game.commander.get_offer().is_empty():
		LevelUpMenu.open(game, get_content())
	elif scene is OverworldView or scene is DungeonView:
		var beat := StoryBeats.next_due(game, get_content())
		if beat != null:
			StoryMenu.open_story(beat, func() -> void:
				game.progress.mark_beat_seen(beat.id)
				show_next_panel())


## The find or the gold of a battle was taken: the HUD says so, and it and the threat flags follow.
func _on_loot_chosen(loot: GameState.Loot) -> void:
	var scene := SceneRouter.current if is_instance_valid(SceneRouter.current) else null
	if scene is DungeonView:
		(scene as DungeonView).show_message(describe_choice(loot))
	var view := scene as OverworldView
	if view != null:
		view.hud.show_message(describe_choice(loot))
		view.refresh_objects()
		view.state_changed.emit()


## Writes the finished battle into the game, then goes back to where it was fought: the overworld (the
## party stands where it was, the group is gone) or the dungeon (the player stands exactly where the enemies
## were touched, and they are gone). After a defeat it goes to the game over screen instead, and after the final
## battle to the victory screen.
## Returns the loot (null when no battle is over).
func finish_battle() -> GameState.Loot:
	if battle == null or not battle.is_battle_over:
		push_error("GameManager.finish_battle: no finished battle")
		return null
	var ended := battle
	var result := ended.get_result()
	var was_won := game.progress.won
	var dungeon_id: StringName = game.dungeon.dungeon_id if game.location == GameState.Location.DUNGEON else &""
	var was_cleared := game.progress.is_dungeon_cleared(dungeon_id)
	var loot := game.apply_battle_result(result, get_content())
	_drop_battle()
	if loot == null:
		return null
	battle_finished.emit(ended, loot)
	if not was_cleared and game.progress.is_dungeon_cleared(dungeon_id):
		Audio.play(&"dungeon_cleared")
	if game.is_defeated():
		SceneRouter.go_to_game_over()
	elif game.progress.won and not was_won:
		SceneRouter.go_to_victory()
	elif game.location == GameState.Location.DUNGEON:
		var view := _open_dungeon()
		view.show_message(describe_loot(loot) if result.outcome == Ids.SIDE_HERO else "")
	else:
		_message = describe_loot(loot)
		SceneRouter.go_to_overworld()
	if result.outcome == Ids.SIDE_HERO and game.progress.won == was_won: # the final battle has the victory screen
		_reward = loot
	show_next_panel()
	return loot


## Message for the overworld HUD, once (empty when there is none).
func take_message() -> String:
	var text := _message
	_message = ""
	return text


## Game over / pause menu: drops the game and goes back to the main menu.
func quit_to_main_menu() -> void:
	end_game()
	SceneRouter.go_to_main_menu()


## Number of save slots, from the rules data ([PLACEHOLDER] 3).
func get_save_slot_count() -> int:
	return get_content().rules.save_slot_count


## True when the running game can be saved now: there is a game, no battle is running and none is pending.
## Saving during combat is disabled ([PLACEHOLDER] rule). So is saving while the party walks into an enemy group: the
## party already stands in its zone, and a load would put it there with no battle, free to walk past a guard.
## The same goes for a dungeon group that has started its battle: after a load it would be back home and calm.
func can_save() -> bool:
	var overworld := SceneRouter.current as OverworldView if is_instance_valid(SceneRouter.current) else null
	var dungeon := SceneRouter.current as DungeonView if is_instance_valid(SceneRouter.current) else null
	return game != null and not is_fighting() and SaveSystem.can_save(game) \
		and not (overworld != null and overworld.is_arriving()) and not (dungeon != null and dungeon.is_fighting())


## Writes the running game to a slot (1..get_save_slot_count()). Returns OK, ERR_BUSY during a battle,
## ERR_INVALID_PARAMETER for no game or a slot out of range, or the SaveSystem error.
func save_game(slot: int) -> Error:
	if game == null or slot < 1 or slot > get_save_slot_count():
		push_error("GameManager.save_game: no game, or slot %d is not 1..%d" % [slot, get_save_slot_count()])
		return ERR_INVALID_PARAMETER
	if not can_save():
		return ERR_BUSY
	return SaveSystem.save_to_slot(game, slot, save_dir)


## Reads a slot without changing the running game (for the slot list). ok = false for an empty or bad slot.
func read_slot(slot: int) -> SaveSystem.LoadResult:
	return SaveSystem.load_from_slot(slot, get_content(), save_dir)


## True when the slot has a file (good or not).
func slot_exists(slot: int) -> bool:
	return FileAccess.file_exists(SaveSystem.slot_path(slot, save_dir))


## Loads a slot and makes it the running game: any battle is dropped, and the overworld or the dungeon opens
## where the save was made. Returns the LoadResult; when it is not ok, the running game is left as it was.
func load_game(slot: int) -> SaveSystem.LoadResult:
	var result := read_slot(slot)
	if not result.ok:
		return result
	var layout: DungeonData = null
	if result.state.location == GameState.Location.DUNGEON:
		layout = DungeonData.load_file(DungeonData.path_for(result.state.dungeon.dungeon_id))
		if not layout.is_valid():
			return SaveSystem.LoadResult.failure("slot %d: %s" % [slot, "; ".join(layout.errors)])
	game = result.state
	_drop_panels()
	_drop_battle()
	dungeon_layout = layout
	if layout != null:
		_message = ""
		var view := _open_dungeon()
		view.show_message("Loaded slot %d" % slot)
	else:
		_message = "Loaded slot %d" % slot
		SceneRouter.go_to_overworld()
	show_next_panel()
	game_loaded.emit(game, slot)
	return result


## The slot with the newest good save (latest `saved_at`; on a tie the lower slot), or 0 when no slot has
## one. Empty, damaged and old-version slots are skipped. Used by Continue (main menu) and Load Last Save (game over).
func newest_save_slot() -> int:
	var best_slot := 0
	var best_time := -1
	for slot in range(1, get_save_slot_count() + 1):
		if not slot_exists(slot):
			continue
		var result := read_slot(slot)
		if result.ok and result.saved_at > best_time:
			best_slot = slot
			best_time = result.saved_at
	return best_slot


## True when a slot holds a save from an older version of the game (it cannot be loaded any more). The menus say so
## when there is nothing else to load.
func has_old_save() -> bool:
	for slot in range(1, get_save_slot_count() + 1):
		if slot_exists(slot) and read_slot(slot).is_old_save:
			return true
	return false


## One line about a slot's save for Continue and Load Last Save: "Slot 2 · Day 3 · 2026-12-18 14:05", with
## " (dungeon)" after the day when it was saved in one. Empty for an empty or damaged slot.
func describe_save(slot: int) -> String:
	var result := read_slot(slot)
	if not result.ok:
		return ""
	var text := "Slot %d · Day %d" % [slot, result.state.overworld.day]
	if result.state.location == GameState.Location.DUNGEON:
		text += " (dungeon)"
	if result.state.progress.won:
		text += " · " + SaveLoadMenu.WON_TEXT
	if result.saved_at > 0:
		text += " · " + SaveLoadMenu.format_timestamp(result.saved_at)
	return text


## Continue / Load Last Save: loads newest_save_slot() and opens its scene. Returns the LoadResult
## (not ok, with nothing changed, when there is no save).
func load_newest_save() -> SaveSystem.LoadResult:
	var slot := newest_save_slot()
	if slot == 0:
		return SaveSystem.LoadResult.failure("no save to load")
	return load_game(slot)


## Connects an overworld view that was opened without a state to the running game (starting one when
## there is none): it shows the game's map, army and rules, and walking into an enemy group starts a battle.
func attach_overworld(view: OverworldView) -> void:
	if game == null and new_game() == null:
		return
	view.rules = get_content().rules
	view.army = game.army
	view.commander = game.commander
	view.enemy_group_reached.connect(start_overworld_battle)
	view.enemy_group_destroyed.connect(func(loot: GameState.Loot) -> void: show_strike_victory(view, loot))
	view.encounter_reached.connect(meet_encounter)
	view.landmark_reached.connect(func(object_id: int) -> void: visit_landmark(view, object_id))
	view.region_crossed.connect(show_next_panel)
	view.dungeon_entrance_reached.connect(meet_place)
	view.base_reached.connect(func(_object_id: int) -> void: visit_base(view))
	view.castle_reached.connect(func(object_id: int) -> void: start_castle_battle(view, object_id))
	view.hud.base_screen.bought.connect(view.refresh_objects) # threat flags follow the army
	view.hud.base_screen.walk_in_pressed.connect(enter_town)
	view.day_started.connect(_on_day_started)
	view.show_state(game.overworld)
	var text := take_message()
	if text != "":
		view.hud.show_message(text)


## End Day: the base gives its gold and creatures, or the last day of a main objective is over and the game is lost.
func _on_day_started(_day: int) -> void:
	if game.is_out_of_time(get_content().rules):
		_drop_panels()
		SceneRouter.go_to_game_over()
	else:
		game.on_new_day(get_content())


## The party is at the base: heals the champions and the commander (GameState.visit_base) and opens the
## base screen over the overworld (M12-T4, 4g). False (nothing happens) when the party is not on the base.
func visit_base(view: OverworldView) -> bool:
	if game == null or is_fighting() or not game.visit_base(get_content()):
		return false
	view.state_changed.emit() # the HUD shows the healed HP
	view.hud.open_base()
	view.hud.show_message("Welcome home: your champions and commander are healed")
	return true


## Walk around the town on the base screen: opens the town in first person. The game itself stays on the overworld, on the
## base's tile, so a save made in the town opens there. False (nothing happens) when the party is not on the base.
func enter_town() -> bool:
	if game == null or is_fighting() or game.get_base_at_party() == -1:
		return false
	Audio.play(&"door_exit")
	_connect_town(SceneRouter.go_to_town(game))
	return true


## The player went out through the town's gate: back to the overworld.
func leave_town() -> void:
	_message = "Left the town"
	SceneRouter.go_to_overworld()
	show_next_panel()


## Connects a town that was opened alone (F6) to the running game, starting one when there is none, with the party at
## the base.
func attach_town(view: TownView) -> void:
	if game == null and new_game() == null:
		return
	if game.get_base_at_party() == -1:
		game.overworld.place_party(game.overworld.objects[game.find_base()]["tile"])
	view.show_town(game)
	_connect_town(view)


func _connect_town(view: TownView) -> void:
	view.gate_reached.connect(leave_town, CONNECT_ONE_SHOT)


## "Took 40 gold", "Found Mend", "Found 60 XP": what the player chose after a battle.
func describe_choice(loot: GameState.Loot) -> String:
	if loot.gold > 0 or loot.offer_kind == &"":
		return "Took %d gold" % loot.gold
	return "Found %d XP" % loot.offer_xp if loot.offer_item == null else "Found %s" % loot.offer_item.get("display_name")


## "Victory: +60 XP, level 2!". The find and the gold are not in it: the player has not chosen yet.
func describe_loot(loot: GameState.Loot) -> String:
	var text := "Victory: +%d XP" % loot.xp
	if loot.levels_gained > 0 and game != null:
		text += ", level %d!" % game.commander.level
	return text


## Goes into the dungeon whose entrance the party stands on (meet_place): loads the dungeon's layout
## (data/dungeons/<id>.json), moves the game into it (GameState.enter_dungeon) and opens the dungeon scene.
## Returns false (nothing changes) when there is no game, a battle is running, the layout does not load or
## the game refuses (party not on the entrance, ...).
func enter_dungeon(object_id: int) -> bool:
	if game == null or is_fighting():
		push_error("GameManager.enter_dungeon: no game, or a battle is running")
		return false
	var dungeon_id := game.get_dungeon_entrance(object_id)
	if dungeon_id == &"":
		push_error("GameManager.enter_dungeon: %d is not a dungeon entrance" % object_id)
		return false
	var layout := DungeonData.load_file(DungeonData.path_for(dungeon_id))
	if not layout.is_valid():
		push_error("GameManager.enter_dungeon: %s" % "; ".join(layout.errors))
		return false
	if not game.enter_dungeon(object_id, layout):
		return false
	dungeon_layout = layout
	Audio.play(&"dungeon_enter")
	_open_dungeon()
	return true


## Opens the dungeon scene for the game's dungeon (the player where DungeonState says) and connects it.
func _open_dungeon() -> DungeonView:
	var view := SceneRouter.go_to_dungeon(dungeon_layout, game.dungeon)
	_connect_dungeon(view)
	return view


func _connect_dungeon(view: DungeonView) -> void:
	view.exit_reached.connect(leave_dungeon, CONNECT_ONE_SHOT)
	view.encounter_started.connect(func(encounter_id: StringName) -> void:
		if start_dungeon_battle(encounter_id) == null and is_instance_valid(view):
			view.cancel_encounter(), CONNECT_ONE_SHOT)
	view.chest_opened.connect(open_chest)
	view.strike_landed.connect(func(encounter_id: StringName) -> void: strike_dungeon_group(view, encounter_id))


## Called when the player's sword hits a group in a dungeon: takes its losses (GameState.strike_dungeon_group) and shows
## them. When nobody is left the victory is already in the game, so its message and reward are shown.
func strike_dungeon_group(view: DungeonView, encounter_id: StringName) -> void:
	if game == null or is_fighting():
		return
	var result := game.strike_dungeon_group(encounter_id, dungeon_layout, get_content())
	for event in result.events:
		if event["type"] == OverworldState.EVENT_GROUP_STRUCK:
			view.show_strike(event)
		else:
			_reward = event["loot"]
			view.show_message(describe_loot(_reward))
			show_next_panel()


## Called when the player opens the chest of a dungeon: the spell in it is added to the collection and shown. Returns null
## (nothing changes) when there is nothing to take.
func open_chest() -> GameState.Loot:
	if game == null or is_fighting():
		return null
	var loot := game.open_chest(dungeon_layout, get_content())
	if loot != null:
		Audio.play(&"dungeon_cleared")
		_reward = loot
		show_next_panel()
	return loot


## Called when the player steps on a dungeon exit: the party goes back to the entrance tile on the
## overworld and the overworld scene opens. Returns false (nothing changes) when not in a dungeon.
func leave_dungeon() -> bool:
	if game == null or is_fighting():
		push_error("GameManager.leave_dungeon: no game, or a battle is running")
		return false
	var dungeon_name := dungeon_layout.display_name if dungeon_layout != null else ""
	if not game.leave_dungeon():
		return false
	dungeon_layout = null
	_message = "Left %s" % dungeon_name if dungeon_name != "" else ""
	SceneRouter.go_to_overworld()
	show_next_panel()
	return true


## Connects a dungeon view that was opened without a state (F6) to the running game, starting one when
## there is none. A game still on the overworld is first put on the map's first dungeon entrance and taken
## in, so the scene can be tried alone.
func attach_dungeon(view: DungeonView) -> void:
	if game == null and new_game() == null:
		return
	if game.location != GameState.Location.DUNGEON:
		var entrance := _first_dungeon_entrance()
		if entrance == -1:
			push_error("GameManager.attach_dungeon: the map has no dungeon entrance")
			return
		game.overworld.place_party(game.overworld.objects[entrance]["tile"])
		var layout := DungeonData.load_file(DungeonData.path_for(game.get_dungeon_entrance(entrance)))
		if not layout.is_valid() or not game.enter_dungeon(entrance, layout):
			push_error("GameManager.attach_dungeon: could not enter: %s" % "; ".join(layout.errors))
			return
		dungeon_layout = layout
	elif dungeon_layout == null or dungeon_layout.id != game.dungeon.dungeon_id:
		dungeon_layout = DungeonData.load_file(DungeonData.path_for(game.dungeon.dungeon_id))
	view.show_dungeon(dungeon_layout, game.dungeon)
	_connect_dungeon(view)


func _first_dungeon_entrance() -> int:
	var ids := game.overworld.objects.keys()
	ids.sort()
	for object_id: int in ids:
		if game.get_dungeon_entrance(object_id) != &"":
			return object_id
	return -1
