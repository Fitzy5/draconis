extends GutTest
## Scene tests for M11-T4: the card hand (a new one every commander turn, one card played, area cards showing their square), the
## HUD, ability buttons, ranged visuals (projectile, full/half damage at the cursor),
## the enemy AI on battle.tscn, the arena restrictions and the overworld threat flags.

const COMMANDER := BattleState.COMMANDER_UNIT_ID
const CARDS: Array[StringName] = [&"firestorm", &"mend", &"rally", &"battle_cry", &"fire_bolt"]

var _content: Content
var _view: BattleView
var _state: BattleState


func before_all() -> void:
	_content = Content.load_default()


## The preview armies with exactly these cards, and a hand of 5 unless told otherwise, so it holds all of them.
func _open(arena: StringName = Ids.ARENA_OVERWORLD, cards: Array[StringName] = CARDS, animate := false,
		hand_size := 5) -> void:
	var setup_state := BattleView.make_demo_state(arena, BattleView.DEMO_SEED, _content)
	assert_not_null(setup_state)
	var config := BattleState.Setup.new()
	config.arena = arena
	config.rules = _content.rules.duplicate()
	config.rules.commander_start_hand_size = hand_size
	config.rules.starter_cards = _content.cards.get_ids() # every card can be played without learning its tree
	config.rng = Rng.new()
	config.rng.set_seed(BattleView.DEMO_SEED)
	config.commander = setup_state.commander
	for stack: StackState in setup_state.get_stacks_on_side(Ids.SIDE_HERO):
		if stack.unit_id != COMMANDER:
			var placement := BattleState.Placement.new()
			placement.source = stack
			placement.anchor = stack.anchor
			config.placements.append(placement)
	config.enemies = setup_state.get_stacks_on_side(Ids.SIDE_ENEMY)
	config.blocked_tiles = BattleView.DEMO_BLOCKED_DUNGEON if arena == Ids.ARENA_DUNGEON \
		else BattleView.DEMO_BLOCKED_OVERWORLD
	config.cards = _content.cards
	config.collection = CardCollection.new()
	for card_id in cards:
		config.collection.add_card(card_id)
	_state = BattleState.new()
	assert_true(_state.setup(config))
	assert_true(_state.start().ok)
	_view = (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate()
	_view.animate = animate
	_view.state = _state
	add_child_autofree(_view)


func _pass_until(condition: Callable) -> void:
	for i in 80:
		if condition.call():
			await wait_process_frames(2)
			return
		assert_true(_view.battle_input.end_turn_with(CombatAction.DEFEND))
	fail_test("the turn never came")


func _pass_to_commander() -> void:
	await _pass_until(func() -> bool: return _state.active_unit_id == COMMANDER)


func _pass_to(type_id: StringName) -> StackState:
	await _pass_until(func() -> bool: return _state.get_active_stack().type.id == type_id)
	return _state.get_active_stack()


func _card(card_id: StringName) -> int:
	for instance_id in _state.deck.hand:
		if _state.deck.get_card(instance_id).id == card_id:
			return instance_id
	fail_test("%s is not in hand" % card_id)
	return -1


func _find(type_id: StringName, side: StringName = Ids.SIDE_ENEMY) -> StackState:
	for stack in _state.get_stacks_on_side(side):
		if stack.type.id == type_id:
			return stack
	return null


func _highlights(prefix: String) -> int:
	return _view.grid_view.get_node("Highlights").get_children().filter(
		func(node: Node) -> bool: return String(node.name).begins_with(prefix)).size()


func test_the_hand_shows_every_card_with_cost_and_text_and_is_dealt_again_each_turn() -> void:
	_open(Ids.ARENA_OVERWORLD, CARDS, true)
	while _state.active_unit_id != COMMANDER:
		assert_true(_state.apply_action(CombatAction.defend(_state.active_unit_id)).ok)
	await wait_process_frames(2)
	var hand := _view.battle_hand
	assert_eq(hand.get_shown_ids(), _state.deck.hand)
	var button := hand.get_card_button(_card(&"fire_bolt"))
	assert_eq((button.get_node("Rows/Picture/CostBadge/Cost") as Label).text, "2")
	assert_eq((button.get_node("Rows/Text") as Label).text, "Deal %d %s damage to an enemy." % [
		BattleCards.scaled_amount(_content.cards.get_by_id(&"fire_bolt"), _state.commander.get_spell_power()), Glyph.FIRE])
	assert_string_contains(_view.mana_panel.mana_bar.plain, " %d/" % _state.deck.mana)
	await wait_seconds(3.0) # the new cards are shown big before they drop into the hand
	assert_false(hand.is_dealing())
	var deals := hand.deals
	assert_true(_state.apply_action(CombatAction.defend(COMMANDER)).ok)
	await wait_process_frames(2)
	assert_false(hand.visible, "no hand between the commander's turns")
	while _state.active_unit_id != COMMANDER:
		assert_true(_state.apply_action(CombatAction.defend(_state.active_unit_id)).ok)
	await wait_process_frames(2)
	assert_eq(hand.deals, deals + 1, "the new hand is dealt in")
	assert_true(hand.is_dealing())
	assert_lt((hand.cards.get_child(4) as Control).modulate.a, 1.0, "the last card is still arriving")
	await wait_seconds(3.0)
	assert_eq((hand.cards.get_child(4) as Control).modulate.a, 1.0)


func test_one_card_a_turn_from_a_hand_of_five() -> void:
	_open(Ids.ARENA_OVERWORLD, [&"mend", &"mend", &"mend", &"mend", &"mend", &"mend", &"quick_draw", &"quick_draw"] as Array[StringName],
		false)
	await _pass_to_commander()
	var hand := _view.battle_hand
	var panel := _view.mana_panel
	for i in 20:
		if _state.deck.hand.any(func(id: int) -> bool: return _state.deck.get_card(id).id == &"quick_draw"):
			break
		assert_true(_view.battle_input.end_turn_with(CombatAction.DEFEND))
		await _pass_to_commander()
	assert_eq(hand.get_shown_ids().size(), 5)
	assert_eq(panel.spell_line.hint, "Can use 1 ability card")
	hand.press_card(_card(&"quick_draw"))
	assert_eq(hand.get_shown_ids().size(), 5, "nothing is played before the click on the field")
	_view.battle_input.unit_picked.emit(COMMANDER)
	await wait_process_frames(2)
	assert_eq(hand.get_shown_ids().size(), 4, "the other cards stay in sight")
	var left := hand.get_card_button(hand.get_shown_ids()[0])
	assert_true(left.disabled)
	assert_string_contains(left.tooltip_text, "already used an ability card this turn")
	assert_eq(panel.spell_line.hint, "Next turn: 7 cards", "5, and 2 from Quick Draw")
	assert_true(_view.battle_input.end_turn_with(CombatAction.DEFEND))
	await _pass_to_commander()
	assert_eq(hand.get_shown_ids().size(), 7)
	assert_eq(panel.spell_line.hint, "Can use 1 ability card")


func test_an_area_card_shows_its_tiles_and_plays_on_the_clicked_tile() -> void:
	_open()
	await _pass_to_commander()
	var storm := _card(&"firestorm")
	var goblins := _find(&"goblin")
	goblins.anchor = Vector2i(8, 6) # away from the edge, so the whole area is on the grid
	_view.grid_view.sync_units()
	_view.battle_hand.press_card(storm)
	assert_true(_view.battle_input.picking_tile)
	_view.battle_input.tile_hovered.emit(goblins.anchor)
	assert_eq(BattleCards.area_tiles(_state, goblins.anchor, 3).size(), 7)
	assert_eq(_highlights("Area"), 1)
	assert_eq(_highlights("Hit_"), BattleCards.area_targets(_state, goblins.anchor, 3).size())
	assert_true(_view.shot_label.visible)
	assert_string_contains(_view.shot_label.text, "Goblin %d %s" % [BattleCards.damage_by_unit(_state, _state.deck.get_card(storm),
		_state.commander.get_spell_power(), Ids.SIDE_HERO, BattleCards.NO_TARGET, goblins.anchor)[goblins.unit_id], Glyph.FIRE])
	_view.battle_input.tile_hovered.emit(Vector2i(0, 0))
	assert_eq(BattleCards.area_tiles(_state, Vector2i(0, 0), 3).size(), 3, "clipped at the grid's edge")
	assert_eq(_highlights("Area"), 1)
	var hp := goblins.get_total_hp()
	_view.battle_input.tile_picked.emit(goblins.anchor)
	assert_lt(goblins.get_total_hp(), hp)
	assert_false(_state.deck.hand.has(storm))
	assert_false(_view.battle_input.picking_tile)


func test_overworld_only_cards_are_greyed_out_in_a_dungeon_and_refused() -> void:
	_open(Ids.ARENA_DUNGEON)
	await _pass_to_commander()
	for card_id: StringName in [&"rally", &"battle_cry"]:
		var instance_id := _card(card_id)
		var button := _view.battle_hand.get_card_button(instance_id)
		assert_true(button.disabled, "%s greyed out" % card_id)
		assert_string_contains(button.tooltip_text, "not allowed here")
		_view.battle_hand.press_card(instance_id)
		assert_eq(_view.battle_hand.selected, -1)
		assert_true(_state.deck.hand.has(instance_id))
	assert_false(_view.battle_hand.get_card_button(_card(&"fire_bolt")).disabled)


func test_ability_buttons_show_uses_and_use_the_ability() -> void:
	_open()
	var knight := await _pass_to(&"knight")
	var ability: AbilityData = knight.type.abilities[0]
	var button := _view.abilities.get_ability_button(ability.id)
	assert_not_null(button)
	assert_string_contains((button.get_node("Row/Price") as IconLine).plain, "%s%d" % [Glyph.MANA, ability.mana_cost])
	_state.deck.mana = 5
	_view.abilities.refresh()
	button = _view.abilities.get_ability_button(ability.id)
	button.pressed.emit()
	assert_eq(_state.deck.mana, 5, "nothing is used before the click on the field")
	_view.battle_input.unit_picked.emit(BattleCards.click_targets(_state, ability, Ids.SIDE_HERO)[0])
	assert_eq(_state.deck.mana, 5 - ability.mana_cost)
	assert_eq(_state.get_actions_left(), 1, "it cost one of the champion's two actions")


func test_pointing_at_an_enemy_shows_whether_it_is_in_range() -> void:
	_open()
	var bowmen := await _pass_to(&"bowman")
	var goblins := _find(&"goblin")
	goblins.anchor = bowmen.anchor + Vector2i(bowmen.type.attack_range, 0)
	_view._show_attack(goblins.unit_id, Vector2(300, 200))
	assert_true(_view.shot_label.visible)
	var expected := _state.preview_attack(goblins.unit_id).damage[goblins.unit_id]
	assert_string_contains(_view.shot_label.text, "%d %s" % [expected, Glyph.DAMAGE_TYPES[bowmen.type.damage_type]])
	assert_false(_view.shot_label.text.contains("%"), "nothing weakens the shot")
	goblins.anchor = bowmen.anchor + Vector2i(bowmen.type.attack_range + 2, 0)
	_view._show_attack(goblins.unit_id, Vector2(300, 200))
	assert_string_contains(_view.shot_label.text, "50%")
	assert_string_contains(_view.shot_label.text, "far away")
	goblins.anchor = bowmen.anchor + Vector2i(bowmen.get_reach() + 1, 0)
	_view._show_attack(goblins.unit_id, Vector2(300, 200))
	assert_string_contains(_view.shot_label.text, "Out of range")
	goblins.anchor = bowmen.anchor + Vector2i(1, 0)
	_view._show_attack(goblins.unit_id, Vector2(300, 200))
	assert_string_contains(_view.shot_label.text, "50%")
	assert_string_contains(_view.shot_label.text, "enemy adjacent")
	_view._show_attack(BattleGridView.NO_UNIT, Vector2.ZERO)
	assert_false(_view.shot_label.visible)


func test_the_enemy_ai_takes_the_enemy_turns_and_the_player_cannot_order_them() -> void:
	_open()
	_view.play_enemies = true
	for i in 80:
		if _view.is_ai_turn():
			break
		assert_true(_view.battle_input.end_turn_with(CombatAction.DEFEND))
	assert_true(_view.is_ai_turn())
	assert_null(_view.battle_input.ready_unit(), "no orders on the computer's turn")
	assert_false(_view.battle_input.end_turn_with(CombatAction.DEFEND))
	await wait_until(func() -> bool: return not _view.is_ai_turn(), 10.0, "the computer finishes")
	assert_eq(_state.get_active_stack().side, Ids.SIDE_HERO)


func test_threat_flags_use_the_size_of_the_group() -> void:
	GameManager.end_game()
	GameManager.new_game(1)
	var view := (load("res://src/scenes/overworld/overworld.tscn") as PackedScene).instantiate() as OverworldView
	add_child_autofree(view)
	var game := GameManager.game
	var own := PowerRating.army_power(game.army, game.commander, 1.0, _content.rules)
	var labels: Dictionary[StringName, bool] = {}
	for object_id: int in game.overworld.objects:
		var entry: Dictionary = game.overworld.objects[object_id]
		if entry["type"] == Ids.OBJECT_ENEMY_GROUP:
			var power := PowerRating.group_power(
				GameState.make_enemy_stacks(EnemyArmy.ids_from(entry), _content), _content.rules)
			labels[PowerRating.threat_label(power, own, _content.rules)] = true
	gut.p("threat labels on the map: %s" % [labels.keys()])
	assert_gt(labels.size(), 1, "not every group reads the same against the starter army")
	GameManager.end_game()
