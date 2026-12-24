extends GutTest
# M10-T4: the commander's cards in the v2 battle (battle_state.gd, battle_cards.gd, deck.gd, effect_data.gd). Acceptance:
#   - the hand rerolls exactly when the cycle rule says: a slow stack lengthens the cycle, the safety cap ends it;
#   - commander cards are refused on any turn but the commander's own;
#   - energy carries between the commander's turns within a cycle and resets at the reroll;
#   - each effect type has exact numbers; damage and healing scale with SP; an area hits every stack touching it.
#
# Exact numbers use made-up types (_type): HP 10, damage 3, ATK = DEF, INI 10, no crits. Unit ids: 1 = the
# commander, then the placements, then the enemies.

const OVERWORLD := Ids.ARENA_OVERWORLD
const DUNGEON := Ids.ARENA_DUNGEON
const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY
const COMMANDER := BattleState.COMMANDER_UNIT_ID
const NO_TARGET := BattleCards.NO_TARGET

var _content: Content
var _rules: RulesConfig ## The real rules without crits.


func before_all():
	_content = Content.load_default()
	_rules = _content.rules.duplicate()
	_rules.crit_chance = 0.0


# --- Helpers --------------------------------------------------------------------------------

func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


func _type(id: StringName, fields: Dictionary = {}) -> UnitTypeData:
	var type := UnitTypeData.new()
	type.id = id
	type.display_name = String(id)
	var all := {"hp": 10, "atk": 5, "def": 5, "dmg_min": 3, "dmg_max": 3, "ini": 10, "mov": 4, "gold_cost": 1}
	all.merge(fields, true)
	for field: String in all:
		type.set(field, all[field])
	assert_eq(type.validate(), PackedStringArray(), "test type %s is legal" % id)
	return type


func _made(id: StringName, count: int, side: StringName, fields: Dictionary = {}) -> StackState:
	return StackState.from_type(-1, _type(id, fields), side, count)


func _at(source: StackState, anchor: Vector2i) -> BattleState.Placement:
	var placement := BattleState.Placement.new()
	placement.source = source
	placement.anchor = anchor
	return placement


## A legal card: cost 0 and named after its effect unless `fields` says otherwise.
func _card(effect: StringName, target: StringName, fields: Dictionary = {}) -> CardData:
	var card := CardData.new()
	card.id = effect
	card.display_name = String(effect)
	card.effect = effect
	card.target = target
	for field: String in fields:
		card.set(field, fields[field])
	assert_eq(card.validate(), PackedStringArray(), "test card %s is legal" % card.id)
	return card


func _haste(fields: Dictionary = {}) -> CardData:
	var all := {"id": &"haste", "amount": 10, "duration_turns": 3}
	all.merge(fields, true)
	return _card(Ids.EFFECT_MODIFY_INITIATIVE, Ids.TARGET_ALLY, all)


func _bolt(fields: Dictionary = {}) -> CardData:
	var all := {"id": &"bolt", "amount": 10, "per_sp": 4, "damage_type": Ids.DAMAGE_FIRE}
	all.merge(fields, true)
	return _card(Ids.EFFECT_DAMAGE, Ids.TARGET_ENEMY, all)


## A battle setup whose deck is exactly `cards` (instance ids 1, 2, ... in this order). The commander has
## `commander_fields` changed on its stat block.
func _config(cards: Array, placements: Array, enemies: Array, seed_value: int = 1,
		commander_fields: Dictionary = {}) -> BattleState.Setup:
	var config := BattleState.Setup.new()
	var definition := (_content.units.get_by_id(&"commander") as UnitTypeData).duplicate() as UnitTypeData
	for field: String in commander_fields:
		definition.set(field, commander_fields[field])
	config.commander = CommanderState.create(definition, _rules)
	config.placements.assign(placements)
	config.enemies.assign(enemies)
	config.rng = _rng(seed_value)
	config.rules = _rules
	config.collection = CardCollection.new()
	config.cards = DataCatalog.new()
	for card: CardData in cards:
		if not config.cards.has_id(card.id):
			assert_true(config.cards.add_resource(card, CardData))
		config.collection.add_card(card.id)
	return config


func _started(config: BattleState.Setup) -> BattleState:
	var battle := BattleState.new()
	assert_eq(BattleState.check_setup(config), "")
	assert_true(battle.setup(config), "sets up")
	assert_true(battle.start().ok, "starts")
	return battle


## The usual battle: 10 "a" (unit 2) and 10 "b" (3) against 10 "x" (4), 10 "y" (5) and 10 "z" (6), at most 5
## cards (all in hand), on the commander's first turn.
func _battle(cards: Array, seed_value: int = 1) -> BattleState:
	var battle := _started(_config(cards,
		[_at(_made(&"a", 10, HERO), Vector2i(2, 0)), _at(_made(&"b", 10, HERO), Vector2i(2, 2))],
		[_made(&"x", 10, ENEMY), _made(&"y", 10, ENEMY, {"resistances": {&"fire": 1.5} as Dictionary[StringName, float]}),
			_made(&"z", 10, ENEMY)], seed_value))
	_run_to(battle, COMMANDER)
	return battle


## Everybody DEFENDs until it is this unit's turn.
func _run_to(battle: BattleState, unit_id: int) -> void:
	for i in 500:
		if battle.active_unit_id == unit_id or battle.is_battle_over:
			break
		battle.apply_action(CombatAction.defend(battle.active_unit_id))
	assert_eq(battle.active_unit_id, unit_id, "unit %d gets a turn" % unit_id)


func _next(battle: BattleState) -> ActionResult:
	return battle.apply_action(CombatAction.defend(battle.active_unit_id))


## Takes a unit that is not active out of the battle, as an attack would.
func _kill(battle: BattleState, unit_id: int) -> void:
	battle.deal_damage(battle.stacks[unit_id], 100000)


func _of_type(events: Array[Dictionary], type: StringName) -> Array[Dictionary]:
	return events.filter(func(event: Dictionary) -> bool: return event["type"] == type)


## Everything a rejected card or a preview must leave alone.
func _snapshot(battle: BattleState) -> String:
	var deck := battle.deck
	var parts: Array = [battle.active_unit_id, battle.active_has_moved, battle.is_battle_over, battle.outcome,
		battle.event_log.size(), battle.rng.get_state(), battle.timeline.now, battle.cycle, battle.cycle_started_at,
		battle.get_cycle_waiting(), deck.draw_pile, deck.hand, deck.discard_pile, deck.energy]
	for id: int in battle.stacks:
		var stack := battle.stacks[id]
		parts.append([id, stack.count, stack.top_hp, stack.get_damage_multiplier(), stack.statuses.get_effects().size(),
			battle.timeline.get_next_at(id) if battle.timeline.has_unit(id) else -1.0])
		for stat in Ids.STACK_STATS:
			parts.append(stack.get_stat(stat))
	return str(parts)


## Plays a card that must be accepted.
func _play(battle: BattleState, instance_id: int, target_id: int = NO_TARGET,
		tile: Vector2i = BattleCards.NO_TILE) -> Array[Dictionary]:
	var result := battle.play_card(instance_id, target_id, tile)
	assert_eq(result.error, ActionResult.ERR_NONE)
	return result.events


func _refused(battle: BattleState, error: StringName, instance_id: int, target_id: int = NO_TARGET,
		tile: Vector2i = BattleCards.NO_TILE) -> void:
	var before := _snapshot(battle)
	assert_eq(battle.check_card(instance_id, target_id, tile), error)
	var result := battle.play_card(instance_id, target_id, tile)
	assert_false(result.ok)
	assert_eq(result.error, error)
	assert_eq(_snapshot(battle), before, "a refused card changes nothing (%s)" % error)


# --- Cycles ---------------------------------------------------------------------------------

func test_the_battle_starts_with_a_hand_and_full_energy():
	var cards: Array = []
	for i in 8:
		cards.append(_bolt())
	var battle := _started(_config(cards, [_at(_made(&"a", 10, HERO), Vector2i(2, 0))], [_made(&"x", 10, ENEMY)]))
	assert_eq([battle.deck.hand.size(), battle.deck.draw_pile.size(), battle.deck.energy, battle.cycle], [5, 3, 4, 1])
	var dealt := battle.event_log[1]
	assert_eq(dealt, {"type": &"hand_drawn", "cycle": 1, "discarded": [] as Array[int],
		"instance_ids": battle.deck.hand, "energy": 4}, "KN 2: 3 + 1 energy")
	assert_eq(battle.event_log[2]["type"], CombatState.EVENT_TURN_STARTED)


## Replays the log against the rule written down separately: which stacks have had a turn since the last reroll,
## and how long ago it was. Returns the length of every finished cycle.
func _check_cycles(battle: BattleState) -> Array[float]:
	var lengths: Array[float] = []
	var acted := {}
	var fallen := {}
	var started := 0.0
	var now := 0.0
	var problems: Array[String] = []
	var log := battle.event_log
	for i in log.size():
		var event := log[i]
		match event["type"]:
			CombatState.EVENT_WENT_DOWN:
				fallen[event["unit_id"]] = true
			CombatState.EVENT_TURN_STARTED:
				now = event["time"]
				if now - started >= 250.0001:
					problems.append("turn at %s, but the cycle began at %s" % [now, started])
			CombatState.EVENT_TURN_ENDED:
				acted[event["unit_id"]] = true
				var waiting := false
				var counted := 0
				for id: int in battle.stacks:
					if id != COMMANDER and battle.stacks[id].side == HERO and not fallen.has(id):
						counted += 1
						waiting = waiting or not acted.has(id)
				if counted == 0:
					waiting = not acted.has(COMMANDER)
				var ended: bool = i + 1 < log.size() and log[i + 1]["type"] == BattleState.EVENT_CYCLE_ENDED
				if i + 1 == log.size() or log[i + 1]["type"] in [CombatState.EVENT_BATTLE_ENDED, CombatState.EVENT_STATUS_REMOVED]:
					continue # the battle is over
				if not waiting:
					if not ended:
						problems.append("everybody acted by %s and there was no reroll" % now)
				elif ended:
					# Only the cap may end it: the turn that follows is 250 or more after the last reroll.
					var next := log.slice(i).filter(func(e: Dictionary) -> bool:
						return e["type"] == CombatState.EVENT_TURN_STARTED)
					if next[0]["time"] - started < 249.9999:
						problems.append("reroll at %s with stacks still waiting" % now)
					now = next[0]["time"]
			BattleState.EVENT_CYCLE_ENDED:
				if event["cycle"] != lengths.size() + 1:
					problems.append("cycle %s ended after %d others" % [event["cycle"], lengths.size()])
				lengths.append(now - started)
				started = now
				acted.clear()
	assert_eq(problems, [] as Array[String])
	return lengths


## A battle in which nobody attacks, for `turns` turns.
func _quiet_battle(inis: Array, turns: int, seed_value: int = 1) -> BattleState:
	var placements: Array = []
	for i in inis.size():
		placements.append(_at(_made(StringName("h%d" % i), 10, HERO, {"ini": inis[i]}), Vector2i(2, i * 2)))
	var battle := _started(_config([_bolt()], placements, [_made(&"x", 10, ENEMY)], seed_value))
	for i in turns:
		_next(battle)
	return battle


func test_a_cycle_ends_when_every_stack_has_had_a_turn():
	for seed_value in 20:
		var battle := _quiet_battle([10, 10, 14], 100, seed_value)
		var lengths := _check_cycles(battle)
		assert_gt(lengths.size(), 5)
		assert_eq(battle.cycle, lengths.size() + 1)


func test_a_slow_stack_makes_every_cycle_longer():
	var fast := _check_cycles(_quiet_battle([10, 10], 120))
	var slow := _check_cycles(_quiet_battle([10, 5], 120))
	for length in fast.slice(1):
		assert_almost_eq(length, 100.0, 0.001, "two INI 10 stacks: a hand every 1000 / 10")
	for length in slow.slice(1):
		assert_almost_eq(length, 200.0, 0.001, "one INI 5 stack: a hand every 1000 / 5")
	assert_gt(fast.size(), 10)
	assert_gt(slow.size(), 5)


func test_the_safety_cap_ends_a_cycle_a_very_slow_stack_would_hold_up():
	# INI 2 acts every 500. INI 10 and the enemy act every 100, so some turn starts within 100 of the cap.
	var battle := _quiet_battle([10, 2], 200)
	var lengths := _check_cycles(battle)
	assert_gt(lengths.size(), 10)
	var capped := 0
	for length in lengths:
		assert_lt(length, 350.0)
		capped += 1 if length >= 249.999 else 0
	assert_gt(capped, 5, "most cycles end by the cap")
	# The cap's reroll comes before the turn it is noticed on, so a commander acting then has the new hand.
	var log := battle.event_log
	for i in log.size():
		if log[i]["type"] == BattleState.EVENT_CYCLE_ENDED:
			assert_eq([log[i + 1]["type"], log[i + 2]["type"]], [&"hand_drawn", &"turn_started"])


func test_the_cap_comes_from_the_rules():
	assert_eq(_content.rules.cycle_cap_time, 250.0)
	var config := _config([_bolt()], [_at(_made(&"a", 10, HERO, {"ini": 2}), Vector2i(2, 0))], [_made(&"x", 10, ENEMY)])
	config.rules = _rules.duplicate()
	config.rules.cycle_cap_time = 10000.0
	var battle := _started(config)
	while battle.timeline.now < 1400.0:
		_next(battle)
	assert_lt(battle.cycle, 5, "without the cap only the INI 2 stack's turns end cycles")
	var bad: RulesConfig = _rules.duplicate()
	bad.cycle_cap_time = 0.0
	assert_string_contains(" ".join(bad.validate()), "cycle_cap_time must be above 0")


func test_the_commander_does_not_hold_a_cycle_up_and_waiting_counts_as_a_turn():
	var battle := _started(_config([_bolt()], [_at(_made(&"a", 10, HERO, {"ini": 40}), Vector2i(2, 0)),
		_at(_made(&"b", 10, HERO, {"ini": 40}), Vector2i(2, 2))], [_made(&"x", 10, ENEMY, {"ini": 1})]))
	for i in 12:
		var waiting := battle.get_cycle_waiting()
		assert_false(waiting.has(COMMANDER))
		var unit_id := battle.active_unit_id
		var before := battle.cycle
		battle.apply_action(CombatAction.wait(unit_id))
		var was_last := waiting.size() == 1 and waiting[0] == unit_id
		assert_eq(battle.cycle, before + (1 if was_last else 0))
	assert_gt(battle.cycle, 3)


func test_a_stack_that_falls_stops_holding_the_cycle_up():
	var battle := _started(_config([_bolt()], [_at(_made(&"a", 10, HERO, {"ini": 40}), Vector2i(2, 0)),
		_at(_made(&"b", 10, HERO, {"ini": 5}), Vector2i(2, 2))], [_made(&"x", 10, ENEMY, {"ini": 40})], 3))
	_run_to(battle, 2)
	_next(battle)
	assert_eq([battle.cycle, battle.get_cycle_waiting()], [1, [3] as Array[int]])
	_kill(battle, 3)
	assert_eq(battle.cycle, 1, "checked when a turn ends")
	_next(battle)
	assert_eq(battle.cycle, 2)


func test_a_commander_alone_rerolls_every_own_turn():
	var battle := _started(_config([_bolt()], [], [_made(&"x", 10, ENEMY)]))
	assert_eq(battle.get_cycle_waiting(), [COMMANDER] as Array[int])
	for i in 5:
		_run_to(battle, COMMANDER)
		var before := battle.cycle
		_next(battle)
		assert_eq(battle.cycle, before + 1)
	_check_cycles(battle)


func test_no_new_hand_once_the_commander_is_down():
	var battle := _battle([_bolt(), _bolt()])
	_next(battle)
	_kill(battle, COMMANDER)
	var hands := _of_type(battle.event_log, CombatState.EVENT_HAND_DRAWN).size()
	var cycle := battle.cycle
	for i in 30:
		_next(battle)
	assert_gt(battle.cycle, cycle + 2, "cycles go on for the champions")
	assert_eq(_of_type(battle.event_log, CombatState.EVENT_HAND_DRAWN).size(), hands)
	_refused(battle, ActionResult.ERR_COMMANDER_DOWN, battle.deck.hand[0], 4)


# --- Whose turn, and energy --------------------------------------------------------------------

func test_commander_cards_are_refused_on_every_other_turn():
	var battle := _battle([_bolt()])
	var seen := {}
	for i in 40:
		if battle.active_unit_id == COMMANDER:
			assert_eq(battle.check_card(1, 4), ActionResult.ERR_NONE)
		else:
			_refused(battle, ActionResult.ERR_NOT_ACTIVE_UNIT, 1, 4)
			seen[battle.active_unit_id] = true
		_next(battle)
	assert_eq(seen.size(), 5, "tried on the turn of every other unit")


func test_energy_carries_between_turns_of_a_cycle_and_resets_at_the_reroll():
	# The commander (INI 40) acts 4 times or more for every turn of the only stack (INI 8). KN 6: 6 energy.
	var cards: Array = []
	for i in 5:
		cards.append(_bolt({"cost": 1, "amount": 1, "per_sp": 0}))
	var config := _config(cards, [_at(_made(&"a", 10, HERO, {"ini": 8}), Vector2i(2, 0))],
		[_made(&"x", 1000, ENEMY)], 1, {"ini": 40})
	config.commander.knowledge = 6
	var battle := _started(config)
	var most_turns := 0
	var leftovers := 0
	for i in 6:
		var cycle := battle.cycle
		var expected := 6
		var turns := 0
		while battle.cycle == cycle:
			if battle.active_unit_id == COMMANDER:
				assert_eq(battle.deck.energy, expected, "what the last turn left")
				turns += 1
				if turns <= 3:
					var events := _play(battle, battle.deck.hand[0], 3)
					expected -= 1
					assert_eq([events[0]["type"], events[0]["cost"], events[0]["energy"]], [&"card_played", 1, expected])
			_next(battle)
		most_turns = maxi(most_turns, turns)
		leftovers += expected
		assert_eq(battle.deck.energy, 6, "back to the maximum, without the %d left over" % expected)
		assert_eq(battle.deck.hand.size(), 5)
	assert_gt(most_turns, 3)
	assert_gt(leftovers, 6)


func test_several_cards_a_move_and_an_attack_fit_in_one_turn():
	var battle := _battle([_bolt({"cost": 1}), _bolt({"cost": 1}), _bolt({"cost": 3, "id": &"big"})])
	_play(battle, 1, 4)
	assert_eq(battle.active_unit_id, COMMANDER, "a card does not end the turn")
	assert_true(battle.apply_action(CombatAction.move(COMMANDER, battle.get_reachable_anchors(COMMANDER).keys()[-1])).ok)
	_play(battle, 2, 4)
	_refused(battle, ActionResult.ERR_NOT_ENOUGH_ENERGY, 3, 4)
	_refused(battle, ActionResult.ERR_NOT_IN_HAND, 1, 4)
	assert_eq(battle.deck.discard_pile, [1, 2] as Array[int])
	assert_true(_next(battle).ok)


func test_refusals_come_in_the_documented_order():
	var battle := _battle([_bolt({"cost": 9, "allowed_arenas": [DUNGEON] as Array[StringName]}),
		_bolt({"cost": 9, "id": &"dear"}), _card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALLY,
			{"stat": Ids.STAT_MAG, "amount": 1, "duration_rounds": 1})])
	_refused(battle, ActionResult.ERR_NOT_IN_HAND, 99, 99)
	_refused(battle, ActionResult.ERR_ARENA_BLOCKED, 1, 99)
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 2, 99)
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 2, 2)
	_refused(battle, ActionResult.ERR_NOT_ENOUGH_ENERGY, 2, 4)
	_refused(battle, ActionResult.ERR_INVALID_ACTION, 3, 2)
	_kill(battle, 4)
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 2, 4)


func test_start_cycle_checks_its_input_and_keeps_every_card():
	var deck := Deck.new()
	deck.start_cycle(4, null, _rng(1))
	assert_push_error("rules and rng are required")
	var config := _config([_bolt(), _bolt(), _bolt(), _bolt(), _bolt(), _bolt(), _bolt()], [], [])
	deck.build(config.collection, config.cards, _rng(1))
	for i in 10:
		deck.start_cycle(4 + i, _rules, config.rng)
		assert_eq([deck.hand.size(), deck.energy, deck.total_cards()], [5, 4 + i, 7])


# --- Effects, exact numbers -----------------------------------------------------------------------

func test_modify_stat_lasts_the_units_own_turns():
	var battle := _battle([_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALLY,
		{"stat": Ids.STAT_ATK, "amount": 4, "duration_turns": 2}),
		_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALL_ENEMIES,
			{"id": &"sunder_all", "stat": Ids.STAT_DEF, "amount": -4, "duration_turns": 3})])
	var events := _play(battle, 1, 2)
	assert_eq(events, [
		{"type": &"card_played", "unit_id": 1, "instance_id": 1, "card_id": &"modify_stat", "cost": 0, "energy": 4,
			"target_id": 2, "target_tile": Vector2i(-1, -1)},
		{"type": &"status_added", "unit_id": 2, "kind": &"atk_up", "stat": &"atk", "add": 4, "mult": 1.0, "turns": 2},
	] as Array[Dictionary])
	assert_eq([battle.stacks[2].get_stat(Ids.STAT_ATK), battle.stacks[3].get_stat(Ids.STAT_ATK)], [9, 5])
	_play(battle, 2)
	for id in [4, 5, 6]:
		battle.stacks[id].statuses.remove(battle.stacks[id], StatusEffects.DEFEND) # from the wait for this turn
		assert_eq(battle.stacks[id].get_stat(Ids.STAT_DEF), 1)
	for turn in 2:
		_run_to(battle, 2)
		assert_eq(battle.stacks[2].get_stat(Ids.STAT_ATK), 9, "own turn %d" % (turn + 1))
		_next(battle)
	_run_to(battle, 2)
	assert_eq(battle.stacks[2].get_stat(Ids.STAT_ATK), 5, "gone on the third")


func test_damage_pct_changes_attacks_and_retaliations():
	var battle := _battle([_card(Ids.EFFECT_DAMAGE_PCT, Ids.TARGET_ALL_ALLIES, {"amount": 20, "duration_turns": 2}),
		_card(Ids.EFFECT_DAMAGE_PCT, Ids.TARGET_ENEMY, {"id": &"dread", "amount": -20, "duration_turns": 5}),
		_card(Ids.EFFECT_DAMAGE_PCT, Ids.TARGET_ALLY, {"id": &"curse", "amount": -50, "duration_turns": 5})])
	var events := _play(battle, 1)
	assert_eq(events[1], {"type": &"status_added", "unit_id": 1, "kind": &"damage_pct_up", "stat": &"damage_pct",
		"add": 0, "mult": 1.2, "turns": 2})
	assert_eq(_of_type(events, CombatState.EVENT_STATUS_ADDED).size(), 3, "the commander too")
	_play(battle, 2, 4)
	battle.stacks[2].anchor = Vector2i(6, 6)
	battle.stacks[4].anchor = Vector2i(7, 6)
	_run_to(battle, 2)
	battle.stacks[4].statuses.remove(battle.stacks[4], StatusEffects.DEFEND)
	var attack := battle.apply_action(CombatAction.attack(2, 4)).events
	assert_eq(attack[0]["amount"], 36, "10 creatures x 3 x 1.2")
	assert_eq(_of_type(attack, BattleState.EVENT_RETALIATED)[0]["amount"], 17, "7 left x 3 x 0.8 = 16.8")
	_run_to(battle, COMMANDER)
	_play(battle, 3, 2)
	assert_almost_eq(battle.stacks[2].get_damage_multiplier(), 0.6, 0.0001, "+20% and -50% multiply")
	assert_eq(battle.stacks[3].get_damage_multiplier(), 1.2)


func test_modify_initiative_moves_the_unit_at_once_and_back_when_it_ends():
	var battle := _battle([_haste(), _card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ENEMY,
		{"id": &"slow", "stat": Ids.STAT_INI, "amount": -5, "duration_turns": 1})])
	var now := battle.timeline.now
	var ally_wait := battle.timeline.get_next_at(2) - now
	var enemy_wait := battle.timeline.get_next_at(4) - now
	var events := _play(battle, 1, 2)
	assert_eq(events.slice(1), [
		{"type": &"status_added", "unit_id": 2, "kind": &"ini_up", "stat": &"ini", "add": 10, "mult": 1.0, "turns": 3},
		{"type": &"timeline_changed", "unit_ids": [2] as Array[int]},
	] as Array[Dictionary])
	assert_almost_eq(battle.timeline.get_next_at(2) - now, ally_wait / 2.0, 0.0001, "INI 10 -> 20 halves the wait")
	_play(battle, 2, 4)
	assert_almost_eq(battle.timeline.get_next_at(4) - now, enemy_wait * 2.0, 0.0001, "INI 10 -> 5 doubles it")
	var starts: Array[float] = []
	while starts.size() < 6:
		if battle.active_unit_id == 2:
			starts.append(battle.timeline.now)
		_next(battle)
	assert_almost_eq(starts[1] - starts[0], 50.0, 0.0001)
	assert_almost_eq(starts[2] - starts[1], 50.0, 0.0001)
	assert_almost_eq(starts[3] - starts[2], 50.0, 0.0001, "set when the third hasted turn ended")
	assert_almost_eq(starts[4] - starts[3], 100.0, 0.0001, "back to INI 10")
	assert_eq(battle.stacks[4].get_stat(Ids.STAT_INI), 10, "Slow is over too")


func test_a_group_initiative_card_reports_one_timeline_change():
	var battle := _battle([_haste({"target": Ids.TARGET_ALL_ALLIES, "amount": 3})])
	var changes := _of_type(_play(battle, 1), BattleState.EVENT_TIMELINE_CHANGED)
	assert_eq(changes, [{"type": &"timeline_changed", "unit_ids": [1, 2, 3] as Array[int]}] as Array[Dictionary])
	assert_eq(battle.timeline.get_ini(COMMANDER), 12)


func test_act_now_gives_the_next_turn():
	for seed_value in 10:
		for target in [2, 3]:
			var battle := _battle([_card(Ids.EFFECT_ACT_NOW, Ids.TARGET_ALLY)], seed_value)
			_refused(battle, ActionResult.ERR_INVALID_TARGET, 1, COMMANDER)
			var events := _play(battle, 1, target)
			assert_eq(events[1], {"type": &"timeline_changed", "unit_ids": [target] as Array[int]})
			assert_eq(battle.timeline.get_next_at(target), battle.timeline.now)
			_next(battle)
			assert_eq(battle.active_unit_id, target)


func test_delay_adds_one_full_interval():
	var battle := _battle([_card(Ids.EFFECT_DELAY, Ids.TARGET_ENEMY)])
	var before := battle.timeline.get_next_at(5)
	var events := _play(battle, 1, 5)
	assert_eq(events[1], {"type": &"timeline_changed", "unit_ids": [5] as Array[int]})
	assert_almost_eq(battle.timeline.get_next_at(5), before + 100.0, 0.0001, "1000 / INI 10")


func test_a_delayed_enemy_cannot_be_delayed_again_until_it_has_taken_a_turn():
	var stall := _card(Ids.EFFECT_DELAY, Ids.TARGET_ENEMY)
	var battle := _battle([stall, stall, stall])
	_play(battle, 1, 5)
	assert_eq(BattleCards.valid_targets(battle, stall), [4, 6] as Array[int])
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 2, 5)
	_play(battle, 2, 4)
	_run_to(battle, 5)
	_next(battle)
	assert_true(BattleCards.valid_targets(battle, stall).has(5))


func test_damage_scales_with_sp_and_resistance_and_kills_creatures():
	# 10 + 4 x SP: SP 2 -> 18, SP 5 -> 30. Unit 5 takes 1.5 x fire.
	for row: Array in [[2, 4, 18, 9, 2], [2, 5, 27, 8, 3], [5, 4, 30, 7, 10], [5, 5, 45, 6, 5], [0, 4, 10, 9, 10]]:
		var battle := _battle([_bolt()])
		battle.commander.spell_power = row[0]
		_play_and_check_damage(battle, row)


func _play_and_check_damage(battle: BattleState, row: Array) -> void:
	var events := _play(battle, 1, row[1])
	assert_eq(events[1], {"type": &"damaged", "unit_id": row[1], "amount": row[2], "hp": 100 - row[2]}, str(row))
	assert_eq(events[2], {"type": &"creatures_killed", "unit_id": row[1], "killed": 10 - row[3], "count": row[3]})
	assert_eq([battle.stacks[row[1]].count, battle.stacks[row[1]].top_hp], [row[3], row[4]])


func test_card_damage_ignores_stats_and_percentages_and_is_at_least_one():
	var battle := _battle([_bolt({"amount": 1, "per_sp": 0}), _card(Ids.EFFECT_DAMAGE_PCT, Ids.TARGET_ALL_ALLIES,
		{"amount": 100, "duration_turns": 2}), _bolt({"id": &"ten", "per_sp": 0})])
	battle.stacks[4].type.resistances[Ids.DAMAGE_FIRE] = 0.1
	battle.stacks[6].type.def = 50
	_play(battle, 2)
	assert_eq(_play(battle, 1, 4)[1]["amount"], 1, "1 x 0.1 still hurts")
	assert_eq(_play(battle, 3, 6)[1]["amount"], 10)


func test_heal_scales_with_sp_and_revives_only_this_battles_losses():
	# 15 + 5 x SP 2 = 25 HP.
	var mend := _card(Ids.EFFECT_HEAL, Ids.TARGET_ALLY, {"amount": 15, "per_sp": 5})
	var battle := _battle([mend, mend, mend])
	battle.deal_damage(battle.stacks[2], 42)
	assert_eq([battle.stacks[2].count, battle.stacks[2].top_hp], [6, 8])
	assert_eq(_play(battle, 1, 2)[1], {"type": &"healed", "unit_id": 2, "amount": 25, "hp": 83, "revived": 3, "count": 9})
	assert_eq(_play(battle, 2, 2)[1], {"type": &"healed", "unit_id": 2, "amount": 17, "hp": 100, "revived": 1, "count": 10},
		"never above the starting count")
	battle.stacks[COMMANDER].take_damage(100)
	assert_eq(_play(battle, 3, COMMANDER)[1]["hp"], 175)


func test_draw_takes_cards_from_the_deck():
	var cards: Array = []
	for i in 9:
		cards.append(_card(Ids.EFFECT_DRAW, Ids.TARGET_NONE, {"amount": 2}))
	var battle := _battle(cards)
	var draws: Array[int] = battle.deck.draw_pile.slice(0, 2)
	var events := _play(battle, battle.deck.hand[0])
	assert_eq(events[1], {"type": &"cards_drawn", "count": 2, "instance_ids": draws})
	assert_eq([battle.deck.hand.size(), battle.deck.total_cards()], [6, 9])


func test_damage_to_all_enemies_and_chain():
	var battle := _battle([_bolt({"id": &"rain", "amount": 5, "per_sp": 2, "target": Ids.TARGET_ALL_ENEMIES}),
		_bolt({"id": &"chain", "amount": 12, "per_sp": 4, "chain_count": 1, "chain_percent": 50}),
		_bolt({"id": &"long_chain", "amount": 12, "per_sp": 4, "chain_count": 5, "chain_percent": 50})])
	var hits := func(events: Array[Dictionary]) -> Array:
		return _of_type(events, CombatState.EVENT_DAMAGED).map(func(e: Dictionary) -> Array: return [e["unit_id"], e["amount"]])
	assert_eq(hits.call(_play(battle, 1)), [[4, 9], [5, 14], [6, 9]], "9 to each, 13.5 to the one weak to fire")
	battle.stacks[4].anchor = Vector2i(10, 0)
	battle.stacks[5].anchor = Vector2i(10, 5)
	battle.stacks[6].anchor = Vector2i(10, 3)
	battle.stacks[2].anchor = Vector2i(10, 1)
	assert_eq(hits.call(_play(battle, 2, 4)), [[4, 20], [6, 10]], "half to the nearest other enemy, not to an ally")
	battle.stacks[5].anchor = Vector2i(13, 0)
	assert_eq(hits.call(_play(battle, 3, 4)), [[4, 20], [5, 15], [6, 10]], "a tie goes to the lower id; no more enemies")


# --- Areas ------------------------------------------------------------------------------------

func _storm(fields: Dictionary = {}) -> CardData:
	var all := {"id": &"storm", "target": Ids.TARGET_AREA, "area_size": 3, "amount": 8, "per_sp": 3}
	all.merge(fields, true)
	return _bolt(all)


func test_an_area_hits_every_stack_touching_the_square():
	var battle := _battle([_storm()])
	# Square centred on (8, 6): x 7..9, y 5..7.
	battle.stacks[COMMANDER].anchor = Vector2i(5, 4) # 2x2: covers up to (6, 5), one column short
	battle.stacks[2].anchor = Vector2i(9, 7) # a corner of the square, own side
	battle.stacks[3].anchor = Vector2i(10, 8) # touches only the outside corner
	battle.stacks[4].anchor = Vector2i(8, 6)
	battle.stacks[5].anchor = Vector2i(7, 5)
	battle.stacks[6].anchor = Vector2i(8, 4)
	var targets: Array[int] = [2, 4, 5]
	assert_eq(BattleCards.area_targets(battle, Vector2i(8, 6), 3), targets)
	battle.stacks[COMMANDER].anchor = Vector2i(6, 4)
	targets = [1, 2, 4, 5]
	assert_eq(BattleCards.area_targets(battle, Vector2i(8, 6), 3), targets, "one tile of the 2x2 rider is enough")
	var events := _play(battle, 1, NO_TARGET, Vector2i(8, 6))
	assert_eq([events[0]["target_id"], events[0]["target_tile"]], [NO_TARGET, Vector2i(8, 6)])
	assert_eq(_of_type(events, CombatState.EVENT_DAMAGED).map(func(e: Dictionary) -> Array: return [e["unit_id"], e["amount"]]),
		[[1, 14], [2, 14], [4, 14], [5, 21]], "8 + 3 x SP 2 to friend and foe")
	assert_eq([battle.stacks[3].get_total_hp(), battle.stacks[6].get_total_hp()], [100, 100])


func test_area_targets_match_a_tile_by_tile_count():
	var dice := _rng(5)
	for round_ in 200:
		var battle := BattleState.new()
		var sizes := [1, 2, 3, 1 + round_ % 3]
		battle.grid = Grid.new(16, 13)
		for i in sizes.size():
			var stack := _made(&"s", 1, HERO if i % 2 == 0 else ENEMY, {"size": sizes[i]})
			stack.unit_id = i + 1
			stack.anchor = Vector2i(dice.roll(0, 16 - sizes[i]), dice.roll(0, 13 - sizes[i]))
			battle.stacks[i + 1] = stack
		var centre := Vector2i(dice.roll(0, 15), dice.roll(0, 12))
		var area: int = [1, 3, 5][round_ % 3]
		var expected: Array[int] = []
		for id: int in battle.stacks:
			for tile in battle.grid.footprint_tiles(battle.stacks[id].anchor, battle.stacks[id].type.size):
				if maxi(absi(tile.x - centre.x), absi(tile.y - centre.y)) <= area / 2 and not expected.has(id):
					expected.append(id)
		assert_eq(BattleCards.area_targets(battle, centre, area), expected)


func test_area_cards_need_a_tile_on_the_grid_that_touches_somebody():
	var battle := _battle([_storm()])
	battle.stacks[4].anchor = Vector2i(15, 12)
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 1)
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 1, 4)
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 1, NO_TARGET, Vector2i(16, 12))
	_refused(battle, ActionResult.ERR_INVALID_TARGET, 1, NO_TARGET, Vector2i(8, 11))
	assert_eq(battle.check_card(1, NO_TARGET, Vector2i(15, 12)), ActionResult.ERR_NONE, "it may hang over the edge")


# --- Cards that fell units ------------------------------------------------------------------------

func test_a_card_that_fells_a_stack_takes_it_off_the_timeline():
	var battle := _battle([_bolt({"amount": 500}), _bolt({"amount": 500}), _bolt({"amount": 500})])
	var events := _play(battle, 1, 4)
	assert_eq(events.slice(1).map(func(e: Dictionary) -> StringName: return e["type"]), [&"damaged", &"creatures_killed", &"went_down"])
	assert_eq(events[1]["amount"], 100, "HP really lost")
	assert_false(battle.timeline.has_unit(4))
	assert_null(battle.get_stack_at(battle.stacks[4].anchor))
	assert_eq(battle.active_unit_id, COMMANDER)
	_play(battle, 2, 5)
	events = _play(battle, 3, 6)
	assert_true(battle.is_battle_over, "no need to end the turn by hand")
	assert_eq(battle.outcome, HERO)
	assert_eq(events.back(), {"type": &"battle_ended", "outcome": HERO})
	assert_eq(battle.get_result().defeated_enemies.size(), 3)
	_refused(battle, ActionResult.ERR_BATTLE_OVER, 1, 4)


func test_a_commander_caught_in_its_own_area_ends_its_turn():
	var battle := _battle([_storm({"amount": 300})])
	battle.stacks[4].anchor = battle.stacks[COMMANDER].anchor + Vector2i(2, 0)
	var events := _play(battle, 1, NO_TARGET, battle.stacks[COMMANDER].anchor + Vector2i(1, 0))
	assert_true(battle.is_commander_down())
	assert_true(battle.stacks[4].is_dead())
	assert_false(battle.is_battle_over, "the army fights on")
	assert_ne(battle.active_unit_id, COMMANDER)
	assert_eq(_of_type(events, CombatState.EVENT_TURN_ENDED)[0]["unit_id"], COMMANDER)
	assert_true(_next(battle).ok)

	var alone := _started(_config([_storm({"amount": 300})], [], [_made(&"x", 10, ENEMY), _made(&"y", 10, ENEMY)]))
	_run_to(alone, COMMANDER)
	_play(alone, 1, NO_TARGET, alone.stacks[COMMANDER].anchor)
	assert_eq([alone.is_battle_over, alone.outcome], [true, ENEMY])


# --- Previews ---------------------------------------------------------------------------------

func test_the_preview_is_the_order_the_card_then_produces():
	var moved := 0
	for seed_value in 15:
		var cases := [
			[_haste(), 2], [_haste({"target": Ids.TARGET_ALL_ALLIES}), NO_TARGET], [_haste(), COMMANDER],
			[_card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ENEMY, {"stat": Ids.STAT_INI, "amount": -50, "duration_turns": 1}), 5],
			[_card(Ids.EFFECT_ACT_NOW, Ids.TARGET_ALLY), 3], [_card(Ids.EFFECT_DELAY, Ids.TARGET_ENEMY), 4],
			[_bolt({"amount": 100}), 6], [_bolt(), 6], [_storm({"amount": 100}), NO_TARGET],
			[_card(Ids.EFFECT_DRAW, Ids.TARGET_NONE, {"amount": 1}), NO_TARGET],
		]
		for case: Array in cases:
			var battle := _battle([case[0], _haste({"id": &"old_haste", "amount": 4})], seed_value)
			_play(battle, 2, 2) # an effect the new Haste replaces
			battle.stacks[6].anchor = Vector2i(9, 0) # so that the area does not win the battle
			var tile := battle.stacks[4].anchor
			var before := _snapshot(battle)
			var order := battle.preview_turns(12)
			var preview := BattleCards.preview_timeline(battle, 1, case[1], 12, tile)
			assert_eq(_snapshot(battle), before, "hovering changes nothing")
			_play(battle, 1, case[1], tile)
			assert_eq(preview, battle.preview_turns(12), "%s, seed %d" % [case[0].id, seed_value])
			moved += 1 if preview != order else 0
	assert_gt(moved, 60, "the cards really change the order")


func test_the_preview_of_a_card_that_cannot_be_played_is_the_current_order():
	var battle := _battle([_haste()])
	assert_eq(BattleCards.preview_timeline(battle, 1, 4, 12), battle.preview_turns(12))
	_next(battle)
	assert_eq(BattleCards.preview_timeline(battle, 1, 2, 12), battle.preview_turns(12))


# --- The definitions -----------------------------------------------------------------------------

func _problems(fields: Dictionary) -> String:
	var card := CardData.new()
	var all := {"id": &"c", "display_name": "C", "amount": 5, "effect": Ids.EFFECT_DAMAGE, "target": Ids.TARGET_ENEMY,
		"damage_type": Ids.DAMAGE_FIRE}
	all.merge(fields, true)
	for field: String in all:
		card.set(field, all[field])
	return " | ".join(card.validate())


func test_v2_fields_are_validated():
	assert_eq(_problems({"per_sp": 3, "tier": 3}), "")
	var haste := {"effect": Ids.EFFECT_MODIFY_INITIATIVE, "target": Ids.TARGET_ALLY}
	var cases := [
		[{"tier": 0}, "tier must be 1 to 3"], [{"tier": 4}, "tier must be 1 to 3"],
		[{"per_sp": -1}, "per_sp must not be negative"],
		[{"effect": Ids.EFFECT_DRAW, "target": Ids.TARGET_NONE, "per_sp": 1}, "per_sp is only for"],
		[{"target": Ids.TARGET_AREA}, "odd area_size"], [{"target": Ids.TARGET_AREA, "area_size": 2}, "odd area_size"],
		[{"area_size": 3}, "area_size is only for"], [{"chain_count": 2}, "needs chain_percent"],
		[{"chain_percent": 50}, "needs chain_count"],
		[{"target": Ids.TARGET_ALL_ENEMIES, "chain_count": 2, "chain_percent": 50}, "only for damage to one enemy"],
		[{"battle_amount": -4}, "must have the sign of amount"], [haste, "needs duration_turns"],
		[{"effect": Ids.EFFECT_DAMAGE_PCT, "amount": 0, "duration_turns": 1}, "needs a non-zero amount"],
		[{"effect": Ids.EFFECT_DAMAGE_PCT, "amount": -100, "duration_turns": 1}, "above -100"],
		[{"effect": Ids.EFFECT_ACT_NOW, "target": Ids.TARGET_ALLY}, "does not use amount"],
		[{"effect": Ids.EFFECT_DELAY, "target": Ids.TARGET_ALLY, "amount": 0}, "not allowed for effect delay"],
		[{"effect": Ids.EFFECT_HEAL, "target": Ids.TARGET_AREA, "area_size": 3}, "not allowed for effect heal"],
		[{"effect": &"explode"}, "effect 'explode' is not one of"],
	]
	for case: Array in cases:
		assert_string_contains(_problems(case[0]), case[1])


func test_a_v2_number_can_differ_from_the_v1_number_of_the_same_card():
	var cry := _card(Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALLY, {"stat": Ids.STAT_ATK, "amount": 3, "duration_rounds": 2,
		"battle_amount": 4, "duration_turns": 3})
	assert_true(cry.works_in_v1())
	var battle := _battle([cry])
	assert_eq(_play(battle, 1, 2)[1], {"type": &"status_added", "unit_id": 2, "kind": &"atk_up", "stat": &"atk", "add": 4,
		"mult": 1.0, "turns": 3})


func test_every_card_in_the_game_works_in_both_battles_or_is_refused_by_v1():
	for card: CardData in _content.cards.get_all():
		var battle := _battle([card])
		battle.commander.knowledge = 20
		battle.deck.energy = 20
		var targets := BattleCards.valid_targets(battle, card)
		_play(battle, 1, NO_TARGET if targets.is_empty() else targets[-1], battle.stacks[4].anchor)

	var setup := CombatState.Setup.new()
	setup.heroes.append(UnitState.from_data(1, _content.heroes.get_by_id(&"knight") as UnitData, HERO))
	setup.enemies.append(_content.enemies.get_by_id(&"goblin"))
	setup.rng = _rng(1)
	setup.rules = _rules
	var old := CombatState.new()
	old.setup(setup)
	old.start()
	while old.get_active_unit().side != HERO:
		old.apply_action(CombatAction.defend(old.active_unit_id))
	for card: CardData in [_haste(), _storm(), _card(Ids.EFFECT_ACT_NOW, Ids.TARGET_ALLY)]:
		assert_false(card.works_in_v1())
		assert_eq(CardEffects.can_play(card, old, 1).error, ActionResult.ERR_INVALID_ACTION)
	assert_true(CardEffects.can_play(_bolt(), old, 2).ok, "SP is simply ignored there")


func test_enemies_can_use_the_same_effects():
	var battle := _battle([])
	var chain := _bolt({"chain_count": 1, "chain_percent": 50})
	assert_eq(BattleCards.valid_targets(battle, chain, ENEMY), [1, 2, 3] as Array[int])
	assert_eq(BattleCards.damage_by_unit(battle, chain, 0, ENEMY, 2, BattleCards.NO_TILE).keys()[0], 2)
	BattleCards.apply_card(battle, chain, 0, 2, BattleCards.NO_TILE, ENEMY)
	assert_eq(battle.stacks[2].get_total_hp(), 90)
	BattleCards.apply_card(battle, chain, 0, 4, BattleCards.NO_TILE, ENEMY)
	assert_push_error("cannot be used now (invalid_target)")
	assert_eq(battle.stacks[4].get_total_hp(), 100)


# --- Whole battles ------------------------------------------------------------------------------

## Random legal play with every effect. Checks piles, previews and refusals on the way. Returns the log as text.
func _play_out(seed_value: int, check: bool) -> String:
	var dice := _rng(seed_value * 7919 + 3)
	var cards: Array = [_haste({"cost": 1}), _haste({"cost": 2, "id": &"march", "target": Ids.TARGET_ALL_ALLIES, "amount": 3}),
		_bolt({"cost": 2}), _storm({"cost": 3, "amount": 20}), _card(Ids.EFFECT_ACT_NOW, Ids.TARGET_ALLY, {"cost": 1}),
		_card(Ids.EFFECT_DELAY, Ids.TARGET_ENEMY, {"cost": 2}), _card(Ids.EFFECT_DRAW, Ids.TARGET_NONE, {"cost": 1, "amount": 2}),
		_card(Ids.EFFECT_HEAL, Ids.TARGET_ALLY, {"cost": 1, "amount": 15, "per_sp": 5}),
		_card(Ids.EFFECT_DAMAGE_PCT, Ids.TARGET_ALL_ALLIES, {"cost": 2, "amount": 20, "duration_turns": 2}),
		_bolt({"id": &"chain", "cost": 3, "chain_count": 2, "chain_percent": 50})]
	var battle := _started(_config(cards, [_at(_made(&"a", 12, HERO, {"ini": 13}), Vector2i(2, 0)),
		_at(_made(&"b", 12, HERO, {"ini": 5, "attack_range": 6, "shots": 9}), Vector2i(2, 2)),
		_at(_made(&"c", 6, HERO, {"size": 2, "hp": 30}), Vector2i(1, 9))],
		[_made(&"x", 14, ENEMY), _made(&"y", 14, ENEMY, {"attack_range": 6, "shots": 9}),
			_made(&"z", 5, ENEMY, {"size": 3, "hp": 40})], seed_value))
	for step in 1500:
		if battle.is_battle_over:
			break
		var unit_id := battle.active_unit_id
		if unit_id == COMMANDER:
			for instance_id: int in battle.deck.hand.duplicate():
				var card := battle.deck.get_card(instance_id)
				var target_id := dice.roll(1, 7)
				var tile := Vector2i(dice.roll(0, 15), dice.roll(0, 12))
				var preview: Array[int] = []
				if check:
					preview = BattleCards.preview_timeline(battle, instance_id, target_id, 8, tile)
				if check and battle.check_card(instance_id, target_id, tile) != ActionResult.ERR_NONE:
					var before := _snapshot(battle)
					assert_false(battle.play_card(instance_id, target_id, tile).ok)
					assert_eq(_snapshot(battle), before)
					continue
				var played := battle.play_card(instance_id, target_id, tile)
				if battle.is_battle_over or battle.active_unit_id != COMMANDER:
					break
				if check and played.ok:
					assert_eq(battle.preview_turns(8), preview, "%s, seed %d" % [card.id, seed_value])
		if battle.is_battle_over or battle.active_unit_id != unit_id:
			continue
		if check:
			assert_eq(battle.deck.total_cards(), cards.size())
		var targets := battle.get_attack_targets(unit_id)
		if targets.is_empty():
			var anchors := battle.get_reachable_anchors(unit_id).keys()
			if not anchors.is_empty():
				battle.apply_action(CombatAction.move(unit_id, anchors[dice.roll(0, anchors.size() - 1)]))
			targets = battle.get_attack_targets(unit_id)
		battle.apply_action(CombatAction.wait(unit_id) if targets.is_empty()
			else CombatAction.attack(unit_id, targets[dice.roll(0, targets.size() - 1)]))
	if check:
		_check_cycles(battle)
		for id: int in battle.stacks:
			assert_between(battle.stacks[id].count, 0, battle.stacks[id].start_count)
			assert_eq(battle.is_battle_over or battle.timeline.has_unit(id), battle.is_battle_over or not battle.stacks[id].is_dead())
	return str(battle.event_log)


func test_random_battles_with_cards_follow_the_rules_and_replay_from_the_seed():
	var effects := {}
	for seed_value in 25:
		var text := _play_out(seed_value, true)
		assert_eq(_play_out(seed_value, false), text, "seed %d replays" % seed_value)
		for kind in ["ini_up", "damage_pct_up", "healed", "cards_drawn", "timeline_changed", "cycle_ended"]:
			if text.contains(kind):
				effects[kind] = true
	assert_eq(effects.size(), 6, "the battles use the cards")
