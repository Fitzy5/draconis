extends GutTest
# M10-T5: unit abilities in the v2 battle (ability_data.gd, battle_cards.gd, battle_state.gd, data/abilities).
# Acceptance: uses per battle run out; the amount scales with the count and respects the cap (the matching
# card's value with SP 5). Exact numbers use the real roster with crits off. Unit ids: 1 = the commander, then
# the placements, then the enemies.

const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY
const NO_TARGET := BattleCards.NO_TARGET
const NO_TILE := BattleCards.NO_TILE

# id: [effect, target, X at the cap (the card in 4b.4.6 / 4b.5 at SP 5), per_creature, uses]
const STACK_ABILITIES := {
	&"shield_wall_lesser": [Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALLY, 15, 1, 1], # Iron Hide: +15 resistance
	&"prayer_lesser": [Ids.EFFECT_HEAL, Ids.TARGET_ALLY, 40, 2, 2], # Mend: 15 + 5 * 5
	&"ember": [Ids.EFFECT_DAMAGE, Ids.TARGET_ENEMY, 30, 2, 2], # Fire Bolt: 10 + 4 * 5
	&"static": [Ids.EFFECT_MODIFY_INITIATIVE, Ids.TARGET_ENEMY, -4, 1, 2], # Slow: -4 INI
	&"fire_breath": [Ids.EFFECT_DAMAGE, Ids.TARGET_AREA, 23, 15, 2], # Firestorm: 8 + 3 * 5
}
# champion: [ability, X with its own MAG, uses]
const CHAMPION_ABILITIES := {
	&"knight": [&"shield_wall", 15, 1],
	&"archer": [&"volley", 7, 2], # 5 + 2 * MAG 1
	&"cleric": [&"prayer", 23, 2], # 8 + 5 * MAG 3
	&"shaman": [&"call_lightning", 22, 2], # 10 + 4 * MAG 3
}

var _content: Content
var _rules: RulesConfig ## The real rules without crits.


func before_all():
	_content = Content.load_default()
	_rules = _content.rules.duplicate()
	_rules.crit_chance = 0.0


# --- Helpers --------------------------------------------------------------------------------

func _unit(id: StringName) -> UnitTypeData:
	return _content.units.get_by_id(id) as UnitTypeData


func _stack(id: StringName, count: int = 1, side: StringName = HERO) -> StackState:
	return StackState.from_type(-1, _unit(id), side, count)


func _ability(id: StringName) -> AbilityData:
	return load("res://data/abilities/%s.tres" % id) as AbilityData


## A started battle: `player` stacks in the third column (every second row), `enemies` where setup puts them.
func _battle(player: Array, enemies: Array, seed_value: int = 1, arena: StringName = Ids.ARENA_OVERWORLD) -> BattleState:
	var config := BattleState.Setup.new()
	config.arena = arena
	config.commander = CommanderState.create(_unit(&"commander"), _rules)
	for i in player.size():
		var placement := BattleState.Placement.new()
		placement.source = player[i]
		placement.anchor = Vector2i(2 if player[i].type.size == 1 else 1, i * 3 + int(player[i].type.size == 3))
		config.placements.append(placement)
	config.enemies.assign(enemies)
	config.rng = Rng.new()
	config.rng.set_seed(seed_value)
	config.rules = _rules
	var battle := BattleState.new()
	assert_eq(BattleState.check_setup(config), "")
	assert_true(battle.setup(config))
	assert_true(battle.start().ok)
	return battle


## Everybody DEFENDs until it is this unit's turn.
func _run_to(battle: BattleState, unit_id: int) -> void:
	for i in 500:
		if battle.active_unit_id == unit_id or battle.is_battle_over:
			break
		battle.apply_action(CombatAction.defend(battle.active_unit_id))
	assert_eq(battle.active_unit_id, unit_id, "unit %d gets a turn" % unit_id)


## The unit uses an ability that must be accepted, on its next turn.
func _use(battle: BattleState, unit_id: int, ability_id: StringName, target_id: int = NO_TARGET,
		tile: Vector2i = NO_TILE) -> Array[Dictionary]:
	_run_to(battle, unit_id)
	var result := battle.apply_action(CombatAction.ability(unit_id, ability_id, target_id, tile))
	assert_eq(result.error, ActionResult.ERR_NONE)
	return result.events


func _of_type(events: Array[Dictionary], type: StringName) -> Array[Dictionary]:
	return events.filter(func(event: Dictionary) -> bool: return event["type"] == type)


func _snapshot(battle: BattleState) -> String:
	var parts: Array = [battle.active_unit_id, battle.active_has_moved, battle.is_battle_over, battle.event_log.size(),
		battle.rng.get_state(), battle.timeline.now, battle.cycle]
	for id: int in battle.stacks:
		var stack := battle.stacks[id]
		parts.append([id, stack.anchor, stack.get_total_hp(), stack.ability_uses, stack.statuses.get_effects().size(),
			battle.timeline.get_next_at(id) if battle.timeline.has_unit(id) else -1.0])
		for stat in Ids.STACK_STATS:
			parts.append(stack.get_stat(stat))
	return str(parts)


func _refused(battle: BattleState, action: CombatAction, error: StringName) -> void:
	var before := _snapshot(battle)
	assert_eq(battle.check_action(action), error)
	var result := battle.apply_action(action)
	assert_false(result.ok)
	assert_eq(result.error, error)
	assert_eq(_snapshot(battle), before, "a refused ability changes nothing (%s)" % error)


# --- Data -----------------------------------------------------------------------------------

func test_the_stack_abilities_hold_the_numbers_of_the_plan():
	assert_true(_content.is_valid(), "; ".join(_content.errors))
	for id: StringName in STACK_ABILITIES:
		var ability := _ability(id)
		var expected: Array = STACK_ABILITIES[id]
		assert_eq(ability.id, id)
		assert_eq(ability.validate(), PackedStringArray())
		assert_eq([ability.effect, ability.target, BattleCards.scaled_amount(ability, _rules.ability_sp_cap),
			ability.per_creature, ability.uses_per_battle], expected, String(id))
	assert_eq([_ability(&"shield_wall_lesser").stat, _ability(&"shield_wall_lesser").duration_turns], [&"resist", 2])
	assert_eq(_ability(&"static").duration_turns, 2)
	assert_eq([_ability(&"ember").damage_type, _ability(&"fire_breath").damage_type], [&"fire", &"fire"])
	assert_eq(_ability(&"fire_breath").area_size, 3)


func test_the_caps_are_the_matching_cards_at_sp_5():
	for pair: Array in [[&"shield_wall_lesser", &"iron_hide"], [&"prayer_lesser", &"mend"], [&"ember", &"fire_bolt"],
			[&"static", &"slow"], [&"fire_breath", &"firestorm"]]:
		var ability := _ability(pair[0])
		var card := _content.cards.get_by_id(pair[1]) as CardData
		assert_eq([ability.effect, ability.target, ability.stat, ability.damage_type, ability.area_size],
			[card.effect, card.target, card.stat, card.damage_type, card.area_size], String(pair[0]))
		assert_eq(BattleCards.scaled_amount(ability, 5), BattleCards.scaled_amount(card, 5), String(pair[0]))


func test_ability_fields_are_checked():
	for case: Array in [
			[{"uses_per_battle": 0}, "uses_per_battle must be at least 1 (got 0)"],
			[{"per_creature": -1}, "per_creature must not be negative (got -1)"],
			[{"effect": Ids.EFFECT_ACT_NOW, "target": Ids.TARGET_ALLY, "amount": 0, "per_sp": 0, "damage_type": &"",
				"per_creature": 1}, "per_creature needs an effect with an amount (got 1)"]]:
		var ability := _ability(&"ember").duplicate() as AbilityData
		for field: String in case[0]:
			ability.set(field, case[0][field])
		assert_eq(ability.validate(), PackedStringArray([case[1]]))


func test_the_cap_comes_from_the_rules():
	assert_eq(_content.rules.ability_sp_cap, 5)
	var rules := _rules.duplicate() as RulesConfig
	rules.ability_sp_cap = 2
	assert_eq(BattleCards.ability_amount(_ability(&"ember"), _stack(&"battle_mage", 50), rules), 18, "10 + 4 * 2")
	rules.ability_sp_cap = 0
	assert_string_contains(" ".join(rules.validate()), "ability_sp_cap must be at least 1")


# --- Amount ---------------------------------------------------------------------------------

func test_the_amount_scales_with_the_count_up_to_the_cap():
	# [ability, unit, count, amount]
	for case: Array in [
			[&"ember", &"battle_mage", 1, 2], [&"ember", &"battle_mage", 10, 20], # the example in 4b.4.7
			[&"ember", &"battle_mage", 14, 28], [&"ember", &"battle_mage", 15, 30], [&"ember", &"battle_mage", 16, 30],
			[&"ember", &"battle_mage", 500, 30],
			[&"prayer_lesser", &"acolyte", 10, 20], [&"prayer_lesser", &"acolyte", 19, 38], [&"prayer_lesser", &"acolyte", 21, 40],
			[&"shield_wall_lesser", &"swordsman", 3, 3], [&"shield_wall_lesser", &"swordsman", 30, 15],
			[&"static", &"storm_shaman", 1, -1], [&"static", &"storm_shaman", 3, -3], [&"static", &"storm_shaman", 9, -4],
			[&"fire_breath", &"dragon", 1, 15], [&"fire_breath", &"dragon", 2, 23]]:
		assert_eq(BattleCards.ability_amount(_ability(case[0]), _stack(case[1], case[2]), _rules), case[3], str(case))


func test_only_living_creatures_count():
	var mages := _stack(&"battle_mage", 10)
	mages.take_damage(34)
	assert_eq(mages.count, 7, "3 killed, the 4th hurt")
	assert_eq(BattleCards.ability_amount(_ability(&"ember"), mages, _rules), 14)


func test_champions_use_their_mag_instead_of_a_count():
	for id: StringName in CHAMPION_ABILITIES:
		var expected: Array = CHAMPION_ABILITIES[id]
		var champion := _stack(id)
		var ability := champion.type.get_ability(expected[0])
		assert_eq(BattleCards.ability_amount(ability, champion, _rules), expected[1], String(id))
		assert_eq(champion.get_uses_left(ability.id), expected[2], String(id))
	var archmage := _unit(&"shaman").duplicate() as UnitTypeData
	archmage.mag = 9
	assert_eq(BattleCards.ability_amount(_ability(&"call_lightning"), StackState.from_type(-1, archmage, HERO, 1), _rules),
		30, "MAG counts up to the cap too: 10 + 4 * 5")


func test_filling_in_the_numbers_leaves_the_data_alone():
	var ability := _ability(&"ember")
	var filled := BattleCards.ability_for(ability, _stack(&"battle_mage", 10), _rules)
	assert_eq([filled.id, BattleCards.scaled_amount(filled, 0), BattleCards.scaled_amount(filled, 5)], [&"ember", 20, 20])
	assert_eq([ability.amount, ability.per_sp], [10, 4])


# --- Uses -----------------------------------------------------------------------------------

func test_uses_per_battle_run_out():
	# Mages on both sides: each stack has its own 2 uses.
	var battle := _battle([_stack(&"battle_mage", 5)], [_stack(&"hydra", 3, ENEMY), _stack(&"battle_mage", 5, ENEMY)])
	assert_eq(_of_type(_use(battle, 2, &"ember", 3), BattleState.EVENT_ABILITY_USED)[0]["uses_left"], 1)
	assert_eq([battle.stacks[2].get_uses_left(&"ember"), battle.stacks[4].get_uses_left(&"ember")], [1, 2])
	assert_eq(_of_type(_use(battle, 2, &"ember", 3), BattleState.EVENT_ABILITY_USED)[0]["uses_left"], 0)
	_run_to(battle, 2)
	_refused(battle, CombatAction.ability(2, &"ember", 3), ActionResult.ERR_NO_USES_LEFT)
	battle.stacks[3].anchor = Vector2i(7, 1) # within its range
	assert_true(battle.apply_action(CombatAction.attack(2, 3)).ok, "it can still attack")
	_use(battle, 4, &"ember", 2)


func test_every_battle_starts_with_full_uses():
	var stack := _stack(&"battle_mage", 5)
	assert_eq(stack.ability_uses, {&"ember": 2} as Dictionary[StringName, int])
	stack.ability_uses[&"ember"] = 0
	var copy := stack.copy_for_battle()
	assert_eq([copy.get_uses_left(&"ember"), stack.get_uses_left(&"ember")], [2, 0])
	assert_eq(copy.get_uses_left(&"static"), 0, "an ability it does not know")
	assert_eq(_stack(&"cave_bear").ability_uses.size(), 0)


# --- Effects --------------------------------------------------------------------------------

func test_ember_burns_a_stack_and_ends_the_turn():
	var battle := _battle([_stack(&"battle_mage", 10)], [_stack(&"goblin", 30, ENEMY), _stack(&"hydra", 1, ENEMY)])
	_run_to(battle, 2)
	var preview := BattleCards.damage_by_unit(battle, BattleCards.ability_for(_ability(&"ember"), battle.stacks[2], _rules),
		0, HERO, 3, NO_TILE)
	assert_eq(preview, {3: 30} as Dictionary[int, int], "20 * 1.5: goblins are weak to fire")
	var shots := battle.stacks[2].shots_left
	var events := _use(battle, 2, &"ember", 3)
	assert_eq(events[0], {"type": &"ability_used", "unit_id": 2, "ability_id": &"ember", "target_id": 3,
		"target_tile": NO_TILE, "amount": 20, "uses_left": 1})
	assert_eq(events[1], {"type": &"damaged", "unit_id": 3, "amount": 30, "hp": 210})
	assert_eq([events[2]["type"], events[2]["killed"]], [BattleState.EVENT_CREATURES_KILLED, 3])
	assert_eq(events[3], {"type": &"turn_ended", "unit_id": 2})
	assert_eq(_of_type(events, BattleState.EVENT_TURN_STARTED).size(), 1)
	assert_eq(_of_type(events, BattleState.EVENT_RETALIATED).size(), 0)
	assert_eq(battle.stacks[2].shots_left, shots, "not a shot")


func test_a_unit_may_move_first_and_then_use_an_ability():
	var battle := _battle([_stack(&"archer")], [_stack(&"hydra", 1, ENEMY)])
	_run_to(battle, 2)
	assert_true(battle.apply_action(CombatAction.move(2, Vector2i(3, 0))).ok)
	assert_eq(battle.active_unit_id, 2, "a champion has two actions")
	_use(battle, 2, &"volley")
	assert_lt(battle.stacks[3].get_total_hp(), 140)
	assert_ne(battle.active_unit_id, 2)


func test_prayer_brings_back_creatures_lost_in_this_battle():
	var battle := _battle([_stack(&"acolyte", 10), _stack(&"swordsman", 5)], [_stack(&"goblin", 5, ENEMY)])
	battle.deal_damage(battle.stacks[3], 30)
	assert_eq([battle.stacks[3].count, battle.stacks[3].top_hp], [3, 6])
	var healed := _of_type(_use(battle, 2, &"prayer_lesser", 3), BattleState.EVENT_HEALED)[0]
	assert_eq(healed, {"type": &"healed", "unit_id": 3, "amount": 20, "hp": 50, "revived": 2, "count": 5})
	_use(battle, 2, &"prayer_lesser", 3)
	assert_eq(battle.stacks[3].get_total_hp(), 60, "never above the start of the battle")


func test_shield_wall_covers_two_turns_of_the_ally():
	var battle := _battle([_stack(&"swordsman", 30), _stack(&"bowman", 5)], [_stack(&"goblin", 5, ENEMY)])
	var added := _of_type(_use(battle, 2, &"shield_wall_lesser", 3), BattleState.EVENT_STATUS_ADDED)[0]
	assert_eq([added["unit_id"], added["kind"], added["add"], added["turns"]], [3, &"resist_up", 15, 2])
	var turns := 0
	while battle.stacks[3].statuses.has_effect(&"resist_up") and turns < 10:
		_run_to(battle, 3)
		if battle.stacks[3].statuses.has_effect(&"resist_up"):
			turns += 1
			assert_eq(battle.stacks[3].get_stat(Ids.STAT_RESIST), 15)
		battle.apply_action(CombatAction.wait(3))
	assert_eq(turns, 2)
	assert_eq(battle.stacks[3].get_stat(Ids.STAT_RESIST), 0)


func test_static_pushes_an_enemy_back_on_the_timeline():
	var battle := _battle([_stack(&"storm_shaman", 6)], [_stack(&"wolf", 10, ENEMY)])
	_run_to(battle, 2)
	var left := battle.timeline.get_next_at(3) - battle.timeline.now
	var now := battle.timeline.now
	battle.apply_action(CombatAction.ability(2, &"static", 3))
	assert_eq(battle.event_log.filter(func(e: Dictionary) -> bool:
		return e["type"] == BattleState.EVENT_TIMELINE_CHANGED)[0]["unit_ids"], [3] as Array[int])
	assert_eq(battle.stacks[3].get_stat(Ids.STAT_INI), 8, "12 - 4")
	assert_almost_eq(battle.timeline.get_next_at(3), now + left * 12.0 / 8.0, 0.001)


func test_fire_breath_hits_every_stack_in_the_area_friends_too():
	var battle := _battle([_stack(&"dragon", 1), _stack(&"swordsman", 20)], [_stack(&"goblin", 20, ENEMY),
		_stack(&"skeleton", 20, ENEMY), _stack(&"cave_bear", 2, ENEMY)])
	battle.stacks[3].anchor = Vector2i(9, 6)
	battle.stacks[4].anchor = Vector2i(9, 7)
	battle.stacks[5].anchor = Vector2i(11, 7) # 2 tiles from the centre
	battle.stacks[6].anchor = Vector2i(10, 8) # one tile inside
	_run_to(battle, 2)
	battle.stacks[2].anchor = Vector2i(1, 1)
	var events := _use(battle, 2, &"fire_breath", NO_TARGET, Vector2i(9, 7))
	assert_eq([events[0]["target_id"], events[0]["target_tile"], events[0]["amount"]], [NO_TARGET, Vector2i(9, 7), 15])
	assert_eq(_of_type(events, BattleState.EVENT_DAMAGED).map(func(e: Dictionary) -> Array: return [e["unit_id"], e["amount"]]),
		[[3, 15], [4, 23], [6, 15]], "goblins: round(15 * 1.5)")


func test_a_champion_ability_without_a_target_hits_every_enemy():
	var battle := _battle([_stack(&"archer")], [_stack(&"goblin", 5, ENEMY), _stack(&"wolf", 5, ENEMY)])
	var events := _use(battle, 2, &"volley", 3) # the target is ignored
	assert_eq(events[0]["target_id"], NO_TARGET)
	assert_eq(_of_type(events, BattleState.EVENT_DAMAGED).map(func(e: Dictionary) -> Array: return [e["unit_id"], e["amount"]]),
		[[3, 7], [4, 7]])


func test_enemies_use_abilities_against_the_player():
	var battle := _battle([_stack(&"bowman", 10)], [_stack(&"battle_mage", 10, ENEMY), _stack(&"acolyte", 5, ENEMY)])
	_run_to(battle, 3)
	_refused(battle, CombatAction.ability(3, &"ember", 4), ActionResult.ERR_INVALID_TARGET)
	_use(battle, 3, &"ember", 2)
	assert_eq(battle.stacks[2].get_total_hp(), 60)
	battle.deal_damage(battle.stacks[3], 25)
	_run_to(battle, 4)
	_refused(battle, CombatAction.ability(4, &"prayer_lesser", 2), ActionResult.ERR_INVALID_TARGET)
	_use(battle, 4, &"prayer_lesser", 3)
	assert_eq(battle.stacks[3].get_total_hp(), 85)


# --- Endings --------------------------------------------------------------------------------

func test_an_ability_can_win_the_battle():
	var battle := _battle([_stack(&"battle_mage", 10)], [_stack(&"goblin", 2, ENEMY)])
	var events := _use(battle, 2, &"ember", 3)
	assert_true(battle.is_battle_over)
	assert_eq(battle.outcome, HERO)
	assert_eq(events[-1]["type"], BattleState.EVENT_BATTLE_ENDED)
	_refused(battle, CombatAction.ability(2, &"ember", 3), ActionResult.ERR_BATTLE_OVER)


func test_an_enemy_ability_can_fell_the_commander():
	var battle := _battle([_stack(&"bowman", 10)], [_stack(&"battle_mage", 10, ENEMY)])
	battle.deal_damage(battle.stacks[1], 240)
	_use(battle, 3, &"ember", 1)
	assert_true(battle.is_commander_down())
	assert_false(battle.is_battle_over, "the army fights on")
	assert_eq(battle.check_card_turn(), ActionResult.ERR_COMMANDER_DOWN)


func test_a_dragon_that_falls_in_its_own_fire_leaves_the_battle():
	var battle := _battle([_stack(&"dragon", 1)], [_stack(&"goblin", 20, ENEMY)])
	battle.deal_damage(battle.stacks[2], 215)
	_run_to(battle, 2)
	var events := _use(battle, 2, &"fire_breath", NO_TARGET, battle.stacks[2].anchor)
	assert_eq(_of_type(events, BattleState.EVENT_WENT_DOWN)[0]["unit_id"], 2, "round(15 * 0.5) = 8 of its 5 HP")
	assert_false(battle.timeline.has_unit(2))
	assert_false(battle.is_battle_over)
	assert_ne(battle.active_unit_id, 2)


# --- Refusals -------------------------------------------------------------------------------

func test_refused_abilities_say_why_and_change_nothing():
	var battle := _battle([_stack(&"battle_mage", 10), _stack(&"dragon", 1)], [_stack(&"goblin", 5, ENEMY),
		_stack(&"wolf", 5, ENEMY)])
	battle.deal_damage(battle.stacks[5], 1000)
	_run_to(battle, 2)
	for case: Array in [
			[CombatAction.ability(2, &"meteor", 4), ActionResult.ERR_INVALID_ACTION],
			[CombatAction.ability(2, &"fire_breath", 4), ActionResult.ERR_INVALID_ACTION],
			[CombatAction.ability(3, &"fire_breath", NO_TARGET, Vector2i(9, 7)), ActionResult.ERR_NOT_ACTIVE_UNIT],
			[CombatAction.ability(5, &"ember", 4), ActionResult.ERR_UNIT_DOWN],
			[CombatAction.ability(77, &"ember", 4), ActionResult.ERR_UNKNOWN_UNIT],
			[CombatAction.ability(2, &"ember"), ActionResult.ERR_INVALID_TARGET],
			[CombatAction.ability(2, &"ember", 3), ActionResult.ERR_INVALID_TARGET],
			[CombatAction.ability(2, &"ember", 5), ActionResult.ERR_INVALID_TARGET]]:
		_refused(battle, case[0], case[1])
	_run_to(battle, 3)
	for tile: Vector2i in [NO_TILE, Vector2i(16, 0), Vector2i(8, 12)]:
		_refused(battle, CombatAction.ability(3, &"fire_breath", NO_TARGET, tile), ActionResult.ERR_INVALID_TARGET)


func test_abilities_blocked_in_a_dungeon_keep_their_uses():
	var battle := _battle([_stack(&"archer")], [_stack(&"goblin", 5, ENEMY)], 1, Ids.ARENA_DUNGEON)
	_run_to(battle, 2)
	_refused(battle, CombatAction.ability(2, &"volley"), ActionResult.ERR_ARENA_BLOCKED)
	assert_eq(battle.stacks[2].get_uses_left(&"volley"), 2)


# --- Whole battles --------------------------------------------------------------------------

## Random legal turns with every ability in play: nothing legal is refused, no use count goes below 0, no
## amount passes the cap and a stack uses an ability at most uses_per_battle times.
func test_random_battles_keep_to_the_uses_and_the_cap():
	var used := {}
	var problems: Array[String] = []
	for seed_value in 30:
		var battle := _battle([_stack(&"swordsman", 20), _stack(&"battle_mage", 12), _stack(&"dragon", 1), _stack(&"cleric")],
			[_stack(&"storm_shaman", 9, ENEMY), _stack(&"acolyte", 15, ENEMY), _stack(&"battle_mage", 8, ENEMY),
				_stack(&"shaman", 1, ENEMY), _stack(&"archer", 1, ENEMY)], seed_value)
		var dice := Rng.new()
		dice.set_seed(1000 + seed_value)
		for turn in 120:
			if battle.is_battle_over:
				break
			var action := _random_action(battle, battle.get_active_stack(), dice)
			var result := battle.apply_action(action)
			if not result.ok:
				problems.append("seed %d: %s refused (%s)" % [seed_value, action.to_dict(), result.error])
				break
		var uses := {}
		for event: Dictionary in _of_type(battle.event_log, BattleState.EVENT_ABILITY_USED):
			var ability := battle.stacks[event["unit_id"]].type.get_ability(event["ability_id"])
			var key := "%d %s" % [event["unit_id"], ability.id]
			uses[key] = int(uses.get(key, 0)) + 1
			used[ability.id] = true
			if uses[key] > ability.uses_per_battle or event["uses_left"] != ability.uses_per_battle - uses[key]:
				problems.append("seed %d: %s used %d times" % [seed_value, key, uses[key]])
			if event["amount"] == 0 or absi(event["amount"]) > absi(BattleCards.scaled_amount(ability, 5)):
				problems.append("seed %d: %s with amount %d" % [seed_value, key, event["amount"]])
	assert_eq(problems, [] as Array[String])
	assert_eq(used.size(), 8, "every ability except the Knight's was used: %s" % [used.keys()])


func _random_action(battle: BattleState, stack: StackState, dice: Rng) -> CombatAction:
	for ability: AbilityData in stack.type.abilities:
		if battle.check_use_left(CombatAction.ABILITY) == ActionResult.ERR_NONE and stack.get_uses_left(ability.id) > 0 and dice.chance(0.5):
			var target := NO_TARGET
			if ability.needs_target_choice():
				var targets := BattleCards.valid_targets(battle, ability, stack.side)
				target = targets[dice.roll(0, targets.size() - 1)]
			var enemies := battle.get_stacks_on_side(ENEMY if stack.side == HERO else HERO)
			var tile := enemies[dice.roll(0, enemies.size() - 1)].anchor if ability.needs_tile_choice() else NO_TILE
			return CombatAction.ability(stack.unit_id, ability.id, target, tile)
	var attacks := battle.get_attack_targets(stack.unit_id)
	if not attacks.is_empty():
		return CombatAction.attack(stack.unit_id, attacks[dice.roll(0, attacks.size() - 1)])
	return CombatAction.defend(stack.unit_id)
