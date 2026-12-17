extends GutTest
# M2-T2: the combat state machine (src/core/combat_state.gd). Acceptance:
#   - states setup -> round_start -> unit_turn -> round_end -> ... -> victory/defeat;
#   - actions move, attack, defend, wait validated (an illegal move/attack returns an error and changes nothing);
#   - each unit acts once per round;
#   - an event (signal + event_log + ActionResult.events) for every change.
#
# Most tests use "fixed" rules: the real data (data/rules/default_rules.tres) with every attack hitting,
# no crit, no variance and a 1-sided initiative die. Then the turn order is by SPD alone (ties: heroes
# first, then lower id) and damage is the bare formula, so the expected numbers can be worked out by hand:
#   damage = max(1, round((ATK * power / 100 - DEF / 2) * resist * ranged_adjacent))
# Tests marked "real rules" use the data file unchanged with a fixed seed.
# Stats used (ROADMAP section 2 "Starting stats"):
#   Knight HP 40 ATK 12 DEF 10 RES 4 SPD 3 MOV 3 RNG 1     Goblin HP 18 ATK 8 DEF 4 RES 2 SPD 5 MOV 4 RNG 1
#   Archer HP 28 ATK 11 DEF 5 SPD 6 MOV 3 RNG 4             Wolf   HP 20 ATK 9 DEF 3 SPD 8 MOV 5 RNG 1
#   Rogue  HP 26 ATK 10 DEF 5 SPD 9 MOV 5 RNG 1
# Default placement on the 10x8 overworld grid: heroes in column 0 and enemies in column 9, rows 3, 4, 2, 5, 1, 6.

const ATK_UP := &"atk_up"
const ALL_HEROES: Array[StringName] = [&"knight", &"archer", &"mage", &"cleric", &"rogue", &"shaman"]
const ALL_ENEMIES: Array[StringName] = [&"goblin", &"skeleton", &"wolf", &"cultist"]

var _content: Content
var _rules: RulesConfig
var _signalled: Array[Dictionary] = []


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func before_each():
	_signalled = []


# --- Helpers --------------------------------------------------------------------------------

## Real rules except: every attack hits, no crit, no variance, initiative die 1 (order = SPD, heroes, id).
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


## Party heroes with unit ids 1..n in the given order.
func _party(hero_ids: Array) -> Array[UnitState]:
	var party: Array[UnitState] = []
	for i in hero_ids.size():
		party.append(UnitState.from_data(i + 1, _content.heroes.get_by_id(hero_ids[i]), Ids.SIDE_HERO))
	return party


func _setup_for(party: Array[UnitState], enemy_ids: Array, rules: RulesConfig, seed_value: int,
		arena: StringName = Ids.ARENA_OVERWORLD, blocked: Array[Vector2i] = []) -> CombatState.Setup:
	var config := CombatState.Setup.new()
	config.arena = arena
	config.heroes = party
	for id: StringName in enemy_ids:
		config.enemies.append(_content.enemies.get_by_id(id) as EnemyData)
	config.blocked_tiles = blocked
	config.rng = _rng(seed_value)
	config.rules = rules
	return config


## A set-up (not started) battle that records every signalled event in _signalled.
func _battle(hero_ids: Array, enemy_ids: Array, rules: RulesConfig = null, seed_value: int = 1,
		arena: StringName = Ids.ARENA_OVERWORLD, blocked: Array[Vector2i] = []) -> CombatState:
	var state := CombatState.new()
	var ok := state.setup(_setup_for(_party(hero_ids), enemy_ids, rules if rules != null else _fixed_rules(),
		seed_value, arena, blocked))
	assert_true(ok, "setup should succeed")
	state.event_added.connect(func(event: Dictionary) -> void: _signalled.append(event))
	return state


func _place(state: CombatState, unit_id: int, tile: Vector2i) -> void:
	state.units[unit_id].grid_pos = tile


## Applies WAIT for whoever is active until `unit_id` is active.
func _wait_until_turn_of(state: CombatState, unit_id: int) -> void:
	for i in 100:
		if state.active_unit_id == unit_id or state.is_over():
			break
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok, "wait should be legal")
	assert_eq(state.active_unit_id, unit_id, "unit %d should get a turn" % unit_id)


## Everything an action could change, in a form assert_eq compares by value.
func _snapshot(state: CombatState) -> Dictionary:
	var rows := {}
	for id: int in state.units:
		var unit := state.units[id]
		var effects := []
		for effect: StatusEffects.Effect in unit.statuses.get_effects():
			effects.append([effect.kind, effect.turns_left])
		var stats := []
		for stat: StringName in Ids.STATS:
			stats.append(unit.get_stat(stat))
		rows[id] = [unit.current_hp, unit.is_down, unit.grid_pos, stats, effects]
	return {
		"phase": state.phase, "round": state.round_number, "active": state.active_unit_id,
		"moved": state.active_has_moved, "log": var_to_str(state.event_log), "rng": state.rng.get_state(),
		"order": state.initiative.order.duplicate(), "remaining": state.initiative.remaining(state.units),
		"units": rows,
	}


## The action must fail with `error` and leave the state (and the signal) untouched.
func _expect_rejected(state: CombatState, action: CombatAction, error: StringName, why: String) -> void:
	var before := _snapshot(state)
	var signalled_before := _signalled.size()
	var result := state.apply_action(action)
	assert_false(result.ok, why + ": should be rejected")
	assert_eq(result.error, error, why + ": error")
	assert_eq(result.events.size(), 0, why + ": no events")
	assert_eq(_signalled.size(), signalled_before, why + ": nothing signalled")
	assert_eq(_snapshot(state), before, why + ": state unchanged")


func _types(events: Array[Dictionary]) -> Array[StringName]:
	var result: Array[StringName] = []
	for event: Dictionary in events:
		result.append(event["type"])
	return result


func _find(events: Array[Dictionary], type: StringName) -> Dictionary:
	for event: Dictionary in events:
		if event["type"] == type:
			return event
	return {}


## Simple driver for whole battles: attack the lowest-id target in range; otherwise step to the reachable
## tile closest to the nearest enemy (ties: lower cost, then y, then x) and attack if now possible; else wait.
## Uses only CombatState's queries, so every action it sends must be legal.
func _drive_turn(state: CombatState) -> void:
	var id := state.active_unit_id
	var targets := state.get_attack_targets(id)
	if targets.is_empty():
		var unit := state.units[id]
		var foes := state.get_units_on_side(Ids.SIDE_ENEMY if unit.side == Ids.SIDE_HERO else Ids.SIDE_HERO)
		var reachable := state.get_reachable_tiles(id)
		var best := Vector2i(-1, -1)
		var best_key := []
		for tile: Vector2i in reachable:
			var nearest := 1000
			for foe: UnitState in foes:
				nearest = mini(nearest, state.grid.distance(tile, foe.grid_pos))
			var key := [nearest, reachable[tile], tile.y, tile.x]
			if best_key.is_empty() or key < best_key:
				best_key = key
				best = tile
		if not best_key.is_empty():
			var current := 1000
			for foe: UnitState in foes:
				current = mini(current, state.grid.distance(unit.grid_pos, foe.grid_pos))
			if best_key[0] < current:
				assert_true(state.apply_action(CombatAction.move(id, best)).ok, "driver move should be legal")
		targets = state.get_attack_targets(id)
	var action := CombatAction.attack(id, targets[0]) if not targets.is_empty() else CombatAction.wait(id)
	var result := state.apply_action(action)
	assert_true(result.ok, "driver action %s should be legal (%s)" % [action.to_dict(), result.error])


# --- Setup ----------------------------------------------------------------------------------

func test_setup_builds_the_overworld_grid_and_places_both_sides():
	var state := _battle(ALL_HEROES, ALL_ENEMIES)
	assert_eq(state.phase, CombatState.Phase.SETUP)
	assert_eq(state.arena, Ids.ARENA_OVERWORLD)
	assert_eq(Vector2i(state.grid.width, state.grid.height), Vector2i(10, 8), "overworld grid from rules data")
	assert_eq(state.units.size(), 10)
	var expected_heroes: Array[Vector2i] = [Vector2i(0, 3), Vector2i(0, 4), Vector2i(0, 2), Vector2i(0, 5),
		Vector2i(0, 1), Vector2i(0, 6)]
	for i in 6:
		var hero := state.units[i + 1]
		assert_eq(hero.side, Ids.SIDE_HERO)
		assert_eq(hero.data.id, ALL_HEROES[i], "heroes keep their party ids")
		assert_eq(hero.grid_pos, expected_heroes[i], "hero %d tile" % (i + 1))
	var expected_enemies: Array[Vector2i] = [Vector2i(9, 3), Vector2i(9, 4), Vector2i(9, 2), Vector2i(9, 5)]
	for i in 4:
		var enemy := state.units[7 + i]
		assert_eq(enemy.side, Ids.SIDE_ENEMY, "enemy ids start above the highest hero id")
		assert_eq(enemy.data.id, ALL_ENEMIES[i])
		assert_eq(enemy.current_hp, enemy.data.stats.max_hp, "enemies start at full HP")
		assert_eq(enemy.grid_pos, expected_enemies[i], "enemy %d tile" % (7 + i))
	assert_eq(state.event_log.size(), 0, "no events before start")
	assert_eq(_signalled.size(), 0)
	assert_null(state.get_active_unit(), "nobody is active in SETUP")


func test_setup_uses_the_smaller_dungeon_grid_and_wraps_into_the_next_column():
	var state := _battle(ALL_HEROES, ALL_ENEMIES, null, 1, Ids.ARENA_DUNGEON)
	assert_eq(Vector2i(state.grid.width, state.grid.height), Vector2i(6, 5), "dungeon grid from rules data")
	# 5 rows: middle-out order is 2, 1, 3, 0, 4; the sixth hero goes to the next column.
	var expected: Array[Vector2i] = [Vector2i(0, 2), Vector2i(0, 1), Vector2i(0, 3), Vector2i(0, 0), Vector2i(0, 4),
		Vector2i(1, 2), Vector2i(5, 2), Vector2i(5, 1), Vector2i(5, 3), Vector2i(5, 0)]
	for i in 10:
		assert_eq(state.units[i + 1].grid_pos, expected[i], "unit %d tile" % (i + 1))


func test_setup_skips_blocked_tiles_when_placing():
	var blocked: Array[Vector2i] = [Vector2i(0, 3), Vector2i(9, 3)]
	var state := _battle([&"knight", &"archer"], [&"goblin"], null, 1, Ids.ARENA_OVERWORLD, blocked)
	assert_true(state.grid.is_blocked(Vector2i(0, 3)))
	assert_true(state.grid.is_blocked(Vector2i(9, 3)))
	assert_eq(state.units[1].grid_pos, Vector2i(0, 4))
	assert_eq(state.units[2].grid_pos, Vector2i(0, 2))
	assert_eq(state.units[3].grid_pos, Vector2i(9, 4))


func test_enemy_ids_start_above_the_highest_party_id():
	var party: Array[UnitState] = [
		UnitState.from_data(2, _content.heroes.get_by_id(&"knight"), Ids.SIDE_HERO),
		UnitState.from_data(5, _content.heroes.get_by_id(&"archer"), Ids.SIDE_HERO),
	]
	var state := CombatState.new()
	assert_true(state.setup(_setup_for(party, [&"goblin", &"wolf"], _fixed_rules(), 1)))
	assert_eq(state.units[6].data.id, &"goblin")
	assert_eq(state.units[7].data.id, &"wolf")
	assert_eq(state.get_units_on_side(Ids.SIDE_HERO).map(func(u: UnitState) -> int: return u.unit_id), [2, 5])


func test_battle_works_on_copies_of_the_party():
	var party := _party([&"knight"])
	party[0].take_damage(5)
	var state := CombatState.new()
	assert_true(state.setup(_setup_for(party, [&"goblin"], _fixed_rules(), 1)))
	var copy := state.units[1]
	assert_ne(copy, party[0], "CombatState holds its own UnitState")
	assert_eq(copy.current_hp, 35, "the copy starts with the party HP")
	copy.take_damage(10)
	copy.statuses.apply(copy, ATK_UP, Ids.STAT_ATK, 5, 1.0, 2)
	assert_eq(party[0].current_hp, 35, "party HP untouched by the battle")
	assert_eq(party[0].get_stat(Ids.STAT_ATK), 12, "party stats untouched by the battle")


func test_a_hero_already_down_stays_off_the_grid_and_never_acts():
	var party := _party([&"knight", &"archer"])
	party[0].take_damage(40)
	var state := CombatState.new()
	assert_true(state.setup(_setup_for(party, [&"goblin"], _fixed_rules(), 1)))
	state.event_added.connect(func(event: Dictionary) -> void: _signalled.append(event))
	assert_true(state.units[1].is_down)
	assert_eq(state.units[1].grid_pos, CombatState.OFF_GRID)
	assert_eq(state.units[2].grid_pos, Vector2i(0, 3), "the first living hero takes the first tile")
	state.start()
	for i in 6:
		state.apply_action(CombatAction.wait(state.active_unit_id))
	for event: Dictionary in _signalled:
		if event["type"] == CombatState.EVENT_TURN_STARTED:
			assert_ne(event["unit_id"], 1, "a down hero never gets a turn")
		if event["type"] == CombatState.EVENT_ROUND_STARTED:
			assert_false((event["order"] as Array).has(1), "a down hero is not in the order")


func test_setup_without_rng_fails_and_changes_nothing():
	var config := _setup_for(_party([&"knight"]), [&"goblin"], _fixed_rules(), 1)
	config.rng = null
	var state := CombatState.new()
	assert_false(state.setup(config))
	assert_push_error("rng is missing")
	assert_eq(state.units.size(), 0)
	assert_null(state.grid)


func test_setup_without_rules_fails():
	var config := _setup_for(_party([&"knight"]), [&"goblin"], _fixed_rules(), 1)
	config.rules = null
	assert_false(CombatState.new().setup(config))
	assert_push_error("rules are missing")


func test_setup_with_an_unknown_arena_fails():
	var config := _setup_for(_party([&"knight"]), [&"goblin"], _fixed_rules(), 1)
	config.arena = &"moon"
	assert_false(CombatState.new().setup(config))
	assert_push_error("unknown arena 'moon'")


func test_setup_without_enemies_fails():
	assert_false(CombatState.new().setup(_setup_for(_party([&"knight"]), [], _fixed_rules(), 1)))
	assert_push_error("no enemies")


func test_setup_without_a_living_hero_fails():
	var party := _party([&"knight"])
	party[0].take_damage(40)
	assert_false(CombatState.new().setup(_setup_for(party, [&"goblin"], _fixed_rules(), 1)))
	assert_push_error("no living hero")


func test_setup_with_duplicate_hero_ids_fails():
	var party := _party([&"knight", &"archer"])
	party[1].unit_id = 1
	assert_false(CombatState.new().setup(_setup_for(party, [&"goblin"], _fixed_rules(), 1)))
	assert_push_error("hero unit id 1 appears twice")


func test_setup_with_a_blocked_tile_off_the_grid_fails():
	var blocked: Array[Vector2i] = [Vector2i(10, 0)]
	var config := _setup_for(_party([&"knight"]), [&"goblin"], _fixed_rules(), 1, Ids.ARENA_OVERWORLD, blocked)
	assert_false(CombatState.new().setup(config))
	assert_push_error("blocked tile (10, 0) is outside the 10 x 8 grid")


func test_setup_with_no_room_fails():
	var blocked: Array[Vector2i] = []
	for y in 5:
		for x in 6:
			if Vector2i(x, y) != Vector2i(0, 0):
				blocked.append(Vector2i(x, y))
	var config := _setup_for(_party([&"knight"]), [&"goblin"], _fixed_rules(), 1, Ids.ARENA_DUNGEON, blocked)
	var state := CombatState.new()
	assert_false(state.setup(config))
	assert_push_error("has no room for 1 heroes and 1 enemies")
	assert_eq(state.units.size(), 0, "nothing kept from a failed setup")


func test_setup_twice_fails():
	var state := _battle([&"knight"], [&"goblin"])
	assert_false(state.setup(_setup_for(_party([&"archer"]), [&"wolf"], _fixed_rules(), 2)))
	assert_push_error("already set up")
	assert_eq(state.units[1].data.id, &"knight", "the first battle is kept")


func test_start_without_setup_fails():
	var result := CombatState.new().start()
	assert_false(result.ok)
	assert_eq(result.error, ActionResult.ERR_INVALID_ACTION)
	assert_push_error("call setup() first")


func test_actions_before_start_are_rejected():
	var state := _battle([&"knight"], [&"goblin"])
	_expect_rejected(state, CombatAction.wait(1), ActionResult.ERR_INVALID_ACTION, "wait in SETUP")
	_expect_rejected(state, CombatAction.move(1, Vector2i(1, 3)), ActionResult.ERR_INVALID_ACTION, "move in SETUP")


# --- Phases ---------------------------------------------------------------------------------

func test_phases_go_setup_round_start_unit_turn_round_end_and_round_start_again():
	# Fixed rules: Goblin (SPD 5) acts before Knight (SPD 3).
	var state := _battle([&"knight"], [&"goblin"])
	var seen: Array = []
	var record := func(event: Dictionary) -> void: seen.append([state.phase, event["type"]])
	state.event_added.connect(record)
	assert_eq(state.phase, CombatState.Phase.SETUP)
	state.start()
	state.apply_action(CombatAction.wait(2))
	state.apply_action(CombatAction.wait(1))
	var P := CombatState.Phase
	var expected: Array = [
		[P.SETUP, CombatState.EVENT_BATTLE_STARTED],
		[P.ROUND_START, CombatState.EVENT_ROUND_STARTED],
		[P.UNIT_TURN, CombatState.EVENT_TURN_STARTED],
		[P.UNIT_TURN, CombatState.EVENT_WAITED],
		[P.UNIT_TURN, CombatState.EVENT_TURN_ENDED],
		[P.UNIT_TURN, CombatState.EVENT_TURN_STARTED],
		[P.UNIT_TURN, CombatState.EVENT_WAITED],
		[P.UNIT_TURN, CombatState.EVENT_TURN_ENDED],
		[P.ROUND_END, CombatState.EVENT_ROUND_ENDED],
		[P.ROUND_START, CombatState.EVENT_ROUND_STARTED],
		[P.UNIT_TURN, CombatState.EVENT_TURN_STARTED],
	]
	state.event_added.disconnect(record) # the recorder holds `state`; drop the cycle
	assert_eq(seen, expected)
	assert_eq(state.phase, CombatState.Phase.UNIT_TURN, "waiting for the next unit's action")
	assert_eq(state.round_number, 2)
	assert_eq(state.active_unit_id, 2)


func test_start_returns_its_events_and_hands_the_first_turn_to_the_initiative_leader():
	var state := _battle([&"knight", &"archer"], [&"goblin", &"wolf"])
	var result := state.start()
	assert_true(result.ok)
	assert_eq(_types(result.events), [CombatState.EVENT_BATTLE_STARTED, CombatState.EVENT_ROUND_STARTED,
		CombatState.EVENT_TURN_STARTED])
	assert_eq(result.events[0]["arena"], Ids.ARENA_OVERWORLD)
	assert_eq(result.events[0]["unit_ids"], [1, 2, 3, 4])
	# SPD: Wolf 8 (id 4), Archer 6 (2), Goblin 5 (3), Knight 3 (1).
	assert_eq(result.events[1]["order"], [4, 2, 3, 1])
	assert_eq(result.events[1]["round"], 1)
	assert_eq(result.events[2]["unit_id"], 4)
	assert_eq(state.get_active_unit(), state.units[4])
	assert_false(state.start().ok, "start only once")


func test_each_unit_acts_exactly_once_per_round_in_initiative_order():
	# Real rules, seed 7: every round re-rolls d20 + SPD.
	var state := _battle(ALL_HEROES, ALL_ENEMIES, _rules, 7)
	state.start()
	var orders: Array = []
	for round_index in 3:
		var order: Array[int] = state.initiative.order.duplicate()
		orders.append(order)
		assert_eq(order.size(), 10, "every living unit is in round %d" % (round_index + 1))
		var turns: Array[int] = []
		for i in 10:
			turns.append(state.active_unit_id)
			var previous := state.active_unit_id
			assert_true(state.apply_action(CombatAction.wait(previous)).ok)
			if i < 9:
				_expect_rejected(state, CombatAction.wait(previous), ActionResult.ERR_NOT_ACTIVE_UNIT,
					"unit %d acting again in round %d" % [previous, round_index + 1])
		assert_eq(turns, order, "round %d: one turn each, in initiative order" % (round_index + 1))
	assert_eq(state.round_number, 4)
	assert_false(orders[0] == orders[1] and orders[1] == orders[2], "a new round re-rolls the order")


func test_a_unit_downed_before_its_turn_loses_it():
	# Fixed rules: Rogue (SPD 9) -> Wolf (8) -> Goblin (5). The Rogue downs the Goblin before it acts.
	var state := _battle([&"rogue"], [&"goblin", &"wolf"])
	_place(state, 1, Vector2i(4, 3))
	_place(state, 2, Vector2i(5, 3))
	state.units[2].take_damage(17) # 1 HP left
	state.start()
	assert_eq(state.initiative.order, [1, 3, 2])
	var result := state.apply_action(CombatAction.attack(1, 2))
	assert_true(result.ok)
	assert_true(state.units[2].is_down)
	assert_eq(state.active_unit_id, 3, "the Wolf is next")
	state.apply_action(CombatAction.wait(3))
	var turns: Array = []
	for event: Dictionary in state.event_log:
		if event["type"] == CombatState.EVENT_TURN_STARTED:
			turns.append(event["unit_id"])
	assert_eq(turns, [1, 3, 1], "round 1: Rogue, Wolf (Goblin skipped); round 2 starts with the Rogue")
	assert_eq(state.initiative.order, [1, 3], "round 2 has no turn for the down Goblin")


# --- Wait and defend ------------------------------------------------------------------------

func test_wait_ends_the_turn_and_changes_nothing_else():
	var state := _battle([&"knight"], [&"goblin"])
	state.start()
	var before := _snapshot(state)
	var result := state.apply_action(CombatAction.wait(2))
	assert_true(result.ok)
	assert_eq(_types(result.events), [CombatState.EVENT_WAITED, CombatState.EVENT_TURN_ENDED,
		CombatState.EVENT_TURN_STARTED])
	assert_eq(result.events[0]["unit_id"], 2)
	assert_eq(_snapshot(state)["units"], before["units"], "no unit changed")
	assert_eq(state.active_unit_id, 1)


func test_defend_raises_def_and_res_until_the_units_next_turn():
	# Fixed rules: Goblin acts first. Goblin ATK 8 vs Knight DEF 10: 8 - 5 = 3.
	# Defending Knight DEF 15: 8 - 7.5 = 0.5 -> round 1 (min 1). Knight RES 4 * 1.5 = 6.
	var state := _battle([&"knight"], [&"goblin"])
	_place(state, 1, Vector2i(4, 3))
	_place(state, 2, Vector2i(5, 3))
	state.start()
	state.apply_action(CombatAction.wait(2))
	var result := state.apply_action(CombatAction.defend(1))
	assert_true(result.ok)
	assert_eq(_types(result.events).slice(0, 3), [CombatState.EVENT_DEFENDED, CombatState.EVENT_STATUS_ADDED,
		CombatState.EVENT_TURN_ENDED])
	assert_eq(result.events[1], {"type": CombatState.EVENT_STATUS_ADDED, "unit_id": 1,
		"kind": StatusEffects.DEFEND, "turns": 0})
	var knight := state.units[1]
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15)
	assert_eq(knight.get_stat(Ids.STAT_RES), 6)
	# Round 2: the Goblin hits the defending Knight.
	result = state.apply_action(CombatAction.attack(2, 1))
	assert_eq(_find(result.events, CombatState.EVENT_DAMAGED)["amount"], 1, "defend cuts 3 damage to 1")
	assert_eq(knight.current_hp, 39)
	# The Knight's turn starts in the same call: Defend ends.
	var removed := _find(result.events, CombatState.EVENT_STATUS_REMOVED)
	assert_eq(removed, {"type": CombatState.EVENT_STATUS_REMOVED, "unit_id": 1, "kind": StatusEffects.DEFEND})
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10, "DEF back to normal on the Knight's next turn")
	state.apply_action(CombatAction.wait(1))
	state.apply_action(CombatAction.attack(2, 1))
	assert_eq(knight.current_hp, 36, "without Defend the same hit deals 3")


func test_a_buff_counts_down_on_the_owners_turns_and_reports_its_end():
	var state := _battle([&"knight"], [&"goblin"])
	var knight := state.units[1]
	knight.statuses.apply(knight, ATK_UP, Ids.STAT_ATK, 5, 1.0, 2)
	state.start()
	for round_index in 3:
		_wait_until_turn_of(state, 1)
		var expected_atk := 17 if round_index < 2 else 12
		assert_eq(knight.get_stat(Ids.STAT_ATK), expected_atk, "Knight ATK on turn %d" % (round_index + 1))
		state.apply_action(CombatAction.wait(1))
	var removals: Array = []
	for event: Dictionary in state.event_log:
		if event["type"] == CombatState.EVENT_STATUS_REMOVED:
			removals.append([event["unit_id"], event["kind"]])
	assert_eq(removals, [[1, ATK_UP]], "removed once, at the start of the Knight's third turn")


# --- Move -----------------------------------------------------------------------------------

func test_move_walks_the_path_and_keeps_the_turn_for_one_action():
	var state := _battle([&"knight"], [&"goblin"])
	state.start()
	state.apply_action(CombatAction.wait(2))
	assert_eq(state.get_reachable_tiles(1)[Vector2i(3, 3)], 3)
	var result := state.apply_action(CombatAction.move(1, Vector2i(3, 3)))
	assert_true(result.ok)
	assert_eq(result.events, [{"type": CombatState.EVENT_MOVED, "unit_id": 1,
		"path": [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3)]}])
	assert_eq(state.units[1].grid_pos, Vector2i(3, 3))
	assert_eq(state.get_unit_at(Vector2i(3, 3)), state.units[1])
	assert_null(state.get_unit_at(Vector2i(0, 3)))
	assert_eq(state.active_unit_id, 1, "a move does not end the turn")
	assert_eq(state.phase, CombatState.Phase.UNIT_TURN)
	assert_true(state.active_has_moved)
	assert_eq(state.get_reachable_tiles(1).size(), 0, "nothing reachable after moving")
	_expect_rejected(state, CombatAction.move(1, Vector2i(4, 3)), ActionResult.ERR_ALREADY_MOVED, "second move")
	assert_true(state.apply_action(CombatAction.wait(1)).ok, "one action after the move")
	assert_eq(state.active_unit_id, 2)


func test_illegal_moves_are_rejected_and_change_nothing():
	# Layout (fixed rules; order Archer 6, Goblin 5, Knight 3):
	#   (1,2) wall   (2,2) Knight   (3,2) Goblin
	#                (2,3) Archer
	var state := _battle([&"knight", &"archer"], [&"goblin"], null, 1, Ids.ARENA_OVERWORLD, [Vector2i(1, 2)])
	_place(state, 1, Vector2i(2, 2))
	_place(state, 2, Vector2i(2, 3))
	_place(state, 3, Vector2i(3, 2))
	state.start()
	_expect_rejected(state, CombatAction.move(1, Vector2i(2, 0)), ActionResult.ERR_NOT_ACTIVE_UNIT, "not its turn")
	_wait_until_turn_of(state, 1)
	var cases := {
		Vector2i(2, 2): "its own tile",
		Vector2i(3, 2): "the Goblin's tile",
		Vector2i(2, 3): "the Archer's tile",
		Vector2i(1, 2): "a wall",
		Vector2i(-1, 2): "off the grid",
		Vector2i(2, 8): "off the grid (bottom)",
		Vector2i(6, 2): "4 tiles away with MOV 3",
		Vector2i(4, 2): "behind the Goblin: the way round costs 4",
	}
	for tile: Vector2i in cases:
		_expect_rejected(state, CombatAction.move(1, tile), ActionResult.ERR_TILE_UNREACHABLE, cases[tile])
	_expect_rejected(state, CombatAction.move(2, Vector2i(2, 4)), ActionResult.ERR_NOT_ACTIVE_UNIT, "the Archer")
	_expect_rejected(state, CombatAction.move(42, Vector2i(2, 4)), ActionResult.ERR_UNKNOWN_UNIT, "unknown unit")
	assert_false(state.active_has_moved, "a rejected move does not use up the move")


func test_moving_through_an_ally_is_allowed_but_not_through_an_enemy():
	var state := _battle([&"knight", &"archer"], [&"goblin"], null, 1, Ids.ARENA_OVERWORLD, [Vector2i(1, 2)])
	_place(state, 1, Vector2i(2, 2))
	_place(state, 2, Vector2i(2, 3))
	_place(state, 3, Vector2i(3, 2))
	state.start()
	_wait_until_turn_of(state, 1)
	var reachable := state.get_reachable_tiles(1)
	assert_false(reachable.has(Vector2i(2, 3)), "cannot end on the Archer")
	assert_false(reachable.has(Vector2i(4, 2)), "cannot pass the Goblin")
	assert_eq(reachable.get(Vector2i(3, 3)), 2, "round the Goblin through the Archer")
	var result := state.apply_action(CombatAction.move(1, Vector2i(2, 4)))
	assert_true(result.ok)
	assert_eq(result.events[0]["path"], [Vector2i(2, 2), Vector2i(2, 3), Vector2i(2, 4)], "through the Archer's tile")
	assert_eq(state.units[2].grid_pos, Vector2i(2, 3), "the Archer did not move")


func test_move_path_preview_matches_the_path_the_move_walks():
	var state := _battle([&"knight", &"archer"], [&"goblin"], null, 1, Ids.ARENA_OVERWORLD, [Vector2i(1, 2)])
	_place(state, 1, Vector2i(2, 2))
	_place(state, 2, Vector2i(2, 3))
	_place(state, 3, Vector2i(3, 2))
	state.start()
	_wait_until_turn_of(state, 1)
	var before := _snapshot(state)
	var preview := state.get_move_path(1, Vector2i(3, 3))
	assert_eq(preview, [Vector2i(2, 2), Vector2i(2, 3), Vector2i(3, 3)], "round the Goblin through the Archer")
	assert_eq(_snapshot(state), before, "a preview changes nothing")
	assert_eq(state.get_move_path(1, Vector2i(2, 3)), [], "cannot end on the Archer")
	assert_eq(state.get_move_path(1, Vector2i(3, 2)), [], "cannot end on the Goblin")
	assert_eq(state.get_move_path(1, Vector2i(1, 2)), [], "wall")
	assert_eq(state.get_move_path(1, Vector2i(2, 2)), [], "own tile is not a move")
	assert_eq(state.get_move_path(1, Vector2i(9, 7)), [], "beyond MOV")
	assert_eq(state.get_move_path(99, Vector2i(3, 3)), [], "unknown unit")
	var result := state.apply_action(CombatAction.move(1, Vector2i(3, 3)))
	assert_eq(result.events[0]["path"], preview, "the move walks the previewed path")
	assert_eq(state.get_move_path(1, Vector2i(3, 4)), [], "nothing once the unit has moved")


# --- Attack ---------------------------------------------------------------------------------

func test_melee_attack_deals_the_formula_damage_and_ends_the_turn():
	# Knight ATK 12 vs Goblin DEF 4: 12 * 100 / 100 - 4 / 2 = 10. Goblin 18 -> 8.
	var state := _battle([&"knight"], [&"goblin"])
	_place(state, 1, Vector2i(4, 3))
	_place(state, 2, Vector2i(5, 3))
	state.start()
	state.apply_action(CombatAction.wait(2))
	assert_eq(state.get_attack_targets(1), [2])
	var result := state.apply_action(CombatAction.attack(1, 2))
	assert_true(result.ok)
	assert_eq(result.events.slice(0, 3), [
		{"type": CombatState.EVENT_ATTACKED, "unit_id": 1, "target_id": 2, "hit": true, "crit": false, "amount": 10},
		{"type": CombatState.EVENT_DAMAGED, "unit_id": 2, "amount": 10, "hp": 8},
		{"type": CombatState.EVENT_TURN_ENDED, "unit_id": 1},
	])
	assert_eq(state.units[2].current_hp, 8)
	assert_eq(state.active_unit_id, 2, "round 2: the Goblin again")


func test_move_then_attack_in_one_turn():
	var state := _battle([&"knight"], [&"goblin"])
	_place(state, 1, Vector2i(2, 3))
	_place(state, 2, Vector2i(5, 3))
	state.start()
	state.apply_action(CombatAction.wait(2))
	assert_eq(state.get_attack_targets(1), [], "out of reach before moving")
	assert_true(state.apply_action(CombatAction.move(1, Vector2i(4, 3))).ok)
	assert_eq(state.get_attack_targets(1), [2])
	assert_true(state.apply_action(CombatAction.attack(1, 2)).ok)
	assert_eq(state.units[2].current_hp, 8)


func test_ranged_attack_reaches_four_tiles_and_is_halved_when_adjacent():
	# Archer ATK 11 vs Goblin DEF 4: 11 - 2 = 9 at range; adjacent 9 * 0.5 = 4.5 -> round 5.
	var state := _battle([&"archer"], [&"goblin", &"wolf"])
	_place(state, 1, Vector2i(1, 3))
	_place(state, 2, Vector2i(5, 3)) # distance 4
	_place(state, 3, Vector2i(1, 4)) # adjacent Wolf
	state.start()
	_wait_until_turn_of(state, 1)
	assert_eq(state.get_attack_targets(1), [2, 3])
	assert_eq(_find(state.apply_action(CombatAction.attack(1, 2)).events, CombatState.EVENT_DAMAGED)["amount"], 9)
	_wait_until_turn_of(state, 1)
	# Wolf DEF 3: 11 - 1.5 = 9.5, adjacent * 0.5 = 4.75 -> 5.
	assert_eq(_find(state.apply_action(CombatAction.attack(1, 3)).events, CombatState.EVENT_DAMAGED)["amount"], 5)
	_place(state, 2, Vector2i(6, 3)) # distance 5
	_wait_until_turn_of(state, 1)
	_expect_rejected(state, CombatAction.attack(1, 2), ActionResult.ERR_OUT_OF_RANGE, "5 tiles with RNG 4")


func test_illegal_attacks_are_rejected_and_change_nothing():
	# Knight at (4,3); Archer (ally) adjacent; Goblin 2 tiles away; Wolf adjacent but already down.
	var state := _battle([&"knight", &"archer"], [&"goblin", &"wolf", &"skeleton"])
	_place(state, 1, Vector2i(4, 3))
	_place(state, 2, Vector2i(4, 4))
	_place(state, 3, Vector2i(6, 3))
	_place(state, 4, Vector2i(3, 3))
	state.units[4].take_damage(20)
	state.start()
	_wait_until_turn_of(state, 1)
	_expect_rejected(state, CombatAction.attack(1, 3), ActionResult.ERR_OUT_OF_RANGE, "Goblin 2 tiles away")
	_expect_rejected(state, CombatAction.attack(1, 2), ActionResult.ERR_INVALID_TARGET, "an ally")
	_expect_rejected(state, CombatAction.attack(1, 1), ActionResult.ERR_INVALID_TARGET, "itself")
	_expect_rejected(state, CombatAction.attack(1, 4), ActionResult.ERR_INVALID_TARGET, "a down Wolf")
	_expect_rejected(state, CombatAction.attack(1, 99), ActionResult.ERR_INVALID_TARGET, "an unknown unit")
	_expect_rejected(state, CombatAction.attack(2, 3), ActionResult.ERR_NOT_ACTIVE_UNIT, "the Archer out of turn")
	_expect_rejected(state, CombatAction.attack(4, 1), ActionResult.ERR_UNIT_DOWN, "a down unit")
	_expect_rejected(state, null, ActionResult.ERR_INVALID_ACTION, "no action")
	var odd := CombatAction.new()
	odd.type = &"dance"
	odd.unit_id = 1
	_expect_rejected(state, odd, ActionResult.ERR_INVALID_ACTION, "unknown action type")


func test_a_miss_deals_nothing_but_still_ends_the_turn():
	var rules := _fixed_rules()
	rules.hit_chance_melee = 0.0
	var state := _battle([&"knight"], [&"goblin"], rules)
	_place(state, 1, Vector2i(4, 3))
	_place(state, 2, Vector2i(5, 3))
	state.start()
	state.apply_action(CombatAction.wait(2))
	var result := state.apply_action(CombatAction.attack(1, 2))
	assert_true(result.ok)
	assert_eq(result.events[0], {"type": CombatState.EVENT_ATTACKED, "unit_id": 1, "target_id": 2,
		"hit": false, "crit": false, "amount": 0})
	assert_eq(_find(result.events, CombatState.EVENT_DAMAGED), {}, "no damaged event on a miss")
	assert_eq(state.units[2].current_hp, 18)
	assert_eq(state.active_unit_id, 2)


func test_attacks_with_real_rules_use_the_shared_rng_through_damage():
	# Real rules: for each seed, the attack must match Damage.roll_attack on an Rng in the same state.
	var hits := 0
	var misses := 0
	for seed_value in range(1, 41):
		var state := _battle([&"knight"], [&"goblin"], _rules, seed_value)
		_place(state, 1, Vector2i(4, 3))
		_place(state, 2, Vector2i(5, 3))
		state.start()
		_wait_until_turn_of(state, 1)
		var probe := _rng(seed_value)
		probe.set_state(state.rng.get_state())
		var expected := Damage.roll_attack(state.units[1], state.units[2], 100, Ids.DAMAGE_PHYSICAL, 1, probe, _rules)
		var hp_before := state.units[2].current_hp
		var attacked := _find(state.apply_action(CombatAction.attack(1, 2)).events, CombatState.EVENT_ATTACKED)
		assert_eq([attacked["hit"], attacked["crit"], attacked["amount"]],
			[expected.hit, expected.crit, expected.amount], "seed %d" % seed_value)
		assert_eq(hp_before - state.units[2].current_hp, expected.amount, "seed %d HP lost" % seed_value)
		if expected.hit:
			hits += 1
		else:
			misses += 1
	assert_gt(hits, 0, "some seeds hit")
	assert_gt(misses, 0, "some seeds miss (90% hit chance over 40 seeds)")


# --- Victory and defeat ---------------------------------------------------------------------

func test_downing_the_last_enemy_is_victory():
	var state := _battle([&"knight", &"archer"], [&"goblin"])
	var knight := state.units[1]
	knight.statuses.apply(knight, ATK_UP, Ids.STAT_ATK, 5, 1.0, 5)
	_place(state, 1, Vector2i(4, 3))
	_place(state, 3, Vector2i(5, 3))
	state.units[3].take_damage(13) # 5 HP left
	state.units[2].take_damage(8) # Archer 20 HP
	state.start()
	_wait_until_turn_of(state, 1)
	var result := state.apply_action(CombatAction.attack(1, 3))
	assert_true(result.ok)
	assert_eq(_types(result.events), [CombatState.EVENT_ATTACKED, CombatState.EVENT_DAMAGED,
		CombatState.EVENT_WENT_DOWN, CombatState.EVENT_TURN_ENDED, CombatState.EVENT_STATUS_REMOVED,
		CombatState.EVENT_BATTLE_ENDED])
	assert_eq(result.events[1]["amount"], 5, "only the HP the Goblin had is lost")
	assert_eq(result.events[1]["hp"], 0)
	assert_eq(result.events[4], {"type": CombatState.EVENT_STATUS_REMOVED, "unit_id": 1, "kind": ATK_UP},
		"buffs end with the battle")
	assert_eq(result.events[5], {"type": CombatState.EVENT_BATTLE_ENDED, "outcome": Ids.SIDE_HERO})
	assert_eq(state.phase, CombatState.Phase.VICTORY)
	assert_true(state.is_over())
	assert_null(state.get_active_unit())
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)
	assert_eq(state.get_reachable_tiles(1).size(), 0, "nothing moves after the battle")
	assert_eq(state.get_attack_targets(2).size(), 0)
	_expect_rejected(state, CombatAction.wait(2), ActionResult.ERR_BATTLE_OVER, "acting after victory")
	var summary := state.get_result()
	assert_eq(summary.outcome, Ids.SIDE_HERO)
	assert_eq(summary.hero_hp, {1: 40, 2: 20})
	assert_eq(summary.defeated_enemies.size(), 1)
	assert_eq(summary.defeated_enemies[0].id, &"goblin")
	assert_eq(summary.defeated_enemies[0].gold_reward, 5)
	assert_eq(summary.rounds, 1)


func test_downing_the_last_hero_is_defeat():
	# Goblin ATK 8 vs Knight DEF 10: 3 damage; the Knight has 2 HP.
	var state := _battle([&"knight"], [&"goblin", &"wolf"])
	_place(state, 1, Vector2i(4, 3))
	_place(state, 2, Vector2i(5, 3))
	state.units[1].take_damage(38)
	state.start()
	_wait_until_turn_of(state, 2)
	var result := state.apply_action(CombatAction.attack(2, 1))
	assert_eq(_types(result.events), [CombatState.EVENT_ATTACKED, CombatState.EVENT_DAMAGED,
		CombatState.EVENT_WENT_DOWN, CombatState.EVENT_TURN_ENDED, CombatState.EVENT_BATTLE_ENDED])
	assert_eq(result.events[4]["outcome"], Ids.SIDE_ENEMY)
	assert_eq(state.phase, CombatState.Phase.DEFEAT)
	var summary := state.get_result()
	assert_eq(summary.outcome, Ids.SIDE_ENEMY)
	assert_eq(summary.hero_hp, {1: 0})
	assert_eq(summary.defeated_enemies.size(), 0)


func test_get_result_before_the_end_is_an_error():
	var state := _battle([&"knight"], [&"goblin"])
	state.start()
	assert_null(state.get_result())
	assert_push_error("the battle is not over")


# --- Queries and events ---------------------------------------------------------------------

func test_queries_report_sides_and_tiles():
	var state := _battle([&"knight", &"archer"], [&"goblin", &"wolf"])
	state.units[3].take_damage(18)
	assert_eq(state.get_units_on_side(Ids.SIDE_HERO).map(func(u: UnitState) -> int: return u.unit_id), [1, 2])
	assert_eq(state.get_units_on_side(Ids.SIDE_ENEMY).map(func(u: UnitState) -> int: return u.unit_id), [4])
	assert_eq(state.get_units_on_side(Ids.SIDE_ENEMY, true).map(func(u: UnitState) -> int: return u.unit_id), [3, 4])
	assert_eq(state.get_unit_at(Vector2i(0, 4)), state.units[2])
	assert_null(state.get_unit_at(Vector2i(9, 3)), "a down unit is not returned")
	assert_null(state.get_unit_at(Vector2i(5, 5)))
	assert_eq(state.get_reachable_tiles(99).size(), 0, "unknown unit")
	assert_eq(state.get_reachable_tiles(3).size(), 0, "down unit")
	assert_eq(state.get_attack_targets(3).size(), 0, "down unit")


func test_same_seed_gives_the_same_log_and_the_signal_carries_all_of_it():
	var logs: Array[String] = []
	for attempt in 2:
		_signalled = []
		var state := _battle(ALL_HEROES, ALL_ENEMIES, _rules, 3)
		state.start()
		for i in 40:
			if state.is_over():
				break
			_drive_turn(state)
		assert_eq(_signalled, state.event_log, "the signal carried every logged event, in order")
		logs.append(var_to_str(state.event_log))
	assert_eq(logs[0], logs[1], "same seed, same log")


func test_action_results_carry_exactly_the_events_they_added():
	var state := _battle([&"knight", &"archer"], [&"goblin", &"wolf"], _rules, 5)
	var from_results: Array[Dictionary] = []
	from_results.append_array(state.start().events)
	var tester := Rng.new()
	tester.set_seed(99)
	for i in 60:
		if state.is_over():
			break
		var id := state.active_unit_id
		var action: CombatAction
		var targets := state.get_attack_targets(id)
		var reachable := state.get_reachable_tiles(id)
		if not targets.is_empty():
			action = CombatAction.attack(id, targets[0])
		elif not reachable.is_empty() and tester.chance(0.7):
			var tiles: Array = reachable.keys()
			tiles.sort()
			action = CombatAction.move(id, tiles[tester.roll(0, tiles.size() - 1)])
		else:
			action = CombatAction.wait(id) if tester.chance(0.5) else CombatAction.defend(id)
		var log_before := state.event_log.size()
		var result := state.apply_action(action)
		assert_true(result.ok, "%s should be legal" % action.to_dict())
		assert_eq(result.events, state.event_log.slice(log_before), "result events = what was logged")
		from_results.append_array(result.events)
	assert_eq(from_results, state.event_log, "results together = the whole log")
	assert_eq(_signalled, state.event_log)


# --- Whole battles --------------------------------------------------------------------------

func test_seeded_battles_end_with_one_turn_per_living_unit_each_round():
	# Real rules, 10 seeds, 6 heroes vs 4 enemies driven by _drive_turn.
	for seed_value in range(1, 11):
		_signalled = []
		var state := _battle(ALL_HEROES, ALL_ENEMIES, _rules, seed_value)
		state.start()
		var steps := 0
		while not state.is_over() and steps < 2000:
			_drive_turn(state)
			steps += 1
		assert_true(state.is_over(), "seed %d ends" % seed_value)
		assert_lt(state.round_number, 50, "seed %d ends within 50 rounds" % seed_value)
		# Replay the log: each round, every unit in round_started.order acts once unless it went down first.
		var down: Dictionary = {}
		var expected: Array = []
		var acted: Array = []
		for event: Dictionary in state.event_log:
			match event["type"]:
				CombatState.EVENT_ROUND_STARTED:
					expected = (event["order"] as Array).duplicate()
					acted = []
					for id: int in expected:
						assert_false(down.has(id), "seed %d: down unit %d in the order" % [seed_value, id])
				CombatState.EVENT_TURN_STARTED:
					assert_false(down.has(event["unit_id"]), "seed %d: down unit %d acts" % [seed_value, event["unit_id"]])
					assert_false(acted.has(event["unit_id"]), "seed %d: unit %d acts twice" % [seed_value, event["unit_id"]])
					acted.append(event["unit_id"])
				CombatState.EVENT_WENT_DOWN:
					down[event["unit_id"]] = true
				CombatState.EVENT_DAMAGED:
					assert_true(event["hp"] >= 0, "HP never negative")
				CombatState.EVENT_ROUND_ENDED:
					var should_act: Array = []
					for id: int in expected:
						if acted.has(id) or not down.has(id):
							should_act.append(id)
					assert_eq(acted, should_act, "seed %d round %d: one turn each, in order" % [seed_value, event["round"]])
		for unit: UnitState in state.units.values():
			assert_true(unit.current_hp >= 0)
			assert_eq(unit.is_down, unit.current_hp == 0)
		var result := state.get_result()
		var losers := Ids.SIDE_ENEMY if result.outcome == Ids.SIDE_HERO else Ids.SIDE_HERO
		assert_eq(state.get_units_on_side(losers).size(), 0, "seed %d: the losing side is all down" % seed_value)


func test_random_actions_never_change_state_when_rejected():
	# Real rules, 20 seeds: random requests (any unit, any tile, any target, any type, many illegal) mixed
	# with legal ones from _drive_turn. Every rejected request must leave the battle exactly as it was.
	var rejected := 0
	var accepted := 0
	var errors_seen := {}
	for seed_value in range(1, 21):
		_signalled = []
		var state := _battle([&"knight", &"archer", &"mage"], [&"goblin", &"cultist", &"wolf"], _rules, seed_value)
		state.start()
		var chooser := _rng(1000 + seed_value)
		for step in 300:
			if state.is_over():
				break
			if chooser.chance(0.3):
				_drive_turn(state)
				continue
			var action := CombatAction.new()
			action.type = [CombatAction.MOVE, CombatAction.ATTACK, CombatAction.DEFEND, CombatAction.WAIT, &"bogus"][chooser.roll(0, 4)]
			action.unit_id = chooser.roll(0, 7)
			action.tile = Vector2i(chooser.roll(-1, 10), chooser.roll(-1, 8))
			action.target_id = chooser.roll(0, 7)
			var before := _snapshot(state)
			var signalled_before := _signalled.size()
			var result := state.apply_action(action)
			if result.ok:
				accepted += 1
				assert_gt(result.events.size(), 0, "an accepted action adds events")
			else:
				rejected += 1
				errors_seen[result.error] = true
				assert_eq(_snapshot(state), before, "seed %d step %d: rejected %s changed state" % [seed_value, step, action.to_dict()])
				assert_eq(_signalled.size(), signalled_before, "rejected action signalled")
			for unit: UnitState in state.units.values():
				assert_true(unit.current_hp >= 0)
			var active := state.get_active_unit()
			if active != null:
				assert_false(active.is_down, "a down unit is never active")
	assert_gt(accepted, 0)
	assert_gt(rejected, 100)
	for error: StringName in [ActionResult.ERR_INVALID_ACTION, ActionResult.ERR_UNKNOWN_UNIT,
			ActionResult.ERR_NOT_ACTIVE_UNIT, ActionResult.ERR_TILE_UNREACHABLE, ActionResult.ERR_INVALID_TARGET,
			ActionResult.ERR_OUT_OF_RANGE]:
		assert_true(errors_seen.has(error), "the random requests hit %s" % error)
