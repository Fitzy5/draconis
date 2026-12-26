extends GutTest
# M10-T9: champion card slots (card_collection.gd, battle_cards.gd, battle_state.gd, save_system.gd). Acceptance:
#   - slotting a card takes it out of the commander's deck (never drawn over 30 cycles) and into the champion's
#     slots, at most 2;
#   - a champion plays a slotted card as its action, with its own MAG; it is back after as many cycles as it costs;
#   - the commander can never play it, and a champion that is down cannot either;
#   - slots survive a save and a load.
#
# Battles use the real champions and cards (the Mage has MAG 4, INI 9; the Rogue MAG 1, INI 14) without crits.
# Unit ids: 1 = the commander, then the placements, then the enemies.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY
const COMMANDER := BattleState.COMMANDER_UNIT_ID
const NO_TARGET := BattleCards.NO_TARGET
const NO_TILE := BattleCards.NO_TILE
const SAVE_DIR := "user://test_champion_saves"

var _content: Content
var _rules: RulesConfig ## The real rules without crits.


func before_all():
	_content = Content.load_default()
	_rules = AllChampions.with_places(_content.rules)
	_rules.crit_chance = 0.0
	_rules.card_tier_skills = [0, 0, 0] as Array[int] # these tests play every card without learning its tree


func after_each():
	for file_name in DirAccess.get_files_at(SAVE_DIR) if DirAccess.dir_exists_absolute(SAVE_DIR) else PackedStringArray():
		DirAccess.remove_absolute(SAVE_DIR.path_join(file_name))
	if DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.remove_absolute(SAVE_DIR)


# --- Helpers --------------------------------------------------------------------------------

## A collection holding these cards as instances 1, 2, ...
func _collection(card_ids: Array) -> CardCollection:
	var collection := CardCollection.new()
	for card_id: StringName in card_ids:
		collection.add_card(card_id)
	return collection


func _champion(id: StringName) -> StackState:
	return StackState.from_type(-1, _content.units.get_by_id(id) as UnitTypeData, HERO, 1)


## 10 damage-3 creatures of 10 HP (or as `fields` says), no resistances.
func _made(id: StringName, side: StringName, fields: Dictionary = {}) -> StackState:
	var type := UnitTypeData.new()
	type.id = id
	type.display_name = String(id)
	var all := {"hp": 10, "atk": 5, "dmg_min": 3, "dmg_max": 3, "ini": 10, "mov": 4, "gold_cost": 1}
	all.merge(fields, true)
	for field: String in all:
		type.set(field, all[field])
	assert_eq(type.validate(), PackedStringArray(), "test type %s is legal" % id)
	return StackState.from_type(-1, type, side, 10)


## A battle on its first turn. Player units stand in column 2, two rows apart.
func _battle(collection: CardCollection, player: Array, enemies: Array, seed_value: int = 1,
		arena: StringName = Ids.ARENA_OVERWORLD) -> BattleState:
	var config := BattleState.Setup.new()
	config.arena = arena
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _rules)
	for i in player.size():
		var placement := BattleState.Placement.new()
		placement.source = player[i]
		placement.anchor = Vector2i(2, 2 * i)
		config.placements.append(placement)
	config.enemies.assign(enemies)
	config.rng = Rng.new()
	config.rng.set_seed(seed_value)
	config.rules = _rules
	config.collection = collection
	config.cards = _content.cards
	var battle := BattleState.new()
	assert_eq(BattleState.check_setup(config), "")
	assert_true(battle.setup(config), "sets up")
	assert_true(battle.start().ok, "starts")
	return battle


## Everybody DEFENDs until it is this unit's turn.
func _run_to(battle: BattleState, unit_id: int) -> void:
	for i in 500:
		if battle.active_unit_id == unit_id or battle.is_battle_over:
			break
		_defend(battle)
	assert_eq(battle.active_unit_id, unit_id, "unit %d gets a turn" % unit_id)


func _defend(battle: BattleState) -> void:
	assert_true(battle.apply_action(CombatAction.defend(battle.active_unit_id)).ok)


func _of_type(events: Array[Dictionary], type: StringName) -> Array[Dictionary]:
	return events.filter(func(event: Dictionary) -> bool: return event["type"] == type)


## The champion plays the card and ends its turn.
func _play(battle: BattleState, unit_id: int, instance_id: int, target_id: int = NO_TARGET,
		tile: Vector2i = NO_TILE) -> Array[Dictionary]:
	var result := battle.play_champion_card(unit_id, instance_id, target_id, tile)
	assert_eq(result.error, ActionResult.ERR_NONE)
	assert_true(result.ok)
	if battle.active_unit_id == unit_id and not battle.is_battle_over:
		result.events.append_array(battle.apply_action(CombatAction.end_turn(unit_id)).events)
	return result.events


## Everything a refused card must leave alone.
func _snapshot(battle: BattleState) -> String:
	var deck := battle.deck
	var parts: Array = [battle.active_unit_id, battle.active_has_moved, battle.is_battle_over, battle.event_log.size(),
		battle.rng.get_state(), battle.timeline.now, battle.cycle, battle.get_cycle_waiting(),
		deck.draw_pile, deck.hand, deck.discard_pile, deck.mana]
	for id: int in battle.stacks:
		parts.append([id, battle.stacks[id].get_total_hp(), battle.stacks[id].statuses.get_effects().size(),
			battle.timeline.get_next_at(id) if battle.timeline.has_unit(id) else -1.0])
		for instance_id in battle.get_champion_cards(id):
			parts.append([instance_id, battle.is_champion_card_played(instance_id)])
	return str(parts)


func _refused(battle: BattleState, error: StringName, unit_id: int, instance_id: int, target_id: int = NO_TARGET,
		tile: Vector2i = NO_TILE) -> void:
	var before := _snapshot(battle)
	assert_eq(battle.check_champion_card(unit_id, instance_id, target_id, tile), error)
	var result := battle.play_champion_card(unit_id, instance_id, target_id, tile)
	assert_false(result.ok)
	assert_eq(result.error, error)
	assert_eq(_snapshot(battle), before, "a refused card changes nothing (%s)" % error)


# --- Slots in the collection ----------------------------------------------------------------

func test_slotting_a_card_moves_it_from_the_deck_to_the_champion():
	var collection := _collection([&"fire_bolt", &"mend", &"rally"])
	assert_true(collection.slot_card(2, &"mage", 2))
	assert_eq(collection.get_slotted(&"mage"), [2] as Array[int])
	assert_eq(collection.get_slot_owner(2), &"mage")
	assert_eq(collection.get_slot_owner(1), &"", "not slotted")
	assert_eq(collection.get_equipped_ids(), [1, 3] as Array[int])
	assert_false(collection.is_equipped(2))
	assert_true(collection.owns(2), "still owned")
	assert_eq(collection.size(), 3)


func test_a_champion_holds_as_many_cards_as_the_rules_say():
	assert_eq(_content.rules.champion_card_slots, 2, "4b.4.13 [PLACEHOLDER]")
	var collection := _collection([&"fire_bolt", &"mend", &"rally", &"sunder"])
	var slots := _content.rules.champion_card_slots
	assert_true(collection.slot_card(3, &"mage", slots))
	assert_true(collection.slot_card(1, &"mage", slots))
	assert_false(collection.slot_card(2, &"mage", slots), "both slots are taken")
	assert_eq(collection.get_slotted(&"mage"), [1, 3] as Array[int], "ascending")
	assert_true(collection.is_equipped(2), "the refused card stays in the deck")
	assert_true(collection.slot_card(2, &"rogue", slots), "every champion has its own slots")
	assert_eq(collection.get_slot_counts(), {&"mage": 2, &"rogue": 1} as Dictionary[StringName, int])
	assert_false(collection.slot_card(4, &"knight", 0), "no slots at all")


func test_slotting_refuses_what_makes_no_sense():
	var collection := _collection([&"fire_bolt", &"mend"])
	assert_false(collection.slot_card(9, &"mage", 2), "not owned")
	assert_false(collection.slot_card(1, &"", 2), "no champion")
	assert_true(collection.slot_card(1, &"mage", 2))
	assert_false(collection.slot_card(1, &"mage", 2), "already there")
	assert_eq(collection.get_slotted(&"mage"), [1] as Array[int])
	assert_false(collection.unslot_card(2), "not in a slot")


func test_a_card_moves_from_one_champion_to_another_only_when_there_is_room():
	var collection := _collection([&"fire_bolt", &"mend", &"rally"])
	collection.slot_card(1, &"mage", 2)
	assert_true(collection.slot_card(1, &"cleric", 2))
	assert_eq(collection.get_slotted(&"mage"), [] as Array[int])
	assert_eq(collection.get_slotted(&"cleric"), [1] as Array[int])
	collection.slot_card(2, &"mage", 2)
	collection.slot_card(3, &"mage", 2)
	assert_false(collection.slot_card(1, &"mage", 2))
	assert_eq(collection.get_slot_owner(1), &"cleric", "a refused move leaves it where it was")


func test_unslotting_puts_a_card_back_where_it_was():
	var collection := _collection([&"fire_bolt", &"mend"])
	collection.unequip(2)
	for instance_id in [1, 2]:
		collection.slot_card(instance_id, &"mage", 2)
		assert_false(collection.equip(instance_id), "a slotted card cannot go in the deck")
		assert_false(collection.unequip(instance_id), "nor be taken out of it")
	assert_true(collection.unslot_card(1))
	assert_true(collection.unslot_card(2))
	assert_eq(collection.get_slotted(&"mage"), [] as Array[int])
	assert_true(collection.is_equipped(1), "back in the deck")
	assert_false(collection.is_equipped(2), "was not in the deck before")
	assert_true(collection.equip(2))


func test_removing_a_card_frees_its_slot():
	var collection := _collection([&"fire_bolt", &"mend", &"rally"])
	collection.slot_card(1, &"mage", 2)
	collection.slot_card(2, &"mage", 2)
	assert_true(collection.remove_card(1))
	assert_eq(collection.get_slotted(&"mage"), [2] as Array[int])
	assert_eq(collection.get_slot_owner(1), &"")
	assert_true(collection.slot_card(3, &"mage", 2))


func test_restore_checks_the_slots():
	var collection := _collection([&"rally"])
	collection.slot_card(1, &"rogue", 2)
	var cards: Dictionary[int, StringName] = {2: &"mend", 5: &"rally"}
	var equipped: Array[int] = [5]
	assert_false(collection.restore(cards, equipped, 9, {3: &"mage"} as Dictionary[int, StringName]))
	assert_push_error("slotted card 3 is not owned")
	assert_false(collection.restore(cards, equipped, 9, {2: &""} as Dictionary[int, StringName]))
	assert_push_error("has no champion")
	assert_eq(collection.get_slotted(&"rogue"), [1] as Array[int], "a refused restore changes nothing")
	assert_true(collection.restore(cards, equipped, 9, {2: &"mage"} as Dictionary[int, StringName]))
	assert_eq(collection.get_slot_counts(), {&"mage": 1} as Dictionary[StringName, int])
	assert_true(collection.restore(cards, equipped, 9))
	assert_eq(collection.get_slot_counts(), {} as Dictionary[StringName, int], "no slots given: none")


func test_the_slot_count_is_checked_in_the_rules():
	var rules: RulesConfig = _content.rules.duplicate()
	rules.champion_card_slots = 0
	assert_string_contains("\n".join(rules.validate()), "champion_card_slots must be at least 1 (got 0)")


# --- The commander's deck -------------------------------------------------------------------

func test_a_slotted_card_is_never_drawn_over_30_cycles():
	var collection := _collection(GameState.default_starter_cards(_content))
	collection.slot_card(1, &"mage", 2)
	collection.slot_card(4, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage"), _made(&"men", HERO)], [_made(&"foe", ENEMY)])
	assert_eq(battle.deck.size(), 18, "20 starter cards, 2 slotted")
	var in_hand := {}
	while battle.cycle <= 30:
		if battle.active_unit_id == COMMANDER:
			for instance_id in [1, 4]:
				assert_eq(battle.check_card(instance_id, 4), ActionResult.ERR_NOT_IN_HAND)
				assert_false(battle.play_card(instance_id, 4).ok, "the commander can never play it")
				_refused(battle, ActionResult.ERR_NOT_SLOTTED, COMMANDER, instance_id, 4)
			# A bigger next hand does not reach it either.
			for instance_id: int in battle.deck.hand.duplicate():
				if battle.deck.get_card(instance_id).effect == Ids.EFFECT_DRAW:
					assert_true(battle.play_card(instance_id).ok)
			for instance_id in battle.deck.hand:
				in_hand[instance_id] = true
		_defend(battle)
	for event in _of_type(battle.event_log, BattleState.EVENT_HAND_DRAWN):
		for instance_id: int in event["instance_ids"]:
			in_hand[instance_id] = true
	assert_gte(_of_type(battle.event_log, BattleState.EVENT_CYCLE_ENDED).size(), 30)
	var seen := in_hand.keys()
	seen.sort()
	assert_eq(seen, [2, 3] + range(5, 21), "every other card came up, the slotted ones never")


func test_cards_of_a_champion_left_at_home_are_in_no_deck():
	var collection := _collection([&"fire_bolt", &"mend"])
	collection.slot_card(1, &"mage", 2)
	var battle := _battle(collection, [_champion(&"rogue")], [_made(&"foe", ENEMY)])
	assert_false(battle.deck.has_card(1))
	assert_eq(battle.get_champion_cards(2), [] as Array[int])
	assert_null(battle.get_champion_card(1))


func test_the_battle_keeps_the_slots_it_started_with():
	var collection := _collection([&"fire_bolt", &"mend"])
	collection.slot_card(1, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage")], [_made(&"foe", ENEMY)])
	collection.unslot_card(1)
	collection.slot_card(2, &"mage", 2)
	assert_eq(battle.get_champion_cards(2), [1] as Array[int])
	assert_eq(battle.get_champion_card(1).id, &"fire_bolt")


func test_an_unknown_card_in_a_slot_is_left_out():
	var collection := _collection([&"joker", &"mend"])
	collection.slot_card(1, &"mage", 2)
	collection.slot_card(2, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage")], [_made(&"foe", ENEMY)])
	assert_push_error("card 'joker' (instance 1) of mage is not in the card catalog")
	assert_eq(battle.get_champion_cards(2), [2] as Array[int])


func test_a_battle_without_cards_has_no_champion_cards():
	var battle := _battle(null, [_champion(&"mage")], [_made(&"foe", ENEMY)])
	_run_to(battle, 2)
	assert_eq(battle.check_champion_card(2, 1, 3), ActionResult.ERR_NOT_SLOTTED)


# --- Playing a slotted card -----------------------------------------------------------------

func test_a_champion_plays_a_card_as_its_action_with_its_own_mag():
	# Fire Bolt deals 10 + 4 x power: 26 with the Mage's MAG 4, 14 with the Rogue's 1, 18 with the commander's SP 2.
	for row: Array in [[&"mage", 26], [&"rogue", 14]]:
		var collection := _collection([&"fire_bolt", &"mend", &"fire_bolt"])
		collection.slot_card(1, row[0], 2)
		var battle := _battle(collection, [_champion(row[0]), _made(&"men", HERO)], [_made(&"foe", ENEMY)])
		battle.commander.spell_power = 9 # must not matter
		_run_to(battle, 2)
		var mana := battle.deck.mana
		var hand := battle.deck.hand.duplicate()
		var cycle := battle.cycle
		var events := _play(battle, 2, 1, 4)
		assert_eq(events[0], {"type": &"card_played", "unit_id": 2, "instance_id": 1, "card_id": &"fire_bolt", "cost": 0,
			"mana": mana, "target_id": 4, "target_tile": NO_TILE})
		assert_eq([events[1]["type"], events[1]["unit_id"], events[1]["amount"]], [&"damaged", 4, row[1]], str(row[0]))
		assert_eq(battle.stacks[4].get_total_hp(), 100 - row[1])
		var ended := _of_type(events, BattleState.EVENT_TURN_ENDED)
		assert_eq(ended.size(), 1, "one turn")
		assert_eq(ended[0]["unit_id"], 2)
		if battle.cycle == cycle:
			assert_eq([battle.deck.mana, battle.deck.hand], [mana, hand], "no mana, no card of the commander")
		assert_eq(battle.deck.total_cards(), 2)


func test_healing_uses_mag_too():
	var collection := _collection([&"mend"])
	collection.slot_card(1, &"cleric", 2)
	var battle := _battle(collection, [_champion(&"cleric"), _champion(&"knight")], [_made(&"foe", ENEMY)])
	battle.stacks[3].take_damage(100)
	_run_to(battle, 2)
	var mend := _content.cards.get_by_id(&"mend") as CardData
	var expected := mend.amount + 3 * mend.per_sp
	assert_eq(_of_type(_play(battle, 2, 1, 3), BattleState.EVENT_HEALED)[0]["amount"], expected, "MAG 3")
	assert_eq(battle.stacks[3].get_total_hp(), 10 + expected)


func test_a_champion_may_move_and_then_play():
	var collection := _collection([&"fire_bolt"])
	collection.slot_card(1, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage")], [_made(&"foe", ENEMY)])
	_run_to(battle, 2)
	assert_true(battle.apply_action(CombatAction.move(2, Vector2i(4, 0))).ok)
	assert_true(battle.play_champion_card(2, 1, 3).ok)
	assert_ne(battle.active_unit_id, 2, "both actions are used")
	assert_eq(battle.stacks[2].anchor, Vector2i(4, 0))


func test_each_card_once_per_cycle():
	# The Rogue (INI 14) gets several turns while the slow stack (INI 4) holds the cycle open.
	var collection := _collection([&"weaken", &"sunder"]) # cost 1: back every cycle
	collection.slot_card(1, &"rogue", 2)
	collection.slot_card(2, &"rogue", 2)
	var battle := _battle(collection, [_champion(&"rogue"), _made(&"slow", HERO, {"ini": 4})],
		[_made(&"foe", ENEMY, {"hp": 1000})])
	_run_to(battle, 2)
	assert_eq(battle.cycle, 1)
	_play(battle, 2, 1, 4)
	assert_true(battle.is_champion_card_played(1))
	assert_false(battle.is_champion_card_played(2))
	_run_to(battle, 2)
	assert_eq(battle.cycle, 1, "still the same cycle")
	_refused(battle, ActionResult.ERR_ALREADY_PLAYED, 2, 1, 4)
	assert_eq(battle.get_champion_cards(2), [1, 2] as Array[int], "a played card stays in its slot")
	_play(battle, 2, 2, 4) # its other card is a card of its own
	while battle.cycle == 1:
		if battle.active_unit_id == 2:
			_refused(battle, ActionResult.ERR_ALREADY_PLAYED, 2, 1, 4)
			_refused(battle, ActionResult.ERR_ALREADY_PLAYED, 2, 2, 4)
		_defend(battle)
	assert_false(battle.is_champion_card_played(1), "the new cycle gives both back")
	assert_false(battle.is_champion_card_played(2))
	_run_to(battle, 2)
	_play(battle, 2, 1, 4)


func test_a_card_that_ends_the_cycle_is_back_at_once():
	# The Mage is the only unit the cycle waits for, so its own turn ends the cycle.
	var collection := _collection([&"weaken"])
	collection.slot_card(1, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage")], [_made(&"foe", ENEMY, {"hp": 1000})])
	_run_to(battle, 2)
	var cycle := battle.cycle
	_play(battle, 2, 1, 3)
	assert_eq(battle.cycle, cycle + 1)
	assert_false(battle.is_champion_card_played(1))
	_run_to(battle, 2)
	_play(battle, 2, 1, 3)


func test_a_dear_card_is_away_for_as_many_cycles_as_it_costs():
	# The Mage alone: each of its turns ends a cycle.
	var collection := _collection([&"war_fury"])
	collection.slot_card(1, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage")], [_made(&"foe", ENEMY, {"hp": 1000})])
	_run_to(battle, 2)
	_play(battle, 2, 1, 2)
	for wait: int in [2, 1]: # cost 3, and the turn it was played on ended the first cycle
		assert_eq(battle.get_champion_card_wait(1), wait)
		_run_to(battle, 2)
		_refused(battle, ActionResult.ERR_ALREADY_PLAYED, 2, 1, 2)
		_defend(battle)
	assert_eq(battle.get_champion_card_wait(1), 0)
	_run_to(battle, 2)
	_play(battle, 2, 1, 2)


func test_refusals_say_why_and_change_nothing():
	var collection := _collection([&"fire_bolt", &"mend", &"rally", &"firestorm"])
	collection.slot_card(1, &"mage", 2)
	collection.slot_card(4, &"mage", 2)
	collection.slot_card(2, &"rogue", 2)
	var battle := _battle(collection, [_champion(&"mage"), _champion(&"rogue"), _made(&"men", HERO)],
		[_made(&"foe", ENEMY)])
	_run_to(battle, 3)
	_refused(battle, ActionResult.ERR_NOT_ACTIVE_UNIT, 2, 1, 5)
	_refused(battle, ActionResult.ERR_UNKNOWN_UNIT, 99, 1, 5)
	_refused(battle, ActionResult.ERR_NOT_SLOTTED, 3, 1, 5) # the Mage's card
	_run_to(battle, 2)
	_refused(battle, ActionResult.ERR_NOT_SLOTTED, 2, 3, 5) # the commander's card
	_refused(battle, ActionResult.ERR_NOT_SLOTTED, 2, 99, 5)
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 2, 1) # nobody chosen
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 2, 1, 3) # a friend
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 2, 4) # an area without a tile
	_run_to(battle, 4)
	_refused(battle, ActionResult.ERR_NOT_SLOTTED, 4, 1, 5) # a creature stack has no slots
	battle.stacks[5].take_damage(99)
	_run_to(battle, 2)
	_play(battle, 2, 1, 5)
	assert_true(battle.is_battle_over)
	_refused(battle, ActionResult.ERR_BATTLE_OVER, 2, 4, NO_TARGET, Vector2i(3, 3))


func test_a_card_blocked_in_a_dungeon_is_refused():
	var blocked: CardData = null
	for card: CardData in _content.cards.get_all():
		if not card.is_allowed_in(Ids.ARENA_DUNGEON):
			blocked = card
	assert_not_null(blocked, "the pool has an overworld-only card")
	var collection := _collection([blocked.id])
	collection.slot_card(1, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage")], [_made(&"foe", ENEMY)], 1, Ids.ARENA_DUNGEON)
	_run_to(battle, 2)
	_refused(battle, ActionResult.ERR_ARENA_BLOCKED, 2, 1, 3, Vector2i(5, 3))


func test_a_champion_that_is_down_cannot_play():
	var collection := _collection([&"fire_bolt"])
	collection.slot_card(1, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage"), _made(&"men", HERO)], [_made(&"foe", ENEMY)])
	_run_to(battle, COMMANDER) # felled on somebody else's turn, as an attack would
	battle.deal_damage(battle.stacks[2], 1000)
	for i in 12:
		assert_ne(battle.active_unit_id, 2)
		_refused(battle, ActionResult.ERR_UNIT_DOWN, 2, 1, 4)
		_defend(battle)
	assert_false(battle.deck.has_card(1), "its cards do not go back to the commander")


func test_champion_cards_go_on_after_the_commander_falls():
	var collection := _collection([&"weaken", &"quick_draw"])
	collection.slot_card(1, &"mage", 2)
	collection.slot_card(2, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage")], [_made(&"foe", ENEMY, {"hp": 1000})])
	_run_to(battle, 2)
	battle.deal_damage(battle.stacks[COMMANDER], 100000)
	_refused(battle, ActionResult.ERR_COMMANDER_DOWN, 2, 2) # nobody to draw for
	for i in 3: # each of its turns is a cycle
		_run_to(battle, 2)
		_play(battle, 2, 1, 3)


func test_a_draw_card_makes_the_commanders_next_hand_bigger():
	var collection := _collection([&"quick_draw", &"mend", &"mend", &"mend", &"mend", &"mend", &"mend", &"mend", &"mend"])
	collection.slot_card(1, &"rogue", 2)
	var battle := _battle(collection, [_champion(&"rogue"), _made(&"slow", HERO, {"ini": 4})], [_made(&"foe", ENEMY)])
	_run_to(battle, 2)
	var raised := _of_type(_play(battle, 2, 1), BattleState.EVENT_NEXT_HAND_RAISED)
	assert_eq(raised, [{"type": &"next_hand_raised", "count": 2, "next_hand": 7}] as Array[Dictionary])
	for expected in [7, 5]:
		_run_to(battle, COMMANDER)
		assert_eq(battle.deck.hand.size(), expected)
		_defend(battle)


func test_a_champion_can_win_the_battle_or_fall_in_its_own_fire():
	var collection := _collection([&"firestorm"])
	collection.slot_card(1, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage"), _made(&"men", HERO)], [_made(&"foe", ENEMY)])
	battle.stacks[4].take_damage(99)
	_run_to(battle, 2)
	_play(battle, 2, 1, NO_TARGET, battle.stacks[4].anchor)
	assert_eq([battle.is_battle_over, battle.outcome], [true, HERO])
	battle = _battle(collection, [_champion(&"mage"), _made(&"men", HERO)], [_made(&"foe", ENEMY)])
	battle.stacks[2].take_damage(59)
	_run_to(battle, 2)
	_play(battle, 2, 1, NO_TARGET, battle.stacks[2].anchor)
	assert_true(battle.stacks[2].is_dead())
	assert_false(battle.timeline.has_unit(2))
	assert_false(battle.is_battle_over)
	assert_ne(battle.active_unit_id, 2, "the next unit acts")


func test_every_card_of_the_pool_works_from_a_slot():
	for card: CardData in _content.cards.get_all():
		var collection := _collection([card.id, &"mend", &"mend"])
		collection.slot_card(1, &"mage", 2)
		var battle := _battle(collection, [_champion(&"mage"), _made(&"men", HERO)],
			[_made(&"foe", ENEMY, {"hp": 100}), _made(&"foe2", ENEMY, {"hp": 100})])
		_run_to(battle, 2)
		var targets := BattleCards.valid_targets(battle, card)
		var target_id := NO_TARGET if targets.is_empty() else targets[-1]
		var events := _play(battle, 2, 1, target_id, battle.stacks[4].anchor)
		assert_eq(events[0]["card_id"], card.id)
		assert_gt(events.find(_of_type(events, BattleState.EVENT_TURN_ENDED)[0]), 1, "%s did something" % card.id)


func test_act_now_from_a_champion_gives_the_ally_the_next_turn():
	var card: CardData = null
	for each: CardData in _content.cards.get_all():
		if each.effect == Ids.EFFECT_ACT_NOW:
			card = each
	var collection := _collection([card.id])
	collection.slot_card(1, &"rogue", 2)
	var battle := _battle(collection, [_champion(&"rogue"), _made(&"slow", HERO, {"ini": 4})], [_made(&"foe", ENEMY)])
	_run_to(battle, 2)
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 2, 1, 2) # itself
	_play(battle, 2, 1, 3)
	assert_eq(battle.active_unit_id, 3)


# --- Army power -----------------------------------------------------------------------------

func test_slotted_cards_count_in_auto_combat():
	var army := Army.new()
	army.add_creatures(_content.units.get_by_id(&"swordsman"), 30, _rules)
	army.add_champion(_content.units.get_by_id(&"mage"))
	army.add_champion(_content.units.get_by_id(&"rogue"))
	var commander := CommanderState.create(_content.units.get_by_id(&"commander"), _rules)
	var collection := _collection([&"fire_bolt", &"mend", &"rally"])
	collection.slot_card(1, &"mage", 2)
	collection.slot_card(2, &"mage", 2)
	collection.slot_card(3, &"rogue", 2)
	var battle := _battle(collection, army.stacks + army.champions, [_made(&"foe", ENEMY)])
	var expected := PowerRating.army_power(army, commander, 0.0, collection.get_slot_counts(), _rules)
	assert_almost_eq(AutoCombat.player_power(battle), expected, 0.001)
	assert_gt(expected, PowerRating.army_power(army, commander, 0.0, {} as Dictionary[StringName, int], _rules))


# --- Saves ----------------------------------------------------------------------------------

func _new_game() -> GameState:
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 7)
	AllChampions.add_to(game, _content)
	return game


func test_slots_survive_a_save_and_a_load():
	var game := _new_game()
	var cards := game.collection
	cards.unequip(5)
	for pair: Array in [[1, &"mage"], [5, &"mage"], [9, &"rogue"]]:
		assert_true(cards.slot_card(pair[0], pair[1], _rules.champion_card_slots))
	assert_eq(SaveSystem.save_to_slot(game, 1, SAVE_DIR), OK)
	var result := SaveSystem.load_from_slot(1, _content, SAVE_DIR)
	assert_true(result.ok, result.error)
	var loaded := result.state.collection
	assert_eq(loaded.get_slotted(&"mage"), [1, 5] as Array[int])
	assert_eq(loaded.get_slotted(&"rogue"), [9] as Array[int])
	assert_eq(loaded.get_slot_counts(), cards.get_slot_counts())
	assert_eq(loaded.get_equipped_ids(), [2, 3, 4, 6, 7, 8, 10] + range(11, 21))
	loaded.unslot_card(1)
	loaded.unslot_card(5)
	assert_true(loaded.is_equipped(1), "remembers it came from the deck")
	assert_false(loaded.is_equipped(5), "and that this one did not")


func test_a_save_without_slots_has_none():
	var game := _new_game()
	game.collection.slot_card(1, &"mage", 2)
	var data := SaveSystem.to_dict(game)
	(data["collection"] as Dictionary).erase("slots")
	var result := SaveSystem.from_dict(data, _content)
	assert_true(result.ok, result.error)
	assert_eq(result.state.collection.get_slot_counts(), {} as Dictionary[StringName, int])
	assert_true(result.state.collection.is_equipped(1))


func test_corrupt_slots_are_an_error():
	var full := SaveSystem.to_dict(_new_game())
	var mage := func(instance_id: Variant) -> Dictionary: return {"instance": instance_id, "champion": "mage"}
	for case: Array in [
			[{}, "collection.slots must be a list"],
			[[5], "collection.slots[0] must be an object"],
			[[mage.call(99)], "collection.slots[0]: instance 99 is not an owned card"],
			[[mage.call(1.5)], "collection.slots[0].instance must be a whole number"],
			[[mage.call(1), mage.call(1)], "collection.slots[1]: instance 1 is not an owned card listed once"],
			[[mage.call(1), mage.call(2), mage.call(3)], "collection.slots[2]: 'mage' has more than 2 cards"],
			[[{"instance": 1, "champion": "swordsman"}], "'swordsman' is not a champion of the army"],
			[[{"instance": 1}], "'' is not a champion of the army"]]:
		var data := full.duplicate(true)
		data["collection"]["slots"] = case[0]
		var result := SaveSystem.from_json(JSON.stringify(data), _content)
		assert_false(result.ok, str(case[0]))
		assert_string_contains(result.error, case[1])


# --- Whole battles --------------------------------------------------------------------------

## Random play in which champions use their cards whenever they can. Checks each play against the log's cycles.
func _play_out(seed_value: int) -> String:
	var dice := Rng.new()
	dice.set_seed(seed_value * 7919 + 3)
	var ids := _content.cards.get_ids()
	var collection := CardCollection.new()
	for i in 12:
		collection.add_card(ids[dice.roll(0, ids.size() - 1)])
	for i in 6:
		assert_true(collection.slot_card(2 * i + 1, [&"mage", &"rogue", &"cleric"][i % 3], 2))
	var battle := _battle(collection, [_champion(&"mage"), _champion(&"rogue"), _champion(&"cleric"),
		_made(&"slow", HERO, {"ini": 5})], [_made(&"x", ENEMY, {"hp": 25}), _made(&"y", ENEMY, {"hp": 25, "ini": 7})], seed_value)
	for step in 1500:
		if battle.is_battle_over:
			break
		var unit_id := battle.active_unit_id
		var played := false
		for instance_id in battle.get_champion_cards(unit_id):
			var target_id := dice.roll(1, 7)
			var tile := battle.stacks[dice.roll(6, 7)].anchor
			if battle.check_champion_card(unit_id, instance_id, target_id, tile) == ActionResult.ERR_NONE:
				_play(battle, unit_id, instance_id, target_id, tile)
				played = true
				break
		if played:
			continue
		var targets := battle.get_attack_targets(unit_id)
		if targets.is_empty():
			var anchors := battle.get_reachable_anchors(unit_id).keys()
			if not anchors.is_empty():
				battle.apply_action(CombatAction.move(unit_id, anchors[dice.roll(0, anchors.size() - 1)]))
			targets = battle.get_attack_targets(unit_id)
		battle.apply_action(CombatAction.wait(unit_id) if targets.is_empty()
			else CombatAction.attack(unit_id, targets[dice.roll(0, targets.size() - 1)]))
	assert_eq(battle.deck.total_cards(), 6)
	var played_now := {}
	for event in battle.event_log:
		if event["type"] == BattleState.EVENT_CYCLE_ENDED:
			played_now.clear()
		elif event["type"] == BattleState.EVENT_CARD_PLAYED:
			assert_false(played_now.has(event["instance_id"]), "once per cycle, seed %d" % seed_value)
			played_now[event["instance_id"]] = true
			assert_eq(collection.get_slot_owner(event["instance_id"]), battle.stacks[event["unit_id"]].type.id)
	return str(battle.event_log)


func test_random_battles_keep_to_one_play_per_cycle_and_replay_from_the_seed():
	var plays := 0
	for seed_value in 6:
		var text := _play_out(seed_value)
		assert_eq(_play_out(seed_value), text, "seed %d replays" % seed_value)
		plays += text.count("card_played")
	assert_gt(plays, 100, "champions play their cards")


func test_the_timeline_preview_of_a_champion_card_changes_nothing() -> void:
	var collection := _collection([&"slow"])
	collection.slot_card(1, &"mage", 2)
	var battle := _battle(collection, [_champion(&"mage")], [_made(&"brute", ENEMY, {"ini": 9, "hp": 100})])
	for i in 20:
		if battle.active_unit_id == 2:
			break
		battle.apply_action(CombatAction.defend(battle.active_unit_id))
	assert_eq(battle.active_unit_id, 2, "the Mage's turn")
	var before := battle.preview_turns(12)
	var after := BattleCards.preview_champion_timeline(battle, 2, 1, 3, 12)
	assert_ne(after, before, "a slowed enemy comes later")
	assert_eq(battle.preview_turns(12), before, "nothing changed")
	assert_eq(BattleCards.preview_champion_timeline(battle, 2, 99, 3, 12), before, "a card it does not have")
	assert_true(battle.play_champion_card(2, 1, 3).ok)
