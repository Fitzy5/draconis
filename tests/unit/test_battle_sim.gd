extends GutTest
# M2-T4: full simulated battle test. Acceptance:
#   - 6 heroes (also driven by the AI for the test) vs 6 enemies, 100 seeds;
#   - every battle ends in victory or defeat within 50 rounds;
#   - no unit acts while down;
#   - HP never negative;
#   - the total event log is reproducible per seed.
#
# Each battle uses the real data and rules (data/rules/default_rules.tres: hit, crit, variance and
# initiative all rolled). From the seed alone it picks: the order of the 6 heroes (so their unit ids and
# start tiles change), 6 enemies (repeats allowed) and a few walls in the middle columns (too few to cut the
# grid in two). Every unit, hero or enemy, plays by EnemyAI.choose_actions() with its own profile, and
# CombatState must accept every action the AI sends.
#
# A BattleWatcher listens to CombatState.event_added and checks every event as it happens, against the live
# state and against what the log said before it (see BattleWatcher). Before each turn the driver also tries to
# act with a downed unit, which must be refused without a change (no event, no dice roll).
# Reproducible: every seed is played twice from scratch; the two event logs must be identical, and different
# seeds must give different logs (so the seed really drives the battle).
# Test 1 is the acceptance run (overworld, 10x8). Test 2 repeats it in the cramped dungeon arena (6x5).
# The last tests check that the watcher itself catches each kind of broken battle, so a pass means something.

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


## Checks every event of one battle as CombatState emits it. Each problem is recorded with the index of the
## event in event_log, so a failing seed points at the exact moment. What it checks:
##   - acting while down: the unit of turn_started, moved, attacked, defended, waited, turn_ended and of a
##     Defend status_added must be alive right now (is_down false) and must never have had a went_down event;
##     an attack target must be alive and on the other side; a downed unit never takes damage again;
##   - HP: after every event, every unit has 0 <= HP <= max HP and is down exactly when HP is 0;
##     damaged events report the unit's real HP; went_down comes once per unit, at HP 0;
##   - turns: a round's order holds every living unit once and no downed one; each unit starts at most one
##     turn per round and only from that order; every unit still alive at round end has had its turn;
##     rounds count up by one; moves end where the unit stands, step tile by tile and fit its MOV;
##     no two living units share a tile;
##   - ending: battle_ended comes once, last, with the outcome of a side that still has living units
##     while the other has none.
class BattleWatcher:
	extends RefCounted

	const ACTOR_EVENTS: Array[StringName] = [CombatState.EVENT_TURN_STARTED, CombatState.EVENT_MOVED,
		CombatState.EVENT_ATTACKED, CombatState.EVENT_DEFENDED, CombatState.EVENT_WAITED, CombatState.EVENT_TURN_ENDED]

	var state: CombatState
	var problems := PackedStringArray()
	var down_ids: Dictionary[int, bool] = {} ## Units with a went_down event so far.
	var round_order: Array[int] = []
	var started_this_round: Dictionary[int, bool] = {}
	var last_round := 0
	var ended := false
	var turns_started := 0

	func _init(watched: CombatState) -> void:
		state = watched
		state.event_added.connect(check_event)

	func check_event(event: Dictionary) -> void:
		var where := "event %d %s" % [state.event_log.size() - 1, event]
		if ended:
			_problem(where, "an event came after battle_ended")
		var type: StringName = event["type"]
		if ACTOR_EVENTS.has(type):
			_check_actor(int(event["unit_id"]), where)
		match type:
			CombatState.EVENT_ROUND_STARTED:
				_check_round_start(event, where)
			CombatState.EVENT_TURN_STARTED:
				_check_turn_start(int(event["unit_id"]), where)
			CombatState.EVENT_MOVED:
				_check_move(event, where)
			CombatState.EVENT_ATTACKED:
				_check_attack(event, where)
			CombatState.EVENT_DAMAGED:
				_check_damage(event, where)
			CombatState.EVENT_WENT_DOWN:
				_check_went_down(int(event["unit_id"]), where)
			CombatState.EVENT_STATUS_ADDED:
				if event["kind"] == StatusEffects.DEFEND:
					_check_actor(int(event["unit_id"]), where)
			CombatState.EVENT_ROUND_ENDED:
				_check_round_end(event, where)
			CombatState.EVENT_BATTLE_ENDED:
				_check_battle_end(event, where)
		_check_every_unit(where)

	func _problem(where: String, what: String) -> void:
		problems.append("%s: %s" % [where, what])

	func _check_actor(unit_id: int, where: String) -> void:
		var unit: UnitState = state.units.get(unit_id)
		if unit == null:
			_problem(where, "unknown unit %d acts" % unit_id)
		elif unit.is_down or down_ids.has(unit_id):
			_problem(where, "unit %d acts while down" % unit_id)

	func _check_round_start(event: Dictionary, where: String) -> void:
		var round_number := int(event["round"])
		if round_number != last_round + 1:
			_problem(where, "round %d follows round %d" % [round_number, last_round])
		last_round = round_number
		round_order.assign(event["order"])
		started_this_round.clear()
		var living: Array[int] = []
		for unit: UnitState in state.units.values():
			if not unit.is_down:
				living.append(unit.unit_id)
		var sorted_order := round_order.duplicate()
		sorted_order.sort()
		living.sort()
		if sorted_order != living:
			_problem(where, "round order %s is not every living unit once (living: %s)" % [round_order, living])

	func _check_turn_start(unit_id: int, where: String) -> void:
		turns_started += 1
		if not round_order.has(unit_id):
			_problem(where, "unit %d starts a turn but is not in this round's order" % unit_id)
		if started_this_round.has(unit_id):
			_problem(where, "unit %d starts a second turn in round %d" % [unit_id, last_round])
		started_this_round[unit_id] = true
		if state.active_unit_id != unit_id or state.phase != CombatState.Phase.UNIT_TURN:
			_problem(where, "turn_started for %d but active is %d in phase %d" % [unit_id, state.active_unit_id, state.phase])

	func _check_move(event: Dictionary, where: String) -> void:
		var unit: UnitState = state.units.get(int(event["unit_id"]))
		if unit == null:
			return
		var path: Array = event["path"]
		if path.size() < 2 or path[-1] != unit.grid_pos:
			_problem(where, "move path %s does not end where unit %d stands (%s)" % [path, unit.unit_id, unit.grid_pos])
			return
		var spent := 0
		for i in range(1, path.size()):
			if state.grid.distance(path[i - 1], path[i]) != 1 or state.grid.is_blocked(path[i]):
				_problem(where, "move path %s jumps or crosses a wall" % [path])
				return
			spent += state.grid.get_cost(path[i])
		if spent > unit.get_stat(Ids.STAT_MOV):
			_problem(where, "move costs %d but unit %d has MOV %d" % [spent, unit.unit_id, unit.get_stat(Ids.STAT_MOV)])

	func _check_attack(event: Dictionary, where: String) -> void:
		var attacker: UnitState = state.units.get(int(event["unit_id"]))
		var target: UnitState = state.units.get(int(event["target_id"]))
		if attacker == null or target == null:
			_problem(where, "attack names an unknown unit")
			return
		if target.is_down or down_ids.has(target.unit_id):
			_problem(where, "unit %d attacks unit %d, which is down" % [attacker.unit_id, target.unit_id])
		if target.side == attacker.side:
			_problem(where, "unit %d attacks its own side" % attacker.unit_id)
		if int(event["amount"]) < 0 or (not event["hit"] and int(event["amount"]) != 0):
			_problem(where, "attack amount %d with hit %s" % [event["amount"], event["hit"]])

	func _check_damage(event: Dictionary, where: String) -> void:
		var unit_id := int(event["unit_id"])
		var unit: UnitState = state.units.get(unit_id)
		if unit == null:
			_problem(where, "unknown unit %d damaged" % unit_id)
			return
		if down_ids.has(unit_id):
			_problem(where, "unit %d takes damage after going down" % unit_id)
		if int(event["amount"]) < 1:
			_problem(where, "a hit takes %d HP" % event["amount"])
		if int(event["hp"]) < 0 or int(event["hp"]) != unit.current_hp:
			_problem(where, "damaged reports HP %d, unit %d has %d" % [event["hp"], unit_id, unit.current_hp])

	func _check_went_down(unit_id: int, where: String) -> void:
		var unit: UnitState = state.units.get(unit_id)
		if unit == null or not unit.is_down or unit.current_hp != 0:
			_problem(where, "went_down for unit %d which is not at 0 HP and down" % unit_id)
		if down_ids.has(unit_id):
			_problem(where, "unit %d goes down twice" % unit_id)
		down_ids[unit_id] = true

	func _check_round_end(event: Dictionary, where: String) -> void:
		if int(event["round"]) != last_round:
			_problem(where, "round_ended %d during round %d" % [event["round"], last_round])
		for unit_id: int in round_order:
			if not state.units[unit_id].is_down and not started_this_round.has(unit_id):
				_problem(where, "unit %d is alive at round end but had no turn" % unit_id)

	func _check_battle_end(event: Dictionary, where: String) -> void:
		ended = true
		var winner: StringName = event["outcome"]
		var loser := Ids.SIDE_ENEMY if winner == Ids.SIDE_HERO else Ids.SIDE_HERO
		if not Ids.SIDES.has(winner):
			_problem(where, "unknown outcome '%s'" % winner)
			return
		if state.get_units_on_side(winner).is_empty() or not state.get_units_on_side(loser).is_empty():
			_problem(where, "outcome %s but %d winners and %d losers stand"
				% [winner, state.get_units_on_side(winner).size(), state.get_units_on_side(loser).size()])
		var expected_phase := CombatState.Phase.VICTORY if winner == Ids.SIDE_HERO else CombatState.Phase.DEFEAT
		if state.phase != expected_phase:
			_problem(where, "outcome %s but phase %d" % [winner, state.phase])

	func _check_every_unit(where: String) -> void:
		var tiles: Dictionary[Vector2i, int] = {}
		for unit: UnitState in state.units.values():
			if unit.current_hp < 0:
				_problem(where, "unit %d has negative HP %d" % [unit.unit_id, unit.current_hp])
			if unit.current_hp > unit.get_max_hp():
				_problem(where, "unit %d has HP %d above max %d" % [unit.unit_id, unit.current_hp, unit.get_max_hp()])
			if unit.is_down != (unit.current_hp <= 0):
				_problem(where, "unit %d has HP %d but is_down %s" % [unit.unit_id, unit.current_hp, unit.is_down])
			if unit.is_down:
				continue
			if tiles.has(unit.grid_pos):
				_problem(where, "units %d and %d share tile %s" % [tiles[unit.grid_pos], unit.unit_id, unit.grid_pos])
			tiles[unit.grid_pos] = unit.unit_id


## Everything one battle left behind.
class SimRun:
	extends RefCounted
	var state: CombatState
	var watcher: BattleWatcher
	var problems := PackedStringArray() ## The watcher's and the driver's.
	var actions_sent := 0
	var down_probes := 0
	var log_text := "" ## var_to_str of the whole event log, for comparing runs.


# --- Helpers --------------------------------------------------------------------------------

func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


## The Setup for a seed: everything about the battle comes from the seed. The lineup is chosen with its own
## Rng (seeded from the seed), so the battle's Rng starts at the seed itself.
func _setup_for_seed(seed_value: int, arena: StringName) -> CombatState.Setup:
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
	# Walls only in the columns no one starts in, and fewer than a column's height, so the sides always meet.
	var wall_columns := Vector2i(2, size.x - 3)
	var walls: Array[Vector2i] = []
	for i in chooser.roll(0, mini(4, size.y - 1)):
		var wall := Vector2i(chooser.roll(wall_columns.x, wall_columns.y), chooser.roll(0, size.y - 1))
		if not walls.has(wall):
			walls.append(wall)
	config.blocked_tiles = walls
	config.rng = _rng(seed_value)
	config.rules = _rules
	return config


## Plays one whole battle with the AI on both sides. Stops at victory/defeat or once round MAX_ROUNDS + 1
## has begun. Never asserts by itself: everything wrong goes into the returned SimRun.problems.
func _play(seed_value: int, arena: StringName) -> SimRun:
	var run := SimRun.new()
	var config := _setup_for_seed(seed_value, arena)
	run.state = CombatState.new()
	if not run.state.setup(config):
		run.problems.append("setup failed")
		return run
	run.watcher = BattleWatcher.new(run.state)
	var state := run.state
	if not state.start().ok:
		run.problems.append("start failed")
		return run
	var turn_limit := (MAX_ROUNDS + 1) * TEAM_SIZE * 2
	var turns := 0
	while not state.is_over() and state.round_number <= MAX_ROUNDS and turns < turn_limit:
		turns += 1
		var unit := state.get_active_unit()
		var label := "round %d turn of unit %d" % [state.round_number, state.active_unit_id]
		if unit == null:
			run.problems.append("%s: no active unit while the battle runs" % label)
			break
		_probe_downed_units(run, label)
		var turns_before := run.watcher.turns_started
		var actions := EnemyAI.choose_actions(state, unit.unit_id)
		if actions.is_empty() or not actions[-1].ends_turn():
			run.problems.append("%s: the AI gave no turn-ending action %s" % [label, actions.map(func(a): return a.to_dict())])
			break
		var rejected := false
		for action: CombatAction in actions:
			var result := state.apply_action(action)
			run.actions_sent += 1
			if not result.ok:
				run.problems.append("%s: %s rejected with %s" % [label, action.to_dict(), result.error])
				rejected = true
				break
		if rejected:
			break
		# A finished turn hands over to the next turn (which may be this unit's again, in the next round).
		if run.watcher.turns_started == turns_before and not state.is_over():
			run.problems.append("%s: the turn did not end" % label)
			break
	run.problems.append_array(run.watcher.problems)
	run.log_text = var_to_str(state.event_log)
	return run


## A downed unit trying to act must be refused with ERR_UNIT_DOWN and change nothing: no event, no roll.
## Tries WAIT and an attack on the nearest living foe for the lowest-id downed unit.
func _probe_downed_units(run: SimRun, label: String) -> void:
	var state := run.state
	var downed: UnitState = null
	for unit: UnitState in state.get_units_on_side(Ids.SIDE_HERO, true) + state.get_units_on_side(Ids.SIDE_ENEMY, true):
		if unit.is_down and (downed == null or unit.unit_id < downed.unit_id):
			downed = unit
	if downed == null:
		return
	var foe_side := Ids.SIDE_ENEMY if downed.is_hero() else Ids.SIDE_HERO
	var foe: UnitState = state.get_units_on_side(foe_side)[0]
	for action: CombatAction in [CombatAction.wait(downed.unit_id), CombatAction.attack(downed.unit_id, foe.unit_id),
			CombatAction.move(downed.unit_id, downed.grid_pos + Vector2i(1, 0))]:
		var log_size := state.event_log.size()
		var rng_state := state.rng.get_state()
		var result := state.apply_action(action)
		run.down_probes += 1
		if result.ok or result.error != ActionResult.ERR_UNIT_DOWN:
			run.problems.append("%s: downed unit %d was allowed %s (error '%s')" % [label, downed.unit_id, action.to_dict(), result.error])
		if state.event_log.size() != log_size or state.rng.get_state() != rng_state:
			run.problems.append("%s: refused %s still changed the log or rolled dice" % [label, action.to_dict()])


## Index of the first event where two logs differ, or -1.
func _first_difference(a: Array[Dictionary], b: Array[Dictionary]) -> int:
	for i in mini(a.size(), b.size()):
		if var_to_str(a[i]) != var_to_str(b[i]):
			return i
	return -1 if a.size() == b.size() else mini(a.size(), b.size())


## The acceptance run for one arena: SEEDS seeds, each played twice and checked. Prints a summary line.
func _run_all_seeds(arena: StringName) -> void:
	var victories := 0
	var defeats := 0
	var max_round := 0
	var total_rounds := 0
	var total_turns := 0
	var total_actions := 0
	var total_probes := 0
	var total_attacks := 0
	var total_downs := 0
	var failed_seeds := 0
	var logs_seen: Dictionary[String, int] = {}
	for seed_value in range(1, SEEDS + 1):
		var first := _play(seed_value, arena)
		var second := _play(seed_value, arena)
		var label := "%s seed %d" % [arena, seed_value]
		var state := first.state

		# Ends in victory or defeat within MAX_ROUNDS.
		var ended_in_time := state.is_over() and state.round_number <= MAX_ROUNDS
		assert_true(ended_in_time, "%s ends in victory or defeat within %d rounds (phase %d, round %d)"
			% [label, MAX_ROUNDS, state.phase, state.round_number])
		var log_ok: bool = not state.event_log.is_empty() \
			and state.event_log[0]["type"] == CombatState.EVENT_BATTLE_STARTED \
			and state.event_log[-1]["type"] == CombatState.EVENT_BATTLE_ENDED
		assert_true(log_ok, "%s: the log runs from battle_started to battle_ended" % label)

		# Acting while down, HP and turn order (the watcher), and every AI action accepted (the driver).
		assert_eq(first.problems.size(), 0, "%s: no problems, first %s" % [label, first.problems.slice(0, 5)])
		assert_eq(second.problems.size(), 0, "%s: no problems on the replay, first %s" % [label, second.problems.slice(0, 5)])

		# Reproducible: the replay's log is identical, event for event.
		var difference := _first_difference(first.state.event_log, second.state.event_log)
		assert_eq(difference, -1, "%s: the replay's log matches (first difference at event %d of %d / %d)"
			% [label, difference, first.state.event_log.size(), second.state.event_log.size()])
		assert_true(first.log_text == second.log_text, "%s: the whole log is reproducible (as text)" % label)
		if logs_seen.has(first.log_text):
			fail_test("%s: same log as seed %d" % [label, logs_seen[first.log_text]])
		logs_seen[first.log_text] = seed_value

		if not ended_in_time or not first.problems.is_empty() or difference != -1:
			failed_seeds += 1
			if failed_seeds >= 5:
				fail_test("stopping after 5 failing seeds")
				return
			continue
		# The result agrees with the log.
		var result := state.get_result()
		var enemies_down := state.get_units_on_side(Ids.SIDE_ENEMY, true).filter(func(u: UnitState) -> bool: return u.is_down).size()
		assert_eq(result.defeated_enemies.size(), enemies_down, "%s: result lists every downed enemy" % label)
		assert_eq(result.rounds, state.round_number, "%s: result rounds" % label)
		if result.outcome == Ids.SIDE_HERO:
			victories += 1
		else:
			defeats += 1
		max_round = maxi(max_round, state.round_number)
		total_rounds += state.round_number
		total_turns += first.watcher.turns_started
		total_actions += first.actions_sent
		total_probes += first.down_probes
		total_downs += first.watcher.down_ids.size()
		for event: Dictionary in state.event_log:
			if event["type"] == CombatState.EVENT_ATTACKED:
				total_attacks += 1

	assert_eq(victories + defeats, SEEDS, "every one of the %d battles finished with a result" % SEEDS)
	assert_eq(logs_seen.size(), SEEDS, "each seed gives its own log")
	# Not acceptance numbers, only proof the battles were real fights: units attacked and went down,
	# and the downed-unit probe really ran.
	assert_gt(total_attacks, SEEDS * 20, "plenty of attacks")
	assert_true(total_downs >= SEEDS * TEAM_SIZE, "at least one full side went down per battle (%d)" % total_downs)
	assert_gt(total_probes, SEEDS * 10, "downed units were tried many times")
	gut.p("%s, %d seeds x 2 runs: %d victories, %d defeats, rounds avg %.1f max %d; %d turns, %d actions, %d attacks, %d units down, %d downed-unit probes refused"
		% [arena, SEEDS, victories, defeats, float(total_rounds) / SEEDS, max_round, total_turns, total_actions,
		total_attacks, total_downs, total_probes])


# --- Acceptance -----------------------------------------------------------------------------

func test_100_seeded_6v6_ai_battles_on_the_overworld_end_cleanly_and_reproducibly():
	_run_all_seeds(Ids.ARENA_OVERWORLD)


func test_100_seeded_6v6_ai_battles_in_a_dungeon_end_cleanly_and_reproducibly():
	_run_all_seeds(Ids.ARENA_DUNGEON)


func test_a_seed_sets_up_the_same_lineup_and_the_party_is_never_changed():
	var a := _setup_for_seed(7, Ids.ARENA_OVERWORLD)
	var b := _setup_for_seed(7, Ids.ARENA_OVERWORLD)
	assert_eq(a.heroes.size(), TEAM_SIZE)
	assert_eq(a.enemies.size(), TEAM_SIZE)
	for i in TEAM_SIZE:
		assert_eq(a.heroes[i].data.id, b.heroes[i].data.id, "hero %d" % i)
		assert_eq(a.enemies[i].id, b.enemies[i].id, "enemy %d" % i)
	assert_eq(a.blocked_tiles, b.blocked_tiles)
	# Playing the battle works on copies: the Setup's heroes keep full HP.
	var state := CombatState.new()
	assert_true(state.setup(a))
	var watcher := BattleWatcher.new(state)
	assert_true(state.start().ok)
	var turns := 0
	while not state.is_over() and state.round_number <= MAX_ROUNDS and turns < 1000:
		turns += 1
		for action: CombatAction in EnemyAI.choose_actions(state, state.active_unit_id):
			assert_true(state.apply_action(action).ok)
	assert_true(state.is_over())
	assert_eq(watcher.problems.size(), 0, str(watcher.problems))
	for hero: UnitState in a.heroes:
		assert_eq(hero.current_hp, hero.data.stats.max_hp, "party hero %d untouched" % hero.unit_id)
		assert_false(hero.is_down)


# --- The watcher catches broken battles -----------------------------------------------------
# Each test breaks a started battle by hand in one way and feeds the watcher the event that would expose it.

## Seed 1's lineup on an open overworld grid (no walls), set up but not started.
func _open_battle() -> CombatState:
	var config := _setup_for_seed(1, Ids.ARENA_OVERWORLD)
	config.blocked_tiles = []
	var state := CombatState.new()
	assert_true(state.setup(config))
	return state


func _has_problem(watcher: BattleWatcher, text: String) -> bool:
	for problem: String in watcher.problems:
		if problem.contains(text):
			return true
	return false


func test_watcher_reports_a_clean_start_as_clean():
	var state := _open_battle()
	var watcher := BattleWatcher.new(state)
	assert_true(state.start().ok)
	assert_eq(watcher.problems.size(), 0, str(watcher.problems))
	assert_eq(watcher.turns_started, 1)


func test_watcher_catches_a_downed_unit_acting():
	var state := _open_battle()
	var watcher := BattleWatcher.new(state)
	assert_true(state.start().ok)
	var unit := state.get_active_unit()
	unit.take_damage(unit.current_hp)
	watcher.check_event({"type": CombatState.EVENT_WAITED, "unit_id": unit.unit_id})
	assert_true(_has_problem(watcher, "acts while down"), str(watcher.problems))


func test_watcher_catches_a_unit_acting_after_its_went_down_event():
	# Even if the down flag were wrongly cleared, the log already said it went down.
	var state := _open_battle()
	var watcher := BattleWatcher.new(state)
	assert_true(state.start().ok)
	var unit := state.get_active_unit()
	watcher.down_ids[unit.unit_id] = true
	watcher.check_event({"type": CombatState.EVENT_MOVED, "unit_id": unit.unit_id, "path": [unit.grid_pos, unit.grid_pos]})
	assert_true(_has_problem(watcher, "acts while down"), str(watcher.problems))


func test_watcher_catches_negative_hp():
	var state := _open_battle()
	var watcher := BattleWatcher.new(state)
	assert_true(state.start().ok)
	var unit := state.get_active_unit()
	unit.current_hp = -3
	unit.is_down = true
	watcher.check_event({"type": CombatState.EVENT_WAITED, "unit_id": state.get_units_on_side(Ids.SIDE_HERO)[0].unit_id})
	assert_true(_has_problem(watcher, "negative HP -3"), str(watcher.problems))


func test_watcher_catches_an_attack_on_a_downed_unit_and_damage_after_going_down():
	var state := _open_battle()
	var watcher := BattleWatcher.new(state)
	assert_true(state.start().ok)
	var attacker := state.get_active_unit()
	var foe_side := Ids.SIDE_ENEMY if attacker.is_hero() else Ids.SIDE_HERO
	var target := state.get_units_on_side(foe_side)[0]
	target.take_damage(target.current_hp)
	watcher.check_event({"type": CombatState.EVENT_WENT_DOWN, "unit_id": target.unit_id})
	watcher.check_event({"type": CombatState.EVENT_ATTACKED, "unit_id": attacker.unit_id, "target_id": target.unit_id,
		"hit": true, "crit": false, "amount": 4})
	watcher.check_event({"type": CombatState.EVENT_DAMAGED, "unit_id": target.unit_id, "amount": 4, "hp": 0})
	assert_true(_has_problem(watcher, "which is down"), str(watcher.problems))
	assert_true(_has_problem(watcher, "takes damage after going down"), str(watcher.problems))


func test_watcher_catches_a_second_turn_in_one_round_and_a_skipped_turn():
	var state := _open_battle()
	var watcher := BattleWatcher.new(state)
	assert_true(state.start().ok)
	var first_id := state.active_unit_id
	watcher.check_event({"type": CombatState.EVENT_TURN_STARTED, "unit_id": first_id})
	assert_true(_has_problem(watcher, "starts a second turn"), str(watcher.problems))
	watcher.check_event({"type": CombatState.EVENT_ROUND_ENDED, "round": 1})
	assert_true(_has_problem(watcher, "had no turn"), "the other living units never had their turn")


func test_watcher_catches_a_round_order_missing_a_living_unit_and_events_after_the_end():
	var state := _open_battle()
	var watcher := BattleWatcher.new(state)
	assert_true(state.start().ok)
	var order: Array[int] = state.initiative.order.duplicate()
	order.pop_back()
	watcher.check_event({"type": CombatState.EVENT_ROUND_STARTED, "round": 2, "order": order})
	assert_true(_has_problem(watcher, "is not every living unit once"), str(watcher.problems))
	watcher.check_event({"type": CombatState.EVENT_BATTLE_ENDED, "outcome": Ids.SIDE_HERO})
	assert_true(_has_problem(watcher, "outcome hero but"), "both sides still stand")
	watcher.check_event({"type": CombatState.EVENT_ROUND_ENDED, "round": 2})
	assert_true(_has_problem(watcher, "after battle_ended"), str(watcher.problems))


func test_watcher_catches_a_move_longer_than_mov_and_two_units_on_one_tile():
	var state := _open_battle()
	var watcher := BattleWatcher.new(state)
	assert_true(state.start().ok)
	var unit := state.get_active_unit()
	var start := unit.grid_pos
	var direction := Vector2i(1, 0) if unit.is_hero() else Vector2i(-1, 0)
	var path: Array[Vector2i] = [start]
	for i in unit.get_stat(Ids.STAT_MOV) + 1:
		path.append(start + direction * (i + 1))
	unit.grid_pos = path[-1]
	watcher.check_event({"type": CombatState.EVENT_MOVED, "unit_id": unit.unit_id, "path": path})
	assert_true(_has_problem(watcher, "but unit %d has MOV" % unit.unit_id), str(watcher.problems))
	var ally: UnitState = null
	for other: UnitState in state.get_units_on_side(unit.side):
		if other != unit:
			ally = other
			break
	ally.grid_pos = unit.grid_pos
	watcher.check_event({"type": CombatState.EVENT_WAITED, "unit_id": unit.unit_id})
	assert_true(_has_problem(watcher, "share tile"), str(watcher.problems))
