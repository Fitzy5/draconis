extends GutTest
## Scene tests for M11-T6: the army panel (6 champions with their abilities) and a hero's ability in battle, which costs mana.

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


# --- The army panel -------------------------------------------------------------------------

func test_the_army_button_and_key_open_the_six_champions_with_their_abilities() -> void:
	await _open_overworld()
	assert_false(_hud.army_screen.visible)
	_hud.army_button.pressed.emit()
	await _settle()
	assert_true(_hud.army_screen.visible, "the button opens it")
	assert_eq(_hud.army_screen.champion_rows.get_child_count(), 1 + 6, "the commander and the champions")
	for champion in GameManager.game.army.champions:
		var row := _hud.army_screen.champion_rows.get_node("Champion_%s" % champion.type.id)
		assert_string_contains((row.find_child("Skills", true, false).get_node("Names") as IconLine).plain, champion.type.abilities[0].display_name)
	assert_eq(_hud.army_screen.army_box.get_child_count(), GameManager.get_content().rules.army_max_stacks, "stacks and empty places")
	for stack in GameManager.game.army.stacks:
		assert_not_null(_hud.army_screen.army_box.get_node_or_null("Stack_%s" % stack.type.id))
	var rect := _hud.army_screen.get_global_rect()
	assert_true(Rect2(Vector2.ZERO, Vector2(WINDOW)).encloses(rect), "it fits the window: %s" % rect)
	await _key(KEY_T)
	assert_false(_hud.army_screen.visible, "T closes it")
	await _key(KEY_T)
	assert_true(_hud.army_screen.visible, "T opens it")
	await _key(KEY_ESCAPE)
	assert_false(_hud.army_screen.visible, "Esc closes it")


# --- Battle ---------------------------------------------------------------------------------

## A battle with the Rogue and two creature stacks against goblins.
func _open_battle() -> BattleView:
	var config := BattleState.Setup.new()
	config.arena = Ids.ARENA_OVERWORLD
	config.rules = _content.rules
	config.rng = Rng.new()
	config.rng.set_seed(SEED)
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _content.rules)
	var player := [[&"rogue", 1], [&"swordsman", 20], [&"bowman", 10]]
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


func test_a_hero_ability_shows_its_price_and_takes_the_mana() -> void:
	var view := _open_battle()
	var state := view.state
	var rogue := await _pass_to(view, &"rogue")
	state.deck.mana = 3
	view.abilities.refresh()
	var button := view.abilities.get_ability_button(&"thrown_knife")
	assert_eq((button.get_node("Row/Name") as Label).text, "Thrown Knife")
	assert_eq((button.get_node("Row/Price") as IconLine).plain, Glyph.MANA + "2")
	button.pressed.emit()
	view.battle_input.pick_cancelled.emit()
	assert_eq([view.abilities.selected, view.battle_input.picking, state.deck.mana], [&"", false, 3], "right click puts it back")
	view.abilities.press(&"thrown_knife")
	view.battle_input.unit_picked.emit(state.get_stacks_on_side(Ids.SIDE_ENEMY)[0].unit_id)
	assert_eq(state.deck.mana, 1)
	assert_eq([state.active_unit_id, state.get_actions_left()], [rogue.unit_id, 1], "it cost one of its two actions")
