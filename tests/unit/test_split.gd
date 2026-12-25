extends GutTest
# The trait `split` (the Wolf's passive): the first time a stack is hit and survives, it becomes two stacks, each with
# 66% of the creatures it has left. Made-up types have a fixed damage roll and ATK = DEF, and crits are off, so
# damage = count * dmg. Unit ids: 1 = the commander, then the placements, then the enemies.

const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY

var _content: Content
var _rules: RulesConfig ## The real rules without crits.


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_rules = _content.rules.duplicate()
	_rules.crit_chance = 0.0


# --- Helpers --------------------------------------------------------------------------------

## HP 10, ATK 5, DEF 5, damage 1, INI 10, MOV 4, melee, size 1, plus `fields`.
func _made(id: StringName, count: int, side: StringName, fields: Dictionary = {}) -> StackState:
	var type := UnitTypeData.new()
	type.id = id
	type.display_name = String(id)
	var all := {"hp": 10, "atk": 5, "def": 5, "dmg_min": 1, "dmg_max": 1, "ini": 10, "mov": 4, "gold_cost": 100}
	all.merge(fields, true)
	for field: String in all:
		type.set(field, all[field])
	assert_eq(type.validate(), PackedStringArray(), "test type %s is legal" % id)
	return StackState.from_type(-1, type, side, count)


func _pack(count: int, side: StringName = ENEMY, fields: Dictionary = {}) -> StackState:
	var all := {"traits": [Ids.TRAIT_SPLIT] as Array[StringName]}
	all.merge(fields)
	return _made(&"pack", count, side, all)


## A started battle on the overworld grid. `places` moves units afterwards: unit id -> anchor.
func _battle(player: Array, enemies: Array, places: Dictionary = {}) -> BattleState:
	var config := BattleState.Setup.new()
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander"), _rules)
	config.commander_anchor = Vector2i(0, 11)
	for i in player.size():
		var placement := BattleState.Placement.new()
		placement.source = player[i]
		placement.anchor = Vector2i(2, i * 2)
		config.placements.append(placement)
	config.enemies.assign(enemies)
	config.rng = Rng.new()
	config.rng.set_seed(1)
	config.rules = _rules
	var battle := BattleState.new()
	assert_true(battle.setup(config), "the test battle is legal")
	for unit_id: int in places:
		battle.stacks[unit_id].anchor = places[unit_id]
	assert_true(battle.start().ok)
	return battle


## Everybody waits until it is this unit's turn.
func _run_to(battle: BattleState, unit_id: int) -> void:
	for i in 500:
		if battle.active_unit_id == unit_id:
			return
		battle.apply_action(CombatAction.wait(battle.active_unit_id))
	fail_test("unit %d never got a turn" % unit_id)


func _splits(events: Array[Dictionary]) -> Array[Dictionary]:
	return events.filter(func(event: Dictionary) -> bool: return event["type"] == BattleState.EVENT_STACK_SPLIT)


func _types(events: Array[Dictionary]) -> Array:
	return events.map(func(event: Dictionary) -> StringName: return event["type"])


# --- The rule -------------------------------------------------------------------------------

func test_the_wolf_has_the_trait_and_the_rules_have_the_numbers() -> void:
	var wolf := _content.units.get_by_id(&"wolf") as UnitTypeData
	assert_true(wolf.has_trait(Ids.TRAIT_SPLIT))
	assert_almost_eq(_rules.split_share, 0.66, 0.0001)
	assert_eq(_rules.split_min_count, 2)
	var problems := "\n".join(RulesConfig.new().validate())
	assert_string_contains(problems, "split_share")
	assert_string_contains(problems, "split_min_count")


func test_the_wolf_hits_about_40_percent_harder_than_before() -> void:
	var now := _content.units.get_by_id(&"wolf") as UnitTypeData
	var before := now.duplicate() as UnitTypeData
	before.atk = 6
	before.dmg_min = 2
	before.dmg_max = 4
	for target_id: StringName in [&"swordsman", &"bowman", &"acolyte", &"knight", &"commander"]:
		var target := StackState.from_type(-1, _content.units.get_by_id(target_id), HERO, 1)
		var damages: Array = [now, before].map(func(type: UnitTypeData) -> float:
			return Damage.expected_stack_damage(StackState.from_type(-1, type, ENEMY, 100), target, 1, false, 1.0, _rules))
		assert_almost_eq(damages[0] / damages[1], 1.4, 0.05, "against %s" % target_id)


func test_a_stack_that_is_hit_becomes_two_with_66_percent_each() -> void:
	# 20 damage kills 2 of 12; 66% of the 10 left is 7.
	var battle := _battle([_made(&"men", 20, HERO)], [_pack(12)], {2: Vector2i(7, 6), 3: Vector2i(8, 6)})
	_run_to(battle, 2)
	var rng_calls := battle.rng.get_state()
	var result := battle.apply_action(CombatAction.attack(2, 3))
	assert_eq(battle.stacks.size(), 4)
	var old := battle.stacks[3]
	var half := battle.stacks[4]
	assert_eq([old.count, half.count], [7, 7])
	assert_eq([half.type, half.side, half.unit_id, half.top_hp], [old.type, ENEMY, 4, 10])
	assert_eq(half.anchor, Vector2i(9, 6), "beside it, on its own army's side")
	assert_eq(_splits(result.events), [{"type": BattleState.EVENT_STACK_SPLIT, "unit_id": 3, "new_unit_id": 4,
		"anchor": Vector2i(9, 6), "count": 7, "new_count": 7}] as Array[Dictionary])
	assert_ne(battle.rng.get_state(), rng_calls, "the attack rolled")
	var types := _types(result.events)
	assert_gt(types.find(BattleState.EVENT_STACK_SPLIT), types.rfind(BattleState.EVENT_DAMAGED), "after all the damage")


func test_the_halves_never_split_again() -> void:
	var battle := _battle([_made(&"men", 20, HERO)], [_pack(12)], {2: Vector2i(7, 6), 3: Vector2i(8, 6)})
	battle.deal_damage(battle.stacks[3], 5)
	assert_eq(battle.stacks.size(), 4)
	battle.deal_damage(battle.stacks[3], 5)
	battle.deal_damage(battle.stacks[4], 5)
	assert_eq(battle.stacks.size(), 4)


func test_rounding_and_a_lone_wolf() -> void:
	# creatures left after the hit -> creatures in each half (0 = no split)
	var expected := {1: 0, 2: 1, 3: 2, 4: 3, 5: 3, 10: 7, 22: 15, 30: 20}
	for left: int in expected:
		var battle := _battle([_made(&"men", 5, HERO)], [_pack(left)])
		battle.deal_damage(battle.stacks[3], 1)
		assert_eq(battle.stacks.size(), 3 if expected[left] == 0 else 4, "%d left" % left)
		assert_eq(battle.stacks[3].count, left if expected[left] == 0 else expected[left], "%d left" % left)


func test_a_stack_that_dies_and_a_stack_without_the_trait_do_not_split() -> void:
	var battle := _battle([_made(&"men", 5, HERO)], [_pack(5), _made(&"foe", 10, ENEMY)])
	assert_false(_types(battle.deal_damage(battle.stacks[4], 15)).has(BattleState.EVENT_STACK_SPLIT))
	assert_false(_types(battle.deal_damage(battle.stacks[3], 1000)).has(BattleState.EVENT_STACK_SPLIT))
	assert_eq(battle.stacks.size(), 4)


func test_without_a_free_tile_it_waits_for_a_later_hit() -> void:
	var battle := _battle([_made(&"men", 5, HERO)], [_pack(10)], {3: Vector2i(15, 0)})
	for tile: Vector2i in [Vector2i(14, 0), Vector2i(15, 1), Vector2i(14, 1)]:
		battle.grid.set_blocked(tile, true)
	battle.deal_damage(battle.stacks[3], 1)
	assert_eq([battle.stacks.size(), battle.stacks[3].count], [3, 10], "stays whole")
	battle.grid.set_blocked(Vector2i(14, 1), false)
	battle.deal_damage(battle.stacks[3], 1)
	assert_eq(battle.stacks[4].anchor, Vector2i(14, 1), "a corner is better than nothing")


func test_big_units_split_onto_a_free_footprint() -> void:
	var battle := _battle([_made(&"men", 5, HERO)], [_pack(4, ENEMY, {"size": 2})], {3: Vector2i(8, 6), 2: Vector2i(10, 7)})
	battle.deal_damage(battle.stacks[3], 1)
	assert_eq(battle.stacks[4].anchor, Vector2i(8, 4), "(10, 6) is taken by the men")


func test_the_players_stack_splits_too_and_towards_its_own_edge() -> void:
	var battle := _battle([_pack(10, HERO)], [_made(&"foe", 5, ENEMY)], {2: Vector2i(8, 6)})
	battle.deal_damage(battle.stacks[2], 1)
	assert_eq([battle.stacks[4].side, battle.stacks[4].anchor], [HERO, Vector2i(7, 6)])


# --- What sets it off -----------------------------------------------------------------------

func test_a_retaliation_splits_the_attacker_and_the_new_half_does_not_act_at_once() -> void:
	var battle := _battle([_made(&"men", 20, HERO)], [_pack(12)], {2: Vector2i(7, 6), 3: Vector2i(8, 6)})
	_run_to(battle, 3)
	var now := battle.timeline.now
	assert_eq(_splits(battle.apply_action(CombatAction.attack(3, 2)).events).size(), 1)
	battle.apply_action(CombatAction.end_turn(3))
	assert_ne(battle.active_unit_id, 4)
	assert_almost_eq(battle.timeline.get_next_at(3), now + 100.0, 0.001)
	assert_almost_eq(battle.timeline.get_next_at(4), now + 100.0, 0.001, "1000 / INI 10 later, like the old half")


func test_the_whole_stack_strikes_back_before_it_splits() -> void:
	# 20 men kill 2 of 12 and take the retaliation of the 10 left: 10 damage.
	var battle := _battle([_made(&"men", 20, HERO)], [_pack(12)], {2: Vector2i(7, 6), 3: Vector2i(8, 6)})
	_run_to(battle, 2)
	battle.apply_action(CombatAction.attack(2, 3))
	assert_eq(battle.stacks[2].get_total_hp(), 190)
	assert_true(battle.stacks[4].has_retaliated, "the new half has no fresh retaliation")


func test_a_damage_card_splits_it_and_an_area_does_not_hit_the_new_half() -> void:
	var battle := _battle([_made(&"men", 5, HERO)], [_pack(20)], {3: Vector2i(10, 6)})
	var firestorm := _content.cards.get_by_id(&"firestorm") as CardData
	var events := BattleCards.apply_card(battle, firestorm, 2, BattleCards.NO_TARGET, Vector2i(10, 6))
	assert_eq(_splits(events).size(), 1)
	assert_eq(battle.stacks[4].get_total_hp(), battle.stacks[4].count * 10)


# --- The new half ---------------------------------------------------------------------------

func test_the_new_half_has_the_same_effects_and_the_next_turn_after_the_old_one() -> void:
	var battle := _battle([_made(&"men", 5, HERO)], [_pack(10)])
	var old := battle.stacks[3]
	old.statuses.apply(old, &"atk_down", Ids.STAT_ATK, -2, 1.0, 1)
	old.statuses.apply(old, &"ini_down", Ids.STAT_INI, -5, 1.0, 3)
	battle.sync_initiative(old)
	battle.deal_damage(old, 1)
	var half := battle.stacks[4]
	assert_eq([half.get_stat(Ids.STAT_ATK), half.get_stat(Ids.STAT_INI), battle.timeline.get_ini(4)], [3, 5, 5])
	assert_eq(battle.timeline.get_next_at(4), battle.timeline.get_next_at(3))
	var order := battle.preview_turns(8)
	assert_eq(order.find(4), order.find(3) + 1)
	half.statuses.clear(half)
	assert_eq([half.get_stat(Ids.STAT_ATK), old.get_stat(Ids.STAT_ATK)], [5, 3], "each half has its own copy")


func test_healing_brings_back_at_most_66_percent_of_the_start() -> void:
	var battle := _battle([_made(&"men", 5, HERO)], [_pack(12)])
	battle.deal_damage(battle.stacks[3], 20)
	for unit_id: int in [3, 4]:
		battle.stacks[unit_id].heal(1000)
		assert_eq(battle.stacks[unit_id].count, 8, "66% of 12")


func test_the_card_cycle_does_not_wait_for_a_half_whose_stack_had_its_turn() -> void:
	var battle := _battle([_pack(10, HERO), _made(&"men", 5, HERO)], [_made(&"foe", 5, ENEMY)],
		{2: Vector2i(8, 6)})
	_run_to(battle, 2)
	assert_true(battle.get_cycle_waiting().has(2))
	battle.deal_damage(battle.stacks[2], 1)
	assert_false(battle.get_cycle_waiting().has(5), "it split during its own turn")


# --- After the battle -----------------------------------------------------------------------

func test_the_player_never_gains_creatures_from_a_split() -> void:
	# losses per half after the split into 7 and 7 -> creatures left of the 10 at the start
	for case: Array in [[0, 0, 10], [3, 2, 9], [7, 2, 5], [2, 7, 5], [7, 7, 0]]:
		var battle := _battle([_pack(10, HERO), _made(&"men", 5, HERO)], [_made(&"foe", 5, ENEMY)])
		battle.deal_damage(battle.stacks[2], 1)
		battle.stacks[2].take_damage(battle.stacks[2].top_hp + 10 * (case[0] - 1) if case[0] > 0 else 0)
		battle.stacks[5].take_damage(10 * case[1])
		battle.is_battle_over = true
		battle.outcome = HERO
		assert_eq(battle.get_result().counts_left, {&"pack": case[2], &"men": 5} as Dictionary[StringName, int], str(case))


func test_gold_and_xp_count_the_stack_from_before_the_split() -> void:
	var battle := _battle([_made(&"men", 5, HERO)], [_pack(12)])
	battle.deal_damage(battle.stacks[3], 20)
	battle.deal_damage(battle.stacks[3], 1000)
	battle.deal_damage(battle.stacks[4], 1000)
	battle.is_battle_over = true
	battle.outcome = HERO
	var result := battle.get_result()
	assert_eq(GameState.victory_gold(result, _rules), roundi(_rules.battle_gold_fraction * 12 * 100))
	assert_almost_eq(result.killed_enemy_power,
		12.0 * PowerRating.creature_power(battle.stacks[3].type, _rules), 0.001)


func test_auto_combat_lists_the_halves_as_one_stack() -> void:
	var battle := _battle([_pack(100, HERO)], [_made(&"foe", 1, ENEMY)])
	battle.deal_damage(battle.stacks[2], 200)
	assert_eq([battle.stacks[2].count, battle.stacks[4].count], [53, 53])
	_rules.auto_loss_min = 0.5
	_rules.auto_loss_max = 0.5
	var result := AutoCombat.resolve(battle)
	assert_true(result.player_won)
	assert_false(result.losses.has(4))
	assert_eq(battle.get_result().counts_left[&"pack"], 100 - result.losses[2], "100 is what 53 + 53 counts as")
	assert_eq(battle.stacks[2].count + battle.stacks[4].count, 100 - result.losses[2])
