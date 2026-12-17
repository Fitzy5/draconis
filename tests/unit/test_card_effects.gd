extends GutTest
# M3-T2: card effects and arena restrictions (src/core/card_effects.gd). Acceptance:
#   - each of the 6 starter effects shows the exact change to the target;
#   - a card with allowed_arenas = [overworld] is rejected in a dungeon battle; same for unit abilities.
# Also the round rule that settles the M1-T6 placeholder: card and ability buffs last whole rounds,
# counting the round they are played in, so "+1 MOV to all allies this round" ends when the round ends,
# even for the hero who played it on its own turn (it no longer carries into that hero's next turn).
#
# Battles use the real data with "fixed" rules: every attack hits, no crit, no variance and a 1-sided
# initiative die, so the turn order is by SPD (ties: heroes first, then lower id).
# Party: Rogue (id 1), Knight (id 2), Cleric (id 3). Enemies: Goblin (id 4), Skeleton (id 5).
# Order every round: Rogue (SPD 9), Goblin (5), Knight (3), Cleric (3, higher id), Skeleton (2).
# Stats used (ROADMAP section 2 "Starting stats"):
#   Rogue  HP 26 ATK 10 DEF 5 MOV 5        Goblin   HP 18 ATK 8 DEF 4 fire 1.5
#   Knight HP 40 ATK 12 DEF 10 MOV 3       Skeleton HP 24 ATK 9 DEF 7 fire 1.5
#   Cleric HP 30 ATK 6 DEF 7 MOV 3         Cultist  HP 18 fire 0.5
# Starter cards (ROADMAP section 2 "Starter cards"): Battle Cry +3 ATK ally 2 rounds, Sunder -3 DEF enemy
# 2 rounds, Mend heal ally 10, Fire Bolt 8 fire damage, Rally +1 MOV all allies 1 round, Quick Draw draw 2.

const ROGUE := 1
const KNIGHT := 2
const CLERIC := 3
const GOBLIN := 4
const SKELETON := 5
const PARTY: Array[StringName] = [&"rogue", &"knight", &"cleric"]
const FOES: Array[StringName] = [&"goblin", &"skeleton"]
const NO_TARGET := CardEffects.NO_TARGET

var _content: Content
var _rules: RulesConfig
var _signalled: Array[Dictionary] = []


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func before_each():
	_signalled = []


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


func _card(id: StringName) -> CardData:
	var card: CardData = _content.cards.get_by_id(id)
	assert_not_null(card, "card %s should be in data/cards" % id)
	return card


## A copy of a starter card that may only be used in the given arenas (the original is never changed).
func _card_only_in(id: StringName, arenas: Array[StringName]) -> CardData:
	var card: CardData = _card(id).duplicate()
	card.allowed_arenas = arenas
	return card


## A copy of a unit definition with these abilities (the loaded definition is never changed).
func _with_abilities(definition: UnitData, abilities: Array[AbilityData]) -> UnitData:
	var copy: UnitData = definition.duplicate()
	copy.abilities = abilities
	return copy


func _ability(id: StringName, effect: StringName, target: StringName, amount: int,
		arenas: Array[StringName] = [Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON]) -> AbilityData:
	var ability := AbilityData.new()
	ability.id = id
	ability.display_name = String(id).capitalize()
	ability.effect = effect
	ability.target = target
	ability.amount = amount
	ability.allowed_arenas = arenas
	return ability


## A started battle. `hero_defs` / `enemy_defs` override the loaded definitions (for abilities).
func _battle(arena: StringName = Ids.ARENA_OVERWORLD, hero_defs: Array[UnitData] = [],
		enemy_defs: Array[EnemyData] = [], rules: RulesConfig = null) -> CombatState:
	var config := CombatState.Setup.new()
	config.arena = arena
	if hero_defs.is_empty():
		for id: StringName in PARTY:
			hero_defs.append(_content.heroes.get_by_id(id) as UnitData)
	for i in hero_defs.size():
		config.heroes.append(UnitState.from_data(i + 1, hero_defs[i], Ids.SIDE_HERO))
	if enemy_defs.is_empty():
		for id: StringName in FOES:
			enemy_defs.append(_content.enemies.get_by_id(id) as EnemyData)
	config.enemies = enemy_defs
	config.rng = _rng(7)
	config.rules = rules if rules != null else _fixed_rules()
	var state := CombatState.new()
	assert_true(state.setup(config), "setup should succeed")
	state.event_added.connect(func(event: Dictionary) -> void: _signalled.append(event))
	assert_true(state.start().ok, "start should succeed")
	return state


## A deck of the six starter cards plus `extra` more Quick Draws, built with the battle's Rng and
## with the first round's hand drawn.
func _give_deck(state: CombatState, extra: int = 4) -> Deck:
	var collection := CardCollection.new()
	for id: StringName in [&"battle_cry", &"sunder", &"mend", &"fire_bolt", &"rally", &"quick_draw"]:
		collection.add_card(id)
	for i in extra:
		collection.add_card(&"quick_draw")
	var deck := Deck.new()
	deck.build(collection, _content.cards, state.rng)
	deck.start_round(state.rules, state.rng)
	state.deck = deck
	return deck


func _wait_until_turn_of(state: CombatState, unit_id: int) -> void:
	for i in 100:
		if state.active_unit_id == unit_id or state.is_over():
			break
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok, "wait should be legal")
	assert_eq(state.active_unit_id, unit_id, "unit %d should get a turn" % unit_id)


## Everyone waits until the current round has ended and the next one has started.
func _finish_round(state: CombatState) -> void:
	var round_now := state.round_number
	for i in 100:
		if state.round_number != round_now or state.is_over():
			break
		assert_true(state.apply_action(CombatAction.wait(state.active_unit_id)).ok, "wait should be legal")
	assert_eq(state.round_number, round_now + 1, "round %d should end" % round_now)


## Everything a card or ability could change, compared by value.
func _snapshot(state: CombatState) -> Dictionary:
	var rows := {}
	for id: int in state.units:
		var unit := state.units[id]
		var effects := []
		for effect: StatusEffects.Effect in unit.statuses.get_effects():
			effects.append([effect.kind, effect.turns_left, effect.until_round, effect.add])
		var stats := []
		for stat: StringName in Ids.STATS:
			stats.append(unit.get_stat(stat))
		rows[id] = [unit.current_hp, unit.is_down, unit.grid_pos, stats, effects]
	var piles := []
	if state.deck != null:
		piles = [state.deck.draw_pile.duplicate(), state.deck.hand.duplicate(),
			state.deck.discard_pile.duplicate(), state.deck.energy]
	return {
		"phase": state.phase, "round": state.round_number, "active": state.active_unit_id,
		"moved": state.active_has_moved, "log": var_to_str(state.event_log), "rng": state.rng.get_state(),
		"units": rows, "deck": piles,
	}


## The card must be refused with `error` by can_play() and by apply(), and change nothing.
func _expect_card_rejected(state: CombatState, card: CardData, target_id: int, error: StringName, why: String) -> void:
	var before := _snapshot(state)
	var check := CardEffects.can_play(card, state, target_id)
	assert_false(check.ok, why + ": can_play should say no")
	assert_eq(check.error, error, why + ": can_play error")
	var result := CardEffects.apply(card, state, target_id)
	assert_false(result.ok, why + ": apply should be refused")
	assert_eq(result.error, error, why + ": apply error")
	assert_eq(result.events.size(), 0, why + ": no events")
	assert_eq(_snapshot(state), before, why + ": state unchanged")


## The ability action must be refused with `error` and change nothing (no event, no signal).
func _expect_ability_rejected(state: CombatState, action: CombatAction, error: StringName, why: String) -> void:
	var before := _snapshot(state)
	var signalled_before := _signalled.size()
	var result := state.apply_action(action)
	assert_false(result.ok, why + ": should be rejected")
	assert_eq(result.error, error, why + ": error")
	assert_eq(result.events.size(), 0, why + ": no events")
	assert_eq(_signalled.size(), signalled_before, why + ": nothing signalled")
	assert_eq(_snapshot(state), before, why + ": state unchanged")


func _play(state: CombatState, card: CardData, target_id: int) -> ActionResult:
	var result := CardEffects.apply(card, state, target_id)
	assert_true(result.ok, "%s on %d should be playable (%s)" % [card.id, target_id, result.error])
	return result


# --- Starter effect 1: Battle Cry, +3 ATK to an ally for 2 rounds ----------------------------

func test_battle_cry_gives_the_ally_plus_3_atk():
	var state := _battle()
	assert_eq(state.active_unit_id, ROGUE, "the Rogue acts first")
	var knight := state.units[KNIGHT]
	var result := _play(state, _card(&"battle_cry"), KNIGHT)
	# Knight ATK 12 + 3 = 15, for round 1 (now) and round 2.
	assert_eq(knight.get_stat(Ids.STAT_ATK), 15, "ATK 12 + 3")
	assert_eq(knight.get_base_stat(Ids.STAT_ATK), 12, "base stat untouched")
	assert_eq(result.events, [{"type": CombatState.EVENT_STATUS_ADDED, "unit_id": KNIGHT, "kind": &"atk_up",
		"stat": Ids.STAT_ATK, "add": 3, "until_round": 2}] as Array[Dictionary])
	for id: int in [ROGUE, CLERIC, GOBLIN, SKELETON]:
		assert_eq(state.units[id].get_stat(Ids.STAT_ATK), state.units[id].get_base_stat(Ids.STAT_ATK),
			"unit %d is not buffed" % id)


func test_battle_cry_lasts_this_round_and_the_next_then_is_gone():
	var state := _battle()
	var knight := state.units[KNIGHT]
	_play(state, _card(&"battle_cry"), KNIGHT)
	_wait_until_turn_of(state, KNIGHT)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 15, "round 1, Knight's turn: buffed")
	_finish_round(state)
	assert_eq(state.round_number, 2)
	_wait_until_turn_of(state, KNIGHT)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 15, "round 2, Knight's turn: still buffed")
	_finish_round(state)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 12, "round 3: gone")
	assert_false(knight.statuses.has_effect(&"atk_up"))
	var removals := state.event_log.filter(func(e: Dictionary) -> bool:
		return e["type"] == CombatState.EVENT_STATUS_REMOVED)
	assert_eq(removals, [{"type": CombatState.EVENT_STATUS_REMOVED, "unit_id": KNIGHT, "kind": &"atk_up"}],
		"removed once, at the end of round 2")
	var end_of_round_2 := state.event_log.find({"type": CombatState.EVENT_ROUND_ENDED, "round": 2})
	assert_eq(state.event_log[end_of_round_2 + 1], removals[0], "removed right after round 2 ended")


func test_battle_cry_on_the_player_itself_does_not_carry_past_the_second_round():
	# M1-T6 placeholder settled: before, a buff played on the hero's own turn also covered its next N turns,
	# so it lasted into round 3. Now it covers round 1 (the rest of this turn) and round 2 only.
	var state := _battle()
	var rogue := state.units[ROGUE]
	_play(state, _card(&"battle_cry"), ROGUE)
	assert_eq(rogue.get_stat(Ids.STAT_ATK), 13, "Rogue ATK 10 + 3 for the rest of this turn")
	_finish_round(state)
	assert_eq(state.active_unit_id, ROGUE, "round 2 starts with the Rogue")
	assert_eq(rogue.get_stat(Ids.STAT_ATK), 13, "round 2: still buffed")
	_finish_round(state)
	assert_eq(state.active_unit_id, ROGUE, "round 3 starts with the Rogue")
	assert_eq(rogue.get_stat(Ids.STAT_ATK), 10, "round 3: gone")


func test_battle_cry_twice_refreshes_instead_of_stacking():
	var state := _battle()
	var knight := state.units[KNIGHT]
	_play(state, _card(&"battle_cry"), KNIGHT)
	_finish_round(state)
	_play(state, _card(&"battle_cry"), KNIGHT)
	assert_eq(knight.get_stat(Ids.STAT_ATK), 15, "12 + 3, not 12 + 6")
	assert_eq(knight.statuses.get_until_round(&"atk_up"), 3, "played in round 2: lasts to the end of round 3")


func test_buffed_attack_deals_more_damage():
	var state := _battle()
	var goblin := state.units[GOBLIN]
	_play(state, _card(&"battle_cry"), ROGUE)
	# Rogue ATK 13 vs Goblin DEF 4: 13 - 4 / 2 = 11 (unbuffed it would be 10 - 2 = 8).
	assert_eq(Damage.expected_damage(state.units[ROGUE], goblin, 100, Ids.DAMAGE_PHYSICAL, 1, state.rules), 11.0)


# --- Starter effect 2: Sunder, -3 DEF to an enemy for 2 rounds -------------------------------

func test_sunder_takes_3_def_from_the_enemy():
	var state := _battle()
	var goblin := state.units[GOBLIN]
	var knight := state.units[KNIGHT]
	# Before: Knight vs Goblin = 12 - 4 / 2 = 10.
	assert_eq(Damage.expected_damage(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, state.rules), 10.0)
	var result := _play(state, _card(&"sunder"), GOBLIN)
	# Goblin DEF 4 - 3 = 1, so Knight vs Goblin = 12 - 1 / 2 = 11.5.
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 1, "DEF 4 - 3")
	assert_eq(Damage.expected_damage(knight, goblin, 100, Ids.DAMAGE_PHYSICAL, 1, state.rules), 11.5)
	assert_eq(result.events, [{"type": CombatState.EVENT_STATUS_ADDED, "unit_id": GOBLIN, "kind": &"def_down",
		"stat": Ids.STAT_DEF, "add": -3, "until_round": 2}] as Array[Dictionary])
	assert_eq(state.units[SKELETON].get_stat(Ids.STAT_DEF), 7, "the other enemy is untouched")


func test_sunder_lasts_two_rounds():
	var state := _battle()
	var goblin := state.units[GOBLIN]
	_play(state, _card(&"sunder"), GOBLIN)
	_finish_round(state)
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 1, "round 2: still sundered")
	_finish_round(state)
	assert_eq(goblin.get_stat(Ids.STAT_DEF), 4, "round 3: DEF back to 4")


func test_sunder_never_takes_def_below_zero():
	var state := _battle()
	_play(state, _card(&"sunder"), GOBLIN)
	_play(state, _card(&"sunder"), GOBLIN) # refreshes, never stacks to -6
	assert_eq(state.units[GOBLIN].get_stat(Ids.STAT_DEF), 1, "4 - 3, not 4 - 6")
	var weak: EnemyData = _content.enemies.get_by_id(&"wolf").duplicate()
	var wolf_state := _battle(Ids.ARENA_OVERWORLD, [], [weak])
	# Wolf DEF 3 - 3 = 0, and a bigger debuff would still stop at 0 (UnitState never goes below 0).
	_play(wolf_state, _card(&"sunder"), 4)
	assert_eq(wolf_state.units[4].get_stat(Ids.STAT_DEF), 0)


# --- Starter effect 3: Mend, heal an ally 10 HP ----------------------------------------------

func test_mend_heals_the_ally_10_hp():
	var state := _battle()
	var knight := state.units[KNIGHT]
	knight.take_damage(15) # 40 -> 25
	var result := _play(state, _card(&"mend"), KNIGHT)
	assert_eq(knight.current_hp, 35, "25 + 10")
	assert_eq(result.events, [{"type": CombatState.EVENT_HEALED, "unit_id": KNIGHT, "amount": 10, "hp": 35}]
		as Array[Dictionary])
	assert_eq(state.units[ROGUE].current_hp, 26, "nobody else healed")


func test_mend_never_heals_above_max_hp():
	var state := _battle()
	var knight := state.units[KNIGHT]
	knight.take_damage(5) # 40 -> 35
	var result := _play(state, _card(&"mend"), KNIGHT)
	assert_eq(knight.current_hp, 40, "35 + 10 stops at max 40")
	assert_eq(result.events[0]["amount"], 5, "only the 5 HP actually gained is reported")
	result = _play(state, _card(&"mend"), KNIGHT)
	assert_eq(knight.current_hp, 40)
	assert_eq(result.events[0]["amount"], 0, "full HP: nothing gained")


func test_mend_cannot_target_a_down_ally_or_an_enemy():
	var state := _battle()
	state.units[CLERIC].take_damage(30) # down
	assert_eq(CardEffects.valid_targets(_card(&"mend"), state), [ROGUE, KNIGHT] as Array[int])
	_expect_card_rejected(state, _card(&"mend"), CLERIC, ActionResult.ERR_INVALID_TARGET, "down ally")
	state.units[GOBLIN].take_damage(5)
	_expect_card_rejected(state, _card(&"mend"), GOBLIN, ActionResult.ERR_INVALID_TARGET, "enemy")


# --- Starter effect 4: Fire Bolt, deal 8 fire damage to an enemy -----------------------------

func test_fire_bolt_deals_8_fire_damage_times_the_weakness():
	var state := _battle()
	var goblin := state.units[GOBLIN]
	var result := _play(state, _card(&"fire_bolt"), GOBLIN)
	# Goblin is weak to fire (1.5): 8 * 1.5 = 12. 18 - 12 = 6. No DEF, RES, roll or crit.
	assert_eq(goblin.current_hp, 6, "18 - 12")
	assert_eq(result.events, [{"type": CombatState.EVENT_DAMAGED, "unit_id": GOBLIN, "amount": 12, "hp": 6}]
		as Array[Dictionary])
	assert_eq(state.units[SKELETON].current_hp, 24, "the other enemy is untouched")


func test_fire_bolt_against_a_fire_resistant_enemy():
	var state := _battle(Ids.ARENA_OVERWORLD, [], [_content.enemies.get_by_id(&"cultist") as EnemyData])
	var cultist := state.units[4]
	_play(state, _card(&"fire_bolt"), 4)
	# Cultist resists fire (0.5): 8 * 0.5 = 4. 18 - 4 = 14.
	assert_eq(cultist.current_hp, 14)


func test_fire_bolt_ignores_rng_and_defend():
	var state := _battle()
	var goblin := state.units[GOBLIN]
	goblin.statuses.apply_defend(goblin, state.rules)
	var rng_before := state.rng.get_state()
	_play(state, _card(&"fire_bolt"), GOBLIN)
	assert_eq(goblin.current_hp, 6, "still 12 damage while defending")
	assert_eq(state.rng.get_state(), rng_before, "nothing rolled")


func test_fire_bolt_can_down_an_enemy_and_it_then_is_no_target():
	var state := _battle()
	var goblin := state.units[GOBLIN]
	_play(state, _card(&"fire_bolt"), GOBLIN) # 18 -> 6
	var result := _play(state, _card(&"fire_bolt"), GOBLIN) # 12 more, only 6 left
	assert_eq(result.events, [
		{"type": CombatState.EVENT_DAMAGED, "unit_id": GOBLIN, "amount": 6, "hp": 0},
		{"type": CombatState.EVENT_WENT_DOWN, "unit_id": GOBLIN},
	] as Array[Dictionary])
	assert_true(goblin.is_down)
	assert_eq(CardEffects.valid_targets(_card(&"fire_bolt"), state), [SKELETON] as Array[int])
	_expect_card_rejected(state, _card(&"fire_bolt"), GOBLIN, ActionResult.ERR_INVALID_TARGET, "down enemy")


func test_card_damage_is_at_least_min_damage():
	var tough: EnemyData = _content.enemies.get_by_id(&"cultist").duplicate()
	tough.resistances = {Ids.DAMAGE_FIRE: 0.05}
	var state := _battle(Ids.ARENA_OVERWORLD, [], [tough])
	# 8 * 0.05 = 0.4, rounds to 0, raised to min_damage 1.
	assert_eq(state.rules.min_damage, 1)
	assert_eq(CardEffects.effect_damage(_card(&"fire_bolt"), state.units[4], state.rules), 1)
	_play(state, _card(&"fire_bolt"), 4)
	assert_eq(state.units[4].current_hp, 17)


# --- Starter effect 5: Rally, +1 MOV to all allies this round --------------------------------

func test_rally_gives_every_living_ally_plus_1_mov():
	var state := _battle()
	state.units[CLERIC].take_damage(30) # down: not an ally that can be buffed
	var result := _play(state, _card(&"rally"), NO_TARGET)
	assert_eq(state.units[ROGUE].get_stat(Ids.STAT_MOV), 6, "Rogue 5 + 1")
	assert_eq(state.units[KNIGHT].get_stat(Ids.STAT_MOV), 4, "Knight 3 + 1")
	assert_eq(state.units[CLERIC].get_stat(Ids.STAT_MOV), 3, "down Cleric unchanged")
	assert_eq(state.units[GOBLIN].get_stat(Ids.STAT_MOV), 4, "enemies unchanged")
	assert_eq(result.events, [
		{"type": CombatState.EVENT_STATUS_ADDED, "unit_id": ROGUE, "kind": &"mov_up", "stat": Ids.STAT_MOV,
			"add": 1, "until_round": 1},
		{"type": CombatState.EVENT_STATUS_ADDED, "unit_id": KNIGHT, "kind": &"mov_up", "stat": Ids.STAT_MOV,
			"add": 1, "until_round": 1},
	] as Array[Dictionary])


func test_rally_lets_the_active_hero_move_one_tile_further():
	var state := _battle()
	var before := state.get_reachable_tiles(ROGUE)
	_play(state, _card(&"rally"), NO_TARGET)
	var after := state.get_reachable_tiles(ROGUE)
	assert_eq(before.values().max(), 5, "MOV 5 reaches cost 5")
	assert_eq(after.values().max(), 6, "MOV 6 reaches cost 6")
	var far := Vector2i(6, 3) # Rogue starts at (0, 3): 6 steps right.
	assert_false(before.has(far))
	assert_true(after.has(far))
	assert_true(state.apply_action(CombatAction.move(ROGUE, far)).ok, "the Rogue can walk 6 tiles now")


func test_rally_ends_with_the_round_even_for_the_hero_who_played_it():
	# The M1-T6 placeholder this task settles: "+1 MOV this round" played on the Rogue's own turn used to
	# carry into the Rogue's next turn. With the round rule it is gone when round 1 ends.
	var state := _battle()
	_play(state, _card(&"rally"), NO_TARGET)
	_wait_until_turn_of(state, KNIGHT)
	assert_eq(state.units[KNIGHT].get_stat(Ids.STAT_MOV), 4, "the Knight still acts in round 1: MOV 4")
	assert_eq(state.get_reachable_tiles(KNIGHT).values().max(), 4)
	_finish_round(state)
	assert_eq(state.active_unit_id, ROGUE, "round 2: the Rogue's next turn")
	assert_eq(state.units[ROGUE].get_stat(Ids.STAT_MOV), 5, "Rally did not carry into the Rogue's next turn")
	assert_eq(state.units[KNIGHT].get_stat(Ids.STAT_MOV), 3)
	var end_of_round_1 := state.event_log.find({"type": CombatState.EVENT_ROUND_ENDED, "round": 1})
	assert_eq(state.event_log.slice(end_of_round_1 + 1, end_of_round_1 + 4), [
		{"type": CombatState.EVENT_STATUS_REMOVED, "unit_id": ROGUE, "kind": &"mov_up"},
		{"type": CombatState.EVENT_STATUS_REMOVED, "unit_id": KNIGHT, "kind": &"mov_up"},
		{"type": CombatState.EVENT_STATUS_REMOVED, "unit_id": CLERIC, "kind": &"mov_up"},
	], "removed when round 1 ends, before round 2 starts")


func test_rally_played_late_in_the_round_does_not_reach_the_next_round():
	# Played on the Knight's turn, after the Rogue already acted: the Rogue gets +1 MOV only until the end
	# of round 1, so it never moves with it (that is what "this round" means).
	var state := _battle()
	_wait_until_turn_of(state, KNIGHT)
	_play(state, _card(&"rally"), NO_TARGET)
	assert_eq(state.units[ROGUE].get_stat(Ids.STAT_MOV), 6)
	_finish_round(state)
	assert_eq(state.active_unit_id, ROGUE)
	assert_eq(state.units[ROGUE].get_stat(Ids.STAT_MOV), 5, "round 2: no Rally left")


# --- Starter effect 6: Quick Draw, draw 2 cards ----------------------------------------------

func test_quick_draw_draws_2_cards():
	var state := _battle()
	var deck := _give_deck(state)
	assert_eq(deck.hand.size(), 5)
	var next_two: Array[int] = []
	next_two.assign(deck.draw_pile.slice(0, 2))
	var hand_before := deck.hand.duplicate()
	var result := _play(state, _card(&"quick_draw"), NO_TARGET)
	assert_eq(deck.hand.size(), 7, "5 + 2")
	assert_eq(deck.hand.slice(0, 5), hand_before, "the old hand is kept")
	assert_eq(deck.hand.slice(5), next_two, "the top two of the draw pile")
	assert_eq(deck.draw_pile.size(), 3, "10 - 5 - 2")
	assert_eq(deck.total_cards(), deck.size(), "card count conserved")
	assert_eq(result.events.size(), 1)
	assert_eq(result.events[0]["type"], CombatState.EVENT_CARDS_DRAWN)
	assert_eq(result.events[0]["count"], 2)
	assert_eq(result.events[0]["instance_ids"], next_two)


func test_quick_draw_draws_fewer_when_the_piles_run_out():
	var state := _battle()
	var deck := _give_deck(state, 0) # 6 cards: 5 in hand, 1 left to draw, nothing discarded
	var result := _play(state, _card(&"quick_draw"), NO_TARGET)
	assert_eq(result.events[0]["count"], 1, "only one card was left")
	assert_eq(deck.hand.size(), 6)
	assert_eq(deck.total_cards(), 6)


func test_quick_draw_needs_a_deck():
	var state := _battle()
	assert_null(state.deck, "no deck until M3-T3 builds one")
	_expect_card_rejected(state, _card(&"quick_draw"), NO_TARGET, ActionResult.ERR_INVALID_ACTION, "no deck")


# --- Targets and when cards can be played ----------------------------------------------------

func test_valid_targets_for_each_target_type():
	var state := _battle()
	assert_eq(CardEffects.valid_targets(_card(&"battle_cry"), state), [ROGUE, KNIGHT, CLERIC] as Array[int], "ally")
	assert_eq(CardEffects.valid_targets(_card(&"sunder"), state), [GOBLIN, SKELETON] as Array[int], "enemy")
	assert_eq(CardEffects.valid_targets(_card(&"rally"), state), [] as Array[int], "all allies: no choice")
	assert_eq(CardEffects.valid_targets(_card(&"quick_draw"), state), [] as Array[int], "none: no choice")
	assert_eq(CardEffects.valid_targets(_card(&"battle_cry"), state, Ids.SIDE_ENEMY), [GOBLIN, SKELETON] as Array[int],
		"an ally of the enemy side is an enemy")


func test_card_on_the_wrong_side_or_unknown_unit_is_rejected():
	var state := _battle()
	_expect_card_rejected(state, _card(&"battle_cry"), GOBLIN, ActionResult.ERR_INVALID_TARGET, "buff on an enemy")
	_expect_card_rejected(state, _card(&"sunder"), KNIGHT, ActionResult.ERR_INVALID_TARGET, "debuff on an ally")
	_expect_card_rejected(state, _card(&"fire_bolt"), 99, ActionResult.ERR_INVALID_TARGET, "unknown unit")
	_expect_card_rejected(state, _card(&"mend"), NO_TARGET, ActionResult.ERR_INVALID_TARGET, "no target chosen")


func test_targets_that_need_no_choice_ignore_the_target_id():
	var state := _battle()
	_play(state, _card(&"rally"), GOBLIN)
	assert_eq(state.units[GOBLIN].get_stat(Ids.STAT_MOV), 4, "the id is ignored: enemies are not rallied")
	assert_eq(state.units[KNIGHT].get_stat(Ids.STAT_MOV), 4)


func test_cards_can_be_played_on_any_heros_turn_only():
	var state := _battle()
	assert_true(CardEffects.can_play(_card(&"battle_cry"), state, KNIGHT).ok, "Rogue's turn")
	_wait_until_turn_of(state, GOBLIN)
	_expect_card_rejected(state, _card(&"battle_cry"), KNIGHT, ActionResult.ERR_INVALID_ACTION, "Goblin's turn")
	_wait_until_turn_of(state, CLERIC)
	assert_true(CardEffects.can_play(_card(&"battle_cry"), state, KNIGHT).ok, "Cleric's turn")


func test_cards_cannot_be_played_once_the_battle_is_over():
	var state := _battle()
	state.units[GOBLIN].take_damage(99)
	state.units[SKELETON].take_damage(99)
	assert_true(state.apply_action(CombatAction.wait(ROGUE)).ok)
	assert_eq(state.phase, CombatState.Phase.VICTORY)
	_expect_card_rejected(state, _card(&"mend"), KNIGHT, ActionResult.ERR_BATTLE_OVER, "battle over")


func test_card_effects_reproduce_with_the_same_seed():
	var logs := []
	for attempt in 2:
		var state := _battle(Ids.ARENA_OVERWORLD, [], [], _rules) # real rules, seed 7
		_give_deck(state)
		state.event_added.connect(func(_e: Dictionary) -> void: pass)
		var played := []
		for id: StringName in [&"battle_cry", &"sunder", &"fire_bolt", &"rally", &"quick_draw"]:
			var target := NO_TARGET
			var targets := CardEffects.valid_targets(_card(id), state)
			if not targets.is_empty():
				target = targets[0]
			played.append(CardEffects.apply(_card(id), state, target).events)
		logs.append(var_to_str(played) + var_to_str(_snapshot(state)))
	assert_eq(logs[0], logs[1])


# --- Arena restrictions: cards ---------------------------------------------------------------

func test_is_allowed_in_arena_reads_allowed_arenas():
	var overworld_only := _card_only_in(&"fire_bolt", [Ids.ARENA_OVERWORLD])
	assert_true(CardEffects.is_allowed_in_arena(overworld_only, Ids.ARENA_OVERWORLD))
	assert_false(CardEffects.is_allowed_in_arena(overworld_only, Ids.ARENA_DUNGEON))
	var both := _card_only_in(&"fire_bolt", [Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON])
	assert_true(CardEffects.is_allowed_in_arena(both, Ids.ARENA_DUNGEON))
	assert_false(CardEffects.is_allowed_in_arena(_card_only_in(&"fire_bolt", [Ids.ARENA_DUNGEON]), Ids.ARENA_OVERWORLD))


func test_overworld_only_card_is_rejected_in_a_dungeon_battle():
	var state := _battle(Ids.ARENA_DUNGEON)
	assert_eq(state.grid.width, 6, "dungeon battle on the 6x5 grid")
	var card := _card_only_in(&"fire_bolt", [Ids.ARENA_OVERWORLD])
	_expect_card_rejected(state, card, GOBLIN, ActionResult.ERR_ARENA_BLOCKED, "overworld-only Fire Bolt in a dungeon")
	assert_eq(state.units[GOBLIN].current_hp, 18, "no damage")
	# The same card works in an overworld battle.
	var overworld := _battle(Ids.ARENA_OVERWORLD)
	_play(overworld, card, GOBLIN)
	assert_eq(overworld.units[GOBLIN].current_hp, 6)


func test_every_starter_effect_is_blocked_in_a_dungeon_when_overworld_only():
	for id: StringName in [&"battle_cry", &"sunder", &"mend", &"fire_bolt", &"rally", &"quick_draw"]:
		var dungeon := _battle(Ids.ARENA_DUNGEON)
		_give_deck(dungeon)
		var target := NO_TARGET
		var targets := CardEffects.valid_targets(_card(id), dungeon)
		if not targets.is_empty():
			target = targets[0]
		_expect_card_rejected(dungeon, _card_only_in(id, [Ids.ARENA_OVERWORLD]), target, ActionResult.ERR_ARENA_BLOCKED,
			"overworld-only %s in a dungeon" % id)
		assert_true(CardEffects.can_play(_card_only_in(id, [Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON]), dungeon, target).ok,
			"%s allowed in both arenas is playable in a dungeon" % id)


func test_dungeon_only_card_is_rejected_in_an_overworld_battle():
	var state := _battle(Ids.ARENA_OVERWORLD)
	_expect_card_rejected(state, _card_only_in(&"mend", [Ids.ARENA_DUNGEON]), KNIGHT, ActionResult.ERR_ARENA_BLOCKED,
		"dungeon-only Mend on the overworld")


func test_arena_is_checked_before_the_target():
	# A blocked card is greyed out whatever the player points it at.
	var state := _battle(Ids.ARENA_DUNGEON)
	_expect_card_rejected(state, _card_only_in(&"fire_bolt", [Ids.ARENA_OVERWORLD]), KNIGHT, ActionResult.ERR_ARENA_BLOCKED,
		"blocked card on a wrong target")


# --- Arena restrictions: unit abilities ------------------------------------------------------

## Rogue with an overworld-only fire ability and a both-arena DEF chant.
func _rogue_with_abilities() -> UnitData:
	var flame := _ability(&"flame_strike", Ids.EFFECT_DAMAGE, Ids.TARGET_ENEMY, 6, [Ids.ARENA_OVERWORLD])
	flame.damage_type = Ids.DAMAGE_FIRE
	var chant := _ability(&"guard_chant", Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALL_ALLIES, 2)
	chant.stat = Ids.STAT_DEF
	chant.duration_rounds = 1
	return _with_abilities(_content.heroes.get_by_id(&"rogue"), [flame, chant])


func _party_with_ability_rogue() -> Array[UnitData]:
	return [_rogue_with_abilities(), _content.heroes.get_by_id(&"knight") as UnitData,
		_content.heroes.get_by_id(&"cleric") as UnitData]


func test_overworld_only_ability_is_rejected_in_a_dungeon_battle():
	var state := _battle(Ids.ARENA_DUNGEON, _party_with_ability_rogue())
	var flame := state.units[ROGUE].data.get_ability(&"flame_strike")
	assert_false(CardEffects.is_allowed_in_arena(flame, Ids.ARENA_DUNGEON))
	assert_eq(CardEffects.can_use_ability(flame, state, ROGUE, GOBLIN).error, ActionResult.ERR_ARENA_BLOCKED)
	_expect_ability_rejected(state, CombatAction.ability(ROGUE, &"flame_strike", GOBLIN), ActionResult.ERR_ARENA_BLOCKED,
		"overworld-only ability in a dungeon")
	var direct := CardEffects.use_ability(flame, state, ROGUE, GOBLIN)
	assert_eq(direct.error, ActionResult.ERR_ARENA_BLOCKED, "use_ability refuses too")
	assert_eq(state.units[GOBLIN].current_hp, 18)
	assert_eq(state.active_unit_id, ROGUE, "still the Rogue's turn: it can do something else")
	assert_true(state.apply_action(CombatAction.ability(ROGUE, &"guard_chant")).ok, "a both-arena ability works")


func test_overworld_only_ability_works_in_an_overworld_battle():
	var state := _battle(Ids.ARENA_OVERWORLD, _party_with_ability_rogue())
	var result := state.apply_action(CombatAction.ability(ROGUE, &"flame_strike", GOBLIN))
	assert_true(result.ok, str(result.error))
	# 6 fire * Goblin weakness 1.5 = 9. 18 - 9 = 9. Using an ability ends the turn.
	assert_eq(state.units[GOBLIN].current_hp, 9)
	assert_eq(result.events, [
		{"type": CombatState.EVENT_ABILITY_USED, "unit_id": ROGUE, "ability_id": &"flame_strike", "target_id": GOBLIN},
		{"type": CombatState.EVENT_DAMAGED, "unit_id": GOBLIN, "amount": 9, "hp": 9},
		{"type": CombatState.EVENT_TURN_ENDED, "unit_id": ROGUE},
		{"type": CombatState.EVENT_TURN_STARTED, "unit_id": GOBLIN},
	] as Array[Dictionary])
	assert_eq(_signalled, state.event_log, "every event signalled and logged")


func test_ability_buff_on_all_allies_lasts_the_round():
	var state := _battle(Ids.ARENA_DUNGEON, _party_with_ability_rogue())
	var result := state.apply_action(CombatAction.ability(ROGUE, &"guard_chant", GOBLIN))
	assert_true(result.ok)
	assert_eq(result.events[0], {"type": CombatState.EVENT_ABILITY_USED, "unit_id": ROGUE,
		"ability_id": &"guard_chant", "target_id": NO_TARGET}, "no target choice: reported as -1")
	assert_eq(state.units[KNIGHT].get_stat(Ids.STAT_DEF), 12, "Knight DEF 10 + 2")
	assert_eq(state.units[ROGUE].get_stat(Ids.STAT_DEF), 7, "Rogue DEF 5 + 2")
	assert_eq(state.units[GOBLIN].get_stat(Ids.STAT_DEF), 4, "enemies unchanged")
	_finish_round(state)
	assert_eq(state.units[KNIGHT].get_stat(Ids.STAT_DEF), 10, "gone at the end of the round")


func test_ability_must_be_known_by_the_active_unit_and_target_right():
	var state := _battle(Ids.ARENA_OVERWORLD, _party_with_ability_rogue())
	_expect_ability_rejected(state, CombatAction.ability(ROGUE, &"meteor", GOBLIN), ActionResult.ERR_INVALID_ACTION,
		"unknown ability")
	_expect_ability_rejected(state, CombatAction.ability(ROGUE, &"flame_strike", KNIGHT), ActionResult.ERR_INVALID_TARGET,
		"fire on an ally")
	_expect_ability_rejected(state, CombatAction.ability(KNIGHT, &"flame_strike", GOBLIN), ActionResult.ERR_NOT_ACTIVE_UNIT,
		"not the Knight's turn")
	var flame := state.units[ROGUE].data.get_ability(&"flame_strike")
	assert_eq(CardEffects.can_use_ability(flame, state, KNIGHT, GOBLIN).error, ActionResult.ERR_NOT_ACTIVE_UNIT)
	assert_eq(CardEffects.can_use_ability(flame, state, 99, GOBLIN).error, ActionResult.ERR_UNKNOWN_UNIT)
	_wait_until_turn_of(state, KNIGHT)
	assert_eq(CardEffects.can_use_ability(flame, state, KNIGHT, GOBLIN).error, ActionResult.ERR_INVALID_ACTION,
		"the Knight does not know the Rogue's ability")


func test_ability_after_a_move_is_the_turns_action():
	var state := _battle(Ids.ARENA_OVERWORLD, _party_with_ability_rogue())
	assert_true(state.apply_action(CombatAction.move(ROGUE, Vector2i(2, 3))).ok)
	assert_true(state.apply_action(CombatAction.ability(ROGUE, &"flame_strike", SKELETON)).ok)
	# 6 * 1.5 = 9 against the Skeleton (24 HP).
	assert_eq(state.units[SKELETON].current_hp, 15)
	assert_eq(state.active_unit_id, GOBLIN)


func test_enemy_abilities_target_the_heroes():
	var jab := _ability(&"rusty_jab", Ids.EFFECT_DAMAGE, Ids.TARGET_ENEMY, 5)
	jab.damage_type = Ids.DAMAGE_PHYSICAL
	var goblin_def: EnemyData = _with_abilities(_content.enemies.get_by_id(&"goblin"), [jab])
	var state := _battle(Ids.ARENA_OVERWORLD, [], [goblin_def, _content.enemies.get_by_id(&"skeleton") as EnemyData])
	_wait_until_turn_of(state, GOBLIN)
	assert_eq(CardEffects.valid_targets(jab, state, Ids.SIDE_ENEMY), [ROGUE, KNIGHT, CLERIC] as Array[int])
	_expect_ability_rejected(state, CombatAction.ability(GOBLIN, &"rusty_jab", SKELETON), ActionResult.ERR_INVALID_TARGET,
		"an enemy cannot jab its own ally")
	assert_true(state.apply_action(CombatAction.ability(GOBLIN, &"rusty_jab", KNIGHT)).ok)
	assert_eq(state.units[KNIGHT].current_hp, 35, "40 - 5 physical (Knight has no physical resistance)")


func test_ability_definitions_validate_and_load_from_data():
	var draw := _ability(&"insight", Ids.EFFECT_DRAW, Ids.TARGET_NONE, 2)
	assert_string_contains(", ".join(draw.validate()), "an ability cannot use effect draw")
	var catalog := DataCatalog.new()
	assert_true(catalog.load_dir("res://tests/fixtures/data/abilities", AbilityData), ", ".join(catalog.errors))
	var chant: AbilityData = catalog.get_by_id(&"fixture_war_chant")
	assert_not_null(chant)
	assert_eq(chant.allowed_arenas, [Ids.ARENA_OVERWORLD] as Array[StringName])
	assert_eq(chant.effect, Ids.EFFECT_MODIFY_STAT)
	assert_eq(chant.duration_rounds, 1)
	var knight := _with_abilities(_content.heroes.get_by_id(&"knight"), [chant, chant])
	assert_string_contains(", ".join(knight.validate()), "'fixture_war_chant' is listed more than once")
	var broken := _with_abilities(_content.heroes.get_by_id(&"knight"), [draw])
	assert_string_contains(", ".join(broken.validate()), "abilities: insight: an ability cannot use effect draw")
	assert_eq(", ".join(_with_abilities(_content.heroes.get_by_id(&"knight"), [chant]).validate()), "")
