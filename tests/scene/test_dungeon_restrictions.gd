extends GutTest
## M6-T3 scene test: arena restrictions in play. Acceptance: at least 2 cards and 1 ability are
## overworld-only (in their data files); in a dungeon battle they are greyed out and cannot be played,
## and every way of trying (a real click on the greyed button, the input calls behind the HUD, and the
## state's own play_card / apply_action) changes nothing.
##
## This covers the v1 battle (CombatState, until M14-T1), which the game no longer opens (M11-T4; the v2
## restrictions are in test_game_battle.gd). The battles are built from a new game's party and cards: in
## dungeon_01 against its Pillar Room skeletons, or against an overworld enemy group for the control case where
## the same cards and abilities work. Scenes go into a
## 1280 x 720 SubViewport (SceneRouter.host) so clicks land where a player would click.
## The party's cards are replaced before the battle by exactly 5 cards, so every hand holds all of them.

const SEED := 88
const PILLAR := &"pillar_skeletons"
const SCREEN_SIZE := Vector2i(1280, 720)
## The test deck: both overworld-only starter cards twice, plus a Fire Bolt allowed everywhere.
const DECK: Array[StringName] = [&"rally", &"battle_cry", &"rally", &"battle_cry", &"fire_bolt"]
const OVERWORLD_ONLY_CARDS: Array[StringName] = [&"rally", &"battle_cry"]
## Hero id -> its overworld-only ability, as listed in data/heroes/*.tres.
const OVERWORLD_ONLY_ABILITIES: Dictionary[StringName, StringName] = {
	&"archer": &"volley", &"shaman": &"call_lightning",
}

var _host: SubViewport


func before_each() -> void:
	GameManager.end_game()
	_host = SubViewport.new()
	_host.size = SCREEN_SIZE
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


# --- Helpers -----------------------------------------------------------------------------------

## A new game with the test deck as the party's whole card collection.
func _new_game() -> GameState:
	var game := GameManager.new_game(SEED)
	game.collection = CardCollection.new()
	for card_id in DECK:
		game.collection.add_card(card_id)
	return game


## A dungeon battle against the Pillar Room skeletons, opened through GameManager.
func _open_dungeon_battle() -> CombatView:
	var game := _new_game()
	var entrance := -1
	for object_id: int in game.overworld.objects:
		if game.get_dungeon_entrance(object_id) != &"":
			entrance = object_id
	game.overworld.place_party(game.overworld.objects[entrance]["tile"])
	assert_true(GameManager.enter_dungeon(entrance), "entered the dungeon")
	await wait_physics_frames(2)
	_open_v1(game.begin_dungeon_encounter(PILLAR, GameManager.dungeon_layout, GameManager.get_content()))
	return await _combat_view(Ids.ARENA_DUNGEON)


## An overworld battle against the first enemy group, opened through GameManager.
func _open_overworld_battle() -> CombatView:
	var game := _new_game()
	var group := -1
	for object_id: int in game.overworld.objects:
		if group == -1 and not game.get_enemy_group(object_id).is_empty():
			group = object_id
	game.overworld.place_party(game.overworld.objects[group]["tile"])
	_open_v1(game.begin_encounter(group, game.get_enemy_group(group), GameManager.get_content()))
	return await _combat_view(Ids.ARENA_OVERWORLD)


## Starts the v1 battle for a Setup and shows it.
func _open_v1(setup: CombatState.Setup) -> void:
	var combat := CombatState.new()
	assert_true(setup != null and combat.setup(setup), "v1 battle sets up")
	combat.start()
	SceneRouter.go_to_combat(combat)


func _combat_view(arena: StringName) -> CombatView:
	var view := SceneRouter.current as CombatView
	assert_not_null(view, "combat scene is open")
	view.auto_play_enemies = false # the test decides whose turn it is
	await _settle()
	assert_eq(view.state.arena, arena)
	assert_eq(view.state.deck.hand.size(), DECK.size(), "the whole test deck is in hand")
	return view


func _settle() -> void:
	await wait_process_frames(3)


## Ends turns with WAIT (straight on the state) until the hero with this data id is active, then redraws.
func _turn_of_hero(view: CombatView, hero_id: StringName) -> UnitState:
	var state := view.state
	for i in 30:
		var active := state.get_active_unit()
		if active != null and active.is_hero() and active.data.id == hero_id:
			break
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok)
	var hero := state.get_active_unit()
	assert_eq(hero.data.id, hero_id, "%s gets a turn" % hero_id)
	view.mouse_input.refresh()
	await _settle()
	return hero


## Left click (press and release) at a screen position, sent through the scene's viewport.
func _click_at(view: CombatView, screen_position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = screen_position
	motion.global_position = screen_position
	view.get_viewport().push_input(motion)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = screen_position
		event.global_position = screen_position
		view.get_viewport().push_input(event)
	await _settle()


func _cards_in_hand(state: CombatState, card_id: StringName) -> Array[int]:
	var result: Array[int] = []
	for instance_id in state.deck.hand:
		if state.deck.get_card(instance_id).id == card_id:
			result.append(instance_id)
	return result


## Every living unit id, so a blocked card or ability is tried on every possible target.
func _all_targets(state: CombatState) -> Array[int]:
	var result: Array[int] = [CardEffects.NO_TARGET]
	for unit in state.get_units_on_side(Ids.SIDE_HERO) + state.get_units_on_side(Ids.SIDE_ENEMY):
		result.append(unit.unit_id)
	return result


## Everything a card or ability could change, compared by value.
func _snapshot(state: CombatState) -> Dictionary:
	var rows := {}
	for id: int in state.units:
		var unit := state.units[id]
		var effects := []
		for effect: StatusEffects.Effect in unit.statuses.get_effects():
			effects.append([effect.kind, effect.turns_left, effect.until_round, effect.add])
		var stats := []
		for stat: StringName in Ids.STATS:
			stats.append(unit.get_stat(stat))
		rows[id] = [unit.current_hp, unit.is_down, unit.grid_pos, stats, effects]
	return {
		"phase": state.phase, "round": state.round_number, "active": state.active_unit_id,
		"moved": state.active_has_moved, "log": var_to_str(state.event_log), "rng": state.rng.get_state(),
		"units": rows,
		"deck": [state.deck.draw_pile.duplicate(), state.deck.hand.duplicate(),
			state.deck.discard_pile.duplicate(), state.deck.energy],
	}


# --- Data --------------------------------------------------------------------------------------

func test_the_data_makes_at_least_2_cards_and_1_ability_overworld_only() -> void:
	var content := Content.load_default()
	assert_true(content.is_valid(), "game data loads: %s" % [content.errors])
	var only_overworld: Array[StringName] = [Ids.ARENA_OVERWORLD]
	var cards: Array[String] = []
	for card: CardData in content.cards.get_all():
		if card.allowed_arenas == only_overworld:
			cards.append(String(card.id))
	cards.sort()
	assert_eq(cards, ["battle_cry", "rally"] as Array[String], "overworld-only cards")
	var abilities := {}
	for hero: UnitData in content.heroes.get_all():
		for ability in hero.abilities:
			if ability.allowed_arenas == only_overworld:
				abilities[hero.id] = ability.id
	assert_eq(abilities, {&"archer": &"volley", &"shaman": &"call_lightning"}, "overworld-only abilities")
	# And some abilities that work everywhere, so a dungeon battle still has abilities to use.
	assert_eq((content.heroes.get_by_id(&"knight") as UnitData).get_ability(&"shield_wall").allowed_arenas,
		[Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON] as Array[StringName])
	assert_eq((content.heroes.get_by_id(&"cleric") as UnitData).get_ability(&"prayer").allowed_arenas,
		[Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON] as Array[StringName])


# --- Dungeon: cards ----------------------------------------------------------------------------

func test_overworld_only_cards_are_greyed_out_in_a_dungeon_battle() -> void:
	var view := await _open_dungeon_battle()
	await _turn_of_hero(view, &"knight")
	var state := view.state
	var hand := view.hud.card_hand
	assert_eq(state.deck.energy, 3, "full energy, so cost is not the reason")
	for card_id in OVERWORLD_ONLY_CARDS:
		for instance_id in _cards_in_hand(state, card_id):
			var button := hand.get_card_button(instance_id)
			assert_true(button.disabled, "%s is greyed out" % card_id)
			assert_eq(button.modulate, CardHand.GREYED_MODULATE)
			assert_string_contains(button.tooltip_text, "only usable on the overworld")
			assert_false(state.get_playable_cards().has(instance_id))
	var bolt := _cards_in_hand(state, &"fire_bolt")[0]
	assert_false(hand.get_card_button(bolt).disabled, "Fire Bolt (both arenas, cost 2) is not greyed out")


func test_overworld_only_cards_cannot_be_played_in_a_dungeon_battle() -> void:
	var view := await _open_dungeon_battle()
	await _turn_of_hero(view, &"knight")
	var state := view.state
	var input := view.mouse_input
	for card_id in OVERWORLD_ONLY_CARDS:
		for instance_id in _cards_in_hand(state, card_id):
			var before := _snapshot(state)
			# A real click on the greyed-out card.
			var button := view.hud.card_hand.get_card_button(instance_id)
			await _click_at(view, button.get_global_rect().get_center())
			assert_eq(input.selected_card, CombatInput.NO_CARD, "%s: the click selects nothing" % card_id)
			# The calls behind the HUD, also with a target (as a drop on a unit panel would send).
			assert_false(input.select_card(instance_id), "%s: select_card refuses" % card_id)
			for target_id in _all_targets(state):
				assert_false(input.can_play_on(instance_id, target_id))
				assert_false(input.play_card(instance_id, target_id), "%s on %d: play_card refuses" % [card_id, target_id])
				# The rules themselves.
				assert_eq(state.check_card(instance_id, target_id), ActionResult.ERR_ARENA_BLOCKED)
				var result := state.play_card(instance_id, target_id)
				assert_false(result.ok)
				assert_eq(result.error, ActionResult.ERR_ARENA_BLOCKED, "%s on %d" % [card_id, target_id])
				assert_eq(result.events.size(), 0)
			await _settle()
			assert_eq(_snapshot(state), before, "%s: state unchanged after every try" % card_id)
	# The card allowed everywhere still plays, so the hand itself works in the dungeon.
	var bolt := _cards_in_hand(state, &"fire_bolt")[0]
	var skeleton := state.get_units_on_side(Ids.SIDE_ENEMY)[0]
	var hp := skeleton.current_hp
	assert_true(input.play_card(bolt, skeleton.unit_id), "Fire Bolt plays in the dungeon")
	assert_lt(skeleton.current_hp, hp)


# --- Dungeon: abilities ------------------------------------------------------------------------

func test_overworld_only_abilities_are_greyed_out_and_cannot_be_used_in_a_dungeon_battle() -> void:
	var view := await _open_dungeon_battle()
	var state := view.state
	var input := view.mouse_input
	var bar := view.hud.ability_bar
	for hero_id: StringName in OVERWORLD_ONLY_ABILITIES:
		var ability_id: StringName = OVERWORLD_ONLY_ABILITIES[hero_id]
		var hero := await _turn_of_hero(view, hero_id)
		assert_true(bar.visible, "%s's ability bar is shown" % hero_id)
		assert_eq(bar.get_shown_ids(), [ability_id] as Array[StringName])
		var button := bar.get_ability_button(ability_id)
		assert_true(button.disabled, "%s is greyed out" % ability_id)
		assert_eq(button.modulate, AbilityBar.GREYED_MODULATE)
		assert_string_contains(button.tooltip_text, "only usable on the overworld")
		assert_false(input.can_use_ability(ability_id))
		var before := _snapshot(state)
		await _click_at(view, button.get_global_rect().get_center())
		assert_eq(input.selected_ability, CombatInput.NO_ABILITY, "%s: the click selects nothing" % ability_id)
		assert_false(input.select_ability(ability_id), "%s: select_ability refuses" % ability_id)
		assert_eq(input.selected_ability, CombatInput.NO_ABILITY)
		for target_id in _all_targets(state):
			assert_false(input.use_ability(ability_id, target_id), "%s on %d: use_ability refuses" % [ability_id, target_id])
			var action := CombatAction.ability(hero.unit_id, ability_id, target_id)
			assert_eq(state.check_action(action), ActionResult.ERR_ARENA_BLOCKED)
			var result := state.apply_action(action)
			assert_false(result.ok)
			assert_eq(result.error, ActionResult.ERR_ARENA_BLOCKED, "%s on %d" % [ability_id, target_id])
			assert_eq(result.events.size(), 0)
		await _settle()
		assert_eq(_snapshot(state), before, "%s: state unchanged after every try" % ability_id)
		assert_eq(state.get_active_unit(), hero, "still the %s's turn" % hero_id)


func test_an_ability_allowed_everywhere_works_in_a_dungeon_battle() -> void:
	var view := await _open_dungeon_battle()
	var state := view.state
	var knight := await _turn_of_hero(view, &"knight")
	var button := view.hud.ability_bar.get_ability_button(&"shield_wall")
	assert_false(button.disabled, "Shield Wall is not greyed out")
	var def_before := knight.get_stat(&"def")
	await _click_at(view, button.get_global_rect().get_center())
	assert_eq(knight.get_stat(&"def"), def_before + 3, "a real click used Shield Wall")
	assert_ne(state.get_active_unit(), knight, "using an ability ended the knight's turn")


func test_an_ability_with_a_target_is_picked_like_a_card_in_a_dungeon_battle() -> void:
	var view := await _open_dungeon_battle()
	var state := view.state
	var input := view.mouse_input
	var cleric := await _turn_of_hero(view, &"cleric")
	var knight: UnitState = state.get_units_on_side(Ids.SIDE_HERO).filter(
		func(u: UnitState) -> bool: return u.data.id == &"knight")[0]
	knight.take_damage(12)
	view.mouse_input.refresh()
	await _settle()
	var button := view.hud.ability_bar.get_ability_button(&"prayer")
	await _click_at(view, button.get_global_rect().get_center())
	assert_eq(input.selected_ability, &"prayer", "Prayer waits for its target")
	assert_true(input.selection_targets().has(knight.unit_id))
	assert_true(view.hud.get_unit_panel(knight.unit_id).visible)
	var hp := knight.current_hp
	view.hud.get_unit_panel(knight.unit_id).pressed.emit(knight.unit_id)
	await _settle()
	assert_eq(knight.current_hp, hp + 8, "Prayer healed the knight")
	assert_ne(state.get_active_unit(), cleric, "the cleric's turn ended")


# --- Overworld: the same cards and abilities work ------------------------------------------------

func test_the_same_cards_and_abilities_work_on_the_overworld() -> void:
	var view := await _open_overworld_battle()
	var state := view.state
	var input := view.mouse_input
	var knight := await _turn_of_hero(view, &"knight")
	var rally := _cards_in_hand(state, &"rally")[0]
	assert_false(view.hud.card_hand.get_card_button(rally).disabled, "Rally is not greyed out on the overworld")
	var mov := knight.get_stat(&"mov")
	await _click_at(view, view.hud.card_hand.get_card_button(rally).get_global_rect().get_center())
	assert_eq(knight.get_stat(&"mov"), mov + 1, "a real click played Rally")
	var battle_cry := _cards_in_hand(state, &"battle_cry")[0]
	assert_false(view.hud.card_hand.get_card_button(battle_cry).disabled, "Battle Cry is not greyed out")
	var atk := knight.get_stat(&"atk")
	assert_true(input.play_card(battle_cry, knight.unit_id))
	assert_eq(knight.get_stat(&"atk"), atk + 3)

	var archer := await _turn_of_hero(view, &"archer")
	var button := view.hud.ability_bar.get_ability_button(&"volley")
	assert_false(button.disabled, "Volley is not greyed out on the overworld")
	var enemy_hp := {}
	for enemy in state.get_units_on_side(Ids.SIDE_ENEMY):
		enemy_hp[enemy.unit_id] = enemy.current_hp
	await _click_at(view, button.get_global_rect().get_center())
	for enemy_id: int in enemy_hp:
		assert_lt(state.units[enemy_id].current_hp, enemy_hp[enemy_id], "Volley hit enemy %d" % enemy_id)
	assert_ne(state.get_active_unit(), archer, "Volley ended the archer's turn")
