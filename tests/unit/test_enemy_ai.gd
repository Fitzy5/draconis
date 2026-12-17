extends GutTest
# M2-T3: simple enemy AI (src/core/enemy_ai.gd). Acceptance:
#   - a melee enemy moves toward the nearest hero and attacks if adjacent;
#   - a ranged enemy attacks from range and steps away if adjacent;
#   - the AI never issues an illegal action (checked over 200 random seeded battles).
#
# Hand-worked tests use "fixed" rules: the real data with every attack hitting, no crit, no variance and a
# 1-sided initiative die, so turn order is by SPD alone and damage is the bare formula:
#   damage = max(1, round((stat * power / 100 - defense / 2) * resist * ranged_adjacent))
# Stats used (data/heroes, data/enemies):
#   Knight HP 40 ATK 12 DEF 10 RES 4 SPD 3 MOV 3 RNG 1    Goblin  HP 18 ATK 8 DEF 4 SPD 5 MOV 4 RNG 1 (melee)
#   Archer HP 28 ATK 11 DEF 5 RES 5 SPD 6 MOV 3 RNG 4     Cultist HP 18 MAG 10 (fire) SPD 4 MOV 3 RNG 4 (ranged)
#   Wolf   HP 20 ATK 9 SPD 8 MOV 5 RNG 1 (melee)
# The overworld battle grid is 10x8. Default placement: heroes in column 0, enemies in column 9, rows 3, 4, 2, ...
# Unit ids: heroes 1..n in the order given, enemies n+1.. in the order given.

const ALL_HEROES: Array[StringName] = [&"knight", &"archer", &"mage", &"cleric", &"rogue", &"shaman"]
const ALL_ENEMIES: Array[StringName] = [&"goblin", &"skeleton", &"wolf", &"cultist"]
const TEST_MODIFIER := &"test_modifier"

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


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


## A set-up (not started) battle. Heroes get ids 1..n, enemies the ids after them.
func _battle(hero_ids: Array, enemy_ids: Array, rules: RulesConfig = null, seed_value: int = 1,
		arena: StringName = Ids.ARENA_OVERWORLD, blocked: Array[Vector2i] = []) -> CombatState:
	var config := CombatState.Setup.new()
	config.arena = arena
	for i in hero_ids.size():
		config.heroes.append(UnitState.from_data(i + 1, _content.heroes.get_by_id(hero_ids[i]), Ids.SIDE_HERO))
	for id: StringName in enemy_ids:
		config.enemies.append(_content.enemies.get_by_id(id) as EnemyData)
	config.blocked_tiles = blocked
	config.rng = _rng(seed_value)
	config.rules = rules if rules != null else _fixed_rules()
	var state := CombatState.new()
	assert_true(state.setup(config), "setup should succeed")
	return state


## Moves units onto given tiles ({unit_id: tile}) and starts the battle.
func _start_with(state: CombatState, tiles: Dictionary) -> void:
	for id: int in tiles:
		state.units[id].grid_pos = tiles[id]
	assert_true(state.start().ok, "start should succeed")


## Applies WAIT for whoever is active until `unit_id` is active.
func _wait_until_turn_of(state: CombatState, unit_id: int) -> void:
	for i in 100:
		if state.active_unit_id == unit_id or state.is_over():
			break
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok, "wait should be legal")
	assert_eq(state.active_unit_id, unit_id, "unit %d should get a turn" % unit_id)


func _dicts(actions: Array[CombatAction]) -> Array:
	var result := []
	for action: CombatAction in actions:
		result.append(action.to_dict())
	return result


func _expect_actions(actual: Array[CombatAction], expected: Array[CombatAction], why: String) -> void:
	assert_eq(_dicts(actual), _dicts(expected), why)


## Applies every action; each must be accepted. Returns all events.
func _apply_all(state: CombatState, actions: Array[CombatAction]) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for action: CombatAction in actions:
		var result := state.apply_action(action)
		assert_true(result.ok, "AI action %s should be legal (%s)" % [action.to_dict(), result.error])
		events.append_array(result.events)
	return events


func _find(events: Array[Dictionary], type: StringName) -> Dictionary:
	for event: Dictionary in events:
		if event["type"] == type:
			return event
	return {}


func _foes_of(state: CombatState, unit: UnitState) -> Array[UnitState]:
	return state.get_units_on_side(Ids.SIDE_ENEMY if unit.side == Ids.SIDE_HERO else Ids.SIDE_HERO)


func _nearest_distance(state: CombatState, tile: Vector2i, foes: Array[UnitState]) -> int:
	var nearest := 1000
	for foe: UnitState in foes:
		nearest = mini(nearest, state.grid.distance(tile, foe.grid_pos))
	return nearest


# --- Melee ----------------------------------------------------------------------------------

func test_melee_attacks_an_adjacent_hero_without_moving():
	var state := _battle([&"knight"], [&"goblin"])
	_start_with(state, {1: Vector2i(4, 3), 2: Vector2i(5, 3)})
	_wait_until_turn_of(state, 2)
	var actions := EnemyAI.choose_actions(state, 2)
	_expect_actions(actions, [CombatAction.attack(2, 1)], "adjacent: attack in place")
	var events := _apply_all(state, actions)
	# Goblin ATK 8 vs Knight DEF 10: 8 - 5 = 3.
	assert_eq(_find(events, CombatState.EVENT_DAMAGED)["amount"], 3)
	assert_eq(state.units[1].current_hp, 37)
	assert_eq(state.units[2].grid_pos, Vector2i(5, 3), "did not move")


func test_melee_moves_next_to_a_hero_in_reach_and_attacks_in_the_same_turn():
	# Goblin MOV 4 at (9,3), Knight at (5,3): (6,3) is 3 steps away and the only tile next to the knight
	# it can reach ((5,2) and (5,4) cost 5).
	var state := _battle([&"knight"], [&"goblin"])
	_start_with(state, {1: Vector2i(5, 3), 2: Vector2i(9, 3)})
	_wait_until_turn_of(state, 2)
	var actions := EnemyAI.choose_actions(state, 2)
	_expect_actions(actions, [CombatAction.move(2, Vector2i(6, 3)), CombatAction.attack(2, 1)], "close in, then attack")
	_apply_all(state, actions)
	assert_eq(state.units[1].current_hp, 37)


func test_melee_out_of_reach_moves_its_full_mov_toward_the_nearest_hero_and_defends():
	# Knight at (0,3) is nearest (attack tile (1,3) is 8 steps away); Archer at (0,6) is farther (11 steps
	# to (1,6)). Goblin MOV 4 from (9,3): the only tile 4 steps closer to (1,3) is (5,3).
	var state := _battle([&"knight", &"archer"], [&"goblin"])
	_start_with(state, {1: Vector2i(0, 3), 2: Vector2i(0, 6), 3: Vector2i(9, 3)})
	_wait_until_turn_of(state, 3)
	var actions := EnemyAI.choose_actions(state, 3)
	_expect_actions(actions, [CombatAction.move(3, Vector2i(5, 3)), CombatAction.defend(3)],
		"walk 4 tiles toward the knight; nothing to attack, so defend")
	_apply_all(state, actions)
	assert_eq(state.grid.distance(state.units[3].grid_pos, state.units[1].grid_pos), 5)


func test_melee_nearest_hero_is_measured_by_walking_around_walls():
	# A wall at x = 5, rows 0..6 (gap at row 7). Goblin at (6,1). The Knight at (4,1) is 2 tiles away
	# on the grid but 13 steps by walking (around through (5,7)); the Archer at (9,6) is 8 tiles away
	# and 7 steps from a tile next to it. The goblin must head for the archer: of the tiles 4 steps
	# away and 3 steps from a tile next to the archer, the lowest row is (9,2).
	var wall: Array[Vector2i] = []
	for y in 7:
		wall.append(Vector2i(5, y))
	var state := _battle([&"knight", &"archer"], [&"goblin"], null, 1, Ids.ARENA_OVERWORLD, wall)
	_start_with(state, {1: Vector2i(4, 1), 2: Vector2i(9, 6), 3: Vector2i(6, 1)})
	_wait_until_turn_of(state, 3)
	var actions := EnemyAI.choose_actions(state, 3)
	_expect_actions(actions, [CombatAction.move(3, Vector2i(9, 2)), CombatAction.defend(3)],
		"toward the archer; 7 steps is out of MOV 4, so no attack this turn")
	assert_eq(state.grid.distance(Vector2i(9, 2), Vector2i(9, 6)), 4, "4 tiles closer to the archer")
	assert_gt(state.grid.distance(Vector2i(9, 2), Vector2i(4, 1)), 2, "moved away from the walled-off knight")
	_apply_all(state, actions)


func test_melee_attacks_the_weakest_adjacent_hero():
	var state := _battle([&"knight", &"archer"], [&"goblin"])
	_start_with(state, {1: Vector2i(4, 3), 2: Vector2i(5, 4), 3: Vector2i(5, 3)})
	_wait_until_turn_of(state, 3)
	_expect_actions(EnemyAI.choose_actions(state, 3), [CombatAction.attack(3, 2)], "archer (28 HP) before knight (40 HP)")
	state.units[1].take_damage(20) # Knight now 20 HP, below the archer.
	_expect_actions(EnemyAI.choose_actions(state, 3), [CombatAction.attack(3, 1)], "now the knight is weaker")
	state.units[2].take_damage(8) # Archer 20 HP too: tie goes to the lower id.
	_expect_actions(EnemyAI.choose_actions(state, 3), [CombatAction.attack(3, 1)], "tie: lower id")


func test_melee_walks_past_allies_but_not_through_heroes():
	# Knight 1, Goblin 2, Wolf 3. Goblin at (9,3) with the wolf in the way at (8,3); the knight at (5,3).
	# Allies can be passed, so the goblin still reaches (6,3) in 3 steps and attacks.
	var state := _battle([&"knight"], [&"goblin", &"wolf"])
	_start_with(state, {1: Vector2i(5, 3), 2: Vector2i(9, 3), 3: Vector2i(8, 3)})
	_wait_until_turn_of(state, 2)
	var actions := EnemyAI.choose_actions(state, 2)
	_expect_actions(actions, [CombatAction.move(2, Vector2i(6, 3)), CombatAction.attack(2, 1)], "through the wolf")
	_apply_all(state, actions)


# --- Ranged ---------------------------------------------------------------------------------

func test_ranged_attacks_from_range_without_moving():
	var state := _battle([&"knight"], [&"cultist"])
	_start_with(state, {1: Vector2i(6, 3), 2: Vector2i(9, 3)})
	_wait_until_turn_of(state, 2)
	var actions := EnemyAI.choose_actions(state, 2)
	_expect_actions(actions, [CombatAction.attack(2, 1)], "3 tiles away, RNG 4: shoot in place")
	var events := _apply_all(state, actions)
	# Cultist MAG 10 fire vs Knight RES 4: 10 - 2 = 8 (not adjacent: full damage).
	assert_eq(_find(events, CombatState.EVENT_DAMAGED)["amount"], 8)


func test_ranged_steps_away_when_adjacent_then_attacks_at_full_damage():
	# Cultist at (5,3), Knight at (4,3). Cheapest tiles no foe is adjacent to and still in range: (5,2),
	# (6,3) and (5,4), 1 step each; the tie goes to the lower row, (5,2).
	var state := _battle([&"knight"], [&"cultist"])
	_start_with(state, {1: Vector2i(4, 3), 2: Vector2i(5, 3)})
	_wait_until_turn_of(state, 2)
	var actions := EnemyAI.choose_actions(state, 2)
	_expect_actions(actions, [CombatAction.move(2, Vector2i(5, 2)), CombatAction.attack(2, 1)], "step away, then shoot")
	var events := _apply_all(state, actions)
	assert_eq(_find(events, CombatState.EVENT_DAMAGED)["amount"], 8, "full 8, not the adjacent 4")
	assert_eq(state.grid.distance(state.units[2].grid_pos, state.units[1].grid_pos), 2)


func test_ranged_steps_away_even_when_it_cannot_shoot_from_there():
	# The cultist's RNG is cut to 1 by a modifier, so it can only hit adjacent units; the ranged profile
	# still steps away and defends instead of standing next to the knight.
	var state := _battle([&"knight"], [&"cultist"])
	_start_with(state, {1: Vector2i(4, 3), 2: Vector2i(5, 3)})
	state.units[2].set_modifier(TEST_MODIFIER, Ids.STAT_ATTACK_RANGE, -3)
	_wait_until_turn_of(state, 2)
	var actions := EnemyAI.choose_actions(state, 2)
	assert_eq(actions.size(), 2)
	assert_eq(actions[0].type, CombatAction.MOVE)
	assert_gt(state.grid.distance(actions[0].tile, Vector2i(4, 3)), 1, "no longer adjacent")
	assert_eq(actions[1].type, CombatAction.DEFEND)
	_apply_all(state, actions)


func test_ranged_moves_into_range_without_getting_adjacent_and_attacks():
	# Cultist MOV 3 at (9,3), Knight at (2,3) 7 tiles away: (6,3) is the only reachable tile within RNG 4.
	var state := _battle([&"knight"], [&"cultist"])
	_start_with(state, {1: Vector2i(2, 3), 2: Vector2i(9, 3)})
	_wait_until_turn_of(state, 2)
	var actions := EnemyAI.choose_actions(state, 2)
	_expect_actions(actions, [CombatAction.move(2, Vector2i(6, 3)), CombatAction.attack(2, 1)], "into range, then shoot")
	_apply_all(state, actions)
	assert_eq(state.units[1].current_hp, 32)


func test_ranged_too_far_to_shoot_closes_in_and_defends():
	# Cultist at (9,0), Knight at (0,7): 16 tiles. After a full 3-tile move it is 13 tiles away.
	var state := _battle([&"knight"], [&"cultist"])
	_start_with(state, {1: Vector2i(0, 7), 2: Vector2i(9, 0)})
	_wait_until_turn_of(state, 2)
	var actions := EnemyAI.choose_actions(state, 2)
	assert_eq(actions.size(), 2)
	assert_eq(actions[0].type, CombatAction.MOVE)
	assert_eq(state.grid.distance(actions[0].tile, Vector2i(0, 7)), 13)
	assert_eq(actions[1].type, CombatAction.DEFEND)
	_apply_all(state, actions)


func test_ranged_boxed_in_shoots_the_adjacent_hero():
	# Cultist in the corner (9,0); a wall at (9,1) and the Knight at (8,0) leave it nowhere to go.
	var blocked: Array[Vector2i] = [Vector2i(9, 1)]
	var state := _battle([&"knight"], [&"cultist"], null, 1, Ids.ARENA_OVERWORLD, blocked)
	_start_with(state, {1: Vector2i(8, 0), 2: Vector2i(9, 0)})
	_wait_until_turn_of(state, 2)
	var actions := EnemyAI.choose_actions(state, 2)
	_expect_actions(actions, [CombatAction.attack(2, 1)], "no way out: shoot at the adjacent penalty")
	var events := _apply_all(state, actions)
	assert_eq(_find(events, CombatState.EVENT_DAMAGED)["amount"], 4, "8 halved for adjacent")


func test_ranged_prefers_a_target_it_is_not_adjacent_to():
	# Boxed in at (9,0) next to the Knight (8,0), with the Archer at (9,3) in range (3 tiles). The knight
	# is weaker, but a ranged unit shoots the archer at full damage rather than the adjacent knight.
	var blocked: Array[Vector2i] = [Vector2i(9, 1)]
	var state := _battle([&"knight", &"archer"], [&"cultist"], null, 1, Ids.ARENA_OVERWORLD, blocked)
	_start_with(state, {1: Vector2i(8, 0), 2: Vector2i(9, 3), 3: Vector2i(9, 0)})
	state.units[1].take_damage(30) # Knight 10 HP, Archer 28 HP.
	_wait_until_turn_of(state, 3)
	_expect_actions(EnemyAI.choose_actions(state, 3), [CombatAction.attack(3, 2)], "full damage target first")


# --- Profiles, heroes and calling rules -----------------------------------------------------

func test_profile_comes_from_enemy_data_or_hero_range_or_the_override():
	var state := _battle([&"knight", &"archer"], [&"goblin", &"cultist"])
	assert_eq(EnemyAI.resolve_profile(state.units[3]), Ids.AI_MELEE, "goblin data says melee")
	assert_eq(EnemyAI.resolve_profile(state.units[4]), Ids.AI_RANGED, "cultist data says ranged")
	assert_eq(EnemyAI.resolve_profile(state.units[1]), Ids.AI_MELEE, "knight: RNG 1")
	assert_eq(EnemyAI.resolve_profile(state.units[2]), Ids.AI_RANGED, "archer: RNG 4")
	assert_eq(EnemyAI.resolve_profile(state.units[2], Ids.AI_MELEE), Ids.AI_MELEE, "override wins")
	assert_eq(EnemyAI.resolve_profile(state.units[3], Ids.AI_RANGED), Ids.AI_RANGED, "override wins")


func test_ai_drives_a_hero_against_enemies():
	# The Archer (hero, ranged by its RNG) next to a Goblin steps away to (4,2) and shoots it.
	var state := _battle([&"archer"], [&"goblin"])
	_start_with(state, {1: Vector2i(4, 3), 2: Vector2i(5, 3)})
	_wait_until_turn_of(state, 1)
	var actions := EnemyAI.choose_actions(state, 1)
	_expect_actions(actions, [CombatAction.move(1, Vector2i(4, 2)), CombatAction.attack(1, 2)], "step away, then shoot")
	_apply_all(state, actions)


func test_override_profile_changes_how_a_unit_plays():
	# The same adjacent Archer with the melee override just attacks in place (at the adjacent penalty).
	var state := _battle([&"archer"], [&"goblin"])
	_start_with(state, {1: Vector2i(4, 3), 2: Vector2i(5, 3)})
	_wait_until_turn_of(state, 1)
	_expect_actions(EnemyAI.choose_actions(state, 1, Ids.AI_MELEE), [CombatAction.attack(1, 2)], "melee: no step away")


func test_after_a_move_only_the_turn_ending_action_is_chosen():
	var state := _battle([&"knight"], [&"goblin"])
	_start_with(state, {1: Vector2i(2, 3), 2: Vector2i(9, 3)})
	_wait_until_turn_of(state, 2)
	assert_true(state.apply_action(CombatAction.move(2, Vector2i(5, 3))).ok)
	_expect_actions(EnemyAI.choose_actions(state, 2), [CombatAction.defend(2)], "moved already, nothing in reach")
	assert_true(state.apply_action(CombatAction.wait(2)).ok)
	# The knight steps next to the goblin; next round the goblin, after a manual non-move, attacks.
	_wait_until_turn_of(state, 1)
	assert_true(state.apply_action(CombatAction.move(1, Vector2i(4, 3))).ok)
	assert_true(state.apply_action(CombatAction.wait(1)).ok)
	_wait_until_turn_of(state, 2)
	_expect_actions(EnemyAI.choose_actions(state, 2), [CombatAction.attack(2, 1)], "adjacent now")


func test_same_state_gives_the_same_actions_and_changes_nothing():
	var state := _battle(ALL_HEROES, ALL_ENEMIES, _rules, 7)
	state.start()
	var log_before := var_to_str(state.event_log)
	var rng_before := state.rng.get_state()
	var positions_before := {}
	for id: int in state.units:
		positions_before[id] = [state.units[id].grid_pos, state.units[id].current_hp]
	var first := _dicts(EnemyAI.choose_actions(state, state.active_unit_id))
	var second := _dicts(EnemyAI.choose_actions(state, state.active_unit_id))
	assert_eq(first, second)
	assert_gt(first.size(), 0)
	assert_eq(var_to_str(state.event_log), log_before, "no events")
	assert_eq(state.rng.get_state(), rng_before, "no dice")
	for id: int in state.units:
		assert_eq([state.units[id].grid_pos, state.units[id].current_hp], positions_before[id], "unit %d unchanged" % id)


func test_a_unit_that_is_not_active_gets_no_actions():
	var state := _battle([&"knight"], [&"goblin"])
	state.start()
	var idle := 1 if state.active_unit_id == 2 else 2
	assert_eq(EnemyAI.choose_actions(state, idle).size(), 0)
	assert_push_error("is not the active unit")


func test_an_unknown_profile_gets_no_actions():
	var state := _battle([&"knight"], [&"goblin"])
	state.start()
	assert_eq(EnemyAI.choose_actions(state, state.active_unit_id, &"berserk").size(), 0)
	assert_push_error("unknown ai profile")


func test_a_null_state_gets_no_actions():
	assert_eq(EnemyAI.choose_actions(null, 1).size(), 0)
	assert_push_error("state is null")


func test_no_actions_once_the_battle_is_over():
	var state := _battle([&"knight"], [&"goblin"])
	_start_with(state, {1: Vector2i(4, 3), 2: Vector2i(5, 3)})
	state.units[1].take_damage(39)
	_wait_until_turn_of(state, 2)
	_apply_all(state, EnemyAI.choose_actions(state, 2))
	assert_true(state.is_over(), "the goblin downed the knight")
	assert_eq(EnemyAI.choose_actions(state, 2).size(), 0)


# --- 200 random seeded battles --------------------------------------------------------------

## Checks a turn's plan against CombatState's own queries before anything is applied: its shape, that
## every action is legal, and what the profile promises. Returns the number of problems (each also fails).
func _check_plan(state: CombatState, unit: UnitState, profile: StringName, actions: Array[CombatAction], label: String) -> int:
	var problems := 0
	var reach := unit.get_stat(Ids.STAT_ATTACK_RANGE)
	var foes := _foes_of(state, unit)
	var reachable := state.get_reachable_tiles(unit.unit_id)
	var candidates: Array[Vector2i] = [unit.grid_pos]
	candidates.append_array(reachable.keys())
	var can_attack_from := func(tile: Vector2i) -> bool:
		for foe: UnitState in foes:
			if state.grid.is_in_range(tile, foe.grid_pos, reach):
				return true
		return false
	var is_safe := func(tile: Vector2i) -> bool:
		return _nearest_distance(state, tile, foes) >= 2

	# Shape: [MOVE?] then exactly one turn-ending action, all for this unit.
	var shape_ok := actions.size() in [1, 2] and actions[-1].ends_turn() \
		and (actions.size() == 1 or actions[0].type == CombatAction.MOVE)
	for action: CombatAction in actions:
		shape_ok = shape_ok and action.unit_id == unit.unit_id
	if not shape_ok:
		fail_test("%s: bad plan %s" % [label, _dicts(actions)])
		return 1
	var final_tile := unit.grid_pos
	if actions.size() == 2:
		final_tile = actions[0].tile
		if not reachable.has(final_tile):
			problems += 1
			fail_test("%s: move to unreachable %s" % [label, final_tile])
	var last := actions[-1]
	if last.type == CombatAction.ATTACK:
		var target: UnitState = state.units.get(last.target_id)
		if target == null or target.is_down or target.side == unit.side \
				or not state.grid.is_in_range(final_tile, target.grid_pos, reach):
			problems += 1
			fail_test("%s: attack on %d from %s is illegal" % [label, last.target_id, final_tile])

	# Profile promises.
	var any_attack_tile := candidates.any(can_attack_from)
	if profile == Ids.AI_MELEE:
		if any_attack_tile and last.type != CombatAction.ATTACK:
			problems += 1
			fail_test("%s: melee could attack this turn but did %s" % [label, last.type])
		if can_attack_from.call(unit.grid_pos) and actions.size() == 2:
			problems += 1
			fail_test("%s: melee moved although it could already attack" % label)
	else:
		var any_safe := candidates.any(is_safe)
		var any_safe_shot := candidates.any(func(t: Vector2i) -> bool: return is_safe.call(t) and can_attack_from.call(t))
		if any_safe and not is_safe.call(final_tile):
			problems += 1
			fail_test("%s: ranged ended next to a foe although it could step away" % label)
		if any_safe_shot and last.type != CombatAction.ATTACK:
			problems += 1
			fail_test("%s: ranged could shoot from a safe tile but did %s" % [label, last.type])
		if is_safe.call(unit.grid_pos) and can_attack_from.call(unit.grid_pos) and actions.size() == 2:
			problems += 1
			fail_test("%s: ranged moved although it could already shoot from range" % label)
		# Not attacking is only allowed when it stepped away to a tile with no shot (safety comes first).
		if any_attack_tile and last.type != CombatAction.ATTACK and not (any_safe and not any_safe_shot):
			problems += 1
			fail_test("%s: ranged could attack this turn but did %s" % [label, last.type])
	return problems


func test_ai_never_issues_an_illegal_action_in_200_random_seeded_battles():
	# Real rules (hit, crit, variance, initiative all rolled). Per seed: random arena, random party (1-6
	# heroes), random enemies (1-6, repeats allowed), up to 6 (overworld) or 3 (dungeon) random walls in
	# the middle columns (too few to cut the grid in two), and random MOV/RNG modifiers on some units.
	# Every unit, hero or enemy, is driven by EnemyAI (heroes get a random profile: their own, melee or
	# ranged); sometimes a hero first makes a random legal move, so the AI is also asked mid-turn. Every
	# plan is checked against CombatState's queries before it is applied, and CombatState must accept
	# every action.
	var actions_sent := 0
	var plan_problems := 0
	var rejected := 0
	var mid_turn_calls := 0
	var attacks := 0
	var moves := 0
	var victories := 0
	var defeats := 0
	for seed_value in range(1, 201):
		var chooser := _rng(90000 + seed_value)
		var arena: StringName = Ids.ARENA_OVERWORLD if chooser.chance(0.6) else Ids.ARENA_DUNGEON
		var size := _rules.get_combat_grid_size(arena)
		var heroes: Array = ALL_HEROES.duplicate()
		chooser.shuffle(heroes)
		heroes = heroes.slice(0, chooser.roll(1, 6))
		var enemies: Array = []
		for i in chooser.roll(1, 6):
			enemies.append(ALL_ENEMIES[chooser.roll(0, ALL_ENEMIES.size() - 1)])
		var walls: Array[Vector2i] = []
		for i in chooser.roll(0, 6 if arena == Ids.ARENA_OVERWORLD else 3):
			var wall := Vector2i(chooser.roll(2, size.x - 3), chooser.roll(0, size.y - 1))
			if not walls.has(wall):
				walls.append(wall)
		var state := _battle(heroes, enemies, _rules, seed_value, arena, walls)
		var hero_profiles := {}
		var ids: Array = state.units.keys()
		ids.sort()
		for id: int in ids:
			var unit := state.units[id]
			if chooser.chance(0.2):
				if chooser.chance(0.5):
					unit.set_modifier(TEST_MODIFIER, Ids.STAT_MOV, chooser.roll(-1, 2))
				else:
					unit.set_modifier(TEST_MODIFIER, Ids.STAT_ATTACK_RANGE, chooser.roll(1, 2))
			if unit.side == Ids.SIDE_HERO:
				hero_profiles[id] = [&"", Ids.AI_MELEE, Ids.AI_RANGED][chooser.roll(0, 2)]
		assert_true(state.start().ok)

		var turns := 0
		while not state.is_over() and state.round_number <= 100 and turns < 5000:
			turns += 1
			var unit := state.get_active_unit()
			var profile: StringName = hero_profiles.get(unit.unit_id, &"")
			var label := "seed %d round %d unit %d" % [seed_value, state.round_number, unit.unit_id]
			if unit.side == Ids.SIDE_HERO and chooser.chance(0.2):
				var reachable := state.get_reachable_tiles(unit.unit_id)
				if not reachable.is_empty():
					var tiles: Array = reachable.keys()
					tiles.sort()
					var moved := state.apply_action(CombatAction.move(unit.unit_id, tiles[chooser.roll(0, tiles.size() - 1)]))
					assert_true(moved.ok, label + ": random legal move")
					mid_turn_calls += 1
			var actions := EnemyAI.choose_actions(state, unit.unit_id, profile)
			plan_problems += _check_plan(state, unit, EnemyAI.resolve_profile(unit, profile), actions, label)
			for action: CombatAction in actions:
				var result := state.apply_action(action)
				actions_sent += 1
				if action.type == CombatAction.ATTACK:
					attacks += 1
				elif action.type == CombatAction.MOVE:
					moves += 1
				if not result.ok:
					rejected += 1
					fail_test("%s: %s rejected with %s" % [label, action.to_dict(), result.error])
					break
			if rejected > 0:
				break
		assert_true(state.is_over(), "seed %d (%s, %d walls) ends within 100 rounds" % [seed_value, arena, walls.size()])
		if state.is_over():
			if state.get_result().outcome == Ids.SIDE_HERO:
				victories += 1
			else:
				defeats += 1
		if rejected > 0 or plan_problems > 20:
			break
	assert_eq(rejected, 0, "CombatState rejected no AI action")
	assert_eq(plan_problems, 0, "every plan legal and true to its profile")
	assert_eq(victories + defeats, 200, "all 200 battles finished")
	assert_gt(attacks, 1000, "plenty of attacks were made")
	assert_gt(moves, 500, "plenty of moves were made")
	assert_gt(mid_turn_calls, 50, "the AI was also asked after a move")
	gut.p("200 battles: %d actions (%d moves, %d attacks), %d mid-turn calls, %d victories, %d defeats"
		% [actions_sent, moves, attacks, mid_turn_calls, victories, defeats])
