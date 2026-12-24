extends GutTest
## Scene tests for M11-T6: the army panel (6 champions, 2 slots each, cards dragged in and out with the mouse)
## and the champion's slotted cards next to its abilities in battle.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const SEED := 4242
const WINDOW := Vector2i(1280, 720)
const COMMANDER := BattleState.COMMANDER_UNIT_ID

var _content: Content
var _view: OverworldView
var _hud: OverworldHud
var _window_before: Vector2i


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_window_before = get_tree().root.size
	get_tree().root.size = WINDOW
	PauseMenu.pause_tree = false


func after_each() -> void:
	PauseMenu.close()
	PauseMenu.pause_tree = true
	FloatingPanel.forget_places()
	if SceneRouter.current != null and is_instance_valid(SceneRouter.current):
		SceneRouter.current.free()
	SceneRouter.current = null
	SceneRouter.host = null
	GameManager.end_game()
	get_tree().root.size = _window_before


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _open_overworld() -> void:
	SceneRouter.host = self
	GameManager.new_game(SEED)
	AllChampions.add_to(GameManager.game, GameManager.get_content())
	var cards := GameManager.game.collection
	cards.unslot_card(cards.get_slotted(&"cleric")[0]) # every slot empty
	for i in 2:
		cards.add_card(&"fire_bolt")
	_view = SceneRouter.go_to_overworld()
	_hud = _view.hud
	await _settle()


func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	get_viewport().push_input(event)
	await _settle()


func _mouse_button(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	event.position = at
	event.global_position = at
	get_viewport().push_input(event)
	await _settle()


func _mouse_move(from: Vector2, to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = to
	event.global_position = to
	event.relative = to - from
	get_viewport().push_input(event)
	await _settle()


## A real drag with the mouse from one control to another.
func _drag(from: Control, to: Control) -> void:
	var start := from.get_global_rect().get_center()
	var end := to.get_global_rect().get_center()
	await _mouse_button(start, true)
	await _mouse_move(start, start.lerp(end, 0.5))
	await _mouse_move(start.lerp(end, 0.5), end)
	await _mouse_button(end, false)


func _instance_of(card_id: StringName) -> int:
	var cards := GameManager.game.collection
	for instance_id in cards.get_instance_ids():
		if cards.get_card_id(instance_id) == card_id:
			return instance_id
	fail_test("%s is not owned" % card_id)
	return -1


func _slot_text(champion_id: StringName, index: int) -> String:
	return (_hud.army_screen.get_slot(champion_id, index).find_child("Card", true, false) as Label).text


# --- The army panel -------------------------------------------------------------------------

func test_the_army_button_and_key_open_the_six_champions_with_two_slots_each() -> void:
	await _open_overworld()
	assert_false(_hud.army_screen.visible)
	_hud.army_button.pressed.emit()
	await _settle()
	assert_true(_hud.army_screen.visible, "the button opens it")
	assert_eq(_hud.army_screen.champion_rows.get_child_count(), 6)
	for champion in GameManager.game.army.champions:
		for index in 2:
			assert_eq(_slot_text(champion.type.id, index), "Empty slot")
		assert_null(_hud.army_screen.get_slot(champion.type.id, 2))
	assert_eq(_hud.army_screen.army_box.get_child_count(), GameManager.game.army.stacks.size())
	var rect := _hud.army_screen.get_global_rect()
	assert_true(Rect2(Vector2.ZERO, Vector2(WINDOW)).encloses(rect), "it fits the window: %s" % rect)
	await _key(KEY_T)
	assert_false(_hud.army_screen.visible, "T closes it")
	await _key(KEY_T)
	assert_true(_hud.army_screen.visible, "T opens it")
	await _key(KEY_ESCAPE)
	assert_false(_hud.army_screen.visible, "Esc closes it")


func test_cards_are_dragged_into_a_slot_and_back_out() -> void:
	await _open_overworld()
	_hud.open_cards()
	_hud.open_army()
	await _settle()
	watch_signals(_hud.army_screen)
	var cards := GameManager.game.collection
	var deck_before := cards.get_equipped_ids().size()
	var screen := _hud.army_screen

	await _drag(screen.get_card_row(&"fire_bolt"), screen.get_slot(&"mage", 0))
	assert_eq(cards.get_slotted(&"mage").size(), 1, "the drag slotted a card")
	assert_eq(_slot_text(&"mage", 0), "Fire Bolt")
	assert_eq(cards.get_equipped_ids().size(), deck_before - 1, "it left the commander's deck")
	assert_eq(_hud.cards_screen.summary_label.text, "%d cards, %d equipped" % [cards.size(), deck_before - 1],
		"the open Cards panel follows")
	assert_signal_emitted(screen, "slots_changed")

	var bolt := cards.get_slotted(&"mage")[0]
	await _drag(screen.get_slot(&"mage", 0), screen.get_slot(&"knight", 1))
	assert_eq(cards.get_slot_owner(bolt), &"knight", "moved between champions")
	assert_eq(_slot_text(&"mage", 0), "Empty slot")

	await _drag(screen.get_slot(&"knight", 0), screen.card_scroll)
	assert_eq(cards.get_slot_owner(bolt), &"", "dragged back to the list")
	assert_eq(cards.get_equipped_ids().size(), deck_before)


func test_a_full_champion_swaps_the_card_dropped_on_and_x_takes_one_out() -> void:
	await _open_overworld()
	_hud.open_army()
	await _settle()
	var screen := _hud.army_screen
	var cards := GameManager.game.collection
	var ids := cards.get_instance_ids()
	assert_true(screen.slot(&"mage", ids[0]))
	assert_true(screen.slot(&"mage", ids[1]))
	assert_false(screen.slot(&"mage", ids[2]), "both slots are full")
	assert_true(screen.slot(&"mage", ids[2], ids[1]), "dropped on a filled slot it replaces that card")
	assert_eq(cards.get_slotted(&"mage"), [ids[0], ids[2]] as Array[int])
	assert_false(screen.slot(&"nobody", ids[3]))
	(screen.get_slot(&"mage", 0).find_child("Remove", true, false) as Button).pressed.emit()
	assert_eq(cards.get_slotted(&"mage"), [ids[2]] as Array[int])


func test_a_card_is_dragged_from_the_cards_panel_onto_a_champion_beside_it() -> void:
	await _open_overworld()
	_hud.open_army()
	_hud.open_cards()
	await _settle()
	var screen := _hud.army_screen
	var panel := _hud.cards_screen
	assert_true(screen.visible and panel.visible, "both stay open")
	var window := Rect2(Vector2.ZERO, Vector2(WINDOW))
	assert_true(window.encloses(screen.get_global_rect()), "army fits: %s" % screen.get_global_rect())
	assert_true(window.encloses(panel.get_global_rect()), "cards fit: %s" % panel.get_global_rect())
	assert_false(screen.get_global_rect().intersects(panel.get_global_rect()),
		"side by side: %s and %s" % [screen.get_global_rect(), panel.get_global_rect()])

	var cards := GameManager.game.collection
	var deck_before := cards.get_equipped_ids().size()
	var row := panel.rows.get_node("Row_fire_bolt") as CardFace
	await _drag(row, screen.get_slot(&"mage", 0))
	assert_eq(cards.get_slotted(&"mage").size(), 1, "the drag slotted a card")
	assert_eq(_slot_text(&"mage", 0), "Fire Bolt")
	assert_eq(cards.get_equipped_ids().size(), deck_before - 1)
	assert_eq(panel.summary_label.text, "%d cards, %d equipped" % [cards.size(), deck_before - 1])
	assert_true(screen.get_slot(&"mage", 0) is CardFace, "a slot and a row share the card look")
	assert_true(screen.get_card_row(&"fire_bolt") is CardFace)


func test_a_card_with_every_copy_in_a_slot_cannot_be_dragged_from_the_cards_panel() -> void:
	await _open_overworld()
	var cards := GameManager.game.collection
	var copies := 0
	for instance_id in cards.get_instance_ids():
		if cards.get_card_id(instance_id) == &"fire_bolt":
			cards.slot_card(instance_id, &"mage", 2)
			copies += 1
	assert_eq(copies, 2)
	_hud.open_cards()
	await _settle()
	var row := _hud.cards_screen.rows.get_node("Row_fire_bolt") as Control
	assert_eq(row.get_meta("instance_id"), -1)
	assert_string_contains(row.tooltip_text, "Every copy")


# --- Battle ---------------------------------------------------------------------------------

## A battle with the Mage (holding these cards) and two creature stacks against goblins.
func _open_battle(slotted: Array[StringName]) -> BattleView:
	var config := BattleState.Setup.new()
	config.arena = Ids.ARENA_OVERWORLD
	config.rules = _content.rules
	config.rng = Rng.new()
	config.rng.set_seed(SEED)
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _content.rules)
	var player := [[&"mage", 1], [&"swordsman", 20], [&"bowman", 10]]
	for i in player.size():
		var placement := BattleState.Placement.new()
		placement.source = StackState.from_type(-1, _content.units.get_by_id(player[i][0]) as UnitTypeData,
			Ids.SIDE_HERO, player[i][1])
		placement.anchor = Vector2i(1, 1 + 3 * i)
		config.placements.append(placement)
	config.enemies.append(StackState.from_type(-1, _content.units.get_by_id(&"goblin") as UnitTypeData,
		Ids.SIDE_ENEMY, 40))
	config.cards = _content.cards
	config.collection = CardCollection.new()
	for card_id in slotted:
		config.collection.slot_card(config.collection.add_card(card_id), &"mage", 2)
	config.collection.add_card(&"rally")
	var state := BattleState.new()
	assert_true(state.setup(config))
	assert_true(state.start().ok)
	var view := (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate() as BattleView
	view.animate = false
	view.state = state
	add_child_autofree(view)
	return view


func _pass_to(view: BattleView, type_id: StringName) -> StackState:
	for i in 40:
		if view.state.get_active_stack().type.id == type_id:
			await _settle()
			return view.state.get_active_stack()
		assert_true(view.battle_input.end_turn_with(CombatAction.DEFEND))
	fail_test("%s never had a turn" % type_id)
	return null


## The Mage's turn with both stacks still to act, so the cycle goes on after it and one more (cards stay used).
func _pass_to_early_mage(view: BattleView) -> StackState:
	for i in 40:
		var mage := await _pass_to(view, &"mage")
		if view.state.get_cycle_waiting().size() > 2:
			return mage
		assert_true(view.battle_input.end_turn_with(CombatAction.DEFEND))
	fail_test("the Mage never acted before the stacks")
	return null


func test_fire_bolt_in_the_mages_slot_is_played_on_the_mages_turn() -> void:
	var view := _open_battle([&"fire_bolt"])
	var state := view.state
	await _pass_to(view, &"commander")
	assert_eq(view.abilities.get_shown_card_ids(), [] as Array[int], "the commander has no champion cards")
	for instance_id in state.deck.hand:
		assert_ne(state.deck.get_card(instance_id).id, &"fire_bolt", "not in the commander's hand")

	var mage := await _pass_to_early_mage(view)
	var bolt := state.get_champion_cards(mage.unit_id)[0]
	assert_true(view.abilities.visible, "shown although the Mage has no abilities")
	assert_eq(view.abilities.get_shown_card_ids(), [bolt] as Array[int])
	var button := view.abilities.get_card_button(bolt)
	assert_false(button.disabled)
	var goblin: StackState = state.get_stacks_on_side(Ids.SIDE_ENEMY)[0]
	var card := state.get_champion_card(bolt)
	var expected: int = BattleCards.damage_by_unit(state, card, mage.type.mag, Ids.SIDE_HERO, goblin.unit_id,
		BattleCards.NO_TILE)[goblin.unit_id]
	var hp := goblin.get_total_hp()
	var energy := state.deck.energy

	button.pressed.emit()
	assert_eq(view.abilities.selected_card, bolt)
	assert_true(view.battle_input.picking)
	view.battle_input.unit_hovered.emit(goblin.unit_id)
	assert_eq(view.hint_label.text, "Fire Bolt: Goblin -%d" % expected)
	view.battle_input.unit_picked.emit(goblin.unit_id)

	assert_eq(goblin.get_total_hp(), hp - expected, "with the Mage's MAG")
	assert_eq(state.deck.energy, energy, "no energy")
	assert_eq(state.get_actions_left(), 1, "it cost one of the Mage's two actions")
	assert_true(state.is_champion_card_played(bolt))
	assert_eq(view.abilities.selected_card, -1)


func test_a_used_card_is_greyed_until_the_next_cycle() -> void:
	var view := _open_battle([&"mend", &"weaken"])
	var state := view.state
	var mage := await _pass_to_early_mage(view)
	var ids := state.get_champion_cards(mage.unit_id)
	assert_eq(view.abilities.get_shown_card_ids(), ids)
	var cycle := state.cycle
	# A second turn in the same cycle, as a Haste card would give.
	view.abilities.press_card(ids[1])
	view.abilities.pick_unit(state.get_stacks_on_side(Ids.SIDE_ENEMY)[0].unit_id)
	assert_true(view.battle_input.end_turn_with(CombatAction.DEFEND))
	assert_eq(state.cycle, cycle, "the cycle is still running")
	state.timeline.act_now(mage.unit_id)
	assert_true(view.battle_input.end_turn_with(CombatAction.DEFEND))
	await _settle()
	assert_eq(state.active_unit_id, mage.unit_id)
	assert_true(view.abilities.get_card_button(ids[1]).disabled, "used: greyed")
	assert_string_contains(view.abilities.get_card_button(ids[1]).tooltip_text, "Used: back once")
	assert_false(view.abilities.get_card_button(ids[0]).disabled)
	view.abilities.press_card(ids[1])
	assert_eq(view.abilities.selected_card, -1, "it cannot be picked up")
	# Around to the next cycle.
	while state.cycle == cycle:
		assert_true(view.battle_input.end_turn_with(CombatAction.DEFEND))
	await _pass_to(view, &"mage")
	assert_false(view.abilities.get_card_button(ids[1]).disabled, "back in the next cycle")


func test_right_click_puts_an_aimed_champion_card_back() -> void:
	var view := _open_battle([&"fire_bolt"])
	var mage := await _pass_to(view, &"mage")
	var bolt := view.state.get_champion_cards(mage.unit_id)[0]
	view.abilities.press_card(bolt)
	view.battle_input.pick_cancelled.emit()
	assert_eq(view.abilities.selected_card, -1)
	assert_false(view.battle_input.picking)
	assert_eq(view.state.active_unit_id, mage.unit_id)
