extends GutTest
# M1-T6: status effects (buffs and debuffs), ROADMAP section 2 and the M1-T6 acceptance:
#   - a +5 ATK for 2 turns buff applies, lasts exactly 2 of the owner's turns, then is gone;
#   - stacking two buffs of the same kind refreshes duration instead of doubling [PLACEHOLDER rule];
#   - Defend (+50% DEF, from RulesConfig.defend_multiplier) expires at the unit's next turn.
# Duration rule (src/core/status_effects.gd): an effect for N turns covers the owner's next N turns and
# is removed when the owner's turn after those starts. Defend covers 0 turns: it ends at the next turn start.
# The knight is one champion with ATK 12, DEF 10, INI 8, MOV 3; the goblins are a stack of 10 with ATK 8, DEF 4,
# INI 10 (made here, so balance changes do not move the numbers).

const ATK_UP := &"atk_up"
const DEF_DOWN := &"def_down"
const MOV_UP := &"mov_up"

var _rules: RulesConfig


func before_all():
	_rules = Content.load_default().rules


func _stack(unit_id: int, id: StringName, side: StringName, count: int, stats: Dictionary) -> StackState:
	var type := UnitTypeData.new()
	type.id = id
	type.hp = 40
	type.dmg_min = 3
	type.dmg_max = 3
	for stat: String in stats:
		type.set(stat, stats[stat])
	return StackState.from_type(unit_id, type, side, count)


func _knight() -> StackState:
	return _stack(1, &"knight", Ids.SIDE_HERO, 1, {"atk": 12, "def": 10, "ini": 8, "mov": 3})


func _goblin() -> StackState:
	return _stack(2, &"goblin", Ids.SIDE_ENEMY, 10, {"atk": 8, "def": 4, "ini": 10, "mov": 4})


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


## +5 ATK for 2 turns: the buff from the acceptance check.
func _apply_atk_buff(unit: StackState, turns: int = 2, add: int = 5) -> bool:
	return unit.statuses.apply(unit, ATK_UP, Ids.STAT_ATK, add, 1.0, turns)


# --- The +5 ATK for 2 turns buff -------------------------------------------------------------------------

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


func test_atk_buff_counts_owner_turns_on_the_timeline():
	# Knight (INI 8) and goblins (INI 10) take turns in the order the Timeline gives. The buff goes on the knight
	# before its first turn: it has it on exactly its first 2 turns, and the goblins' turns never count it down.
	var knight := _knight()
	var goblin := _goblin()
	_apply_atk_buff(knight)
	var timeline := Timeline.new()
	var rng := _rng(7)
	for unit in [knight, goblin]:
		timeline.add_unit(unit.unit_id, unit.side, unit.get_stat(Ids.STAT_INI), rng, _rules)
	var knight_atk_by_turn: Array[int] = []
	var goblin_turns := 0
	while knight_atk_by_turn.size() < 4:
		var actor := knight if timeline.next_unit() == 1 else goblin
		actor.statuses.on_owner_turn_start(actor)
		if actor == knight:
			knight_atk_by_turn.append(knight.get_stat(Ids.STAT_ATK))
		else:
			goblin_turns += 1
			assert_eq(knight.statuses.get_turns_left(ATK_UP) >= 0, knight_atk_by_turn.size() < 3,
				"the buff is on between the knight's turns until its 3rd turn starts")
		timeline.end_turn(actor.unit_id, _rules)
	assert_eq(knight_atk_by_turn, [17, 17, 12, 12] as Array[int], "buffed on exactly 2 of the knight's 4 turns")
	assert_gt(goblin_turns, 3, "the faster goblins acted in between")


func test_buff_applied_between_turns_still_covers_two_owner_turns():
	# An ally puts the buff on the knight during its own turn. The knight's next turn is the first covered one.
	var knight := _knight()
	_apply_atk_buff(knight)
	knight.statuses.on_owner_turn_start(knight) # turn 1
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17)
	knight.statuses.on_owner_turn_start(knight) # turn 2
	assert_eq(knight.get_stat(Ids.STAT_ATK), 17)
	knight.statuses.on_owner_turn_start(knight) # turn 3
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)


func test_atk_buff_raises_damage_only_while_active():
	# Knight on goblins, damage 3 (Damage.expected_stack_damage, no randomness), 5% per point of ATK over DEF:
	#   buffed:   3 * (1 + 0.05 * (17 - 4)) = 4.95
	#   unbuffed: 3 * (1 + 0.05 * (12 - 4)) = 4.2
	var knight := _knight()
	var goblin := _goblin()
	_apply_atk_buff(knight)
	knight.statuses.on_owner_turn_start(knight)
	assert_almost_eq(Damage.expected_stack_damage(knight, goblin, 1, false, 1.0, _rules), 4.95, 0.0001)
	knight.statuses.on_owner_turn_start(knight)
	knight.statuses.on_owner_turn_start(knight)
	assert_almost_eq(Damage.expected_stack_damage(knight, goblin, 1, false, 1.0, _rules), 4.2, 0.0001)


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
	assert_true(knight.has_modifier(ATK_UP))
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
	# Knight on goblins: 3 * (1 + 0.05 * (12 - 1)) = 4.65 while debuffed, 3 * (1 + 0.05 * (12 - 4)) = 4.2 after.
	var knight := _knight()
	var goblin := _goblin()
	assert_true(goblin.statuses.apply(goblin, DEF_DOWN, Ids.STAT_DEF, -3, 1.0, 2))
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 1)
	assert_almost_eq(Damage.expected_stack_damage(knight, goblin, 1, false, 1.0, _rules), 4.65, 0.0001)
	goblin.statuses.on_owner_turn_start(goblin)
	goblin.statuses.on_owner_turn_start(goblin)
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 1, "still on during the goblin's 2nd turn")
	goblin.statuses.on_owner_turn_start(goblin)
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 4, "gone at its 3rd turn")
	assert_almost_eq(Damage.expected_stack_damage(knight, goblin, 1, false, 1.0, _rules), 4.2, 0.0001)


func test_debuff_never_takes_a_stat_below_zero():
	var goblin := _goblin()
	goblin.statuses.apply(goblin, DEF_DOWN, Ids.STAT_DEF, -10, 1.0, 1)
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 0, "DEF 4 - 10 stops at 0")


func test_multiplier_effect():
	# x0.25 INI (a slow): goblin INI 10 * 0.25 = 2.5 -> round 3 (Godot rounds half away from zero).
	var goblin := _goblin()
	goblin.statuses.apply(goblin, &"slow", Ids.STAT_INI, 0, 0.25, 1)
	assert_eq(goblin.get_stat(Ids.STAT_INI), 3)


# --- Defend ----------------------------------------------------------------------------------------------------

func test_defend_multiplier_comes_from_the_rules_data():
	assert_almost_eq(_rules.defend_multiplier, 1.5, 0.0001, "data/rules/default_rules.tres: +50%")


func test_defend_raises_def_by_half():
	# Knight DEF 10 * 1.5 = 15. Other stats untouched.
	var knight := _knight()
	assert_true(knight.statuses.apply_defend(knight, _rules))
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)
	assert_true(knight.statuses.has_effect(StatusEffects.DEFEND))
	assert_eq(knight.statuses.get_turns_left(StatusEffects.DEFEND), 0, "ends at the next turn start")


func test_defend_lasts_through_enemy_turns_and_expires_at_the_units_next_turn():
	# The knight defends on its turn. The goblin's turns in between do not touch it (each unit counts its
	# own turns). 10 goblins with damage 3 on the knight: 30 * (1 + 0.05 * (8 - 15)) = 19.5 while defending,
	# 30 * (1 + 0.05 * (8 - 10)) = 27 after.
	var knight := _knight()
	var goblin := _goblin()
	knight.statuses.on_owner_turn_start(knight) # the knight's turn starts...
	knight.statuses.apply_defend(knight, _rules) # ...and it defends
	goblin.statuses.on_owner_turn_start(goblin) # goblin's turn
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15, "still defending during the goblin's turn")
	assert_almost_eq(Damage.expected_stack_damage(goblin, knight, 1, false, 1.0, _rules), 19.5, 0.0001)
	goblin.statuses.on_owner_turn_start(goblin) # goblin acts again (before the knight)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15, "still defending")
	var removed := knight.statuses.on_owner_turn_start(knight) # the knight's next turn
	assert_eq(removed, [StatusEffects.DEFEND] as Array[StringName])
	assert_eq(knight.get_stat(Ids.STAT_DEF), 10, "Defend expired at the knight's next turn")
	assert_false(knight.statuses.has_effect(StatusEffects.DEFEND))
	assert_almost_eq(Damage.expected_stack_damage(goblin, knight, 1, false, 1.0, _rules), 27.0, 0.0001)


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
	assert_true(knight.has_modifier(&"equipment"))
	assert_false(knight.has_modifier(ATK_UP))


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


func test_remove_one_effect():
	var knight := _knight()
	_apply_atk_buff(knight)
	knight.statuses.apply_defend(knight, _rules)
	assert_true(knight.statuses.remove(knight, ATK_UP))
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12)
	assert_eq(knight.get_stat(Ids.STAT_DEF), 15, "Defend stays")
	assert_false(knight.statuses.remove(knight, ATK_UP), "already gone")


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
	assert_eq(effects[1].stats, [Ids.STAT_DEF] as Array[StringName])
	assert_almost_eq(effects[1].mult, 1.5, 0.0001)
	effects[0].turns_left = 99
	effects[0].stats.append(Ids.STAT_INI)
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
