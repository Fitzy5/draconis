extends GutTest
## M6-T3 scene test, on the stack battle since M14-T1: arena restrictions in play. At least 2 cards and 1 ability are
## overworld-only (in their data files); in a dungeon battle they are greyed out and cannot be used, and every way of
## trying (a real click on the greyed button, the calls behind the HUD, and the state's own play_card / apply_action)
## changes nothing. On the overworld the same cards and abilities work.
##
## The battle scene goes into a 1280 x 720 SubViewport so clicks land where a player would click. The commander has
## exactly 5 cards and these tests deal hands of 5, so its hand holds all of them.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const COMMANDER := BattleState.COMMANDER_UNIT_ID
const SCREEN_SIZE := Vector2i(1280, 720)
## Both overworld-only starter cards twice, plus a Fire Bolt allowed everywhere.
const DECK: Array[StringName] = [&"rally", &"battle_cry", &"rally", &"battle_cry", &"fire_bolt"]
const OVERWORLD_ONLY_CARDS: Array[StringName] = [&"rally", &"battle_cry"]
## Champion id -> its overworld-only ability, as listed in data/units.
const OVERWORLD_ONLY_ABILITIES: Dictionary[StringName, StringName] = {
	&"archer": &"volley", &"shaman": &"call_lightning",
}

var _content: Content
var _host: SubViewport
var _view: BattleView
var _state: BattleState


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_host = SubViewport.new()
	_host.size = SCREEN_SIZE
	add_child_autofree(_host)


# --- Helpers -----------------------------------------------------------------------------------

## A battle of the Archer, the Shaman and one more champion against 40 skeletons, shown by battle.tscn.
func _open(arena: StringName, third: StringName = &"knight") -> void:
	var config := BattleState.Setup.new()
	config.arena = arena
	config.rules = AllChampions.with_places(_content.rules)
	config.rules.commander_start_hand_size = DECK.size()
	config.rules.starter_cards = _content.cards.get_ids() # these tests play every card without learning its tree
	config.rng = Rng.new()
	config.rng.set_seed(88)
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _content.rules)
	for champion_id: StringName in [&"archer", &"shaman", third]:
		var placement := BattleState.Placement.new()
		placement.source = StackState.from_type(-1, _content.units.get_by_id(champion_id) as UnitTypeData,
			Ids.SIDE_HERO, 1)
		placement.anchor = Vector2i(1, config.placements.size() * 2)
		config.placements.append(placement)
	config.enemies.append(StackState.from_type(-1, _content.units.get_by_id(&"skeleton") as UnitTypeData,
		Ids.SIDE_ENEMY, 40))
	config.cards = _content.cards
	config.collection = CardCollection.new()
	for card_id in DECK:
		config.collection.add_card(card_id)
	_state = BattleState.new()
	assert_true(_state.setup(config))
	assert_true(_state.start().ok)
	_view = (load("res://src/scenes/combat/battle.tscn") as PackedScene).instantiate()
	_view.animate = false
	_view.play_enemies = false # the test decides whose turn it is
	_view.state = _state
	_host.add_child(_view)
	await _settle()
	assert_eq(_state.arena, arena)


func _settle() -> void:
	await wait_process_frames(3)


## Ends turns with DEFEND until the unit of this type is active.
func _turn_of(type_id: StringName) -> StackState:
	for i in 60:
		if _state.get_active_stack().type.id == type_id:
			break
		assert_true(_state.apply_action(CombatAction.defend(_state.active_unit_id)).ok)
	assert_eq(_state.get_active_stack().type.id, type_id, "%s gets a turn" % type_id)
	await _settle()
	return _state.get_active_stack()


## Left click (press and release) in the middle of a button, sent through the scene's viewport.
func _click(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	_host.push_input(motion)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		_host.push_input(event)
	await _settle()


func _cards_in_hand(card_id: StringName) -> Array[int]:
	var result: Array[int] = []
	for instance_id in _state.deck.hand:
		if _state.deck.get_card(instance_id).id == card_id:
			result.append(instance_id)
	return result


## Every living unit id, so a blocked card or ability is tried on every possible target.
func _all_targets() -> Array[int]:
	var result: Array[int] = [BattleCards.NO_TARGET]
	for unit in _state.get_stacks_on_side(Ids.SIDE_HERO) + _state.get_stacks_on_side(Ids.SIDE_ENEMY):
		result.append(unit.unit_id)
	return result


## Everything a card or ability could change, compared by value.
func _snapshot() -> Dictionary:
	var rows := {}
	for id: int in _state.stacks:
		var unit := _state.stacks[id]
		var effects := []
		for effect: StatusEffects.Effect in unit.statuses.get_effects():
			effects.append([effect.kind, effect.turns_left, effect.add])
		var stats := []
		for stat: StringName in Ids.STACK_STATS:
			stats.append(unit.get_stat(stat))
		rows[id] = [unit.get_total_hp(), unit.anchor, stats, effects, unit.ability_uses.duplicate()]
	return {
		"active": _state.active_unit_id, "log": var_to_str(_state.event_log),
		"rng": _state.rng.get_state(), "units": rows,
		"deck": [_state.deck.draw_pile.duplicate(), _state.deck.hand.duplicate(),
			_state.deck.discard_pile.duplicate(), _state.deck.mana],
	}


# --- Data --------------------------------------------------------------------------------------

func test_the_data_makes_at_least_2_cards_and_1_ability_overworld_only() -> void:
	assert_true(_content.is_valid(), "game data loads: %s" % [_content.errors])
	var only_overworld: Array[StringName] = [Ids.ARENA_OVERWORLD]
	var cards: Array[String] = []
	for card: CardData in _content.cards.get_all():
		if card.allowed_arenas == only_overworld:
			cards.append(String(card.id))
	cards.sort()
	assert_eq(cards, ["battle_cry", "rally"] as Array[String], "overworld-only cards")
	var abilities := {}
	for unit: UnitTypeData in _content.units.get_all():
		for ability in unit.abilities:
			if ability.allowed_arenas == only_overworld:
				abilities[unit.id] = ability.id
	assert_eq(abilities, {&"archer": &"volley", &"shaman": &"call_lightning"}, "overworld-only abilities")
	# And some abilities that work everywhere, so a dungeon battle still has abilities to use.
	for pair: Array in [[&"knight", &"shield_wall"], [&"cleric", &"prayer"]]:
		assert_eq((_content.units.get_by_id(pair[0]) as UnitTypeData).get_ability(pair[1]).allowed_arenas,
			[Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON] as Array[StringName])


# --- Dungeon: cards ----------------------------------------------------------------------------

func test_overworld_only_cards_are_greyed_out_and_cannot_be_played_in_a_dungeon_battle() -> void:
	await _open(Ids.ARENA_DUNGEON)
	await _turn_of(&"commander")
	assert_eq(_state.deck.hand.size(), DECK.size(), "the whole test deck is in hand")
	assert_gte(_state.deck.mana, 3, "full mana, so cost is not the reason")
	for card_id in OVERWORLD_ONLY_CARDS:
		for instance_id in _cards_in_hand(card_id):
			var button := _view.battle_hand.get_card_button(instance_id)
			assert_true(button.disabled, "%s is greyed out" % card_id)
			assert_string_contains(button.tooltip_text, "not allowed here")
			var before := _snapshot()
			await _click(button)
			assert_eq(_view.battle_hand.selected, -1, "%s: the click selects nothing" % card_id)
			_view.battle_hand.press_card(instance_id)
			assert_eq(_view.battle_hand.selected, -1, "%s: nor does the call behind it" % card_id)
			for target_id in _all_targets():
				assert_eq(_state.check_card(instance_id, target_id), ActionResult.ERR_ARENA_BLOCKED)
				var result := _state.play_card(instance_id, target_id)
				assert_eq([result.ok, result.error, result.events.size()], [false, ActionResult.ERR_ARENA_BLOCKED, 0],
					"%s on %d" % [card_id, target_id])
			await _settle()
			assert_eq(_snapshot(), before, "%s: state unchanged after every try" % card_id)
	# The card allowed everywhere still plays, so the hand itself works in the dungeon.
	var bolt := _cards_in_hand(&"fire_bolt")[0]
	assert_false(_view.battle_hand.get_card_button(bolt).disabled, "Fire Bolt (both arenas) is not greyed out")
	var skeletons := _state.get_stacks_on_side(Ids.SIDE_ENEMY)[0]
	var hp := skeletons.get_total_hp()
	await _click(_view.battle_hand.get_card_button(bolt))
	assert_eq(_view.battle_hand.selected, bolt, "a real click picks it up")
	_view.battle_input.unit_picked.emit(skeletons.unit_id)
	assert_lt(skeletons.get_total_hp(), hp)


# --- Dungeon: abilities ------------------------------------------------------------------------

func test_overworld_only_abilities_are_greyed_out_and_cannot_be_used_in_a_dungeon_battle() -> void:
	await _open(Ids.ARENA_DUNGEON)
	var bar := _view.abilities
	for champion_id: StringName in OVERWORLD_ONLY_ABILITIES:
		var ability_id: StringName = OVERWORLD_ONLY_ABILITIES[champion_id]
		var champion := await _turn_of(champion_id)
		assert_true(bar.visible, "%s's ability bar is shown" % champion_id)
		assert_eq(bar.get_shown_ids(), [ability_id] as Array[StringName])
		_state.deck.mana = 5
		bar.refresh()
		var button := bar.get_ability_button(ability_id)
		assert_true(button.disabled, "%s is greyed out" % ability_id)
		assert_eq(button.modulate, AbilityBar.GREYED_MODULATE)
		assert_string_contains(button.tooltip_text, "Not allowed here")
		var before := _snapshot()
		await _click(button)
		assert_eq(bar.selected, &"", "%s: the click selects nothing" % ability_id)
		bar.press(ability_id)
		assert_eq(bar.selected, &"", "%s: nor does the call behind it" % ability_id)
		for target_id in _all_targets():
			var action := CombatAction.ability(champion.unit_id, ability_id, target_id)
			assert_eq(_state.check_action(action), ActionResult.ERR_ARENA_BLOCKED)
			var result := _state.apply_action(action)
			assert_eq([result.ok, result.error, result.events.size()], [false, ActionResult.ERR_ARENA_BLOCKED, 0],
				"%s on %d" % [ability_id, target_id])
		await _settle()
		assert_eq(_snapshot(), before, "%s: state unchanged after every try" % ability_id)
		assert_same(_state.get_active_stack(), champion, "still the %s's turn" % champion_id)


func test_an_ability_allowed_everywhere_works_in_a_dungeon_battle() -> void:
	await _open(Ids.ARENA_DUNGEON)
	var knight := await _turn_of(&"knight")
	_state.deck.mana = 5
	_view.abilities.refresh()
	var button := _view.abilities.get_ability_button(&"shield_wall")
	assert_false(button.disabled, "Shield Wall is not greyed out")
	knight.statuses.clear(knight) # the Defends that passed the turns
	var archer := _state.get_stacks_on_side(Ids.SIDE_HERO).filter(
		func(stack: StackState) -> bool: return stack.type.id == &"archer")[0] as StackState
	var def_before := archer.get_stat(Ids.STAT_RESIST)
	await _click(button)
	assert_eq(archer.get_stat(Ids.STAT_RESIST), def_before, "it waits for a click on the field")
	_view.battle_input.unit_picked.emit(archer.unit_id)
	await _settle()
	assert_gt(archer.get_stat(Ids.STAT_RESIST), def_before, "a real click used Shield Wall")
	assert_eq(_state.get_actions_left(), 1, "using an ability cost one of the knight's two actions")


func test_an_ability_with_a_target_is_picked_like_a_card_in_a_dungeon_battle() -> void:
	await _open(Ids.ARENA_DUNGEON, &"cleric")
	var cleric := await _turn_of(&"cleric")
	var archer := _state.get_stacks_on_side(Ids.SIDE_HERO).filter(
		func(stack: StackState) -> bool: return stack.type.id == &"archer")[0] as StackState
	archer.take_damage(50)
	_state.deck.mana = 5
	_view.abilities.refresh()
	await _click(_view.abilities.get_ability_button(&"prayer"))
	assert_eq(_view.abilities.selected, &"prayer", "Prayer waits for its target")
	assert_true(_view.battle_input.picking)
	var hp := archer.get_total_hp()
	_view.battle_input.unit_picked.emit(archer.unit_id)
	await _settle()
	assert_gt(archer.get_total_hp(), hp, "Prayer healed the archer")
	assert_eq(_state.get_actions_left(), 1, "it cost one of the cleric's two actions")


# --- Overworld: the same cards and abilities work ------------------------------------------------

func test_the_same_cards_and_abilities_work_on_the_overworld() -> void:
	await _open(Ids.ARENA_OVERWORLD)
	await _turn_of(&"commander")
	assert_eq(_state.deck.hand.size(), DECK.size(), "the whole test deck is in hand")
	var archer := _state.get_stacks_on_side(Ids.SIDE_HERO).filter(
		func(stack: StackState) -> bool: return stack.type.id == &"archer")[0] as StackState
	var rally := _cards_in_hand(&"rally")[0]
	assert_false(_view.battle_hand.get_card_button(rally).disabled, "Rally is not greyed out on the overworld")
	var mov := archer.get_stat(Ids.STAT_MOV)
	await _click(_view.battle_hand.get_card_button(rally))
	_view.battle_input.unit_picked.emit(archer.unit_id)
	await _settle()
	assert_eq(archer.get_stat(Ids.STAT_MOV), mov + 1, "a real click played Rally")
	# One card a turn, so Battle Cry waits for the commander's next one.
	assert_true(_state.apply_action(CombatAction.defend(COMMANDER)).ok)
	await _turn_of(&"commander")
	var battle_cry := _cards_in_hand(&"battle_cry")[0]
	assert_false(_view.battle_hand.get_card_button(battle_cry).disabled, "Battle Cry is not greyed out")
	var share := archer.get_damage_multiplier()
	await _click(_view.battle_hand.get_card_button(battle_cry))
	_view.battle_input.unit_picked.emit(archer.unit_id)
	assert_almost_eq(archer.get_damage_multiplier(), share * 1.15, 0.0001, "+15%")

	await _turn_of(&"archer")
	var button := _view.abilities.get_ability_button(&"volley")
	assert_false(button.disabled, "Volley is not greyed out on the overworld")
	var skeletons := _state.get_stacks_on_side(Ids.SIDE_ENEMY)[0]
	var hp := skeletons.get_total_hp()
	await _click(button)
	_view.battle_input.unit_picked.emit(skeletons.unit_id)
	await _settle()
	assert_lt(skeletons.get_total_hp(), hp, "Volley hit the skeletons")
	assert_ne(_state.get_active_stack(), archer, "Volley was the archer's one action")
