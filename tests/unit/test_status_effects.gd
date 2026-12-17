extends GutTest
# M1-T6: status effects (buffs and debuffs), ROADMAP section 2 and the M1-T6 acceptance:
#   - a +5 ATK for 2 rounds buff applies, lasts exactly 2 of the owner's turns, then is gone;
#   - stacking two buffs of the same kind refreshes duration instead of doubling [PLACEHOLDER rule];
#   - Defend (+50% DEF and RES, from RulesConfig.defend_multiplier) expires at the unit's next turn.
# Duration rule (src/core/status_effects.gd): an effect for N turns covers the owner's next N turns and
# is removed when the owner's turn after those starts. Defend covers 0 turns: it ends at the next turn start.
# Stats used (ROADMAP section 2 "Starting stats"):
#   Knight HP 40, ATK 12, DEF 10, RES 4, SPD 3, MOV 3
#   Goblin HP 18, ATK 8, DEF 4, RES 2, SPD 5

const ATK_UP := &"atk_up"
const DEF_DOWN := &"def_down"
const MOV_UP := &"mov_up"
const HP_UP := &"max_hp_up"

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func _hero(unit_id: int, id: StringName) -> UnitState:
	return UnitState.from_data(unit_id, _content.heroes.get_by_id(id), Ids.SIDE_HERO)


func _enemy(unit_id: int, id: StringName) -> UnitState:
	return UnitState.from_data(unit_id, _content.enemies.get_by_id(id), Ids.SIDE_ENEMY)


func _knight() -> UnitState:
	return _hero(1, &"knight")


func _goblin() -> UnitState:
	return _enemy(2, &"goblin")


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


## +5 ATK for 2 turns: the buff from the acceptance check.
func _apply_atk_buff(unit: UnitState, turns: int = 2, add: int = 5) -> bool:
	return unit.statuses.apply(unit, ATK_UP, Ids.STAT_ATK, add, 1.0, turns)


# --- The +5 ATK for 2 rounds buff -------------------------------------------------------------------------

func test_atk_buff_applies_at_once():
	var knight := _knight()
	assert_true(_apply_atk_buff(knight))
	# 12 + 5 = 17
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17, "ATK 12 + 5")
	assert_eq(knight.get_base_stat(Ids.STAT_ATK), 12, "base stat untouched")
	assert_true(knight.statuses.has_effect(ATK_UP))
	assert_true(knight.has_modifier(ATK_UP), "the buff is a modifier on the unit with source = kind")
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 2)


func test_atk_buff_lasts_exactly_two_of_the_owners_turns_then_is_gone():
	var knight := _knight()
	_apply_atk_buff(knight)

	var removed := knight.statuses.on_owner_turn_start(knight)
	assert_eq(removed, [] as Array[StringName], "turn 1: nothing ends")
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17, "turn 1: buffed")
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 1)

	removed = knight.statuses.on_owner_turn_start(knight)
	assert_eq(removed, [] as Array[StringName], "turn 2: nothing ends")
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17, "turn 2: still buffed")
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 0, "turn 2 is the last covered turn")

	removed = knight.statuses.on_owner_turn_start(knight)
	assert_eq(removed, [ATK_UP] as Array[StringName], "turn 3: the buff ends as the turn starts")
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12, "turn 3: back to base ATK 12")
	assert_false(knight.statuses.has_effect(ATK_UP))
	assert_false(knight.has_modifier(ATK_UP), "its modifier is removed from the unit too")
	assert_eq(knight.statuses.get_turns_left(ATK_UP), -1)
	assert_true(knight.statuses.is_empty())

	removed = knight.statuses.on_owner_turn_start(knight)
	assert_eq(removed, [] as Array[StringName], "turn 4: nothing left to remove")
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)


func test_atk_buff_counts_owner_turns_not_rounds_in_a_seeded_battle():
	# Knight (unit 1) and Goblin (unit 2) take turns in the order Initiative gives each round. The buff
	# goes on the knight before round 1. Whatever the order, the knight has it on exactly its first 2 turns
	# and the goblin's turns never count it down.
	var knight := _knight()
	var goblin := _goblin()
	var units: Array[UnitState] = [knight, goblin]
	var by_id: Dictionary[int, UnitState] = {1: knight, 2: goblin}
	_apply_atk_buff(knight)
	var initiative := Initiative.new()
	var rng := _rng(7)
	var knight_atk_by_turn: Array[int] = []
	var goblin_turns := 0
	for round_number in 4:
		initiative.start_round(units, rng, _rules)
		var id := initiative.next_unit(by_id)
		while id != -1:
			var actor: UnitState = by_id[id]
			actor.statuses.on_owner_turn_start(actor)
			if actor == knight:
				knight_atk_by_turn.append(knight.get_stat(Ids.STAT_ATK))
			else:
				goblin_turns += 1
				assert_eq(knight.statuses.get_turns_left(ATK_UP) >= 0, knight_atk_by_turn.size() < 3,
					"the buff is on between the knight's turns until its 3rd turn starts")
			id = initiative.next_unit(by_id)
	assert_eq(knight_atk_by_turn, [17, 17, 12, 12] as Array[int], "buffed on exactly 2 of the knight's 4 turns")
	assert_eq(goblin_turns, 4)


func test_buff_applied_in_the_middle_of_a_round_still_covers_two_owner_turns():
	# The goblin acts first and puts the buff on the knight during its turn (for example an ally card in
	# a later milestone). The knight's turn later in the same round is the first covered turn.
	var knight := _knight()
	_apply_atk_buff(knight)
	knight.statuses.on_owner_turn_start(knight) # round 1, after the goblin
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17)
	knight.statuses.on_owner_turn_start(knight) # round 2
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17)
	knight.statuses.on_owner_turn_start(knight) # round 3
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)


func test_atk_buff_raises_damage_only_while_active():
	# Knight on goblin, physical power 100, distance 1 (Damage.expected_damage, no randomness):
	#   buffed:   17 * 100 / 100 - 4 / 2 = 15
	#   unbuffed: 12 * 100 / 100 - 4 / 2 = 10
	var knight := _knight()
	var goblin := _goblin()
	_apply_atk_buff(knight)
	knight.statuses.on_owner_turn_start(knight)
	assert_almost_eq(Damage.expected_damage(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, _rules), 15.0, 0.0001)
	knight.statuses.on_owner_turn_start(knight)
	knight.statuses.on_owner_turn_start(knight)
	assert_almost_eq(Damage.expected_damage(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, _rules), 10.0, 0.0001)


func test_one_turn_effect_covers_only_the_next_turn():
	# +1 MOV for 1 turn (the "+1 MOV this round" starter card shape): MOV 3 -> 4 for one turn.
	var knight := _knight()
	assert_true(knight.statuses.apply(knight, MOV_UP, Ids.STAT_MOV, 1, 1.0, 1))
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_MOV), 4, "covered turn")
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_MOV), 3, "gone at the next turn")


# --- Refresh, not stack (placeholder rule) -----------------------------------------------------------------

func test_same_buff_twice_refreshes_duration_instead_of_doubling():
	var knight := _knight()
	_apply_atk_buff(knight)
	knight.statuses.on_owner_turn_start(knight) # 1 turn left
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 1)
	assert_true(_apply_atk_buff(knight), "the second application is accepted")
	# 12 + 5 = 17, not 12 + 5 + 5 = 22.
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17, "not doubled")
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 2, "duration back to 2")
	assert_eq(knight.statuses.get_effects().size(), 1, "still one effect")
	# Refreshed: it covers 2 more turns from here.
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17)
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17)
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)


func test_same_buff_twice_at_once_is_not_doubled():
	var knight := _knight()
	_apply_atk_buff(knight)
	_apply_atk_buff(knight)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17, "12 + 5 once")
	assert_eq(knight.get_modifier_sources(), [ATK_UP] as Array[StringName])
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 2)


func test_refresh_with_a_shorter_duration_never_shortens():
	var knight := _knight()
	_apply_atk_buff(knight, 3)
	_apply_atk_buff(knight, 1)
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 3, "keeps the longer duration")


func test_refresh_with_new_values_replaces_the_old_ones():
	var knight := _knight()
	_apply_atk_buff(knight, 2, 5)
	_apply_atk_buff(knight, 2, 3)
	# 12 + 3 = 15: the newest amount, never 12 + 5 + 3.
	assert_eq(knight.get_stat(Ids.STAT_ATK), 15)


func test_refresh_moving_a_kind_to_another_stat_removes_the_old_stat():
	var knight := _knight()
	knight.statuses.apply(knight, &"blessing", Ids.STAT_ATK, 5, 1.0, 2)
	knight.statuses.apply(knight, &"blessing", Ids.STAT_DEF, 5, 1.0, 2)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12, "old stat back to base")
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15, "DEF 10 + 5")


func test_refreshing_a_max_hp_buff_does_not_cost_hp():
	# Knight max HP 40 + 10 = 50, healed to 50. Refreshing must not clamp HP down to 40 on the way.
	var knight := _knight()
	knight.statuses.apply(knight, HP_UP, Ids.STAT_MAX_HP, 10, 1.0, 2)
	knight.heal(10)
	assert_eq(knight.current_hp, 50)
	knight.statuses.apply(knight, HP_UP, Ids.STAT_MAX_HP, 10, 1.0, 2)
	assert_eq(knight.current_hp, 50, "HP kept through the refresh")
	assert_eq(knight.get_max_hp(), 50)


func test_different_kinds_stack():
	# Two different kinds on the same stat both count: 12 + 5 + 2 = 19.
	var knight := _knight()
	_apply_atk_buff(knight)
	knight.statuses.apply(knight, &"war_cry", Ids.STAT_ATK, 2, 1.0, 1)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 19)
	knight.statuses.on_owner_turn_start(knight)
	knight.statuses.on_owner_turn_start(knight)
	# war_cry (1 turn) is gone, atk_up (2 turns) is on its last turn: 12 + 5 = 17.
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17)
	assert_false(knight.statuses.has_effect(&"war_cry"))


# --- Debuffs -------------------------------------------------------------------------------------------------

func test_def_debuff_on_an_enemy_lowers_damage_taken_stat_and_expires():
	# -3 DEF on the goblin for 2 of its turns: DEF 4 - 3 = 1.
	# Knight on goblin, physical 100: 12 - 1 / 2 = 11.5 while debuffed, 12 - 4 / 2 = 10 after.
	var knight := _knight()
	var goblin := _goblin()
	assert_true(goblin.statuses.apply(goblin, DEF_DOWN, Ids.STAT_DEF, -3, 1.0, 2))
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 1)
	assert_almost_eq(Damage.expected_damage(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, _rules), 11.5, 0.0001)
	goblin.statuses.on_owner_turn_start(goblin)
	goblin.statuses.on_owner_turn_start(goblin)
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 1, "still on during the goblin's 2nd turn")
	goblin.statuses.on_owner_turn_start(goblin)
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 4, "gone at its 3rd turn")
	assert_almost_eq(Damage.expected_damage(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, _rules), 10.0, 0.0001)


func test_debuff_never_takes_a_stat_below_zero():
	var goblin := _goblin()
	goblin.statuses.apply(goblin, DEF_DOWN, Ids.STAT_DEF, -10, 1.0, 1)
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 0, "DEF 4 - 10 stops at 0")


func test_multiplier_effect():
	# x0.5 SPD (a slow): Goblin SPD 5 * 0.5 = 2.5 -> round 3 (Godot rounds half away from zero).
	var goblin := _goblin()
	goblin.statuses.apply(goblin, &"slow", Ids.STAT_SPD, 0, 0.5, 1)
	assert_eq(goblin.get_stat(Ids.STAT_SPD), 3)


# --- Defend ----------------------------------------------------------------------------------------------------

func test_defend_multiplier_comes_from_the_rules_data():
	assert_almost_eq(_rules.defend_multiplier, 1.5, 0.0001, "data/rules/default_rules.tres: +50%")


func test_defend_raises_def_and_res_by_half():
	# Knight DEF 10 * 1.5 = 15, RES 4 * 1.5 = 6. Other stats untouched.
	var knight := _knight()
	assert_true(knight.statuses.apply_defend(knight, _rules))
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15)
	assert_eq(knight.get_stat(Ids.STAT_RES), 6)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)
	assert_true(knight.statuses.has_effect(StatusEffects.DEFEND))
	assert_eq(knight.statuses.get_turns_left(StatusEffects.DEFEND), 0, "ends at the next turn start")


func test_defend_lasts_through_enemy_turns_and_expires_at_the_units_next_turn():
	# The knight defends on its turn. The goblin's turns in between do not touch it (each unit counts its
	# own turns). Goblin on knight, physical 100: 8 - 15 / 2 = 0.5 -> min damage 1 while defending,
	# 8 - 10 / 2 = 3 after.
	var knight := _knight()
	var goblin := _goblin()
	knight.statuses.on_owner_turn_start(knight) # the knight's turn starts...
	knight.statuses.apply_defend(knight, _rules) # ...and it defends
	goblin.statuses.on_owner_turn_start(goblin) # goblin's turn
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15, "still defending during the goblin's turn")
	assert_almost_eq(Damage.expected_damage(goblin, knight, 100, Ids.DAMAGE_PHYSICAL, 1, _rules), 1.0, 0.0001)
	goblin.statuses.on_owner_turn_start(goblin) # goblin acts again (next round, before the knight)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15, "still defending")
	var removed := knight.statuses.on_owner_turn_start(knight) # the knight's next turn
	assert_eq(removed, [StatusEffects.DEFEND] as Array[StringName])
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10, "Defend expired at the knight's next turn")
	assert_eq(knight.get_stat(Ids.STAT_RES), 4)
	assert_false(knight.statuses.has_effect(StatusEffects.DEFEND))
	assert_almost_eq(Damage.expected_damage(goblin, knight, 100, Ids.DAMAGE_PHYSICAL, 1, _rules), 3.0, 0.0001)


func test_defend_twice_does_not_stack():
	# 10 * 1.5 = 15, not 10 * 1.5 * 1.5 = 22.5.
	var knight := _knight()
	knight.statuses.apply_defend(knight, _rules)
	knight.statuses.apply_defend(knight, _rules)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15)
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10)


func test_defend_uses_the_rules_multiplier_not_a_fixed_number():
	var rules: RulesConfig = _rules.duplicate()
	rules.defend_multiplier = 2.0
	var knight := _knight()
	knight.statuses.apply_defend(knight, rules)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 20, "DEF 10 * 2")
	assert_eq(knight.get_stat(Ids.STAT_RES), 8, "RES 4 * 2")


func test_defend_and_a_def_buff_combine():
	# (DEF 10 + 5) * 1.5 = 22.5 -> round 23. Defend ends first, the buff stays its 2 turns.
	var knight := _knight()
	knight.statuses.apply(knight, &"def_up", Ids.STAT_DEF, 5, 1.0, 2)
	knight.statuses.apply_defend(knight, _rules)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 23)
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15, "Defend gone, +5 left")
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15)
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10)


# --- Other units, other modifiers, clear, HUD copies -----------------------------------------------------------

func test_effects_are_per_unit():
	var knight := _knight()
	var goblin := _goblin()
	_apply_atk_buff(knight)
	goblin.statuses.on_owner_turn_start(goblin)
	goblin.statuses.on_owner_turn_start(goblin)
	goblin.statuses.on_owner_turn_start(goblin)
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 2, "the goblin's turns never count the knight's buff")
	assert_eq(goblin.get_stat(Ids.STAT_ATK), 8, "goblin untouched")


func test_expiry_leaves_modifiers_from_other_sources_alone():
	var knight := _knight()
	knight.set_modifier(&"equipment", Ids.STAT_ATK, 1)
	_apply_atk_buff(knight, 1)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 18, "12 + 1 + 5")
	knight.statuses.on_owner_turn_start(knight)
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 13, "12 + 1: only the buff went away")
	assert_eq(knight.get_modifier_sources(), [&"equipment"] as Array[StringName])


func test_clear_removes_every_effect_and_restores_stats():
	var knight := _knight()
	_apply_atk_buff(knight)
	knight.statuses.apply_defend(knight, _rules)
	knight.set_modifier(&"equipment", Ids.STAT_ATK, 1)
	var removed := knight.statuses.clear(knight)
	assert_eq(removed, [ATK_UP, StatusEffects.DEFEND] as Array[StringName], "in the order applied")
	assert_true(knight.statuses.is_empty())
	assert_eq(knight.get_stat(Ids.STAT_ATK), 13, "12 + 1 (equipment stays)")
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10)
	assert_eq(knight.get_stat(Ids.STAT_RES), 4)


func test_remove_one_effect():
	var knight := _knight()
	_apply_atk_buff(knight)
	knight.statuses.apply_defend(knight, _rules)
	assert_true(knight.statuses.remove(knight, ATK_UP))
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15, "Defend stays")
	assert_false(knight.statuses.remove(knight, ATK_UP), "already gone")


func test_expired_max_hp_buff_lowers_hp_to_the_base_max():
	# Max HP 40 + 10 for 1 turn, healed to 50. When it ends, HP drops to the new max 40.
	var knight := _knight()
	knight.statuses.apply(knight, HP_UP, Ids.STAT_MAX_HP, 10, 1.0, 1)
	knight.heal(10)
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.current_hp, 50)
	knight.statuses.on_owner_turn_start(knight)
	assert_eq(knight.get_max_hp(), 40)
	assert_eq(knight.current_hp, 40)


func test_get_effects_returns_copies_in_apply_order():
	var knight := _knight()
	_apply_atk_buff(knight)
	knight.statuses.apply_defend(knight, _rules)
	var effects := knight.statuses.get_effects()
	assert_eq(effects.size(), 2)
	assert_eq(effects[0].kind, ATK_UP)
	assert_eq(effects[0].stats, [Ids.STAT_ATK] as Array[StringName])
	assert_eq(effects[0].add, 5)
	assert_eq(effects[0].turns_left, 2)
	assert_eq(effects[1].kind, StatusEffects.DEFEND)
	assert_eq(effects[1].stats, [Ids.STAT_DEF, Ids.STAT_RES] as Array[StringName])
	assert_almost_eq(effects[1].mult, 1.5, 0.0001)
	effects[0].turns_left = 99
	effects[0].stats.append(Ids.STAT_SPD)
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 2, "changing a copy changes nothing")
	assert_eq(knight.statuses.get_effects()[0].stats.size(), 1)


func test_copy_for_battle_starts_without_effects():
	var knight := _knight()
	_apply_atk_buff(knight)
	var copy := knight.copy_for_battle()
	assert_true(copy.statuses.is_empty())
	assert_eq(copy.get_stat(Ids.STAT_ATK), 12)


# --- Bad input (programmer errors) -----------------------------------------------------------------------------

func test_apply_rejects_zero_turns():
	var knight := _knight()
	assert_false(_apply_atk_buff(knight, 0))
	assert_push_error("turns must be at least 1")
	assert_true(knight.statuses.is_empty())
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)


func test_apply_rejects_an_unknown_stat():
	var knight := _knight()
	assert_false(knight.statuses.apply(knight, ATK_UP, &"luck", 5, 1.0, 2))
	assert_push_error("unknown stat 'luck'")
	assert_true(knight.statuses.is_empty())


func test_apply_rejects_an_empty_kind():
	var knight := _knight()
	assert_false(knight.statuses.apply(knight, &"", Ids.STAT_ATK, 5, 1.0, 2))
	assert_push_error("kind is empty")
	assert_true(knight.statuses.is_empty())


func test_apply_rejects_a_negative_multiplier():
	var knight := _knight()
	assert_false(knight.statuses.apply(knight, ATK_UP, Ids.STAT_ATK, 0, -1.0, 2))
	assert_push_error("mult must not be negative")
	assert_true(knight.statuses.is_empty())


func test_apply_refuses_the_defend_kind():
	var knight := _knight()
	assert_false(knight.statuses.apply(knight, StatusEffects.DEFEND, Ids.STAT_DEF, 0, 1.5, 1))
	assert_push_error("use apply_defend()")
	assert_true(knight.statuses.is_empty())


func test_apply_defend_without_rules_is_an_error():
	var knight := _knight()
	assert_false(knight.statuses.apply_defend(knight, null))
	assert_push_error("rules is null")
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10)


func test_another_units_statuses_are_refused():
	# The knight's StatusEffects must never put modifiers on the goblin.
	var knight := _knight()
	var goblin := _goblin()
	assert_false(knight.statuses.apply(goblin, ATK_UP, Ids.STAT_ATK, 5, 1.0, 2))
	assert_push_error("does not own this StatusEffects")
	assert_eq(goblin.get_stat(Ids.STAT_ATK), 8)
	assert_true(knight.statuses.is_empty())


func test_null_owner_is_an_error():
	var statuses := StatusEffects.new()
	assert_eq(statuses.on_owner_turn_start(null), [] as Array[StringName])
	assert_push_error("owner is null")


# --- Round effects (M3-T2: cards and abilities) ----------------------------------------------------------------
# Round rule [PLACEHOLDER]: an effect for N rounds is active from now to the end of round (current + N - 1).
# Owner turns never count it down; on_round_end() removes it.

func test_round_effect_applies_at_once_and_ignores_owner_turns():
	var knight := _knight()
	assert_true(knight.statuses.apply_for_rounds(knight, MOV_UP, Ids.STAT_MOV, 1, 1.0, 3, 1))
	assert_eq(knight.get_stat(Ids.STAT_MOV), 4, "MOV 3 + 1")
	assert_eq(knight.statuses.get_until_round(MOV_UP), 3, "played in round 3 for 1 round: ends with round 3")
	assert_eq(knight.statuses.get_turns_left(MOV_UP), -1, "not counted in turns")
	for i in 4:
		assert_eq(knight.statuses.on_owner_turn_start(knight), [] as Array[StringName], "turn %d removes nothing" % i)
	assert_eq(knight.get_stat(Ids.STAT_MOV), 4, "still active after 4 owner turns")


func test_round_effect_ends_with_its_last_round():
	var knight := _knight()
	knight.statuses.apply_for_rounds(knight, ATK_UP, Ids.STAT_ATK, 3, 1.0, 1, 2) # rounds 1 and 2
	assert_eq(knight.statuses.on_round_end(knight, 1), [] as Array[StringName], "round 1 ends: still on")
	assert_eq(knight.get_stat(Ids.STAT_ATK), 15, "12 + 3")
	assert_eq(knight.statuses.on_round_end(knight, 2), [ATK_UP] as Array[StringName], "round 2 ends: removed")
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)
	assert_true(knight.statuses.is_empty())


func test_round_end_leaves_turn_effects_alone():
	var knight := _knight()
	_apply_atk_buff(knight) # turn-counted
	knight.statuses.apply_defend(knight, _rules)
	knight.statuses.apply_for_rounds(knight, MOV_UP, Ids.STAT_MOV, 1, 1.0, 1, 1)
	assert_eq(knight.statuses.on_round_end(knight, 1), [MOV_UP] as Array[StringName])
	assert_true(knight.statuses.has_effect(ATK_UP))
	assert_true(knight.statuses.has_effect(StatusEffects.DEFEND))
	assert_eq(knight.statuses.get_until_round(ATK_UP), 0, "turn effects report 0")


func test_round_effect_refresh_keeps_the_later_end_and_new_values():
	var knight := _knight()
	knight.statuses.apply_for_rounds(knight, ATK_UP, Ids.STAT_ATK, 3, 1.0, 1, 3) # to round 3
	knight.statuses.apply_for_rounds(knight, ATK_UP, Ids.STAT_ATK, 2, 1.0, 2, 1) # to round 2
	assert_eq(knight.get_stat(Ids.STAT_ATK), 14, "new value replaces: 12 + 2, never 12 + 5")
	assert_eq(knight.statuses.get_until_round(ATK_UP), 3, "a refresh never shortens")
	knight.statuses.apply_for_rounds(knight, ATK_UP, Ids.STAT_ATK, 2, 1.0, 3, 2) # to round 4
	assert_eq(knight.statuses.get_until_round(ATK_UP), 4)


func test_round_effect_replaces_the_timing_of_a_turn_effect_of_the_same_kind():
	var knight := _knight()
	_apply_atk_buff(knight, 2, 5)
	knight.statuses.apply_for_rounds(knight, ATK_UP, Ids.STAT_ATK, 3, 1.0, 1, 1)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 15, "12 + 3")
	assert_eq(knight.statuses.get_until_round(ATK_UP), 1)
	assert_eq(knight.statuses.on_owner_turn_start(knight), [] as Array[StringName], "no longer counted in turns")
	assert_eq(knight.statuses.on_round_end(knight, 1), [ATK_UP] as Array[StringName])
	_apply_atk_buff(knight, 2, 5)
	assert_eq(knight.statuses.get_turns_left(ATK_UP), 2, "and back to turns when a turn effect comes next")


func test_apply_for_rounds_rejects_bad_input():
	var knight := _knight()
	assert_false(knight.statuses.apply_for_rounds(knight, ATK_UP, Ids.STAT_ATK, 3, 1.0, 1, 0))
	assert_push_error("current_round and rounds must be at least 1")
	assert_false(knight.statuses.apply_for_rounds(knight, ATK_UP, Ids.STAT_ATK, 3, 1.0, 0, 1))
	assert_push_error("current_round and rounds must be at least 1")
	assert_false(knight.statuses.apply_for_rounds(knight, StatusEffects.DEFEND, Ids.STAT_DEF, 3, 1.0, 1, 1))
	assert_push_error("must not be empty or 'defend'")
	assert_false(knight.statuses.apply_for_rounds(knight, ATK_UP, &"luck", 3, 1.0, 1, 1))
	assert_push_error("unknown stat 'luck'")
	assert_false(knight.statuses.apply_for_rounds(_goblin(), ATK_UP, Ids.STAT_ATK, 3, 1.0, 1, 1))
	assert_push_error("does not own this StatusEffects")
	assert_true(knight.statuses.is_empty())
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)
