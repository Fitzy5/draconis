extends GutTest
## Scene test for M4-T4: loads combat.tscn headless with a fixed battle that has a deck, and checks the HUD:
## the turn order bar, the unit panels (HP bars) and the card hand (cost, greyed-out cards, playing a card
## with real mouse clicks on the card button and on the target's capsule).
##
## Overworld arena 10 x 8. Knight (unit 1) at (2, 3), Mage (unit 2) at (0, 6), Goblin (unit 3) at (3, 3),
## Wolf (unit 4) at (8, 6). The deck holds exactly the 5 cards of HAND, so every round's hand is those 5
## (in a shuffled order). Enemy auto-play is off, so the test decides whose turn it is.

const KNIGHT := 1
const MAGE := 2
const GOBLIN := 3
const WOLF := 4
const PLACES: Dictionary[int, Vector2i] = {
	KNIGHT: Vector2i(2, 3), MAGE: Vector2i(0, 6), GOBLIN: Vector2i(3, 3), WOLF: Vector2i(8, 6),
}
const HAND: Array[StringName] = [&"fire_bolt", &"fire_bolt", &"mend", &"rally", &"sunder"]
const SCREEN_SIZE := Vector2i(1280, 720)

var _content: Content


func before_each() -> void:
	_content = Content.load_default()
	assert_true(_content.is_valid(), "content loads: %s" % [_content.errors])


# --- Setup helpers -----------------------------------------------------------------------------

## The real card catalog plus "fire_bolt_dungeon": a Fire Bolt that may only be used in dungeons.
func _catalog_with_dungeon_only_card() -> DataCatalog:
	var catalog := DataCatalog.new()
	for card: Resource in _content.cards.get_all():
		assert_true(catalog.add_resource(card, CardData))
	var limited: CardData = (_content.cards.get_by_id(&"fire_bolt") as CardData).duplicate()
	limited.id = &"fire_bolt_dungeon"
	limited.display_name = "Dungeon Bolt"
	limited.allowed_arenas = [Ids.ARENA_DUNGEON]
	assert_true(catalog.add_resource(limited, CardData), str(catalog.errors))
	return catalog


func _make_state(card_ids: Array[StringName] = HAND, catalog: DataCatalog = null) -> CombatState:
	var config := CombatState.Setup.new()
	config.arena = Ids.ARENA_OVERWORLD
	config.heroes.append(UnitState.from_data(KNIGHT, _content.heroes.get_by_id(&"knight"), Ids.SIDE_HERO))
	config.heroes.append(UnitState.from_data(MAGE, _content.heroes.get_by_id(&"mage"), Ids.SIDE_HERO))
	config.enemies.append(_content.enemies.get_by_id(&"goblin") as EnemyData)
	config.enemies.append(_content.enemies.get_by_id(&"wolf") as EnemyData)
	config.rng = Rng.new()
	config.rng.set_seed(7)
	config.rules = _content.rules
	config.cards = catalog if catalog != null else _content.cards
	if not card_ids.is_empty(): # no cards = no collection = a battle without a deck
		config.collection = CardCollection.new()
		for card_id in card_ids:
			config.collection.add_card(card_id)
	var state := CombatState.new()
	assert_true(state.setup(config), "setup succeeds")
	for unit_id: int in PLACES:
		state.units[unit_id].grid_pos = PLACES[unit_id]
	return state


## The scene inside a 1280 x 720 SubViewport, so clicks land where a player would click. Waits until the
## HUD has laid itself out.
func _make_view(state: CombatState) -> CombatView:
	var screen := SubViewport.new()
	screen.size = SCREEN_SIZE
	add_child_autofree(screen)
	var view: CombatView = (load("res://src/scenes/combat/combat.tscn") as PackedScene).instantiate()
	view.state = state
	view.animate = false
	view.auto_play_enemies = false
	screen.add_child(view)
	await _settle()
	return view


## Lets deferred HUD redraws and container layout run.
func _settle() -> void:
	await wait_process_frames(3)


func _start(state: CombatState) -> void:
	assert_true(state.start().ok, "battle starts")


## Ends turns with WAIT (straight on the state) until `unit_id` is active, then redraws.
func _turn_of(view: CombatView, unit_id: int) -> void:
	var state := view.state
	for i in 20:
		if state.active_unit_id == unit_id:
			break
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok)
	assert_eq(state.active_unit_id, unit_id, "unit %d gets a turn" % unit_id)
	view.mouse_input.refresh()
	await _settle()


## First card in hand with this card id.
func _card_in_hand(state: CombatState, card_id: StringName) -> int:
	for instance_id in state.deck.hand:
		if state.deck.get_card(instance_id).id == card_id:
			return instance_id
	fail_test("no %s in hand" % card_id)
	return -1


## Left click (press and release) at a screen position, sent through the scene's viewport like a real click.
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


func _click_card(view: CombatView, instance_id: int) -> void:
	var button := view.hud.card_hand.get_card_button(instance_id)
	assert_not_null(button, "card %d is on screen" % instance_id)
	await _click_at(view, button.get_global_rect().get_center())


func _unit_on_screen(view: CombatView, unit_id: int) -> Vector2:
	var body := view.grid_view.unit_nodes[unit_id].get_node("Body") as Node3D
	return view.camera.unproject_position(body.global_position)


func _press_key(view: CombatView, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	view.get_viewport().push_input(event)
	await _settle()


func _highlight_names(view: CombatView, prefix: String) -> Array[String]:
	var names: Array[String] = []
	for child in view.get_node("GridView/Highlights").get_children():
		if String(child.name).begins_with(prefix):
			names.append(String(child.name))
	names.sort()
	return names


# --- Turn order bar ----------------------------------------------------------------------------

func test_turn_order_bar_matches_initiative_and_drops_a_unit_that_goes_down():
	var state := _make_state()
	state.units[GOBLIN].current_hp = 1
	_start(state)
	var view := await _make_view(state)
	var bar := view.hud.turn_order_bar
	assert_eq(state.initiative.order.size(), 4, "all four units roll")
	assert_eq(bar.get_chip_ids(), state.initiative.order, "chips follow the initiative order")
	assert_eq(bar.round_label.text, "Round 1")
	var first := bar.entries.get_child(0) as PanelContainer
	var style := first.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(style.border_color, TurnOrderBar.ACTIVE_BORDER, "the first unit to act is marked active")

	await _turn_of(view, KNIGHT)
	var bolt := _card_in_hand(state, &"fire_bolt")
	assert_true(view.mouse_input.play_card(bolt, GOBLIN), "Fire Bolt on the Goblin")
	assert_true(state.units[GOBLIN].is_down, "the Goblin went down")
	await _settle()
	var expected: Array[int] = []
	for unit_id in state.initiative.order:
		if unit_id != GOBLIN:
			expected.append(unit_id)
	assert_eq(bar.get_chip_ids(), expected, "the Goblin's chip is gone, the rest keep their order")
	assert_null(bar.entries.get_node_or_null("Turn_%d" % GOBLIN))

	# Units before the Knight already acted this round: their chips are dimmed.
	var knight_index := state.initiative.order.find(KNIGHT)
	for unit_id in expected:
		var chip := bar.entries.get_node("Turn_%d" % unit_id) as Control
		var acted := state.initiative.order.find(unit_id) < knight_index
		assert_eq(chip.modulate, TurnOrderBar.DONE_MODULATE if acted else Color.WHITE,
			"unit %d dimmed only if it already acted" % unit_id)


func test_turn_order_bar_shows_the_new_round_order():
	var state := _make_state()
	_start(state)
	var view := await _make_view(state)
	for i in 4:
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok)
	assert_eq(state.round_number, 2, "round 2 started")
	await _settle()
	assert_eq(view.hud.turn_order_bar.get_chip_ids(), state.initiative.order, "round 2 order")
	assert_eq(view.hud.turn_order_bar.round_label.text, "Round 2")


# --- Unit panels -------------------------------------------------------------------------------

func test_unit_panels_show_hp_bars_for_every_unit():
	var state := _make_state()
	state.units[WOLF].current_hp = 5
	_start(state)
	var view := await _make_view(state)
	assert_eq(view.hud.hero_panels.get_child_count(), 2, "one panel per hero")
	assert_eq(view.hud.enemy_panels.get_child_count(), 2, "one panel per enemy")
	for unit_id: int in state.units:
		var unit: UnitState = state.units[unit_id]
		var panel := view.hud.get_unit_panel(unit_id)
		assert_not_null(panel, "panel for unit %d" % unit_id)
		assert_eq(panel.name_label.text, unit.data.display_name)
		assert_eq(int(panel.hp_bar.max_value), unit.get_max_hp(), "bar max = max HP")
		assert_eq(int(panel.hp_bar.value), unit.current_hp, "bar value = HP")
		assert_eq(panel.hp_label.text, "HP %d / %d" % [unit.current_hp, unit.get_max_hp()])
	assert_eq(int(view.hud.get_unit_panel(WOLF).hp_bar.value), 5, "the hurt Wolf's bar is low")


# --- Card hand ---------------------------------------------------------------------------------

func test_hand_shows_five_cards_with_their_cost_and_the_energy():
	var state := _make_state()
	_start(state)
	var view := await _make_view(state)
	await _turn_of(view, KNIGHT)
	var hand := view.hud.card_hand
	assert_true(hand.visible, "the hand shows when the battle has a deck")
	assert_eq(state.deck.hand.size(), 5, "5 cards drawn")
	assert_eq(hand.get_shown_ids(), state.deck.hand, "one card button per card, in hand order")
	for instance_id in state.deck.hand:
		var card := state.deck.get_card(instance_id)
		var button := hand.get_card_button(instance_id)
		assert_eq((button.get_node("Rows/Cost") as Label).text, str(card.cost), "%s shows its cost" % card.id)
		assert_eq((button.get_node("Rows/Name") as Label).text, card.display_name)
		assert_false(button.disabled, "%s is playable with 3 energy" % card.id)
	assert_eq(hand.energy_label.text, "Energy\n3 / 3")


func test_hand_is_hidden_in_a_battle_without_a_deck():
	var empty: Array[StringName] = []
	var state := _make_state(empty)
	_start(state)
	var view := await _make_view(state)
	assert_null(state.deck, "no collection, no deck")
	assert_false(view.hud.card_hand.visible, "no hand on screen")


func test_cards_the_player_cannot_afford_are_greyed_out():
	var state := _make_state()
	_start(state)
	var view := await _make_view(state)
	await _turn_of(view, KNIGHT)
	var bolt := _card_in_hand(state, &"fire_bolt")
	assert_true(view.mouse_input.play_card(bolt, WOLF), "Fire Bolt played (3 -> 1 energy)")
	await _settle()
	assert_eq(state.deck.energy, 1)
	var hand := view.hud.card_hand
	assert_eq(hand.energy_label.text, "Energy\n1 / 3")
	for instance_id in state.deck.hand:
		var card := state.deck.get_card(instance_id)
		var button := hand.get_card_button(instance_id)
		var affordable := card.cost <= 1
		assert_eq(button.disabled, not affordable, "%s (cost %d) greyed out only if unaffordable" % [card.id, card.cost])
		assert_eq(button.modulate, Color.WHITE if affordable else CardHand.GREYED_MODULATE)
		if not affordable:
			assert_string_contains(button.tooltip_text, "not enough energy")
	# A click on a greyed-out card does nothing.
	var other_bolt := _card_in_hand(state, &"fire_bolt")
	var before := state.event_log.size()
	await _click_card(view, other_bolt)
	assert_eq(view.mouse_input.selected_card, CombatInput.NO_CARD, "not selected")
	assert_eq(state.event_log.size(), before, "nothing happened")
	assert_eq(state.deck.energy, 1)


func test_cards_blocked_by_the_arena_are_greyed_out():
	var ids: Array[StringName] = [&"fire_bolt_dungeon", &"fire_bolt", &"mend", &"rally", &"sunder"]
	var state := _make_state(ids, _catalog_with_dungeon_only_card())
	_start(state)
	var view := await _make_view(state)
	await _turn_of(view, KNIGHT)
	var blocked := _card_in_hand(state, &"fire_bolt_dungeon")
	var normal := _card_in_hand(state, &"fire_bolt")
	var hand := view.hud.card_hand
	assert_eq(state.deck.energy, 3, "full energy, so cost is not the reason")
	assert_true(hand.get_card_button(blocked).disabled, "the dungeon-only card is greyed out on the overworld")
	assert_string_contains(hand.get_card_button(blocked).tooltip_text, "blocked in this arena")
	assert_false(hand.get_card_button(normal).disabled, "the normal Fire Bolt with the same cost is not")
	var before := state.event_log.size()
	await _click_card(view, blocked)
	assert_eq(state.event_log.size(), before, "clicking it does nothing")


func test_cards_are_greyed_out_during_an_enemy_turn():
	var state := _make_state()
	_start(state)
	var view := await _make_view(state)
	await _turn_of(view, GOBLIN)
	for instance_id in state.deck.hand:
		var button := view.hud.card_hand.get_card_button(instance_id)
		assert_true(button.disabled, "no card can be played on the Goblin's turn")
		assert_string_contains(button.tooltip_text, "wait for a hero's turn")


# --- Playing cards -----------------------------------------------------------------------------

## The acceptance test: click a card, then click the target's capsule. Energy and the target's HP change.
func test_clicking_a_card_then_an_enemy_plays_it():
	var state := _make_state()
	_start(state)
	var view := await _make_view(state)
	await _turn_of(view, KNIGHT)
	var bolt := _card_in_hand(state, &"fire_bolt")
	var card := state.deck.get_card(bolt)
	var wolf := state.units[WOLF]
	var hp_before := wolf.current_hp
	var expected_damage := CardEffects.effect_damage(card, wolf, state.rules)
	assert_gt(expected_damage, 0)

	await _click_card(view, bolt)
	assert_eq(view.mouse_input.selected_card, bolt, "the card waits for its target")
	assert_eq(state.deck.energy, 3, "nothing spent yet")
	assert_eq(_highlight_names(view, "CardTarget_"), ["CardTarget_3_3", "CardTarget_8_6"],
		"both enemies are marked as targets")
	var button_style := view.hud.card_hand.get_card_button(bolt).get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(button_style.border_color, CardHand.SELECTED_BORDER, "the selected card is outlined")
	assert_eq((view.hud.get_unit_panel(WOLF).get_theme_stylebox("panel") as StyleBoxFlat).border_color,
		UnitPanel.TARGET_BORDER, "the Wolf's panel is marked as a target")

	await _click_at(view, _unit_on_screen(view, WOLF))
	assert_eq(state.deck.energy, 3 - card.cost, "energy paid")
	assert_eq(wolf.current_hp, hp_before - expected_damage, "the Wolf took the card's damage")
	assert_false(state.deck.hand.has(bolt), "the card left the hand")
	assert_eq(view.mouse_input.selected_card, CombatInput.NO_CARD, "selection cleared")
	assert_eq(state.active_unit_id, KNIGHT, "playing a card does not end the turn")
	assert_eq(view.hud.card_hand.energy_label.text, "Energy\n%d / 3" % (3 - card.cost))
	assert_eq(int(view.hud.get_unit_panel(WOLF).hp_bar.value), wolf.current_hp, "the Wolf's HP bar dropped")
	assert_false(view.hud.card_hand.get_shown_ids().has(bolt), "the card button is gone")
	assert_eq(_highlight_names(view, "CardTarget_"), [], "target marks cleared")
	assert_false(_highlight_names(view, "Reach_").is_empty(), "the move tiles are back")


func test_clicking_a_card_then_an_ally_panel_heals_it():
	var state := _make_state()
	_start(state)
	var view := await _make_view(state)
	await _turn_of(view, KNIGHT)
	var mage := state.units[MAGE]
	mage.current_hp = 3
	var mend := _card_in_hand(state, &"mend")
	var card := state.deck.get_card(mend)
	await _click_card(view, mend)
	assert_eq(view.mouse_input.selected_card, mend)
	var panel := view.hud.get_unit_panel(MAGE)
	await _click_at(view, panel.get_global_rect().get_center())
	assert_eq(mage.current_hp, mini(3 + card.amount, mage.get_max_hp()), "the Mage was healed")
	assert_eq(state.deck.energy, 3 - card.cost, "energy paid")
	assert_eq(int(panel.hp_bar.value), mage.current_hp, "the Mage's HP bar rose")


func test_a_card_without_a_target_plays_on_click():
	var state := _make_state()
	_start(state)
	var view := await _make_view(state)
	await _turn_of(view, KNIGHT)
	var rally := _card_in_hand(state, &"rally")
	var mov_before := state.units[KNIGHT].get_stat(&"mov")
	await _click_card(view, rally)
	assert_eq(state.deck.energy, 3 - state.deck.get_card(rally).cost, "energy paid")
	assert_eq(state.units[KNIGHT].get_stat(&"mov"), mov_before + 1, "+1 MOV")
	assert_eq(view.mouse_input.selected_card, CombatInput.NO_CARD, "nothing left selected")
	assert_true(view.hud.get_unit_panel(KNIGHT).status_label.visible, "the buff shows on the Knight's panel")


func test_wrong_target_does_nothing_and_escape_cancels():
	var state := _make_state()
	_start(state)
	var view := await _make_view(state)
	await _turn_of(view, KNIGHT)
	var bolt := _card_in_hand(state, &"fire_bolt")
	await _click_card(view, bolt)
	var before := state.event_log.size()
	var knight_pos := state.units[KNIGHT].grid_pos
	await _click_at(view, _unit_on_screen(view, MAGE))
	assert_eq(state.event_log.size(), before, "an ally is not a Fire Bolt target: nothing happens")
	assert_eq(state.units[KNIGHT].grid_pos, knight_pos, "and the Knight does not move")
	assert_eq(view.mouse_input.selected_card, bolt, "the card stays selected")
	await _press_key(view, KEY_ESCAPE)
	assert_eq(view.mouse_input.selected_card, CombatInput.NO_CARD, "Esc cancels")
	assert_eq(state.deck.energy, 3, "nothing spent")
	assert_eq(_highlight_names(view, "CardTarget_"), [])
	# Clicking the card twice also cancels.
	await _click_card(view, bolt)
	await _click_card(view, bolt)
	assert_eq(view.mouse_input.selected_card, CombatInput.NO_CARD, "second click cancels")


func test_dropping_a_card_on_a_unit_panel_plays_it():
	var state := _make_state()
	_start(state)
	var view := await _make_view(state)
	await _turn_of(view, KNIGHT)
	var bolt := _card_in_hand(state, &"fire_bolt")
	var drag_data := {"card_instance_id": bolt}
	var goblin_panel := view.hud.get_unit_panel(GOBLIN)
	var mage_panel := view.hud.get_unit_panel(MAGE)
	assert_false(mage_panel._can_drop_data(Vector2.ZERO, drag_data), "a Fire Bolt cannot be dropped on an ally")
	assert_true(goblin_panel._can_drop_data(Vector2.ZERO, drag_data), "but can on an enemy")

	# A real drag: press on the card, move the mouse over the Goblin's panel, release.
	var hp_before := state.units[GOBLIN].current_hp
	var from := view.hud.card_hand.get_card_button(bolt).get_global_rect().get_center()
	var to := goblin_panel.get_global_rect().get_center()
	await _drag(view, from, to)
	assert_lt(state.units[GOBLIN].current_hp, hp_before, "the Goblin took damage")
	assert_eq(state.deck.energy, 1, "2 energy paid")
	assert_false(state.deck.hand.has(bolt), "the card left the hand")

	# Dropped on an ally instead, the other Fire Bolt is not played.
	var other := _card_in_hand(state, &"sunder")
	var before := state.event_log.size()
	await _drag(view, view.hud.card_hand.get_card_button(other).get_global_rect().get_center(),
		mage_panel.get_global_rect().get_center())
	assert_eq(state.event_log.size(), before, "Sunder dropped on an ally does nothing")


func _drag(view: CombatView, from: Vector2, to: Vector2) -> void:
	var viewport := view.get_viewport()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = from
	press.global_position = from
	viewport.push_input(press)
	for step in range(1, 11):
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = from.lerp(to, step / 10.0)
		motion.global_position = motion.position
		motion.relative = (to - from) / 10.0
		viewport.push_input(motion)
		await wait_process_frames(1)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = to
	release.global_position = to
	viewport.push_input(release)
	await _settle()
