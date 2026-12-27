extends GutTest
# M10-T2: the initiative timeline (ROADMAP 4b.4.3).
#   interval      = timeline_scale / INI   (1000 / INI: INI 8 -> 125, INI 12 -> 83.33, INI 16 -> 62.5)
#   first turn at = random in [0, interval]
#   after a turn  : next_at += interval;  wait: += interval / 2;  delay: += interval;  act now: next_at = now
#   INI change    : remaining = (next_at - now) * old_INI / new_INI
#   Ties: higher INI, then the player's side, then lower id.
# Hand-checked cases start from a known position: act_now() at time 0 puts every unit at next_at 0, so the
# numbers below come only from the rules above, not from the random start.

const EPS := 0.0001

var _rules: RulesConfig


func before_all():
	_rules = Content.load_default().rules


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


## Adds units ({id, side, ini}) with a seeded Rng.
func _timeline(units: Array, seed_value: int = 1) -> Timeline:
	var timeline := Timeline.new()
	var rng := _rng(seed_value)
	for unit: Dictionary in units:
		timeline.add_unit(unit.id, unit.side, unit.ini, rng, _rules)
	return timeline


## Same, then every unit at next_at 0 (a known start for hand-checked numbers).
func _zeroed(units: Array) -> Timeline:
	var timeline := _timeline(units)
	for unit: Dictionary in units:
		timeline.act_now(unit.id)
	return timeline


func _hero(unit_id: int, ini: int) -> Dictionary:
	return {"id": unit_id, "side": Ids.SIDE_HERO, "ini": ini}


func _enemy(unit_id: int, ini: int) -> Dictionary:
	return {"id": unit_id, "side": Ids.SIDE_ENEMY, "ini": ini}


## Plays one turn: next_unit then end_turn. Returns the unit id.
func _play(timeline: Timeline) -> int:
	var unit_id := timeline.next_unit()
	timeline.end_turn(unit_id, _rules)
	return unit_id


func _play_turns(timeline: Timeline, count: int) -> Array[int]:
	var order: Array[int] = []
	for i in count:
		order.append(_play(timeline))
	return order


## Everything a timeline holds, to prove a call changed nothing.
func _snapshot(timeline: Timeline) -> Dictionary:
	var units := {}
	for unit_id: int in timeline.get_unit_ids():
		units[unit_id] = [timeline.get_next_at(unit_id), timeline.get_ini(unit_id)]
	return {"now": timeline.now, "active": timeline.get_active_unit(), "units": units}


# --- rules numbers ---

func test_timeline_scale_comes_from_the_rules_file():
	assert_eq(_rules.timeline_scale, 1000.0)
	var rules: RulesConfig = _rules.duplicate()
	rules.timeline_scale = 0.0
	assert_true(Array(rules.validate()).any(func(p: String) -> bool: return p.begins_with("timeline_scale")),
		"a missing timeline_scale fails validate()")


func test_interval_is_scale_over_ini():
	assert_almost_eq(Timeline.interval_for(8, _rules), 125.0, EPS)
	assert_almost_eq(Timeline.interval_for(12, _rules), 1000.0 / 12.0, EPS)
	assert_almost_eq(Timeline.interval_for(16, _rules), 62.5, EPS)
	var rules: RulesConfig = _rules.duplicate()
	rules.timeline_scale = 500.0
	assert_almost_eq(Timeline.interval_for(8, rules), 62.5, EPS, "reads the scale, not a fixed 1000")


func test_ini_below_one_counts_as_one():
	assert_almost_eq(Timeline.interval_for(0, _rules), 1000.0, EPS)
	assert_almost_eq(Timeline.interval_for(-3, _rules), 1000.0, EPS)
	var timeline := _timeline([_hero(1, 0)])
	assert_eq(timeline.get_ini(1), 1)


# --- first turn ---

func test_first_turn_is_within_one_interval_and_uses_one_roll_per_unit():
	var starts := {}
	for seed_value in 30:
		var rng := _rng(seed_value)
		var probe := _rng(seed_value)
		var timeline := Timeline.new()
		timeline.add_unit(1, Ids.SIDE_HERO, 8, rng, _rules)
		timeline.add_unit(2, Ids.SIDE_ENEMY, 12, rng, _rules)
		var first := timeline.get_next_at(1)
		var second := timeline.get_next_at(2)
		assert_almost_eq(first, probe.range_float(0.0, 125.0), EPS, "seed %d: unit 1 = first roll" % seed_value)
		assert_almost_eq(second, probe.range_float(0.0, 1000.0 / 12.0), EPS, "seed %d: unit 2 = second roll" % seed_value)
		assert_eq(rng.get_state(), probe.get_state(), "seed %d: exactly one roll per unit" % seed_value)
		assert_between(first, 0.0, 125.0)
		assert_between(second, 0.0, 1000.0 / 12.0)
		starts[snappedf(first, 0.001)] = true
	assert_gt(starts.size(), 25, "the start offset is random, not a fixed value")


func test_a_unit_added_mid_battle_starts_after_now():
	var timeline := _zeroed([_hero(1, 10)])
	_play_turns(timeline, 5)
	var now := timeline.now
	timeline.add_unit(9, Ids.SIDE_ENEMY, 10, _rng(4), _rules)
	assert_between(timeline.get_next_at(9), now, now + 100.0)


func test_same_seed_gives_the_same_order():
	var units := [_hero(1, 8), _hero(2, 12), _enemy(3, 9), _enemy(4, 5)]
	var a := _play_turns(_timeline(units, 77), 60)
	var b := _play_turns(_timeline(units, 77), 60)
	var c := _play_turns(_timeline(units, 78), 60)
	assert_eq(a, b)
	assert_ne(a, c, "another seed gives another start, so another order")


# --- how often units act ---

func test_ini_12_acts_3_times_for_every_2_of_ini_8_over_a_long_battle():
	# 3 intervals of INI 12 = 2 intervals of INI 8 = 250 time units. In every 250-unit window each unit acts
	# exactly that many times, whatever the random start, and the totals stay at 3:2.
	for seed_value in 10:
		var timeline := _timeline([_hero(1, 12), _enemy(2, 8)], seed_value)
		var windows := 400
		var per_window: Array[Dictionary] = []
		for w in windows:
			per_window.append({1: 0, 2: 0})
		var total := {1: 0, 2: 0}
		while true:
			var unit_id := timeline.next_unit()
			if timeline.now >= windows * 250.0:
				break
			per_window[int(timeline.now / 250.0)][unit_id] += 1
			total[unit_id] += 1
			timeline.end_turn(unit_id, _rules)
		for w in windows:
			assert_eq(per_window[w], {1: 3, 2: 2}, "seed %d window %d" % [seed_value, w])
		assert_eq(total, {1: 1200, 2: 800}, "seed %d totals over %d turns" % [seed_value, total[1] + total[2]])


func test_ini_10_acts_twice_for_every_turn_of_ini_5():
	for seed_value in 10:
		var timeline := _timeline([_enemy(1, 5), _hero(2, 10)], seed_value)
		var counts := {1: 0, 2: 0}
		for unit_id in _play_turns(timeline, 300):
			counts[unit_id] += 1
		# Over 300 turns the counts can be one off 100 / 200, depending on where the first turns fall.
		assert_between(counts[1], 99, 101, "seed %d" % seed_value)
		assert_between(counts[2] - 2 * counts[1], -2, 2, "seed %d: %s" % [seed_value, counts])


func test_end_turn_adds_one_interval_and_next_unit_sets_now():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 12)])
	# Both at 0: unit 2 has the higher INI.
	assert_eq(timeline.next_unit(), 2)
	assert_almost_eq(timeline.now, 0.0, EPS)
	assert_eq(timeline.get_active_unit(), 2)
	timeline.end_turn(2, _rules)
	assert_almost_eq(timeline.get_next_at(2), 83.3333, EPS)
	assert_eq(timeline.get_active_unit(), -1)
	assert_eq(_play(timeline), 1)
	assert_almost_eq(timeline.get_next_at(1), 125.0, EPS)
	assert_eq(timeline.next_unit(), 2)
	assert_almost_eq(timeline.now, 83.3333, EPS, "now jumps to the next_at of the unit whose turn starts")


# --- ties ---

func test_tie_goes_to_higher_ini_first():
	var timeline := _zeroed([_hero(1, 6), _enemy(2, 9), _hero(3, 7)])
	assert_eq(_play_turns(timeline, 3), [2, 3, 1])


func test_tie_with_same_ini_goes_to_the_player_side():
	var timeline := _zeroed([_enemy(1, 8), _hero(2, 8)])
	assert_eq(_play(timeline), 2, "hero before enemy even with a higher id")


func test_tie_with_same_ini_and_side_goes_to_lower_id():
	var timeline := _zeroed([_enemy(5, 8), _enemy(3, 8), _hero(9, 8), _hero(4, 8)])
	assert_eq(_play_turns(timeline, 4), [4, 9, 3, 5])


func test_ties_use_current_ini_after_a_change():
	var timeline := _zeroed([_hero(1, 8), _hero(2, 8)])
	timeline.set_initiative(2, 10)  # remaining is 0 for both, so both stay at 0
	assert_eq(_play(timeline), 2)


func test_tie_survives_float_rounding():
	# Unit 1 reaches 250 by adding 1000/12 three times, unit 2 by adding 250 once. Floats may differ in the last
	# bit; it is still a tie, so INI 12 goes first even though unit 2 is on the player's side.
	var timeline := _zeroed([_enemy(1, 12), _hero(2, 4)])
	assert_eq(_play_turns(timeline, 6), [1, 2, 1, 1, 1, 2])


# --- wait ---

func test_wait_acts_again_half_an_interval_later():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 4)])
	assert_eq(timeline.next_unit(), 1)
	timeline.wait(1, _rules)
	assert_almost_eq(timeline.get_next_at(1), 62.5, EPS)
	assert_eq(timeline.get_active_unit(), -1, "wait ends the turn")
	# Unit 2 (at 0) goes to 250; unit 1 acts at 62.5 and 187.5, both before unit 2 again.
	assert_eq(_play_turns(timeline, 3), [2, 1, 1])
	assert_almost_eq(timeline.get_next_at(1), 62.5 + 125.0 + 125.0, EPS, "after the wait, full intervals again")


func test_wait_is_not_a_skip():
	# Without wait unit 1 would act at 0, 125, 250; with one wait at 0 it acts at 0, 62.5, 187.5.
	var timeline := _zeroed([_hero(1, 8)])
	assert_eq(timeline.next_unit(), 1)
	timeline.wait(1, _rules)
	assert_eq(timeline.next_unit(), 1)
	assert_almost_eq(timeline.now, 62.5, EPS)


# --- act now and delay ---

func test_act_now_makes_a_unit_next():
	var timeline := _zeroed([_hero(1, 10), _enemy(2, 10), _hero(3, 4)])
	assert_eq(_play_turns(timeline, 3), [1, 2, 3])  # all at 0: INI 10 hero, INI 10 enemy, INI 4
	# Times now: 1 at 100, 2 at 100, 3 at 250.
	assert_eq(timeline.next_unit(), 1)
	assert_almost_eq(timeline.now, 100.0, EPS)
	timeline.act_now(3)  # the commander plays "act now" on unit 3 during unit 1's turn
	assert_almost_eq(timeline.get_next_at(3), 100.0, EPS)
	timeline.end_turn(1, _rules)
	# 2 and 3 both at 100: the tie rule still applies, and unit 2 has the higher INI.
	assert_eq(_play_turns(timeline, 2), [2, 3])
	assert_almost_eq(timeline.get_next_at(3), 350.0, EPS, "after acting it continues from now with its own interval")


func test_act_now_beats_a_unit_that_was_due_sooner():
	var timeline := _zeroed([_hero(1, 10), _enemy(2, 5), _hero(3, 2)])
	_play_turns(timeline, 3)  # 1 at 100, 2 at 200, 3 at 500
	assert_eq(timeline.next_unit(), 1)  # now = 100
	timeline.act_now(3)
	timeline.end_turn(1, _rules)  # unit 1 to 200
	assert_eq(_play_turns(timeline, 3), [3, 1, 2], "3 at 100 first; then 1 and 2 tie at 200 and INI 10 wins")


func test_act_now_on_the_active_unit_changes_nothing():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 8)])
	assert_eq(timeline.next_unit(), 1)
	var before := _snapshot(timeline)
	timeline.act_now(1)
	assert_eq(_snapshot(timeline), before)


func test_delay_pushes_back_one_full_interval_without_ending_a_turn():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 10)])
	assert_eq(timeline.next_unit(), 2)  # now 0
	timeline.delay(1, _rules)
	assert_almost_eq(timeline.get_next_at(1), 125.0, EPS)
	assert_eq(timeline.get_active_unit(), 2, "delaying another unit does not end the active turn")
	timeline.end_turn(2, _rules)  # unit 2 to 100
	assert_eq(_play_turns(timeline, 3), [2, 1, 2], "2 at 100, 1 at 125, 2 at 200")


func test_delay_uses_the_current_ini():
	var timeline := _zeroed([_enemy(1, 8)])
	timeline.set_initiative(1, 4)
	timeline.delay(1, _rules)
	assert_almost_eq(timeline.get_next_at(1), 250.0, EPS)


func test_a_unit_is_delayed_once_until_it_has_taken_a_turn():
	for waits: bool in [false, true]:
		var timeline := _zeroed([_hero(1, 8), _enemy(2, 10)])
		assert_eq(timeline.next_unit(), 2)
		assert_false(timeline.is_delayed(1))
		timeline.delay(1, _rules)
		assert_true(timeline.is_delayed(1))
		assert_true(timeline.copy().is_delayed(1), "a preview copy knows too")
		timeline.set_initiative(1, 4)
		timeline.act_now(1)
		assert_true(timeline.is_delayed(1), "other effects do not lift it")
		var before := _snapshot(timeline)
		timeline.delay(1, _rules)
		assert_push_error("already delayed")
		assert_eq(_snapshot(timeline), before)
		timeline.end_turn(2, _rules)
		assert_eq(timeline.next_unit(), 1)
		if waits:
			timeline.wait(1, _rules)
		else:
			timeline.end_turn(1, _rules)
		assert_false(timeline.is_delayed(1), "it had its turn")
		var next_at := timeline.get_next_at(1)
		timeline.delay(1, _rules)
		assert_almost_eq(timeline.get_next_at(1), next_at + 250.0, EPS)


# --- INI changes ---

func test_haste_rescales_the_time_still_to_wait():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 10)])
	assert_eq(_play(timeline), 2)  # now 0, unit 2 to 100
	assert_eq(_play(timeline), 1)  # now 0, unit 1 to 125
	assert_eq(timeline.next_unit(), 2)  # now 100
	# Unit 1 has 25 left at INI 8. Haste to 16: 25 * 8 / 16 = 12.5 left.
	timeline.set_initiative(1, 16)
	assert_almost_eq(timeline.get_next_at(1), 112.5, EPS)
	assert_eq(timeline.get_ini(1), 16)
	timeline.end_turn(2, _rules)
	assert_eq(_play(timeline), 1)
	assert_almost_eq(timeline.get_next_at(1), 112.5 + 62.5, EPS, "its next interval uses the new INI")


func test_slow_rescales_the_wait_up():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 20)])
	assert_eq(_play(timeline), 2)  # unit 2 to 50
	assert_eq(_play(timeline), 1)  # unit 1 to 125
	assert_eq(timeline.next_unit(), 2)  # now 50: unit 1 has 75 left
	timeline.set_initiative(1, 4)  # 75 * 8 / 4 = 150 left
	assert_almost_eq(timeline.get_next_at(1), 200.0, EPS)
	timeline.set_initiative(1, 8)  # the effect ends: 150 * 4 / 8 = 75 left, back where it was
	assert_almost_eq(timeline.get_next_at(1), 125.0, EPS)


func test_ini_change_on_the_active_unit_only_changes_its_next_interval():
	var timeline := _zeroed([_hero(1, 8)])
	assert_eq(timeline.next_unit(), 1)
	timeline.set_initiative(1, 10)
	assert_almost_eq(timeline.get_next_at(1), 0.0, EPS)
	timeline.end_turn(1, _rules)
	assert_almost_eq(timeline.get_next_at(1), 100.0, EPS)


func test_ini_change_to_zero_counts_as_one():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 10)])
	assert_eq(_play(timeline), 2)
	assert_eq(_play(timeline), 1)  # unit 1 to 125
	assert_eq(timeline.next_unit(), 2)  # now 100, 25 left
	timeline.set_initiative(1, 0)  # 25 * 8 / 1 = 200 left
	assert_eq(timeline.get_ini(1), 1)
	assert_almost_eq(timeline.get_next_at(1), 300.0, EPS)


func test_haste_moves_a_unit_forward_on_the_preview_at_once():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 10)])
	_play_turns(timeline, 2)  # 2 to 100, 1 to 125
	assert_eq(timeline.preview_turns(3, _rules), [2, 1, 2])
	timeline.set_initiative(1, 16)  # 125 -> 62.5
	assert_eq(timeline.preview_turns(3, _rules), [1, 2, 1])


# --- removing units ---

func test_removed_unit_loses_its_future_turns():
	var timeline := _zeroed([_hero(1, 12), _enemy(2, 8), _enemy(3, 8)])
	timeline.remove_unit(2)
	assert_false(timeline.has_unit(2))
	assert_eq(timeline.get_unit_ids(), [1, 3])
	assert_false(timeline.preview_turns(20, _rules).has(2))
	assert_false(_play_turns(timeline, 20).has(2))


func test_unit_dying_on_its_own_turn_ends_that_turn():
	var timeline := _zeroed([_hero(1, 12), _enemy(2, 8)])
	assert_eq(timeline.next_unit(), 1)
	timeline.remove_unit(1)  # killed by retaliation
	assert_eq(timeline.get_active_unit(), -1)
	assert_eq(timeline.next_unit(), 2)


func test_empty_timeline_has_no_next_unit_and_no_preview():
	var timeline := Timeline.new()
	assert_eq(timeline.next_unit(), -1)
	assert_eq(timeline.preview_turns(12, _rules), [])
	var one := _zeroed([_hero(1, 8)])
	one.remove_unit(1)
	assert_eq(one.next_unit(), -1)


# --- previews ---

func test_preview_turns_matches_the_turns_that_follow():
	for seed_value in 20:
		var units := [_hero(1, 8), _hero(2, 12), _enemy(3, 9), _enemy(4, 5), _hero(5, 3)]
		var timeline := _timeline(units, seed_value)
		_play_turns(timeline, seed_value)  # start from a different point each time
		var preview := timeline.preview_turns(12, _rules)
		assert_eq(preview.size(), 12)
		assert_eq(preview, _play_turns(timeline, 12), "seed %d" % seed_value)


func test_preview_turns_changes_nothing():
	var timeline := _timeline([_hero(1, 8), _hero(2, 12), _enemy(3, 9)], 5)
	_play_turns(timeline, 7)
	var before := _snapshot(timeline)
	var first := timeline.preview_turns(12, _rules)
	assert_eq(_snapshot(timeline), before, "between turns")
	assert_eq(timeline.preview_turns(12, _rules), first, "same preview twice")
	timeline.next_unit()
	var during := _snapshot(timeline)
	timeline.preview_turns(30, _rules)
	assert_eq(_snapshot(timeline), during, "during a turn")


func test_fast_unit_can_appear_more_than_once_in_the_preview():
	# INI 20 (every 50) vs INI 5 (every 200) from a tie at 0: unit 1 at 0, 50, 100, 150, 200 (wins the tie with
	# unit 2 at 200 on INI), 250, ...; unit 2 at 0, 200, 400.
	var timeline := _zeroed([_hero(1, 20), _enemy(2, 5)])
	assert_eq(timeline.preview_turns(12, _rules), [1, 2, 1, 1, 1, 1, 2, 1, 1, 1, 1, 2])


func test_preview_during_a_turn_starts_with_the_active_unit():
	var timeline := _zeroed([_hero(1, 10), _enemy(2, 10), _hero(3, 4)])
	_play_turns(timeline, 3)  # 1 and 2 at 100, 3 at 250
	assert_eq(timeline.next_unit(), 1)  # now 100
	timeline.act_now(3)  # 3 ties at 100 with the active unit; the active unit still comes first
	var preview := timeline.preview_turns(4, _rules)
	assert_eq(preview, [1, 2, 3, 1])
	timeline.end_turn(1, _rules)
	assert_eq(_play_turns(timeline, 3), preview.slice(1))


func test_preview_count_zero_or_less_is_empty():
	var timeline := _zeroed([_hero(1, 8)])
	assert_eq(timeline.preview_turns(0, _rules), [])
	assert_eq(timeline.preview_turns(-2, _rules), [])


func test_preview_with_a_card_on_a_copy_does_not_change_the_battle():
	# What the bar shows when hovering a card: copy, apply the card's timeline effect to the copy, preview it.
	var timeline := _zeroed([_hero(1, 8), _hero(2, 10), _enemy(3, 5), _enemy(4, 4)])
	assert_eq(_play_turns(timeline, 4), [2, 1, 3, 4])  # now 2 at 100, 1 at 125, 3 at 200, 4 at 250
	assert_eq(timeline.next_unit(), 2)  # unit 2 (the commander) is playing its turn at 100
	var before := _snapshot(timeline)
	var real_preview := timeline.preview_turns(6, _rules)
	assert_eq(real_preview, [2, 1, 2, 3, 1, 4])
	var haste := timeline.copy()
	haste.set_initiative(4, 16)  # 150 left -> 37.5: unit 4 at 137.5
	assert_eq(haste.preview_turns(6, _rules), [2, 1, 4, 4, 2, 3])
	var stall := timeline.copy()
	stall.delay(1, _rules)  # unit 1 from 125 to 250
	assert_eq(stall.preview_turns(6, _rules), [2, 2, 3, 1, 4, 2])
	var ambush := timeline.copy()
	ambush.act_now(4)  # unit 4 at 100, right after the turn in progress
	assert_eq(ambush.preview_turns(6, _rules), [2, 4, 1, 2, 3, 1])
	assert_eq(_snapshot(timeline), before, "the battle's timeline is untouched")
	assert_eq(timeline.preview_turns(6, _rules), real_preview)


func test_copy_is_deep_both_ways():
	var timeline := _timeline([_hero(1, 8), _enemy(2, 10)], 2)
	timeline.next_unit()
	var copied := timeline.copy()
	assert_eq(_snapshot(copied), _snapshot(timeline))
	var before := _snapshot(timeline)
	copied.set_initiative(1, 3)
	copied.delay(2, _rules)
	copied.end_turn(copied.get_active_unit(), _rules)
	copied.remove_unit(2)
	copied.add_unit(7, Ids.SIDE_ENEMY, 5, _rng(1), _rules)
	assert_eq(_snapshot(timeline), before, "changing the copy leaves the original alone")
	var copy_state := _snapshot(copied)
	timeline.end_turn(timeline.get_active_unit(), _rules)
	timeline.set_initiative(2, 20)
	assert_eq(_snapshot(copied), copy_state, "changing the original leaves the copy alone")


# --- bad input ---

func test_adding_a_unit_twice_is_an_error_and_uses_no_roll():
	var rng := _rng(3)
	var timeline := Timeline.new()
	timeline.add_unit(1, Ids.SIDE_HERO, 8, rng, _rules)
	var state := rng.get_state()
	var at := timeline.get_next_at(1)
	timeline.add_unit(1, Ids.SIDE_ENEMY, 12, rng, _rules)
	assert_push_error("already on the timeline")
	assert_eq(rng.get_state(), state)
	assert_eq(timeline.get_next_at(1), at)
	assert_eq(timeline.get_ini(1), 8)


func test_adding_with_bad_side_rng_or_rules_is_an_error():
	var timeline := Timeline.new()
	timeline.add_unit(1, &"neutral", 8, _rng(1), _rules)
	assert_push_error("unknown side")
	timeline.add_unit(2, Ids.SIDE_HERO, 8, null, _rules)
	assert_push_error("needs an Rng")
	timeline.add_unit(3, Ids.SIDE_HERO, 8, _rng(1), null)
	assert_push_error("needs an Rng")
	var rules: RulesConfig = _rules.duplicate()
	rules.timeline_scale = 0.0
	timeline.add_unit(4, Ids.SIDE_HERO, 8, _rng(1), rules)
	assert_push_error("timeline_scale must be above 0")
	assert_eq(timeline.get_unit_ids(), [])


func test_calls_on_a_unit_not_on_the_timeline_are_errors():
	var timeline := _zeroed([_hero(1, 8)])
	var before := _snapshot(timeline)
	timeline.remove_unit(5)
	timeline.act_now(5)
	timeline.delay(5, _rules)
	timeline.set_initiative(5, 10)
	assert_eq(timeline.get_next_at(5), 0.0)
	assert_eq(timeline.get_ini(5), 0)
	for i in 6:
		assert_push_error("is not on the timeline")
	assert_false(timeline.has_unit(5))
	assert_eq(_snapshot(timeline), before)


func test_ending_the_turn_of_a_unit_that_is_not_active_is_an_error():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 8)])
	var before := _snapshot(timeline)
	timeline.end_turn(1, _rules)
	assert_push_error("is not the active unit")
	timeline.wait(2, _rules)
	assert_push_error("is not the active unit")
	assert_eq(_snapshot(timeline), before)
	assert_eq(timeline.next_unit(), 1)
	timeline.end_turn(2, _rules)
	assert_push_error("is not the active unit")
	assert_eq(timeline.get_active_unit(), 1)


func test_next_unit_during_a_turn_is_an_error():
	var timeline := _zeroed([_hero(1, 8), _enemy(2, 8)])
	assert_eq(timeline.next_unit(), 1)
	assert_eq(timeline.next_unit(), -1)
	assert_push_error("still in progress")
	assert_eq(timeline.get_active_unit(), 1)


func test_missing_rules_are_errors():
	var timeline := _zeroed([_hero(1, 8)])
	assert_eq(timeline.next_unit(), 1)
	var before := _snapshot(timeline)
	timeline.end_turn(1, null)
	timeline.delay(1, null)
	assert_eq(timeline.preview_turns(5, null), [])
	assert_eq(Timeline.interval_for(8, null), 0.0)
	for i in 4:
		assert_push_error("needs RulesConfig")
	assert_eq(_snapshot(timeline), before)


# --- The units of the game ---

func test_fast_units_of_the_game_get_more_turns_than_slow_ones() -> void:
	var units := Content.load_default().units
	var timeline := Timeline.new()
	var rng := Rng.new()
	rng.set_seed(5)
	var ids: Array[StringName] = [&"swordsman", &"skirmisher", &"rogue"]
	for i in ids.size():
		timeline.add_unit(i + 1, Ids.SIDE_HERO, (units.get_by_id(ids[i]) as UnitTypeData).ini, rng, _rules)
	var turns := timeline.preview_turns(90, _rules)
	assert_gt(turns.count(2), turns.count(1) * 2, "a Skirmisher acts more than twice as often as a Swordsman")
	assert_gt(turns.count(3), turns.count(2), "and a Rogue more often still")
