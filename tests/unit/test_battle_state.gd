extends GutTest
# M10-T3: the v2 battle (src/core/battle_state.gd) and the commander (src/core/commander_state.gd). Acceptance:
#   - setup takes army stacks + champions + the commander and a deployment inside the left 3 columns;
#   - a champion takes one slot; too many units, tiles outside the zone, overlaps and huge units in dungeons are refused;
#   - turns come from the timeline; commander down = cards locked; the result has stack counts and commander HP.
#
# Tests with exact numbers use made-up types (_type) with attack 3
# and no resistance: damage = count * attack. The rest uses the real roster.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const OVERWORLD := Ids.ARENA_OVERWORLD
const DUNGEON := Ids.ARENA_DUNGEON
const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY

var _content: Content
var _rules: RulesConfig ## The real rules.


func before_all():
	_content = Content.load_default()
	_rules = _content.rules.duplicate()
	_rules.starter_cards = _content.cards.get_ids() # these tests play every card without learning its tree


# --- Helpers --------------------------------------------------------------------------------

func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


func _unit(id: StringName) -> UnitTypeData:
	return _content.units.get_by_id(id) as UnitTypeData


func _stack(id: StringName, count: int = 1, side: StringName = HERO) -> StackState:
	return StackState.from_type(-1, _unit(id), side, count)


## A made-up creature: HP 10, ATK 5, DEF 5, damage 3, INI 10, MOV 4, melee, size 1, plus `fields`.
func _type(id: StringName, fields: Dictionary = {}) -> UnitTypeData:
	var type := UnitTypeData.new()
	type.id = id
	type.display_name = String(id)
	var all := {"hp": 10, "atk": 3, "ini": 10, "mov": 4, "gold_cost": 1}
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


func _commander() -> CommanderState:
	return CommanderState.create(_unit(&"commander"), _rules)


func _config(placements: Array, enemies: Array, arena: StringName = OVERWORLD, seed_value: int = 1) -> BattleState.Setup:
	var config := BattleState.Setup.new()
	config.arena = arena
	config.commander = _commander()
	config.placements.assign(placements)
	config.enemies.assign(enemies)
	config.rng = _rng(seed_value)
	config.rules = _rules
	return config


func _goblins() -> Array:
	return [_stack(&"goblin", 10, ENEMY)]


## Sets up and starts a battle that must be legal.
func _started(config: BattleState.Setup) -> BattleState:
	var battle := BattleState.new()
	assert_eq(BattleState.check_setup(config), "")
	assert_true(battle.setup(config), "sets up")
	assert_true(battle.start().ok, "starts")
	return battle


## Everybody WAITs until it is this unit's turn.
func _run_to(battle: BattleState, unit_id: int) -> void:
	for i in 500:
		if battle.active_unit_id == unit_id:
			return
		battle.apply_action(CombatAction.wait(battle.active_unit_id))
	fail_test("unit %d never got a turn" % unit_id)


## Takes a unit that is not active out of the battle, as an attack would.
func _kill(battle: BattleState, unit_id: int) -> void:
	battle.stacks[unit_id].take_damage(100000)
	battle.timeline.remove_unit(unit_id)


func _of_type(events: Array[Dictionary], type: StringName) -> Array[Dictionary]:
	return events.filter(func(event: Dictionary) -> bool: return event["type"] == type)


## Everything that an illegal request must leave alone.
func _snapshot(battle: BattleState) -> String:
	var parts: Array = [battle.active_unit_id, battle.active_has_moved, battle.is_battle_over, battle.outcome,
		battle.event_log.size(), battle.rng.get_state(), battle.timeline.now]
	for id: int in battle.stacks:
		var stack := battle.stacks[id]
		parts.append([id, stack.count, stack.top_hp, stack.anchor, stack.has_retaliated,
			stack.get_stat(Ids.STAT_RESIST), battle.timeline.get_next_at(id) if battle.timeline.has_unit(id) else -1.0])
	return str(parts)


func _refused(config: BattleState.Setup, fragment: String) -> void:
	var problem := BattleState.check_setup(config)
	assert_string_contains(problem, fragment)
	var battle := BattleState.new()
	var rng_state := config.rng.get_state() if config != null and config.rng != null else 0
	assert_false(battle.setup(config), "refused: %s" % fragment)
	assert_push_error(fragment)
	assert_true(battle.stacks.is_empty(), "nothing was built")
	if config != null and config.rng != null:
		assert_eq(config.rng.get_state(), rng_state, "no roll")


# --- Commander ------------------------------------------------------------------------------

func test_new_commander_has_the_starting_numbers():
	var commander := _commander()
	assert_eq([commander.level, commander.xp, commander.spell_power, commander.knowledge], [1, 0, 2, 2])
	assert_eq(commander.current_hp, 250)
	assert_eq(commander.get_max_hp(_rules), 250)


func test_mana_is_10_plus_half_of_knowledge_rounded_down():
	var commander := _commander()
	for pair: Array in [[0, 10], [1, 10], [2, 11], [3, 11], [5, 12], [8, 14]]:
		commander.knowledge = pair[0]
		assert_eq(commander.get_max_mana(_rules), pair[1], "KN %d" % pair[0])


func test_higher_level_commander_fights_with_the_higher_maximum():
	var commander := _commander()
	commander.level = 3
	assert_eq(commander.get_max_hp(_rules), 330, "250 + 2 * 40")
	commander.current_hp = 330
	var stack := commander.make_battle_stack(1, _rules)
	assert_eq(stack.get_total_hp(), 330)
	stack.take_damage(1)
	assert_eq([stack.count, stack.get_total_hp()], [1, 329], "still one rider, not 250 + 79")
	stack.heal(500)
	assert_eq(stack.get_total_hp(), 330)
	assert_eq(_unit(&"commander").hp, 250, "the shared stat block is untouched")


func test_wounded_commander_enters_wounded_and_bad_input_is_an_error():
	var commander := _commander()
	commander.current_hp = 40
	assert_eq(commander.make_battle_stack(7, _rules).get_total_hp(), 40)
	assert_eq(commander.make_battle_stack(7, _rules).unit_id, 7)
	commander.current_hp = 0
	assert_null(commander.make_battle_stack(1, _rules))
	assert_push_error("the commander is down")
	assert_null(CommanderState.create(_unit(&"knight"), _rules))
	assert_null(CommanderState.create(null, _rules))
	assert_null(CommanderState.create(_unit(&"commander"), null))
	assert_push_error_count(4)


# --- Setup ----------------------------------------------------------------------------------

func test_setup_places_the_commander_the_deployment_and_the_enemies():
	var swordsmen := _stack(&"swordsman", 30)
	var knight := _stack(&"knight")
	knight.top_hp = 50
	var goblins := _stack(&"goblin", 12, ENEMY)
	var config := _config([_at(swordsmen, Vector2i(2, 0)), _at(knight, Vector2i(0, 12))],
		[goblins, _stack(&"cave_bear", 2, ENEMY)])
	var battle := BattleState.new()
	assert_true(battle.setup(config))
	assert_eq(Vector2i(battle.grid.width, battle.grid.height), Vector2i(16, 13))
	assert_eq(battle.stacks.keys(), [1, 2, 3, 4, 5], "commander, placements, enemies")
	assert_eq(battle.commander_unit_id, 1)
	assert_eq(battle.stacks[1].type.id, &"commander")
	assert_eq(battle.stacks[1].anchor, Vector2i(0, 6), "size 2 in columns 0 and 1, from the middle row")
	assert_eq([battle.stacks[2].type.id, battle.stacks[2].count, battle.stacks[2].anchor], [&"swordsman", 30, Vector2i(2, 0)])
	assert_eq([battle.stacks[3].type.id, battle.stacks[3].top_hp, battle.stacks[3].anchor], [&"knight", 50, Vector2i(0, 12)])
	assert_eq([battle.stacks[4].type.id, battle.stacks[4].count, battle.stacks[4].side], [&"goblin", 12, ENEMY])
	assert_eq(battle.stacks[5].anchor, Vector2i(14, 6), "the size 2 bear is placed first")
	assert_eq(battle.stacks[4].anchor, Vector2i(15, 5), "the goblins next to it, closest free row to the middle")
	for id in [2, 3, 4]:
		assert_eq(battle.stacks[id].unit_id, id)
	battle.stacks[2].take_damage(100)
	battle.stacks[4].take_damage(100)
	battle.stacks[1].take_damage(100)
	assert_eq([swordsmen.count, goblins.count, config.commander.current_hp], [30, 12, 250], "the battle works on copies")
	assert_eq(swordsmen.unit_id, -1)


func test_the_commander_can_fight_alone_and_be_placed_by_hand():
	var config := _config([], _goblins(), DUNGEON)
	config.commander_anchor = Vector2i(1, 6)
	var battle := BattleState.new()
	assert_true(battle.setup(config))
	assert_eq(Vector2i(battle.grid.width, battle.grid.height), Vector2i(10, 8))
	assert_eq(battle.stacks[1].anchor, Vector2i(1, 6))
	for bad: Vector2i in [Vector2i(2, 0), Vector2i(0, 7), Vector2i(-1, 0)]:
		config.commander_anchor = bad
		_refused(config, "outside the deployment zone")


func test_stacks_and_heroes_have_their_own_places():
	var ids: Array[StringName] = [&"swordsman", &"bowman", &"acolyte", &"skirmisher", &"battle_mage"]
	var placements: Array = []
	for i in ids.size():
		placements.append(_at(_stack(ids[i], 5), Vector2i(2, i)))
	placements.append(_at(_stack(&"knight"), Vector2i(2, 5)))
	var config := _config(placements, _goblins())
	assert_eq(BattleState.check_setup(config), "", "5 stacks and 1 champion")
	config.placements.append(_at(_stack(&"mage"), Vector2i(2, 6)))
	_refused(config, "2 heroes deployed, but only 1 fit")
	config.placements[6] = _at(_stack(&"wolf", 5), Vector2i(2, 6))
	_refused(config, "6 stacks deployed, but only 5 fit")


func test_dungeons_have_three_stack_places_and_one_for_a_hero():
	var config := _config([_at(_stack(&"swordsman", 5), Vector2i(2, 0)), _at(_stack(&"bowman", 5), Vector2i(2, 1)),
		_at(_stack(&"acolyte", 5), Vector2i(2, 2)), _at(_stack(&"mage"), Vector2i(2, 3))], _goblins(), DUNGEON)
	assert_eq(BattleState.check_setup(config), "")
	config.placements.append(_at(_stack(&"skirmisher", 5), Vector2i(2, 4)))
	_refused(config, "4 stacks deployed, but only 3 fit")


func test_tiles_outside_the_left_three_columns_are_refused():
	for case: Array in [[&"swordsman", Vector2i(3, 0)], [&"swordsman", Vector2i(-1, 0)], [&"swordsman", Vector2i(0, 13)],
			[&"swordsman", Vector2i(15, 6)], [&"cave_bear", Vector2i(2, 0)], [&"cave_bear", Vector2i(0, 12)],
			[&"dragon", Vector2i(2, 1)], [&"dragon", Vector2i(1, 0)], [&"dragon", Vector2i(0, 11)]]:
		_refused(_config([_at(_stack(case[0]), case[1])], _goblins()), "%s at %s is outside the deployment zone" % case)
	for case: Array in [[&"swordsman", Vector2i(2, 12)], [&"cave_bear", Vector2i(1, 11)], [&"dragon", Vector2i(1, 11)]]:
		assert_eq(BattleState.check_setup(_config([_at(_stack(case[0]), case[1])], _goblins())), "", "%s at %s" % case)


func test_overlaps_and_blocked_tiles_are_refused():
	_refused(_config([_at(_stack(&"swordsman"), Vector2i(1, 1)), _at(_stack(&"bowman"), Vector2i(1, 1))], _goblins()),
		"bowman at (1, 1) overlaps")
	_refused(_config([_at(_stack(&"cave_bear"), Vector2i(0, 0)), _at(_stack(&"bowman"), Vector2i(0, 1))], _goblins()),
		"bowman at (0, 1) overlaps")
	var config := _config([_at(_stack(&"swordsman"), Vector2i(1, 0))], _goblins())
	config.commander_anchor = Vector2i(0, 0)
	_refused(config, "commander at (0, 0) overlaps")
	config = _config([_at(_stack(&"cave_bear"), Vector2i(0, 0))], _goblins())
	config.blocked_tiles = [Vector2i(0, 1)]
	_refused(config, "cave_bear at (0, 0) stands on a blocked tile")


func test_huge_units_are_refused_in_dungeons_only():
	_refused(_config([_at(_stack(&"hydra"), Vector2i(0, 0))], _goblins(), DUNGEON), "hydra is too big for a dungeon")
	_refused(_config([], [_stack(&"dragon", 1, ENEMY)], DUNGEON), "dragon is too big for a dungeon")
	assert_eq(BattleState.check_setup(_config([_at(_stack(&"cave_bear"), Vector2i(0, 0))], _goblins(), DUNGEON)), "")
	assert_eq(BattleState.check_setup(_config([_at(_stack(&"hydra"), Vector2i(1, 1))],
		[_stack(&"dragon", 1, ENEMY)])), "")


func test_the_commander_goes_where_the_deployment_leaves_room():
	var config := _config([_at(_stack(&"swordsman"), Vector2i(0, 3)), _at(_stack(&"cave_bear"), Vector2i(0, 4))],
		_goblins(), DUNGEON)
	var battle := BattleState.new()
	assert_true(battle.setup(config))
	# Column 0 rows 3 to 5 are taken: rows 2 to 5 do not fit there, and row 1 is closer to the middle than row 6.
	assert_eq(battle.stacks[1].anchor, Vector2i(0, 1))
	config = _config([_at(_stack(&"swordsman"), Vector2i(1, 1)), _at(_stack(&"bowman"), Vector2i(1, 3)),
		_at(_stack(&"acolyte"), Vector2i(1, 5))], _goblins(), DUNGEON)
	config.blocked_tiles = [Vector2i(1, 0), Vector2i(1, 2), Vector2i(1, 4), Vector2i(1, 6), Vector2i(1, 7)]
	_refused(config, "no room for the commander")


func test_bad_setups_are_refused():
	_refused(null, "config is null")
	var config := _config([], _goblins())
	config.rules = null
	_refused(config, "rules are missing")
	config = _config([], _goblins())
	config.rng = null
	_refused(config, "rng is missing")
	_refused(_config([], _goblins(), &"moon"), "unknown arena 'moon'")
	config = _config([], _goblins())
	config.commander = null
	_refused(config, "the commander is missing")
	config = _config([], _goblins())
	config.commander.current_hp = 0
	_refused(config, "the commander is down")
	config = _config([], _goblins())
	config.collection = CardCollection.new()
	_refused(config, "without the card catalog")
	config = _config([], _goblins())
	config.blocked_tiles = [Vector2i(16, 0)]
	_refused(config, "outside the 16 x 13 grid")
	_refused(_config([], []), "no enemies")
	_refused(_config([], [_stack(&"goblin", 3)]), "goblin is on side 'hero', expected 'enemy'")
	_refused(_config([_at(_stack(&"swordsman", 3, ENEMY), Vector2i.ZERO)], _goblins()), "expected 'hero'")
	_refused(_config([null], _goblins()), "a placement has no unit")
	_refused(_config([_at(null, Vector2i.ZERO)], _goblins()), "a unit of side 'hero' is missing")
	_refused(_config([_at(_stack(&"commander"), Vector2i.ZERO)], _goblins()), "it always fights")
	_refused(_config([_at(_stack(&"swordsman", 3), Vector2i(0, 0)), _at(_stack(&"swordsman", 4), Vector2i(0, 1))],
		_goblins()), "swordsman is deployed twice")
	var dead := _stack(&"swordsman", 3)
	dead.take_damage(1000)
	_refused(_config([_at(dead, Vector2i.ZERO)], _goblins()), "swordsman has no living creature")


func test_enemies_that_do_not_fit_are_refused_and_never_enter_the_players_zone():
	# Dungeon: columns 3 to 9, 8 rows = 56 tiles, and a bear takes 3: never more than 18.
	var bears: Array = []
	for i in 9:
		bears.append(_stack(&"cave_bear", 1, ENEMY))
	var battle := BattleState.new()
	assert_true(battle.setup(_config([], bears, DUNGEON)))
	for stack in battle.get_stacks_on_side(ENEMY):
		assert_gt(stack.anchor.x, 2)
	for more in 10:
		bears.append(_stack(&"cave_bear", 1, ENEMY))
	_refused(_config([], bears, DUNGEON), "no room for the enemy cave_bear on the 10 x 8 grid")


func test_second_setup_and_wrong_start_are_refused():
	var battle := BattleState.new()
	assert_false(battle.start().ok)
	assert_push_error("call setup() first")
	assert_true(battle.is_commander_down(), "no commander without a setup")
	assert_true(battle.setup(_config([], _goblins())))
	assert_eq(battle.apply_action(CombatAction.wait(1)).error, ActionResult.ERR_INVALID_ACTION, "not started")
	assert_eq(battle.preview_turns(5), [] as Array[int])
	assert_false(battle.setup(_config([], _goblins())))
	assert_push_error("already set up")
	assert_true(battle.start().ok)
	assert_eq(battle.start().error, ActionResult.ERR_INVALID_ACTION)
	assert_null(battle.get_result())
	assert_push_error("the battle is not over")


## The tiles of a footprint, spelled out: odd rows lie half a tile further east.
func _covers(anchor: Vector2i, size: int) -> Array[Vector2i]:
	var x := anchor.x + (anchor.y & 1) # below and to the right
	if size == 1:
		return [anchor]
	if size == 2:
		return [anchor, anchor + Vector2i(1, 0), Vector2i(x, anchor.y + 1)]
	return [anchor + Vector2i(-1, 0), anchor, anchor + Vector2i(1, 0), Vector2i(x - 1, anchor.y - 1),
		Vector2i(x, anchor.y - 1), Vector2i(x - 1, anchor.y + 1), Vector2i(x, anchor.y + 1)]


## Random deployments against a second, tile by tile reading of the rules.
func test_random_deployments_are_judged_like_a_simple_tile_check():
	var ids: Array[StringName] = [&"swordsman", &"cave_bear", &"dragon", &"knight", &"griffin", &"mage", &"bowman"]
	var accepted := 0
	for seed_value in 400:
		var dice := _rng(seed_value)
		var arena: StringName = DUNGEON if dice.chance(0.5) else OVERWORLD
		var pool := ids.duplicate()
		dice.shuffle(pool)
		var placements: Array = []
		var covered := {}
		var legal := true
		var in_dungeon := arena == DUNGEON
		var height := 8 if in_dungeon else 13
		for i in dice.roll(1, 4 if in_dungeon else 6):
			var stack := _stack(pool[i])
			var anchor := Vector2i(dice.roll(0, 3 - mini(stack.type.size, 2)), dice.roll(0, height - 1))
			placements.append(_at(stack, anchor))
			legal = legal and not (in_dungeon and stack.type.size == 3)
			for tile: Vector2i in _covers(anchor, stack.type.size):
				legal = legal and tile.x >= 0 and tile.x < 3 and tile.y >= 0 and tile.y < height and not covered.has(tile)
				covered[tile] = true
		var heroes := placements.filter(func(placement: BattleState.Placement) -> bool:
			return placement.source.type.kind == Ids.UNIT_KIND_CHAMPION).size()
		legal = legal and heroes <= 1 and placements.size() - heroes <= (3 if in_dungeon else 5)
		var commander_fits := false
		for x in 2:
			for y in height - 1:
				commander_fits = commander_fits or not _covers(Vector2i(x, y), 2).any(func(tile: Vector2i) -> bool: return covered.has(tile))
		var problem := BattleState.check_setup(_config(placements, _goblins(), arena))
		assert_eq(problem.is_empty(), legal and commander_fits, "seed %d: '%s'" % [seed_value, problem])
		accepted += 1 if problem.is_empty() else 0
	assert_between(accepted, 40, 360, "the sample has both kinds")


# --- Turns ----------------------------------------------------------------------------------

func test_turns_come_from_the_timeline():
	for seed_value in 10:
		var battle := _started(_config([_at(_stack(&"swordsman", 5), Vector2i(2, 0)), _at(_stack(&"rogue"), Vector2i(2, 1))],
			[_stack(&"goblin", 5, ENEMY), _stack(&"wolf", 5, ENEMY)], OVERWORLD, seed_value))
		# The same rolls on a timeline of our own: one per unit, in id order.
		var expected := Timeline.new()
		var dice := _rng(seed_value)
		for id: int in battle.stacks:
			expected.add_unit(id, battle.stacks[id].side, battle.stacks[id].type.ini, dice, _rules)
		assert_eq(battle.preview_turns(12), expected.preview_turns(12, _rules))
		for turn in 40:
			assert_eq(battle.active_unit_id, expected.next_unit(), "seed %d turn %d" % [seed_value, turn])
			if battle.active_unit_id == 3 and turn % 2 == 0:
				assert_true(battle.apply_action(CombatAction.wait(3)).ok)
				expected.wait(3, _rules)
			else:
				assert_true(battle.apply_action(CombatAction.defend(battle.active_unit_id)).ok)
				expected.end_turn(expected.get_active_unit(), _rules)


func test_a_creature_has_one_action_and_a_free_melee_attack():
	# Walk and strike, or strike and walk; one attack a turn.
	for walks_first: bool in [true, false]:
		var battle := _duel()
		battle.stacks[2].anchor = Vector2i(5, 5)
		battle.stacks[3].anchor = Vector2i(8, 6) if walks_first else Vector2i(6, 6)
		var walk := CombatAction.move(2, Vector2i(7, 5) if walks_first else Vector2i(4, 5))
		var strike := CombatAction.attack(2, 3)
		assert_true(battle.apply_action(walk if walks_first else strike).ok)
		assert_eq([battle.active_unit_id, battle.get_actions_left()], [2, 0 if walks_first else 1])
		assert_eq(battle.check_action(CombatAction.defend(2)),
			ActionResult.ERR_NO_ACTIONS if walks_first else ActionResult.ERR_NONE)
		if not walks_first:
			assert_eq(battle.check_action(strike), ActionResult.ERR_ALREADY_ACTED)
		var events := battle.apply_action(strike if walks_first else walk).events
		assert_eq(_of_type(events, BattleState.EVENT_TURN_ENDED).size(), 1, "nothing left to do")
	var far := _duel()
	far.stacks[3].anchor = Vector2i(9, 0)
	assert_eq(_of_type(far.apply_action(CombatAction.move(2, Vector2i(4, 0))).events, BattleState.EVENT_TURN_ENDED).size(),
		1, "nobody in reach: the walk was its turn")


func test_a_shot_costs_an_action():
	var bow := {"attack_range": 5}
	var battle := _duel(bow)
	assert_eq(_of_type(battle.apply_action(CombatAction.attack(2, 3)).events, BattleState.EVENT_TURN_ENDED).size(), 1)
	_run_to(battle, 2)
	battle.apply_action(CombatAction.move(2, Vector2i(2, 2)))
	assert_ne(battle.active_unit_id, 2, "moved, so no shot")
	battle = _started(_config([_at(_stack(&"archer"), Vector2i(2, 0))], [_made(&"b", 80, ENEMY)]))
	_run_to(battle, 2)
	assert_true(battle.apply_action(CombatAction.move(2, Vector2i(2, 2))).ok)
	assert_ne(battle.active_unit_id, 2, "a ranged hero has one action too")


## Odell could not move after the first turn: a move followed by WAIT was carried over to every later turn.
func test_a_unit_that_moves_and_waits_can_move_again_next_turn():
	var battle := _started(_config([_at(_stack(&"cleric"), Vector2i(2, 4))], _goblins()))
	for unit_id: int in [2, battle.commander_unit_id]:
		for turn in 3:
			_run_to(battle, unit_id)
			var started := battle.timeline.now
			var spots := battle.get_reachable_anchors(unit_id)
			assert_false(spots.is_empty(), "unit %d can move on its turn %d" % [unit_id, turn + 1])
			assert_true(battle.apply_action(CombatAction.move(unit_id, spots.keys()[0])).ok)
			assert_true(battle.apply_action(CombatAction.wait(unit_id)).ok)
			assert_almost_eq(battle.timeline.get_next_at(unit_id) - started,
				Timeline.interval_for(battle.timeline.get_ini(unit_id), _rules), 0.001, "a whole turn later")


func test_a_unit_with_an_action_left_may_have_nothing_to_do():
	var battle := _duel()
	battle.stacks[2].anchor = Vector2i(5, 5)
	battle.stacks[3].anchor = Vector2i(6, 6)
	assert_true(battle.has_something_to_do())
	assert_true(battle.apply_action(CombatAction.attack(2, 3)).ok)
	assert_true(battle.has_something_to_do(), "it can still walk")
	for tile in battle.grid.tiles_around(Vector2i(5, 5), 1, 1):
		if battle.get_stack_at(tile) == null:
			battle.grid.set_blocked(tile, true)
	assert_eq([battle.active_unit_id, battle.get_actions_left()], [2, 1])
	assert_false(battle.has_something_to_do(), "walled in")


func test_the_commander_moves_then_defends():
	var battle := _started(_config([], _goblins()))
	_run_to(battle, 1)
	var from := battle.stacks[1].anchor
	var to := from + Vector2i(3, 0)
	assert_eq(battle.get_reachable_anchors(1)[to], 3)
	var result := battle.apply_action(CombatAction.move(1, to))
	assert_true(result.ok)
	assert_eq(result.events.size(), 1)
	assert_eq(result.events[0]["path"].front(), from)
	assert_eq(result.events[0]["path"].back(), to)
	assert_eq(result.events[0]["path"].size(), 4)
	assert_eq(battle.stacks[1].anchor, to)
	assert_eq(battle.active_unit_id, 1, "moving does not end the turn")
	assert_eq(battle.get_reachable_anchors(1).size(), 0)
	assert_eq(battle.apply_action(CombatAction.move(1, from)).error, ActionResult.ERR_ALREADY_MOVED)
	result = battle.apply_action(CombatAction.defend(1))
	assert_eq(_of_type(result.events, BattleState.EVENT_TURN_ENDED)[0]["unit_id"], 1)
	assert_eq(_of_type(result.events, BattleState.EVENT_TURN_STARTED)[0]["unit_id"], battle.active_unit_id)


func test_units_move_as_whole_footprints_around_the_others():
	var battle := _started(_config([_at(_stack(&"swordsman", 5), Vector2i(2, 5)), _at(_stack(&"griffin"), Vector2i(0, 0))],
		[_made(&"wall", 1, ENEMY)]))
	_run_to(battle, 1)
	battle.stacks[1].anchor = Vector2i(0, 5)
	assert_false(battle.get_reachable_anchors(1).has(Vector2i(1, 5)), "would land on the swordsmen")
	assert_false(battle.get_reachable_anchors(1).has(Vector2i(2, 4)), "its lower right tile would")
	assert_eq(battle.get_reachable_anchors(1)[Vector2i(3, 5)], 3, "rides through its own side")
	battle.stacks[4].anchor = Vector2i(2, 5) # swap: the enemy stands there instead
	battle.stacks[2].anchor = Vector2i(2, 12)
	assert_eq(battle.get_reachable_anchors(1)[Vector2i(3, 5)], 4, "an enemy blocks the way: around it one row down")
	battle.stacks[3].anchor = Vector2i(0, 5)
	battle.stacks[1].anchor = Vector2i(0, 9)
	assert_eq(battle.get_reachable_anchors(3)[Vector2i(3, 5)], 3, "a flyer passes over it")
	assert_eq(battle.get_stack_at(Vector2i(1, 6)).unit_id, 3, "any tile of the footprint")
	assert_null(battle.get_stack_at(Vector2i(2, 6)))


func test_illegal_actions_say_why_and_change_nothing():
	var battle := _started(_config([_at(_stack(&"knight"), Vector2i(2, 0))], _goblins()))
	_run_to(battle, 2)
	var before := _snapshot(battle)
	for case: Array in [
			[null, ActionResult.ERR_INVALID_ACTION],
			[CombatAction.new(), ActionResult.ERR_INVALID_ACTION],
			[CombatAction.wait(99), ActionResult.ERR_UNKNOWN_UNIT],
			[CombatAction.wait(1), ActionResult.ERR_NOT_ACTIVE_UNIT],
			[CombatAction.move(2, Vector2i(2, 0)), ActionResult.ERR_TILE_UNREACHABLE],
			[CombatAction.move(2, Vector2i(9, 0)), ActionResult.ERR_TILE_UNREACHABLE],
			[CombatAction.move(2, Vector2i(-1, 0)), ActionResult.ERR_TILE_UNREACHABLE],
			[CombatAction.attack(2, 3), ActionResult.ERR_OUT_OF_RANGE],
			[CombatAction.attack(2, 1), ActionResult.ERR_INVALID_TARGET],
			[CombatAction.attack(2, 99), ActionResult.ERR_INVALID_TARGET],
			[CombatAction.ability(2, &"volley"), ActionResult.ERR_INVALID_ACTION]]:
		assert_eq(battle.check_action(case[0]), case[1])
		var result := battle.apply_action(case[0])
		assert_false(result.ok)
		assert_eq(result.error, case[1])
		assert_eq(_snapshot(battle), before)


func test_defend_raises_def_until_the_units_next_turn():
	var battle := _started(_config([_at(_stack(&"knight"), Vector2i(2, 0))], _goblins()))
	_run_to(battle, 2)
	var result := battle.apply_action(CombatAction.defend(2))
	assert_eq(battle.stacks[2].get_stat(Ids.STAT_RESIST), 15)
	assert_eq(_of_type(result.events, BattleState.EVENT_STATUS_ADDED)[0]["kind"], StatusEffects.DEFEND)
	_run_to(battle, 2)
	assert_eq(battle.stacks[2].get_stat(Ids.STAT_RESIST), 0)


func test_an_initiative_effect_that_ends_moves_the_unit_on_the_timeline():
	var battle := _started(_config([], _goblins()))
	_run_to(battle, 1)
	var commander := battle.stacks[1]
	assert_true(commander.statuses.apply(commander, &"ini_up", Ids.STAT_INI, 11, 1.0, 1), "StackState owns effects")
	battle.timeline.set_initiative(1, commander.get_stat(Ids.STAT_INI))
	battle.apply_action(CombatAction.defend(1))
	assert_almost_eq(battle.timeline.get_next_at(1), battle.timeline.now + 50.0, 50.0, "INI 20: at most 50 later")
	_run_to(battle, 1)
	assert_eq(battle.timeline.get_ini(1), 20, "still on for the turn it covers")
	battle.apply_action(CombatAction.defend(1))
	battle.event_log.clear()
	_run_to(battle, 1)
	assert_eq(battle.timeline.get_ini(1), 9, "back to the commander's own INI")
	var changed := _of_type(battle.event_log, BattleState.EVENT_TIMELINE_CHANGED)
	assert_eq(changed.size(), 1)
	assert_eq(changed[0]["unit_ids"], [1] as Array[int])


# --- Attacks --------------------------------------------------------------------------------

## Ten `a` next to eight `b` (unit ids 2 and 3), a's turn. `b` has the trait Strike Back.
func _duel(a_fields: Dictionary = {}, b_fields: Dictionary = {}, a_count: int = 10, b_count: int = 8) -> BattleState:
	var battle := _started(_config([_at(_made(&"a", a_count, HERO, a_fields), Vector2i(2, 0))],
		[_made(&"b", b_count, ENEMY, b_fields)]))
	battle.stacks[3].anchor = Vector2i(2 + battle.stacks[2].type.size, 0)
	battle.stacks[3].perks[SkillData.PERK_STRIKE_BACK] = 100
	_run_to(battle, 2)
	return battle


func test_melee_attack_and_retaliation_with_exact_numbers():
	var battle := _duel()
	var result := battle.apply_action(CombatAction.attack(2, 3))
	# 10 * 3 = 30 off 80: 50 left = 5 creatures. They strike back: 5 * 3 = 15 off 100: 85 = 9 creatures.
	assert_true(result.ok)
	assert_eq(result.events, [
		{"type": &"attacked", "unit_id": 2, "target_id": 3, "hit": true, "amount": 30, "shot": false},
		{"type": &"damaged", "unit_id": 3, "amount": 30, "hp": 50, "damage_type": Ids.DAMAGE_SLASH},
		{"type": &"creatures_killed", "unit_id": 3, "killed": 3, "count": 5},
		{"type": &"retaliated", "unit_id": 3, "target_id": 2, "amount": 15},
		{"type": &"damaged", "unit_id": 2, "amount": 15, "hp": 85, "damage_type": Ids.DAMAGE_SLASH},
		{"type": &"creatures_killed", "unit_id": 2, "killed": 1, "count": 9}] as Array[Dictionary])
	assert_eq([battle.stacks[2].count, battle.stacks[2].top_hp], [9, 5])
	assert_eq(battle.stacks[3].count, 5)


func test_a_stack_strikes_back_once_until_its_own_turn():
	# a acts three times for every turn of b.
	var battle := _duel({"ini": 30, "atk": 1, "hp": 1000}, {"ini": 10}, 10, 100)
	var may_strike := true
	var retaliations := 0
	var unanswered := 0
	for turn in 60:
		if battle.active_unit_id == 2:
			var result := battle.apply_action(CombatAction.attack(2, 3))
			var struck := _of_type(result.events, BattleState.EVENT_RETALIATED).size()
			assert_eq(struck, 1 if may_strike else 0, "turn %d" % turn)
			retaliations += struck
			unanswered += 1 - struck
			may_strike = false
			battle.stacks[3].heal(1000)
			battle.apply_action(CombatAction.end_turn(2))
		else:
			may_strike = may_strike or battle.active_unit_id == 3
			battle.apply_action(CombatAction.defend(battle.active_unit_id))
	assert_gt(retaliations, 5, "again after each of its own turns")
	assert_gt(unanswered, retaliations, "about two of three attacks go unanswered")


func test_shooters_reach_as_far_as_their_range():
	var bow := {"attack_range": 5}
	var battle := _duel(bow, {"hp": 1000})
	battle.stacks[3].anchor = Vector2i(8, 0) # 6 tiles away
	assert_eq(battle.get_attack_targets(2), [] as Array[int])
	assert_eq(battle.check_action(CombatAction.attack(2, 3)), ActionResult.ERR_OUT_OF_RANGE)
	battle.stacks[3].anchor = Vector2i(7, 0) # 5 tiles away
	assert_eq(battle.get_attack_targets(2), [3] as Array[int])
	var result := battle.apply_action(CombatAction.attack(2, 3))
	assert_eq(result.events[0]["amount"], 30)
	assert_true(result.events[0]["shot"])
	assert_eq(_of_type(result.events, BattleState.EVENT_RETALIATED).size(), 0, "shots are never struck back")
	_run_to(battle, 2)
	battle.stacks[3].anchor = Vector2i(3, 0) # adjacent: half
	assert_true(battle.has_adjacent_enemy(battle.stacks[2]))
	assert_eq(battle.apply_action(CombatAction.attack(2, 3)).events[0]["amount"], 15)


func test_multi_strike_hits_every_adjacent_enemy_the_chosen_one_first():
	var hydra := _made(&"hydra_like", 1, HERO, {"size": 2, "atk": 7, "hp": 500,
		"traits": [&"multi_strike"] as Array[StringName]})
	var battle := _started(_config([_at(hydra, Vector2i(0, 0))], [_made(&"b", 2, ENEMY), _made(&"c", 2, ENEMY),
		_made(&"d", 2, ENEMY), _made(&"e", 2, ENEMY)]))
	battle.stacks[3].anchor = Vector2i(2, 0)
	battle.stacks[4].anchor = Vector2i(1, 1)
	battle.stacks[5].anchor = Vector2i(1, 2)
	battle.stacks[6].anchor = Vector2i(0, 2)
	for id in [3, 4, 5]:
		battle.stacks[id].perks[SkillData.PERK_STRIKE_BACK] = 100
	_run_to(battle, 2)
	var result := battle.apply_action(CombatAction.attack(2, 4))
	var hit := _of_type(result.events, BattleState.EVENT_ATTACKED).map(func(event: Dictionary) -> int: return event["target_id"])
	assert_eq(hit, [4, 3, 5, 6])
	assert_eq(_of_type(result.events, BattleState.EVENT_RETALIATED).size(), 3, "each with the trait strikes back")
	assert_eq(battle.stacks[2].get_total_hp(), 500 - 3 * 6)
	assert_eq(battle.stacks[5].get_total_hp(), 13)
	assert_eq(battle.stacks[3].get_total_hp(), 13)


## Fights the attack for real after the preview, and compares what every unit lost.
func _assert_preview_is_exact(battle: BattleState, target_id: int) -> BattleState.AttackPreview:
	var before := {}
	for id: int in battle.stacks:
		before[id] = [battle.stacks[id].get_total_hp() + battle.stacks[id].temp_hp, battle.stacks[id].count]
	var logged := battle.event_log.size()
	var preview := battle.preview_attack(target_id)
	assert_eq(battle.event_log.size(), logged, "the preview logs nothing")
	for id: int in before:
		assert_eq([battle.stacks[id].get_total_hp() + battle.stacks[id].temp_hp, battle.stacks[id].count], before[id], "and changes nothing")
	assert_true(battle.apply_action(CombatAction.attack(battle.active_unit_id, target_id)).ok)
	for id: int in before:
		var stack := battle.stacks[id]
		assert_eq([preview.damage.get(id, 0), preview.killed.get(id, 0)],
			[before[id][0] - stack.get_total_hp() - stack.temp_hp, before[id][1] - stack.count], "unit %d" % id)
	return preview


func test_the_attack_preview_is_what_the_attack_does_with_buffs_and_resistance():
	var battle := _started(_config([_at(_made(&"a", 10, HERO), Vector2i(2, 5))],
		[_made(&"b", 9, ENEMY, {"resistances": {Ids.DAMAGE_SLASH: 20} as Dictionary[StringName, int]})]))
	battle.stacks[3].anchor = Vector2i(3, 5)
	_run_to(battle, 2)
	battle.stacks[2].set_modifier(&"test", Ids.STAT_DAMAGE_PCT, 0, 1.5)
	battle.stacks[3].temp_hp = 5
	battle.stacks[3].perks[SkillData.PERK_STRIKE_BACK] = 50
	var preview := _assert_preview_is_exact(battle, 3)
	assert_eq(preview.damage[3], 40, "10 * 3, +50%, +10% from the commander's aura, 20 resistance: 39.6")
	assert_true(preview.damage.has(2), "the strike back is in it")


func test_the_attack_preview_splits_the_damage_by_type():
	var battle := _started(_config([_at(_made(&"a", 10, HERO, {"element": Ids.DAMAGE_FIRE}), Vector2i(2, 5))],
		[_made(&"b", 9, ENEMY)]))
	battle.stacks[3].anchor = Vector2i(3, 5)
	_run_to(battle, 2)
	var preview := _assert_preview_is_exact(battle, 3)
	var types := preview.by_type[3]
	assert_eq(types.keys(), [Ids.DAMAGE_SLASH, Ids.DAMAGE_FIRE])
	assert_eq(types[Ids.DAMAGE_SLASH] + types[Ids.DAMAGE_FIRE], preview.damage[3])


func test_the_attack_preview_covers_everybody_a_multi_strike_hits():
	var battle := _started(_config([_at(_made(&"many", 9, HERO, {"traits": [&"multi_strike"] as Array[StringName]}),
		Vector2i(2, 5))], [_made(&"b", 9, ENEMY), _made(&"c", 2, ENEMY)]))
	battle.stacks[3].anchor = Vector2i(3, 5)
	battle.stacks[4].anchor = Vector2i(2, 4)
	_run_to(battle, 2)
	var preview := _assert_preview_is_exact(battle, 3)
	assert_eq([preview.damage[4], preview.killed[4]], [20, 2], "no more than it has")
	assert_eq(preview.damage.keys().size(), 2, "nobody strikes back without the trait")


func test_a_multi_strike_attacker_that_falls_stops_attacking():
	var battle := _started(_config([_at(_made(&"brittle", 1, HERO, {"traits": [&"multi_strike"] as Array[StringName]}),
		Vector2i(2, 5))], [_made(&"b", 9, ENEMY), _made(&"c", 9, ENEMY)]))
	battle.stacks[3].anchor = Vector2i(3, 5)
	battle.stacks[4].anchor = Vector2i(2, 4)
	_run_to(battle, 2)
	battle.stacks[3].perks[SkillData.PERK_STRIKE_BACK] = 100
	var result := battle.apply_action(CombatAction.attack(2, 3))
	assert_eq(_of_type(result.events, BattleState.EVENT_ATTACKED).size(), 1)
	assert_true(battle.stacks[2].is_dead(), "9 * 3 off 10 HP")
	assert_eq(battle.stacks[4].get_total_hp(), 90, "never reached")
	assert_false(battle.timeline.has_unit(2))
	assert_ne(battle.active_unit_id, 2, "the turn moved on")
	assert_false(battle.is_battle_over, "the commander is still up")


func test_a_fallen_stack_leaves_the_grid_and_the_timeline():
	var battle := _started(_config([_at(_made(&"a", 100, HERO), Vector2i(2, 0))],
		[_made(&"b", 3, ENEMY), _made(&"c", 3, ENEMY)]))
	battle.stacks[3].anchor = Vector2i(3, 0)
	_run_to(battle, 2)
	var result := battle.apply_action(CombatAction.attack(2, 3))
	assert_eq(_of_type(result.events, BattleState.EVENT_WENT_DOWN).size(), 1)
	assert_eq(result.events[1]["amount"], 30, "only the HP it had")
	assert_false(battle.preview_turns(30).has(3))
	assert_null(battle.get_stack_at(Vector2i(3, 0)))
	assert_eq(battle.get_reachable_anchors(3).size(), 0)
	assert_eq(battle.get_stacks_on_side(ENEMY).size(), 1)
	assert_eq(battle.get_stacks_on_side(ENEMY, true).size(), 2)
	battle.apply_action(CombatAction.end_turn(2))
	_run_to(battle, 2)
	assert_eq(battle.apply_action(CombatAction.attack(2, 3)).error, ActionResult.ERR_INVALID_TARGET)
	assert_eq(battle.apply_action(CombatAction.wait(3)).error, ActionResult.ERR_UNIT_DOWN)


# --- Commander down, the end and the result --------------------------------------------------

func _with_cards(config: BattleState.Setup) -> BattleState.Setup:
	config.collection = CardCollection.new()
	for card_id in _content.rules.starter_cards:
		config.collection.add_card(card_id)
	config.cards = _content.cards
	return config


func test_cards_need_the_commanders_own_turn():
	var battle := _started(_with_cards(_config([_at(_stack(&"knight"), Vector2i(2, 0))], _goblins())))
	assert_eq(battle.deck.size(), 10, "the deck comes from the equipped cards")
	_run_to(battle, 2)
	assert_eq(battle.check_card_turn(), ActionResult.ERR_NOT_ACTIVE_UNIT)
	_run_to(battle, 1)
	assert_eq(battle.check_card_turn(), ActionResult.ERR_NONE)
	var plain := _started(_config([], _goblins()))
	_run_to(plain, 1)
	assert_eq(plain.check_card_turn(), ActionResult.ERR_INVALID_ACTION, "a battle without cards")


func test_commander_down_locks_the_cards_and_the_army_fights_on():
	var config := _with_cards(_config([_at(_made(&"a", 50, HERO), Vector2i(2, 0))],
		[_made(&"b", 20, ENEMY), _made(&"ogre", 1, ENEMY, {"atk": 40, "hp": 30})]))
	config.commander.current_hp = 30
	var battle := _started(config)
	battle.stacks[4].anchor = battle.stacks[1].anchor + Vector2i(2, 0)
	battle.stacks[3].anchor = Vector2i(3, 0)
	_run_to(battle, 4)
	assert_false(battle.is_commander_down())
	var result := battle.apply_action(CombatAction.attack(4, 1))
	assert_true(battle.is_commander_down())
	assert_eq(_of_type(result.events, BattleState.EVENT_WENT_DOWN)[0]["unit_id"], 1)
	assert_false(battle.is_battle_over, "the stack fights on")
	assert_false(battle.preview_turns(30).has(1))
	for turn in 20:
		if battle.is_battle_over:
			break
		assert_eq(battle.check_card_turn(), ActionResult.ERR_COMMANDER_DOWN)
		var before := _snapshot(battle)
		var played := battle.play_card(battle.deck.draw_pile[0], 3)
		assert_eq(played.error, ActionResult.ERR_COMMANDER_DOWN)
		assert_eq(_snapshot(battle), before)
		if battle.active_unit_id == 2:
			var targets := battle.get_attack_targets(2)
			if targets.is_empty():
				battle.stacks[4].anchor = Vector2i(3, 0)
				targets = battle.get_attack_targets(2)
			battle.apply_action(CombatAction.attack(2, targets[0]))
			battle.apply_action(CombatAction.end_turn(2))
		else:
			battle.apply_action(CombatAction.defend(battle.active_unit_id))
	assert_true(battle.is_battle_over)
	var summary := battle.get_result()
	assert_eq(summary.outcome, HERO, "won without the commander")
	assert_eq(summary.commander_hp, 0)


func test_defeat_needs_every_player_unit_down():
	var battle := _started(_config([_at(_stack(&"swordsman", 5), Vector2i(2, 0)), _at(_stack(&"knight"), Vector2i(2, 1))],
		_goblins()))
	_run_to(battle, 4)
	_kill(battle, 1)
	_kill(battle, 2)
	battle.apply_action(CombatAction.wait(4))
	assert_false(battle.is_battle_over, "the champion still stands")
	_run_to(battle, 4)
	_kill(battle, 3)
	battle.apply_action(CombatAction.defend(4))
	assert_true(battle.is_battle_over)
	assert_eq(battle.outcome, ENEMY)
	assert_eq(battle.event_log.back(), {"type": &"battle_ended", "outcome": ENEMY})
	assert_true(battle.stacks[4].statuses.is_empty(), "Defend does not outlive the battle")
	assert_null(battle.get_active_stack())
	assert_eq(battle.apply_action(CombatAction.wait(4)).error, ActionResult.ERR_BATTLE_OVER)
	assert_eq(battle.start().error, ActionResult.ERR_BATTLE_OVER)
	assert_eq(battle.check_card_turn(), ActionResult.ERR_BATTLE_OVER)
	assert_eq(battle.preview_turns(3), [] as Array[int])
	assert_eq(battle.get_reachable_anchors(4).size() + battle.get_attack_targets(4).size(), 0)
	var summary := battle.get_result()
	assert_eq(summary.counts_left, {&"swordsman": 0} as Dictionary[StringName, int])
	assert_eq(summary.champions_down, [&"knight"] as Array[StringName])
	assert_eq(summary.commander_hp, 0)
	assert_eq(summary.killed_enemy_power, 0.0)


func test_result_has_counts_champion_and_commander_hp_and_killed_power():
	var config := _config([_at(_stack(&"swordsman", 30), Vector2i(2, 0)), _at(_stack(&"bowman", 20), Vector2i(2, 1)),
		_at(_stack(&"knight"), Vector2i(2, 2)), _at(_stack(&"mage"), Vector2i(2, 3))],
		[_stack(&"goblin", 10, ENEMY), _stack(&"wolf", 4, ENEMY)])
	config.rules = AllChampions.with_places(_rules)
	var battle := _started(config)
	_run_to(battle, 2)
	battle.stacks[1].take_damage(37)
	battle.stacks[2].take_damage(12 * 7 + 5) # 7 dead and one hurt
	battle.stacks[4].take_damage(30)
	for id in [5, 6, 7]:
		_kill(battle, id)
	battle.apply_action(CombatAction.wait(2))
	var summary := battle.get_result()
	assert_eq(summary.outcome, HERO)
	assert_eq(summary.counts_left, {&"swordsman": 23, &"bowman": 20} as Dictionary[StringName, int])
	assert_eq(summary.champion_hp, {&"knight": 80, &"mage": 0} as Dictionary[StringName, int])
	assert_eq(summary.champions_down, [&"mage"] as Array[StringName])
	assert_eq(summary.commander_hp, 213)
	assert_eq(summary.defeated_enemies.map(func(stack: StackState) -> Array: return [stack.type.id, stack.start_count]),
		[[&"goblin", 10], [&"wolf", 4]])
	assert_eq(summary.killed_enemy_power, 10.0 * PowerRating.creature_power(_unit(&"goblin"), _rules)
		+ 4.0 * PowerRating.creature_power(_unit(&"wolf"), _rules))


# --- Whole battles ---------------------------------------------------------------------------

## Plays a battle of real units: attack when possible, else walk toward the nearest foe. Checks the state after
## every action. Returns the log as text.
func _play_out(seed_value: int, arena: StringName, check: bool) -> String:
	var dice := _rng(seed_value * 7919 + 1)
	var army: Array[StringName] = [&"swordsman", &"bowman", &"skirmisher", &"cave_bear", &"knight", &"archer"]
	var foes: Array[StringName] = [&"goblin", &"wolf", &"skeleton", &"cultist", &"cave_bear"]
	if arena == OVERWORLD:
		army.append_array([&"griffin", &"hydra"] as Array[StringName])
		foes.append_array([&"hydra", &"dragon"] as Array[StringName])
	dice.shuffle(army)
	var placements: Array = []
	for i in 3:
		var type := _unit(army[i])
		placements.append(_at(_stack(army[i], 1 if type.kind == Ids.UNIT_KIND_CHAMPION else maxi(1, 200 / type.hp)),
			Vector2i(2 if type.size == 1 else 1, i * (3 if arena == OVERWORLD else 2) + int(type.size == 3))))
	var enemies: Array = []
	for i in 3:
		var id := foes[dice.roll(0, foes.size() - 1)]
		enemies.append(_stack(id, maxi(1, 250 / _unit(id).hp), ENEMY))
	var config := _config(placements, enemies, arena, seed_value)
	config.rules = AllChampions.with_places(_content.rules)
	var battle := _started(config)
	var steps := 0
	while not battle.is_battle_over and steps < 2000:
		steps += 1
		var unit := battle.get_active_stack()
		if check:
			_check_state(battle)
			var before := _snapshot(battle)
			var wild := CombatAction.move(unit.unit_id, Vector2i(dice.roll(-1, 16), dice.roll(-1, 13)))
			if not battle.get_reachable_anchors(unit.unit_id).has(wild.tile):
				assert_false(battle.apply_action(wild).ok)
				assert_eq(_snapshot(battle), before)
		if battle.get_attack_targets(unit.unit_id).is_empty():
			var best := unit.anchor
			var best_distance := _nearest_foe(battle, unit, best)
			for anchor: Vector2i in battle.get_reachable_anchors(unit.unit_id):
				var distance := _nearest_foe(battle, unit, anchor)
				if distance < best_distance:
					best = anchor
					best_distance = distance
			if best != unit.anchor:
				assert_true(battle.apply_action(CombatAction.move(unit.unit_id, best)).ok)
				if battle.active_unit_id != unit.unit_id:
					continue
		var targets := battle.get_attack_targets(unit.unit_id)
		var action := CombatAction.defend(unit.unit_id) if targets.is_empty() \
			else CombatAction.attack(unit.unit_id, targets[steps % targets.size()])
		assert_true(battle.apply_action(action).ok)
	assert_true(battle.is_battle_over, "seed %d ends" % seed_value)
	return str(battle.event_log)


func _nearest_foe(battle: BattleState, unit: StackState, anchor: Vector2i) -> int:
	var nearest := 1000
	for other: StackState in battle.stacks.values():
		if other.side != unit.side and not other.is_dead():
			nearest = mini(nearest, battle.grid.footprint_distance(anchor, unit.type.size, other.anchor, other.type.size))
	return nearest


func _check_state(battle: BattleState) -> void:
	var covered := {}
	var problems: Array[String] = []
	for id: int in battle.stacks:
		var stack := battle.stacks[id]
		if stack.count < 0 or stack.count > stack.start_count or stack.top_hp > stack.type.hp:
			problems.append("unit %d has %d creatures, top %d" % [id, stack.count, stack.top_hp])
		if stack.is_dead() == battle.timeline.has_unit(id):
			problems.append("unit %d: dead %s but on the timeline %s" % [id, stack.is_dead(), battle.timeline.has_unit(id)])
		if stack.is_dead():
			continue
		for tile in battle.grid.footprint_tiles(stack.anchor, stack.type.size):
			if covered.has(tile) or not battle.grid.in_bounds(tile):
				problems.append("unit %d stands on a taken tile %s" % [id, tile])
			covered[tile] = true
	assert_eq(problems, [] as Array[String])


func test_whole_battles_keep_a_legal_state_and_replay_from_the_seed():
	var logs := {}
	for seed_value in 8:
		for arena: StringName in [OVERWORLD, DUNGEON]:
			var log_text := _play_out(seed_value, arena, true)
			assert_eq(_play_out(seed_value, arena, false), log_text, "seed %d replays" % seed_value)
			logs[log_text] = true
	assert_eq(logs.size(), 16, "every battle is different")


func test_every_event_is_logged_signalled_and_returned():
	var battle := BattleState.new()
	battle.setup(_config([_at(_stack(&"swordsman", 9), Vector2i(2, 0))], _goblins()))
	var signalled: Array[Dictionary] = []
	battle.event_added.connect(func(event: Dictionary) -> void: signalled.append(event))
	var returned: Array[Dictionary] = []
	returned.append_array(battle.start().events)
	assert_eq(returned[0], {"type": &"battle_started", "arena": OVERWORLD, "unit_ids": [1, 2, 3] as Array[int]})
	for i in 10:
		returned.append_array(battle.apply_action(CombatAction.defend(battle.active_unit_id)).events)
	assert_eq(signalled, battle.event_log)
	assert_eq(returned, battle.event_log)


# --- StatusEffects on stacks, and the rules numbers -------------------------------------------

func test_status_effects_check_the_stats_of_their_owner():
	var stack := _stack(&"swordsman", 3)
	assert_true(stack.statuses.apply_defend(stack, _rules))
	assert_eq(stack.statuses.get_effects()[0].stats, [Ids.STAT_RESIST] as Array[StringName], "Defend raises resistance")
	assert_false(stack.statuses.apply(stack, &"res_up", &"res", 1, 1.0, 1))
	assert_push_error("unknown stat 'res'")


func test_rules_hold_the_deployment_and_commander_numbers():
	var rules := _content.rules
	assert_eq([rules.get_deploy_slots(OVERWORLD), rules.get_deploy_slots(DUNGEON), rules.deploy_columns,
		rules.max_dungeon_unit_size], [5, 3, 3, 2])
	assert_eq([rules.hero_places_start, rules.hero_places_max, rules.hero_places_dungeon_max], [1, 3, 2])
	assert_eq([rules.commander_start_spell_power, rules.commander_start_knowledge, rules.commander_hp_per_level,
		rules.mana_per_battle, rules.mana_per_knowledge], [2, 2, 40, 10, 2])
	var empty := "\n".join(RulesConfig.new().validate())
	for field in ["deploy_slots_overworld", "deploy_slots_dungeon", "deploy_columns", "max_dungeon_unit_size",
			"mana_per_knowledge", "starter_commander"]:
		assert_string_contains(empty, field)
	var bad: RulesConfig = rules.duplicate()
	bad.deploy_columns = 10
	bad.commander_hp_per_level = -1
	bad.battle_gold_fraction = -0.1
	var text := "\n".join(bad.validate())
	assert_string_contains(text, "must leave room for the enemy on battle_grid_dungeon")
	assert_string_contains(text, "commander_hp_per_level must not be negative")
	assert_string_contains(text, "battle_gold_fraction must not be negative")
	bad = rules.duplicate()
	bad.starter_commander = &"knight"
	var content := Content.load_default()
	content.rules = bad
	assert_string_contains("\n".join(content.check_starter_units()), "starter_commander: 'knight' is not a commander")
	assert_eq(rules.get_deploy_slots(&"moon"), 0)
	assert_push_error("unknown arena 'moon'")
