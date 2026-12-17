extends GutTest
# M3-T3: cards inside the combat loop (src/core/combat_state.gd). Acceptance:
#   - the player can play cards during any hero's turn;
#   - energy refills and the hand redraws at round start;
#   - the M2-T4 battle sim runs with a simple "play the first affordable card" policy on 100 seeds without errors.
#
# The first part uses the real data with "fixed" rules (every attack hits, no crit, no variance, a 1-sided
# initiative die), so the order every round is by SPD: Rogue (id 1, SPD 9), Goblin (4, SPD 5), Knight (2, SPD 3),
# Cleric (3, SPD 3, higher id), Skeleton (5, SPD 2). Rules: hand_size 5, energy_per_round 3.
# Cards (ROADMAP section 2): Battle Cry 1, Sunder 1, Mend 1, Fire Bolt 2 (8 fire; Goblin and Skeleton take x1.5 = 12),
# Rally 2, Quick Draw 1 (draw 2).
#
# The sim part reuses the M2-T4 BattleWatcher (tests/unit/test_battle_sim.gd) unchanged and adds a CardWatcher
# that checks every card event against the live deck.

const BattleSim := preload("res://tests/unit/test_battle_sim.gd")

const ROGUE := 1
const KNIGHT := 2
const CLERIC := 3
const GOBLIN := 4
const SKELETON := 5
const PARTY: Array[StringName] = [&"rogue", &"knight", &"cleric"]
const FOES: Array[StringName] = [&"goblin", &"skeleton"]
const STARTERS: Array[StringName] = [&"battle_cry", &"sunder", &"mend", &"fire_bolt", &"rally", &"quick_draw"]
const NO_TARGET := CardEffects.NO_TARGET

const ALL_HEROES: Array[StringName] = [&"knight", &"archer", &"mage", &"cleric", &"rogue", &"shaman"]
const ALL_ENEMIES: Array[StringName] = [&"goblin", &"skeleton", &"wolf", &"cultist"]
const SEEDS := 100
const MAX_ROUNDS := 50
const TEAM_SIZE := 6

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = _content.rules
	assert_true(_content.is_valid(), "game data loads: %s" % [_content.errors])


# --- Helpers --------------------------------------------------------------------------------

func _fixed_rules() -> RulesConfig:
	var rules: RulesConfig = _rules.duplicate()
	rules.hit_chance_melee = 1.0
	rules.hit_chance_ranged = 1.0
	rules.crit_chance = 0.0
	rules.variance_min = 1.0
	rules.variance_max = 1.0
	rules.initiative_die = 1
	return rules


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


func _collection(card_ids: Array[StringName]) -> CardCollection:
	var collection := CardCollection.new()
	for id: StringName in card_ids:
		collection.add_card(id)
	return collection


## `count` copies of one card id.
func _copies(id: StringName, count: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	for i in count:
		ids.append(id)
	return ids


## The real card catalog plus "fire_bolt_overworld": a Fire Bolt that may only be used on the overworld.
func _catalog_with_overworld_only_card() -> DataCatalog:
	var catalog := DataCatalog.new()
	for card: Resource in _content.cards.get_all():
		assert_true(catalog.add_resource(card, CardData))
	var limited: CardData = (_content.cards.get_by_id(&"fire_bolt") as CardData).duplicate()
	limited.id = &"fire_bolt_overworld"
	limited.allowed_arenas = [Ids.ARENA_OVERWORLD]
	assert_true(catalog.add_resource(limited, CardData), str(catalog.errors))
	return catalog


func _setup(card_ids: Array[StringName], arena: StringName = Ids.ARENA_OVERWORLD,
		foes: Array[StringName] = FOES, catalog: DataCatalog = null) -> CombatState.Setup:
	var config := CombatState.Setup.new()
	config.arena = arena
	for i in PARTY.size():
		config.heroes.append(UnitState.from_data(i + 1, _content.heroes.get_by_id(PARTY[i]), Ids.SIDE_HERO))
	for id: StringName in foes:
		config.enemies.append(_content.enemies.get_by_id(id) as EnemyData)
	config.rng = _rng(7)
	config.rules = _fixed_rules()
	config.collection = _collection(card_ids)
	config.cards = catalog if catalog != null else _content.cards
	return config


## A started battle with a deck of these cards.
func _battle(card_ids: Array[StringName], arena: StringName = Ids.ARENA_OVERWORLD,
		foes: Array[StringName] = FOES, catalog: DataCatalog = null) -> CombatState:
	var state := CombatState.new()
	assert_true(state.setup(_setup(card_ids, arena, foes, catalog)), "setup should succeed")
	assert_true(state.start().ok, "start should succeed")
	return state


## First instance in hand of this card id (fails the test if there is none).
func _in_hand(state: CombatState, card_id: StringName) -> int:
	for instance_id: int in state.deck.hand:
		if state.deck.get_card(instance_id).id == card_id:
			return instance_id
	fail_test("no %s in hand %s" % [card_id, state.deck.hand])
	return -1


func _wait_until_turn_of(state: CombatState, unit_id: int) -> void:
	for i in 100:
		if state.active_unit_id == unit_id or state.is_over():
			break
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok, "wait should be legal")
	assert_eq(state.active_unit_id, unit_id, "unit %d should get a turn" % unit_id)


func _finish_round(state: CombatState) -> void:
	var round_now := state.round_number
	for i in 100:
		if state.round_number != round_now or state.is_over():
			break
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok, "wait should be legal")
	assert_eq(state.round_number, round_now + 1, "round %d should end" % round_now)


## Everything play_card could change, compared by value.
func _snapshot(state: CombatState) -> Dictionary:
	var rows := {}
	for id: int in state.units:
		var unit := state.units[id]
		var effects := []
		for effect: StatusEffects.Effect in unit.statuses.get_effects():
			effects.append([effect.kind, effect.until_round, effect.add])
		rows[id] = [unit.current_hp, unit.is_down, unit.grid_pos, effects]
	var piles := []
	if state.deck != null:
		piles = [state.deck.draw_pile.duplicate(), state.deck.hand.duplicate(),
			state.deck.discard_pile.duplicate(), state.deck.energy]
	return {
		"phase": state.phase, "round": state.round_number, "active": state.active_unit_id,
		"moved": state.active_has_moved, "log": var_to_str(state.event_log), "rng": state.rng.get_state(),
		"units": rows, "deck": piles,
	}


func _expect_rejected(state: CombatState, instance_id: int, target_id: int, error: StringName, why: String) -> void:
	var before := _snapshot(state)
	assert_eq(state.check_card(instance_id, target_id), error, "check_card: " + why)
	var result := state.play_card(instance_id, target_id)
	assert_false(result.ok, why)
	assert_eq(result.error, error, why)
	assert_eq(result.events.size(), 0, "a rejected card has no events: " + why)
	assert_eq(_snapshot(state), before, "a rejected card changes nothing (no event, no roll): " + why)


func _types(events: Array[Dictionary]) -> Array[StringName]:
	var types: Array[StringName] = []
	for event: Dictionary in events:
		types.append(event["type"])
	return types


# --- Deck setup -----------------------------------------------------------------------------

func test_setup_builds_the_deck_from_the_equipped_cards():
	var config := _setup(STARTERS + STARTERS)
	var unequipped := config.collection.add_card(&"mend")
	config.collection.unequip(unequipped)
	var state := CombatState.new()
	assert_true(state.setup(config))
	assert_not_null(state.deck)
	assert_eq(state.deck.size(), 12, "the 12 equipped cards, not the unequipped Mend")
	assert_false(state.deck.has_card(unequipped))
	assert_eq(state.deck.draw_pile.size(), 12, "all in the draw pile before the battle starts")
	assert_eq(state.deck.hand.size(), 0)
	assert_eq(state.deck.energy, 0)
	assert_eq(config.collection.size(), 13, "the collection is never changed")


func test_the_deck_shuffle_comes_from_the_battle_seed():
	var a := CombatState.new()
	var b := CombatState.new()
	var c := CombatState.new()
	assert_true(a.setup(_setup(STARTERS + STARTERS)))
	assert_true(b.setup(_setup(STARTERS + STARTERS)))
	var other := _setup(STARTERS + STARTERS)
	other.rng = _rng(8)
	assert_true(c.setup(other))
	assert_eq(a.deck.draw_pile, b.deck.draw_pile, "same seed, same order")
	assert_ne(a.deck.draw_pile, c.deck.draw_pile, "another seed, another order")


func test_a_battle_without_a_collection_has_no_deck_and_refuses_cards():
	var config := _setup([])
	config.collection = null
	var state := CombatState.new()
	assert_true(state.setup(config))
	assert_true(state.start().ok)
	assert_null(state.deck)
	assert_false(_types(state.event_log).has(CombatState.EVENT_HAND_DRAWN), "no hand without a deck")
	_expect_rejected(state, 1, NO_TARGET, ActionResult.ERR_INVALID_ACTION, "no deck")
	assert_eq(state.get_playable_cards(), [] as Array[int])


func test_a_collection_without_the_card_catalog_is_refused():
	var config := _setup(STARTERS)
	config.cards = null
	var state := CombatState.new()
	assert_false(state.setup(config), "the deck cannot be built without card definitions")
	assert_null(state.deck)
	assert_null(state.grid, "nothing was set up")
	assert_push_error("card collection was given without the card catalog")


func test_an_empty_collection_gives_an_empty_hand_and_still_refills_energy():
	var state := _battle([])
	assert_not_null(state.deck)
	assert_eq(state.deck.hand.size(), 0)
	assert_eq(state.deck.energy, 3)
	assert_eq(state.get_playable_cards(), [] as Array[int])


# --- Round start: energy refill and hand redraw ---------------------------------------------

func test_round_one_draws_a_hand_of_5_and_gives_3_energy_right_after_round_started():
	var state := _battle(STARTERS + STARTERS)
	var types := _types(state.event_log)
	assert_eq(types.slice(0, 4), [CombatState.EVENT_BATTLE_STARTED, CombatState.EVENT_ROUND_STARTED,
		CombatState.EVENT_HAND_DRAWN, CombatState.EVENT_TURN_STARTED] as Array[StringName])
	var drawn: Dictionary = state.event_log[2]
	assert_eq(drawn["round"], 1)
	assert_eq(drawn["discarded"], [] as Array[int])
	assert_eq(drawn["instance_ids"], state.deck.hand)
	assert_eq(drawn["energy"], 3)
	assert_eq(state.deck.hand.size(), 5)
	assert_eq(state.deck.energy, 3)
	assert_eq(state.deck.draw_pile.size(), 7)
	assert_eq(state.deck.total_cards(), 12)


func test_every_round_start_refills_energy_and_redraws_the_hand():
	var state := _battle(_copies(&"mend", 12))
	_wait_until_turn_of(state, ROGUE)
	var first_hand := state.deck.hand.duplicate()
	var mend := _in_hand(state, &"mend")
	assert_true(state.play_card(mend, KNIGHT).ok)
	assert_true(state.play_card(_in_hand(state, &"mend"), KNIGHT).ok)
	assert_eq(state.deck.energy, 1, "3 - 1 - 1")
	assert_eq(state.deck.hand.size(), 3)
	var kept := state.deck.hand.duplicate()
	var log_before := state.event_log.size()
	_finish_round(state)

	assert_eq(state.deck.energy, 3, "energy refills to 3 (the 1 left does not carry over)")
	assert_eq(state.deck.hand.size(), 5, "a full new hand")
	for instance_id: int in kept:
		assert_false(state.deck.hand.has(instance_id), "unplayed card %d was discarded, not kept" % instance_id)
		assert_true(state.deck.discard_pile.has(instance_id))
	for instance_id: int in first_hand:
		assert_false(state.deck.hand.has(instance_id), "no card of round 1's hand is in round 2's (12 cards)")
	assert_eq(state.deck.discard_pile.size(), 5, "2 played + 3 unplayed")
	assert_eq(state.deck.draw_pile.size(), 2)
	assert_eq(state.deck.total_cards(), 12)

	var new_events := state.event_log.slice(log_before)
	var types := _types(new_events)
	var round_at := types.find(CombatState.EVENT_ROUND_STARTED)
	assert_eq(types[round_at + 1], CombatState.EVENT_HAND_DRAWN, "the hand comes right after round_started")
	var drawn: Dictionary = new_events[round_at + 1]
	assert_eq(drawn["round"], 2)
	assert_eq(drawn["discarded"], kept, "the event names the unplayed cards it discarded")
	assert_eq(drawn["instance_ids"], state.deck.hand)
	assert_eq(drawn["energy"], 3)


func test_the_draw_pile_reshuffles_when_it_runs_out_at_round_start():
	var state := _battle(_copies(&"mend", 7))
	assert_eq(state.deck.draw_pile.size(), 2)
	_finish_round(state)
	assert_eq(state.deck.hand.size(), 5, "2 from the draw pile, then 3 after reshuffling the 5 discarded")
	assert_eq(state.deck.total_cards(), 7)
	_finish_round(state)
	assert_eq(state.deck.hand.size(), 5)
	assert_eq(state.deck.energy, 3)
	assert_eq(state.deck.total_cards(), 7)


# --- Playing cards during any hero's turn ---------------------------------------------------

func test_cards_can_be_played_on_every_heros_turn_and_never_on_an_enemys():
	var state := _battle(_copies(&"battle_cry", 15))
	# Order: Rogue, Goblin, Knight, Cleric, Skeleton.
	assert_eq(state.active_unit_id, ROGUE)
	var played := state.play_card(_in_hand(state, &"battle_cry"), ROGUE)
	assert_true(played.ok, "on the Rogue's turn")
	assert_eq(played.events[0]["unit_id"], ROGUE)
	assert_true(state.apply_action(CombatAction.wait(ROGUE)).ok)

	assert_eq(state.active_unit_id, GOBLIN)
	_expect_rejected(state, _in_hand(state, &"battle_cry"), ROGUE, ActionResult.ERR_INVALID_ACTION, "goblin's turn")
	assert_eq(state.get_playable_cards(), [] as Array[int], "nothing is playable on an enemy's turn")
	assert_true(state.apply_action(CombatAction.wait(GOBLIN)).ok)

	assert_eq(state.active_unit_id, KNIGHT)
	played = state.play_card(_in_hand(state, &"battle_cry"), CLERIC)
	assert_true(played.ok, "on the Knight's turn, on another hero")
	assert_eq(played.events[0]["unit_id"], KNIGHT)
	assert_true(state.apply_action(CombatAction.wait(KNIGHT)).ok)

	assert_eq(state.active_unit_id, CLERIC)
	played = state.play_card(_in_hand(state, &"battle_cry"), KNIGHT)
	assert_true(played.ok, "on the Cleric's turn")
	assert_eq(played.events[0]["unit_id"], CLERIC)
	assert_eq(state.deck.energy, 0)
	assert_true(state.apply_action(CombatAction.wait(CLERIC)).ok)

	assert_eq(state.active_unit_id, SKELETON)
	_expect_rejected(state, _in_hand(state, &"battle_cry"), ROGUE, ActionResult.ERR_INVALID_ACTION, "skeleton's turn")


func test_playing_a_card_does_not_use_the_move_or_the_action_or_end_the_turn():
	var state := _battle(_copies(&"battle_cry", 10))
	assert_eq(state.active_unit_id, ROGUE)
	var start := state.units[ROGUE].grid_pos
	assert_true(state.play_card(_in_hand(state, &"battle_cry"), ROGUE).ok)
	assert_eq(state.active_unit_id, ROGUE, "still the Rogue's turn")
	assert_eq(state.phase, CombatState.Phase.UNIT_TURN)
	assert_false(state.active_has_moved)
	assert_eq(state.units[ROGUE].get_stat(Ids.STAT_ATK), 13, "10 + 3")
	# Move, then another card after moving, then the action.
	var tile := start + Vector2i(1, 0)
	assert_true(state.apply_action(CombatAction.move(ROGUE, tile)).ok, "the move is still there")
	assert_true(state.play_card(_in_hand(state, &"battle_cry"), KNIGHT).ok, "a card after moving")
	assert_eq(state.units[ROGUE].grid_pos, tile)
	assert_eq(state.active_unit_id, ROGUE)
	var result := state.apply_action(CombatAction.defend(ROGUE))
	assert_true(result.ok, "the action is still there")
	assert_true(_types(result.events).has(CombatState.EVENT_TURN_ENDED))


func test_several_cards_in_one_turn_until_the_energy_runs_out():
	var state := _battle(_copies(&"mend", 10))
	state.units[KNIGHT].take_damage(30)
	for i in 3:
		assert_true(state.play_card(_in_hand(state, &"mend"), KNIGHT).ok, "mend %d" % (i + 1))
	assert_eq(state.units[KNIGHT].current_hp, 40, "10 + 3 x 10")
	assert_eq(state.deck.energy, 0)
	assert_eq(state.deck.hand.size(), 2)
	_expect_rejected(state, _in_hand(state, &"mend"), KNIGHT, ActionResult.ERR_NOT_ENOUGH_ENERGY, "no energy left")
	assert_eq(state.get_playable_cards(), [] as Array[int])


func test_a_played_card_pays_its_cost_goes_to_the_discard_pile_and_logs_card_played_before_its_effect():
	var state := _battle(_copies(&"fire_bolt", 10))
	var bolt := _in_hand(state, &"fire_bolt")
	var log_before := state.event_log.size()
	var signalled: Array[Dictionary] = []
	state.event_added.connect(func(event: Dictionary) -> void: signalled.append(event))
	var result := state.play_card(bolt, GOBLIN)
	assert_true(result.ok)
	assert_eq(result.events.size(), 2, "card_played, damaged")
	assert_eq(result.events[0], {"type": CombatState.EVENT_CARD_PLAYED, "unit_id": ROGUE, "instance_id": bolt,
		"card_id": &"fire_bolt", "cost": 2, "energy": 1, "target_id": GOBLIN})
	assert_eq(result.events[1], {"type": CombatState.EVENT_DAMAGED, "unit_id": GOBLIN, "amount": 12, "hp": 6})
	assert_eq(state.event_log.slice(log_before), result.events, "the events are in the log")
	assert_eq(signalled, result.events, "and were emitted")
	assert_eq(state.deck.energy, 1)
	assert_false(state.deck.hand.has(bolt))
	assert_eq(state.deck.discard_pile, [bolt] as Array[int])
	_expect_rejected(state, bolt, GOBLIN, ActionResult.ERR_NOT_IN_HAND, "already played")
	_expect_rejected(state, _in_hand(state, &"fire_bolt"), GOBLIN, ActionResult.ERR_NOT_ENOUGH_ENERGY, "1 energy, costs 2")


func test_a_card_that_needs_no_target_ignores_the_target_id():
	var state := _battle(_copies(&"quick_draw", 10))
	var draw := _in_hand(state, &"quick_draw")
	var result := state.play_card(draw, 99)
	assert_true(result.ok, "the id is ignored")
	assert_eq(result.events[0]["target_id"], NO_TARGET, "logged as no target")
	assert_eq(result.events[1]["type"], CombatState.EVENT_CARDS_DRAWN)
	assert_eq(state.deck.hand.size(), 6, "5 - 1 + 2")
	assert_eq(state.deck.energy, 2)
	assert_eq(state.deck.total_cards(), 10)


func test_rejections_in_order_change_nothing():
	var catalog := _catalog_with_overworld_only_card()
	var ids: Array[StringName] = [&"fire_bolt_overworld", &"fire_bolt_overworld", &"fire_bolt_overworld",
		&"mend", &"mend"]
	var state := _battle(ids, Ids.ARENA_DUNGEON, FOES, catalog)
	assert_eq(state.active_unit_id, ROGUE)
	var limited := _in_hand(state, &"fire_bolt_overworld")
	var mend := _in_hand(state, &"mend")
	_expect_rejected(state, 999, KNIGHT, ActionResult.ERR_NOT_IN_HAND, "not a card in the deck")
	_expect_rejected(state, limited, GOBLIN, ActionResult.ERR_ARENA_BLOCKED, "overworld-only card in a dungeon")
	_expect_rejected(state, limited, 999, ActionResult.ERR_ARENA_BLOCKED, "the arena is checked before the target")
	_expect_rejected(state, mend, GOBLIN, ActionResult.ERR_INVALID_TARGET, "mend on an enemy")
	_expect_rejected(state, mend, 999, ActionResult.ERR_INVALID_TARGET, "unknown unit")
	state.units[CLERIC].take_damage(100)
	_expect_rejected(state, mend, CLERIC, ActionResult.ERR_INVALID_TARGET, "a downed ally")
	var playable := state.get_playable_cards()
	assert_eq(playable.size(), 2, "both Mends, never the blocked Fire Bolts")
	for instance_id: int in playable:
		assert_eq(state.deck.get_card(instance_id).id, &"mend")


func test_the_overworld_only_card_plays_on_the_overworld():
	var catalog := _catalog_with_overworld_only_card()
	var state := _battle(_copies(&"fire_bolt_overworld", 5), Ids.ARENA_OVERWORLD, FOES, catalog)
	assert_true(state.play_card(_in_hand(state, &"fire_bolt_overworld"), SKELETON).ok)
	assert_eq(state.units[SKELETON].current_hp, 12, "24 - 12")


func test_no_card_once_the_battle_is_over():
	var state := _battle(_copies(&"fire_bolt", 10), Ids.ARENA_OVERWORLD, [&"goblin"] as Array[StringName])
	state.units[GOBLIN].take_damage(10)
	assert_true(state.play_card(_in_hand(state, &"fire_bolt"), GOBLIN).ok)
	assert_true(state.is_over())
	_expect_rejected(state, state.deck.hand[0], GOBLIN, ActionResult.ERR_BATTLE_OVER, "battle over")
	assert_eq(state.get_playable_cards(), [] as Array[int])


func test_a_card_that_downs_the_last_enemy_wins_the_battle_at_once():
	# One Goblin (id 4) at 6 HP; Fire Bolt deals 12.
	var state := _battle(_copies(&"fire_bolt", 10), Ids.ARENA_OVERWORLD, [&"goblin"] as Array[StringName])
	assert_eq(state.active_unit_id, ROGUE)
	state.units[GOBLIN].take_damage(12)
	var result := state.play_card(_in_hand(state, &"fire_bolt"), GOBLIN)
	assert_true(result.ok)
	assert_eq(_types(result.events), [CombatState.EVENT_CARD_PLAYED, CombatState.EVENT_DAMAGED,
		CombatState.EVENT_WENT_DOWN, CombatState.EVENT_TURN_ENDED, CombatState.EVENT_BATTLE_ENDED] as Array[StringName])
	assert_eq(result.events[3]["unit_id"], ROGUE, "the hero's turn ends")
	assert_eq(result.events[4]["outcome"], Ids.SIDE_HERO)
	assert_eq(state.phase, CombatState.Phase.VICTORY)
	assert_eq(state.get_result().outcome, Ids.SIDE_HERO)
	assert_eq(state.get_result().rounds, 1)
	assert_false(state.apply_action(CombatAction.wait(ROGUE)).ok, "nobody acts after the end")


func test_a_card_that_downs_one_of_two_enemies_keeps_the_battle_going():
	var state := _battle(_copies(&"fire_bolt", 10))
	state.units[GOBLIN].take_damage(12)
	var result := state.play_card(_in_hand(state, &"fire_bolt"), GOBLIN)
	assert_eq(_types(result.events), [CombatState.EVENT_CARD_PLAYED, CombatState.EVENT_DAMAGED,
		CombatState.EVENT_WENT_DOWN] as Array[StringName])
	assert_false(state.is_over())
	assert_eq(state.active_unit_id, ROGUE, "still the Rogue's turn")
	assert_true(state.apply_action(CombatAction.wait(ROGUE)).ok)
	assert_eq(state.active_unit_id, KNIGHT, "the downed Goblin loses its turn")


func test_buffs_from_cards_end_with_their_last_round():
	# Battle Cry lasts 2 rounds counting the one it is played in (M3-T2 round rule).
	var state := _battle(_copies(&"battle_cry", 10))
	assert_true(state.play_card(_in_hand(state, &"battle_cry"), KNIGHT).ok)
	assert_eq(state.units[KNIGHT].get_stat(Ids.STAT_ATK), 15)
	_finish_round(state)
	assert_eq(state.units[KNIGHT].get_stat(Ids.STAT_ATK), 15, "round 2 still has it")
	_finish_round(state)
	assert_eq(state.units[KNIGHT].get_stat(Ids.STAT_ATK), 12, "gone in round 3")


func test_get_playable_cards_lists_affordable_cards_with_a_target_in_hand_order():
	var state := _battle(STARTERS + STARTERS)
	var playable := state.get_playable_cards()
	for instance_id: int in state.deck.hand:
		assert_eq(playable.has(instance_id), state.deck.can_afford(instance_id),
			"everything affordable is playable on the overworld (card %d)" % instance_id)
	var in_order := state.deck.hand.filter(func(id: int) -> bool: return playable.has(id))
	assert_eq(playable, in_order as Array[int])


# --- Battle sim with cards (acceptance) -----------------------------------------------------

## Checks every card event of one battle against the live deck, alongside the M2-T4 BattleWatcher:
##   - hand_drawn comes right after round_started, with the hand the deck holds, a full hand (or the whole deck
##     if smaller), energy refilled to energy_per_round, and `discarded` = the hand the log said was left;
##   - card_played only in a hero's turn, by the active living hero, for a card the log says is in hand and is
##     allowed in this arena; it costs the card's cost and energy goes down by exactly that, never below 0;
##   - at every event the deck's hand equals the hand rebuilt from the log, energy is 0..energy_per_round and
##     no card is lost or duplicated.
class CardWatcher:
	extends RefCounted

	var state: CombatState
	var rules: RulesConfig
	var problems := PackedStringArray()
	var hand: Array[int] = [] ## The hand as rebuilt from the events.
	var energy := 0
	var played := 0
	var played_by_card: Dictionary[StringName, int] = {}
	var played_on_turn_of: Dictionary[StringName, int] = {} ## Hero definition id -> cards played on its turn.
	var hands_drawn := 0
	var ended_by_card := false

	func _init(watched: CombatState) -> void:
		state = watched
		rules = watched.rules
		state.event_added.connect(check_event)

	func check_event(event: Dictionary) -> void:
		var where := "event %d %s" % [state.event_log.size() - 1, event]
		var deck := state.deck
		match event["type"]:
			CombatState.EVENT_HAND_DRAWN:
				hands_drawn += 1
				var before: Dictionary = state.event_log[-2] if state.event_log.size() >= 2 else {}
				if before.get("type") != CombatState.EVENT_ROUND_STARTED or before.get("round") != event["round"]:
					_problem(where, "hand_drawn does not follow its round_started")
				var discarded: Array[int] = []
				discarded.assign(event["discarded"])
				if discarded != hand:
					_problem(where, "discarded %s but the hand was %s" % [discarded, hand])
				hand.assign(event["instance_ids"])
				energy = int(event["energy"])
				if energy != rules.energy_per_round:
					_problem(where, "energy refilled to %d, not %d" % [energy, rules.energy_per_round])
				if hand.size() != mini(rules.hand_size, deck.size()):
					_problem(where, "a hand of %d cards from a deck of %d" % [hand.size(), deck.size()])
			CombatState.EVENT_CARD_PLAYED:
				played += 1
				var instance_id := int(event["instance_id"])
				var hero: UnitState = state.units.get(int(event["unit_id"]))
				if state.phase != CombatState.Phase.UNIT_TURN or hero == null or hero.side != Ids.SIDE_HERO \
						or hero.is_down or hero.unit_id != state.active_unit_id:
					_problem(where, "card played outside a living hero's own turn")
				if not hand.has(instance_id):
					_problem(where, "card %d was not in hand %s" % [instance_id, hand])
				var card := deck.get_card(instance_id)
				if card == null or card.id != event["card_id"] or card.cost != int(event["cost"]):
					_problem(where, "card id or cost does not match the deck")
				elif not card.is_allowed_in(state.arena):
					_problem(where, "%s is not allowed in the %s" % [card.id, state.arena])
				if int(event["energy"]) != energy - int(event["cost"]) or int(event["energy"]) < 0:
					_problem(where, "energy %d after paying %d from %d" % [event["energy"], event["cost"], energy])
				hand.erase(instance_id)
				energy = int(event["energy"])
				if card != null:
					played_by_card[card.id] = played_by_card.get(card.id, 0) + 1
				if hero != null:
					played_on_turn_of[hero.data.id] = played_on_turn_of.get(hero.data.id, 0) + 1
			CombatState.EVENT_CARDS_DRAWN:
				for instance_id: int in event["instance_ids"]:
					hand.append(instance_id)
			CombatState.EVENT_BATTLE_ENDED:
				var last_played := -1
				for i in range(state.event_log.size() - 1, -1, -1):
					var type: StringName = state.event_log[i]["type"]
					if type == CombatState.EVENT_CARD_PLAYED:
						last_played = i
						break
					if type == CombatState.EVENT_ATTACKED or type == CombatState.EVENT_ABILITY_USED:
						break
				ended_by_card = last_played >= 0
		if deck.hand != hand:
			_problem(where, "the deck's hand %s differs from the log's %s" % [deck.hand, hand])
		if deck.energy != energy or energy < 0 or energy > rules.energy_per_round:
			_problem(where, "deck energy %d, log energy %d" % [deck.energy, energy])
		if deck.total_cards() != deck.size():
			_problem(where, "%d cards in the piles, %d in the deck" % [deck.total_cards(), deck.size()])

	func _problem(where: String, what: String) -> void:
		problems.append("%s: %s" % [where, what])


class CardRun:
	extends RefCounted
	var state: CombatState
	var watcher: RefCounted ## BattleSim.BattleWatcher
	var cards: CardWatcher
	var problems := PackedStringArray()
	var log_text := ""


## The M2-T4 lineup for a seed (same choices as test_battle_sim.gd) plus a deck: every starter card twice,
## and two overworld-only Fire Bolts (blocked in the dungeon).
func _sim_setup(seed_value: int, arena: StringName, catalog: DataCatalog) -> CombatState.Setup:
	var chooser := _rng(70000 + seed_value)
	var size := _rules.get_combat_grid_size(arena)
	var hero_order: Array = ALL_HEROES.duplicate()
	chooser.shuffle(hero_order)
	var config := CombatState.Setup.new()
	config.arena = arena
	for i in TEAM_SIZE:
		config.heroes.append(UnitState.from_data(i + 1, _content.heroes.get_by_id(hero_order[i]), Ids.SIDE_HERO))
	for i in TEAM_SIZE:
		config.enemies.append(_content.enemies.get_by_id(ALL_ENEMIES[chooser.roll(0, ALL_ENEMIES.size() - 1)]) as EnemyData)
	var walls: Array[Vector2i] = []
	for i in chooser.roll(0, mini(4, size.y - 1)):
		var wall := Vector2i(chooser.roll(2, size.x - 3), chooser.roll(0, size.y - 1))
		if not walls.has(wall):
			walls.append(wall)
	config.blocked_tiles = walls
	config.rng = _rng(seed_value)
	config.rules = _rules
	var ids: Array[StringName] = STARTERS + STARTERS
	ids.append_array([&"fire_bolt_overworld", &"fire_bolt_overworld"] as Array[StringName])
	config.collection = _collection(ids)
	config.cards = catalog
	return config


## The policy: on each hero's turn, before the AI acts, play the first card in hand (hand order) that energy
## covers, on the first valid target (lowest id). A card the arena blocks is skipped. At most one card a turn,
## so cards are spread over the heroes. Every refusal other than ERR_ARENA_BLOCKED is a problem.
func _play_first_affordable_card(run: CardRun, label: String) -> void:
	var state := run.state
	var playable := state.get_playable_cards()
	for instance_id: int in state.deck.hand.duplicate():
		if not state.deck.can_afford(instance_id):
			continue
		var card := state.deck.get_card(instance_id)
		var target := NO_TARGET
		if card.needs_target_choice():
			var targets := CardEffects.valid_targets(card, state)
			if targets.is_empty():
				run.problems.append("%s: %s has no target" % [label, card.id])
				return
			target = targets[0]
		var hero_id := state.active_unit_id
		var result := state.play_card(instance_id, target)
		if result.ok:
			if playable.is_empty() or playable[0] != instance_id:
				run.problems.append("%s: played %d but get_playable_cards said %s" % [label, instance_id, playable])
			if not state.is_over() and state.active_unit_id != hero_id:
				run.problems.append("%s: playing %s ended the turn" % [label, card.id])
			return
		if result.error != ActionResult.ERR_ARENA_BLOCKED:
			run.problems.append("%s: %s on %d refused with %s" % [label, card.id, target, result.error])
			return
		if playable.has(instance_id):
			run.problems.append("%s: get_playable_cards lists blocked card %d" % [label, instance_id])
	if not playable.is_empty():
		run.problems.append("%s: no card played but get_playable_cards said %s" % [label, playable])


func _sim(seed_value: int, arena: StringName, catalog: DataCatalog) -> CardRun:
	var run := CardRun.new()
	run.state = CombatState.new()
	var state := run.state
	if not state.setup(_sim_setup(seed_value, arena, catalog)):
		run.problems.append("setup failed")
		return run
	run.watcher = BattleSim.BattleWatcher.new(state)
	run.cards = CardWatcher.new(state)
	if not state.start().ok:
		run.problems.append("start failed")
		return run
	var turns := 0
	while not state.is_over() and state.round_number <= MAX_ROUNDS and turns < (MAX_ROUNDS + 1) * TEAM_SIZE * 2:
		turns += 1
		var unit := state.get_active_unit()
		var label := "round %d turn of unit %d" % [state.round_number, state.active_unit_id]
		if unit == null:
			run.problems.append("%s: no active unit" % label)
			break
		if unit.is_hero():
			_play_first_affordable_card(run, label)
			if state.is_over():
				break
		var actions := EnemyAI.choose_actions(state, unit.unit_id)
		if actions.is_empty() or not actions[-1].ends_turn():
			run.problems.append("%s: the AI gave no turn-ending action" % label)
			break
		var rejected := false
		for action: CombatAction in actions:
			var result := state.apply_action(action)
			if not result.ok:
				run.problems.append("%s: %s rejected with %s" % [label, action.to_dict(), result.error])
				rejected = true
				break
		if rejected:
			break
	run.problems.append_array(run.watcher.problems)
	run.problems.append_array(run.cards.problems)
	run.log_text = var_to_str(state.event_log)
	return run


func _run_card_sims(arena: StringName) -> Dictionary:
	var catalog := _catalog_with_overworld_only_card()
	var totals := {"played": 0, "by_card": {}, "by_hero": {}, "hands": 0, "ended_by_card": 0,
		"victories": 0, "defeats": 0, "max_round": 0, "rounds": 0}
	var failed := 0
	var logs_seen: Dictionary[String, int] = {}
	for seed_value in range(1, SEEDS + 1):
		var first := _sim(seed_value, arena, catalog)
		var second := _sim(seed_value, arena, catalog)
		var label := "%s seed %d" % [arena, seed_value]
		var state := first.state
		var ended := state.is_over() and state.round_number <= MAX_ROUNDS
		assert_true(ended, "%s ends within %d rounds (phase %d round %d)" % [label, MAX_ROUNDS, state.phase, state.round_number])
		assert_eq(first.problems.size(), 0, "%s: no problems, first %s" % [label, first.problems.slice(0, 5)])
		assert_eq(second.problems.size(), 0, "%s: no problems on the replay, first %s" % [label, second.problems.slice(0, 5)])
		assert_true(first.log_text == second.log_text, "%s: the log is reproducible" % label)
		if logs_seen.has(first.log_text):
			fail_test("%s: same log as seed %d" % [label, logs_seen[first.log_text]])
		logs_seen[first.log_text] = seed_value
		if not ended or not first.problems.is_empty() or first.log_text != second.log_text:
			failed += 1
			if failed >= 5:
				fail_test("stopping after 5 failing seeds")
				return totals
			continue
		if state.get_result().outcome == Ids.SIDE_HERO:
			totals["victories"] += 1
		else:
			totals["defeats"] += 1
		totals["max_round"] = maxi(totals["max_round"], state.round_number)
		totals["rounds"] += state.round_number
		totals["played"] += first.cards.played
		totals["hands"] += first.cards.hands_drawn
		assert_eq(first.cards.hands_drawn, state.round_number, "%s: one hand per round" % label)
		if first.cards.ended_by_card:
			totals["ended_by_card"] += 1
		for id: StringName in first.cards.played_by_card:
			totals["by_card"][id] = totals["by_card"].get(id, 0) + first.cards.played_by_card[id]
		for id: StringName in first.cards.played_on_turn_of:
			totals["by_hero"][id] = totals["by_hero"].get(id, 0) + first.cards.played_on_turn_of[id]
	assert_eq(totals["victories"] + totals["defeats"], SEEDS, "every battle finished with a result")
	gut.p("%s with cards, %d seeds x 2 runs: %d victories, %d defeats, rounds avg %.1f max %d; %d cards played %s; on the turns of %s; %d battles won by a card"
		% [arena, SEEDS, totals["victories"], totals["defeats"], float(totals["rounds"]) / SEEDS, totals["max_round"],
		totals["played"], totals["by_card"], totals["by_hero"], totals["ended_by_card"]])
	return totals


func test_100_seeded_battles_with_the_first_affordable_card_policy_on_the_overworld():
	var totals := _run_card_sims(Ids.ARENA_OVERWORLD)
	# Proof the cards were really in the fight, not acceptance numbers.
	assert_gt(totals["played"], SEEDS * 5, "cards were played")
	for id: StringName in STARTERS + ([&"fire_bolt_overworld"] as Array[StringName]):
		assert_gt(totals["by_card"].get(id, 0), 0, "%s was played" % id)
	for id: StringName in ALL_HEROES:
		assert_gt(totals["by_hero"].get(id, 0), 0, "cards were played on the %s's turn" % id)


func test_100_seeded_battles_with_the_first_affordable_card_policy_in_a_dungeon():
	var totals := _run_card_sims(Ids.ARENA_DUNGEON)
	assert_gt(totals["played"], SEEDS * 5, "cards were played")
	assert_eq(totals["by_card"].get(&"fire_bolt_overworld", 0), 0, "the overworld-only card is never played in a dungeon")
	# Since M6-T3 some starter cards are overworld-only in their data files (Battle Cry, Rally): those must
	# never be played here, and every other starter must be.
	var blocked := 0
	for id: StringName in STARTERS:
		if (_content.cards.get_by_id(id) as CardData).is_allowed_in(Ids.ARENA_DUNGEON):
			assert_gt(totals["by_card"].get(id, 0), 0, "%s was played" % id)
		else:
			blocked += 1
			assert_eq(totals["by_card"].get(id, 0), 0, "overworld-only %s is never played in a dungeon" % id)
	assert_gte(blocked, 2, "at least 2 starter cards are overworld-only (M6-T3)")


## True when one of the watcher's problems from index `since` on contains `text`.
func _reported(watcher: CardWatcher, since: int, text: String) -> bool:
	for problem: String in watcher.problems.slice(since):
		if problem.contains(text):
			return true
	return false


func test_card_watcher_catches_a_wrong_hand_wrong_energy_and_a_card_on_an_enemy_turn():
	var state := CombatState.new()
	assert_true(state.setup(_setup(_copies(&"mend", 10))))
	var watcher := CardWatcher.new(state)
	assert_true(state.start().ok)
	assert_eq(watcher.problems.size(), 0, str(watcher.problems))
	state.deck.energy = 2
	watcher.check_event({"type": CombatState.EVENT_WAITED, "unit_id": ROGUE})
	assert_true(_reported(watcher, 0, "deck energy 2"), str(watcher.problems))
	state.deck.energy = 3
	var count := watcher.problems.size()
	var lost: int = state.deck.hand.pop_back()
	watcher.check_event({"type": CombatState.EVENT_WAITED, "unit_id": ROGUE})
	assert_true(_reported(watcher, count, "differs from the log's"), str(watcher.problems))
	assert_true(_reported(watcher, count, "9 cards in the piles, 10 in the deck"), str(watcher.problems))
	state.deck.hand.append(lost)
	count = watcher.problems.size()
	assert_true(state.apply_action(CombatAction.wait(ROGUE)).ok)
	assert_eq(watcher.problems.size(), count, "a clean event adds no problem")
	assert_eq(state.active_unit_id, GOBLIN)
	watcher.check_event({"type": CombatState.EVENT_CARD_PLAYED, "unit_id": GOBLIN, "instance_id": watcher.hand[0],
		"card_id": &"mend", "cost": 1, "energy": 2, "target_id": GOBLIN})
	assert_true(_reported(watcher, count, "outside a living hero's own turn"), str(watcher.problems))
	count = watcher.problems.size()
	watcher.check_event({"type": CombatState.EVENT_HAND_DRAWN, "round": 1, "discarded": [], "instance_ids": [], "energy": 3})
	assert_true(_reported(watcher, count, "does not follow its round_started"), str(watcher.problems))
