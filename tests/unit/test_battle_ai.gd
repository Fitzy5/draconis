extends GutTest
# M10-T6: the AI for stacks (src/core/battle_ai.gd). Acceptance:
#   - it handles footprints, flying, ranged units (shoot when they can, no wasted moves) and abilities;
#   - it never issues an illegal action over 200 seeds.
#
# Hand-worked cases use made-up types (_type): HP 10, damage 3, ATK = DEF, INI 10, MOV 4, no crits, so 10 of them hit
# for 30 HP = 3 creatures. Unit ids: 1 = the commander, then the player's stacks, then the enemies; _battle puts
# every unit on the tile it is given. The commander stands in the bottom left corner unless a test moves it.
# Unless a test is about the commander, the deciding unit is an enemy (the AI's normal job).

const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY
const COMMANDER := BattleState.COMMANDER_UNIT_ID
const NO_TARGET := BattleCards.NO_TARGET
const NO_TILE := BattleCards.NO_TILE
const RANGED := {"attack_range": 4, "shots": 5}
const RANGED_HERO := {"attack_range": 4, "shots": 5, "kind": Ids.UNIT_KIND_CHAMPION, "gold_cost": 0} ## One action, like every ranged unit.

var _content: Content
var _rules: RulesConfig ## The real rules without crits.


func before_all():
	_content = Content.load_default()
	_rules = _content.rules.duplicate()
	_rules.crit_chance = 0.0
	_rules.starter_cards = _content.cards.get_ids() # these tests play every card without learning its tree


# --- Helpers --------------------------------------------------------------------------------

func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


func _type(id: StringName, fields: Dictionary = {}) -> UnitTypeData:
	var type := UnitTypeData.new()
	type.id = id
	type.display_name = String(id)
	var all := {"hp": 10, "atk": 5, "dmg_min": 3, "dmg_max": 3, "ini": 10, "mov": 4, "gold_cost": 1}
	all.merge(fields, true)
	for field: String in all:
		type.set(field, all[field])
	assert_eq(type.validate(), PackedStringArray(), "test type %s is legal" % id)
	return type


func _ability(id: StringName) -> AbilityData:
	return load("res://data/abilities/%s.tres" % id) as AbilityData


func _knows(id: StringName, fields: Dictionary = {}) -> Dictionary:
	return {"abilities": [_ability(id)] as Array[AbilityData]}.merged(fields)


## A started battle on the turn of `unit_id`. Each unit is [anchor, count] or [anchor, count, type fields].
## `cards` (CardData or ids from the real pool) are the commander's whole deck.
func _battle(player: Array, enemies: Array, unit_id: int, walls: Array[Vector2i] = [], cards: Array = [],
		arena: StringName = Ids.ARENA_OVERWORLD) -> BattleState:
	var config := BattleState.Setup.new()
	config.arena = arena
	config.rng = _rng(1)
	config.rules = _rules
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _rules)
	config.commander_anchor = Vector2i(0, _rules.get_battle_grid_size(arena).y - 2)
	for i in player.size():
		var placement := BattleState.Placement.new()
		placement.source = _made(StringName("hero_%d" % i), player[i], HERO)
		placement.anchor = Vector2i(2 if placement.source.type.size == 1 else 1, i * 2)
		config.placements.append(placement)
	for i in enemies.size():
		config.enemies.append(_made(StringName("enemy_%d" % i), enemies[i], ENEMY))
	if not cards.is_empty():
		config.cards = DataCatalog.new()
		config.collection = CardCollection.new()
		for entry: Variant in cards:
			var card: CardData = entry if entry is CardData else _content.cards.get_by_id(entry)
			if not config.cards.has_id(card.id):
				assert_true(config.cards.add_resource(card, CardData))
			config.collection.add_card(card.id)
	var battle := BattleState.new()
	assert_true(battle.setup(config), "sets up")
	assert_true(battle.start().ok, "starts")
	for i in 100:
		if battle.active_unit_id == unit_id:
			break
		battle.apply_action(CombatAction.defend(battle.active_unit_id))
	assert_eq(battle.active_unit_id, unit_id)
	# Only now does everybody stand where the test wants, with no trace of the turns before.
	for wall in walls:
		battle.grid.set_blocked(wall, true)
	var units := player + enemies
	for i in units.size():
		battle.stacks[i + 2].anchor = units[i][0]
	for stack: StackState in battle.stacks.values():
		stack.statuses.clear(stack)
	return battle


func _made(id: StringName, unit: Array, side: StringName) -> StackState:
	return StackState.from_type(-1, _type(id, unit[2] if unit.size() > 2 else {}), side, unit[1])


## What the AI does, as readable text: "move (x, y), attack 3".
func _choice(battle: BattleState) -> String:
	var parts := PackedStringArray()
	for action: CombatAction in BattleAI.choose_actions(battle, battle.active_unit_id):
		match action.type:
			CombatAction.MOVE:
				parts.append("move %s" % action.tile)
			CombatAction.ATTACK:
				parts.append("attack %d" % action.target_id)
			CombatAction.ABILITY:
				parts.append("%s %s" % [action.ability_id, action.target_id if action.target_id != NO_TARGET else action.tile])
			_:
				parts.append(String(action.type))
	return ", ".join(parts)


## Applies the AI's whole turn; every action must be accepted.
func _take_turn(battle: BattleState) -> void:
	for action: CombatAction in BattleAI.choose_actions(battle, battle.active_unit_id):
		assert_eq(battle.apply_action(action).error, ActionResult.ERR_NONE, str(action.to_dict()))


## Everything a decision must leave alone.
func _snapshot(battle: BattleState) -> String:
	var parts: Array = [battle.active_unit_id, battle.active_has_moved, battle.event_log.size(), battle.rng.get_state(),
		battle.timeline.preview_turns(30, _rules)]
	if battle.deck != null:
		parts.append_array([battle.deck.hand, battle.deck.draw_pile, battle.deck.discard_pile, battle.deck.mana])
	for id: int in battle.stacks:
		var stack := battle.stacks[id]
		parts.append([id, stack.anchor, stack.get_total_hp(), stack.shots_left, stack.has_retaliated, stack.ability_uses,
			stack.statuses.get_effects().size()])
	return str(parts)


# --- Melee ----------------------------------------------------------------------------------

func test_a_melee_stack_walks_up_and_attacks():
	var battle := _battle([[Vector2i(5, 5), 10]], [[Vector2i(9, 5), 10]], 3)
	assert_eq(_choice(battle), "move (6, 5), attack 2", "3 steps, MOV 4")
	_take_turn(battle)
	assert_eq(battle.stacks[2].count, 7)


func test_a_melee_stack_next_to_its_target_does_not_move():
	assert_eq(_choice(_battle([[Vector2i(5, 5), 10]], [[Vector2i(6, 5), 10]], 3)), "attack 2")


func test_after_its_move_only_the_action_is_left():
	var battle := _battle([[Vector2i(5, 5), 10]], [[Vector2i(9, 5), 10]], 3)
	battle.active_uses = {CombatAction.MOVE: 1}
	assert_eq(_choice(battle), "end_turn", "still 3 tiles away and no action left")
	battle.stacks[3].anchor = Vector2i(5, 6)
	assert_eq(_choice(battle), "attack 2")


func test_too_far_to_attack_it_gets_as_close_as_it_can_around_a_wall():
	# The wall fills column 8 except row 8, so the way from (12, 4) is down and through the gap, not straight at it.
	var walls: Array[Vector2i] = []
	for y in 13:
		if y != 8:
			walls.append(Vector2i(8, y))
	var battle := _battle([[Vector2i(4, 4), 10]], [[Vector2i(9, 4), 10]], 3, walls)
	assert_eq(_choice(battle), "move (9, 8)")
	battle.stacks[3].anchor = Vector2i(9, 7)
	assert_eq(_choice(battle), "move (7, 6)", "through the gap to 4 steps from the target")


func test_it_queues_behind_allies_and_gets_close_when_walled_off():
	# The target sits in a corner; allies hold both tiles next to it.
	var battle := _battle([[Vector2i(0, 0), 10]], [[Vector2i(1, 0), 10], [Vector2i(0, 1), 10], [Vector2i(6, 0), 10]], 5)
	battle.deal_damage(battle.stacks[COMMANDER], 1000) # nobody else to go for
	assert_eq(_choice(battle), "move (2, 0)")
	var wall: Array[Vector2i] = []
	for y in 13:
		wall.append(Vector2i(4, y))
	battle = _battle([[Vector2i(0, 5), 10]], [[Vector2i(8, 5), 10]], 3, wall)
	assert_eq(_choice(battle), "move (5, 5)", "right up to the wall")
	battle.stacks[3].anchor = Vector2i(5, 5)
	assert_eq(_choice(battle), "defend", "and then no wandering about")


func test_it_picks_the_hit_that_costs_the_enemy_most():
	# Both adjacent, 30 damage either way: creatures that deal 9 instead of 3 are worth more per HP.
	assert_eq(_choice(_battle([[Vector2i(5, 4), 10], [Vector2i(5, 6), 10, {"dmg_min": 9, "dmg_max": 9}]],
		[[Vector2i(5, 5), 10, {"traits": [Ids.TRAIT_NO_RETALIATION] as Array[StringName]}]], 4)), "attack 3")
	# Same creatures, but one stack has only 10 HP: 20 of the 30 would be wasted on it.
	var free := {"traits": [Ids.TRAIT_NO_RETALIATION] as Array[StringName]}
	assert_eq(_choice(_battle([[Vector2i(5, 4), 1], [Vector2i(5, 6), 10]], [[Vector2i(5, 5), 10, free]], 4)), "attack 3")
	# With retaliation it is the other way round: 10 HP for free, or 30 HP for the 21 that 7 survivors deal.
	assert_eq(_choice(_battle([[Vector2i(5, 4), 1], [Vector2i(5, 6), 10]], [[Vector2i(5, 5), 10]], 4)), "attack 2")


func test_it_prefers_a_target_that_cannot_strike_back():
	var battle := _battle([[Vector2i(5, 4), 10], [Vector2i(5, 6), 10]], [[Vector2i(5, 5), 10]], 4)
	assert_eq(_choice(battle), "attack 2", "equal: the lower id")
	battle.stacks[3].has_retaliated = true
	assert_eq(_choice(battle), "attack 3")


func test_a_weak_stack_still_attacks_a_strong_one():
	assert_eq(_choice(_battle([[Vector2i(5, 5), 100]], [[Vector2i(6, 5), 1]], 3)), "attack 2")


# --- Footprints, flying, multi strike -------------------------------------------------------

func test_a_big_stack_only_goes_where_its_whole_footprint_fits():
	# A 1-wide gap at row 5 lets a small unit through to the target; a size 2 one has to use the 2-wide gap (rows 9, 10).
	var walls: Array[Vector2i] = []
	for y in 13:
		if y != 5 and y != 9 and y != 10:
			walls.append(Vector2i(7, y))
	assert_eq(_choice(_battle([[Vector2i(5, 5), 10]], [[Vector2i(8, 5), 10]], 3, walls)), "move (6, 5), attack 2")
	var battle := _battle([[Vector2i(5, 5), 10]], [[Vector2i(8, 5), 10, {"size": 2}]], 3, walls)
	assert_eq(_choice(battle), "move (7, 9)", "into the gap")
	battle.stacks[3].anchor = Vector2i(8, 9)
	assert_eq(_choice(battle), "move (5, 8)")
	battle.stacks[3].anchor = Vector2i(5, 8)
	assert_eq(_choice(battle), "move (4, 6), attack 2", "two of its tiles are right below the target")


func test_a_flyer_crosses_walls_and_units_but_lands_on_free_tiles():
	var walls: Array[Vector2i] = []
	for y in 13:
		walls.append(Vector2i(7, y))
	var flying := {"traits": [Ids.TRAIT_FLYING] as Array[StringName]}
	assert_eq(_choice(_battle([[Vector2i(5, 5), 10]], [[Vector2i(9, 5), 10, flying]], 3, walls)), "move (6, 5), attack 2")
	# Size 2: the far side of the wall needs columns 5 and 6 for it, so it goes over the top.
	var big := flying.merged({"size": 2, "mov": 6})
	var battle := _battle([[Vector2i(4, 5), 10]], [[Vector2i(8, 5), 10, big]], 3, walls)
	assert_eq(_choice(battle), "move (5, 5), attack 2")
	# Too far to attack: it may not stop on the wall, so it stays on this side of it, as near as it can.
	battle = _battle([[Vector2i(0, 5), 10]], [[Vector2i(10, 5), 10, flying.merged({"mov": 3})]], 3, walls)
	assert_eq(_choice(battle), "move (8, 5)")


func test_multi_strike_stands_where_it_hits_most():
	var sweeping := {"traits": [Ids.TRAIT_MULTI_STRIKE, Ids.TRAIT_NO_RETALIATION] as Array[StringName]}
	var player := [[Vector2i(4, 4), 10], [Vector2i(5, 5), 10], [Vector2i(9, 4), 10]]
	# (6, 4) is one step away and touches unit 3, but at (5, 4) it hits both others.
	var battle := _battle(player, [[Vector2i(7, 4), 10, sweeping]], 5)
	assert_eq(_choice(battle), "move (5, 4), attack 2")
	_take_turn(battle)
	assert_eq([battle.stacks[2].count, battle.stacks[3].count, battle.stacks[4].count], [7, 7, 10])
	assert_eq(_choice(_battle(player, [[Vector2i(7, 4), 10]], 5)), "move (6, 4), attack 3", "a normal unit takes the shortest way")


# --- Ranged ---------------------------------------------------------------------------------

func test_a_shooter_in_range_shoots_without_moving():
	assert_eq(_choice(_battle([[Vector2i(5, 5), 10]], [[Vector2i(9, 5), 10, RANGED]], 3)), "attack 2", "exactly RNG 4")


func test_a_shooter_steps_just_into_range():
	assert_eq(_choice(_battle([[Vector2i(5, 5), 10]], [[Vector2i(12, 5), 1, RANGED_HERO]], 3)), "move (9, 5)", "one action: it shoots next turn")
	assert_eq(_choice(_battle([[Vector2i(5, 5), 10]], [[Vector2i(12, 5), 10, RANGED]], 3)), "move (9, 5)")


func test_a_shooter_out_of_range_walks_closer():
	assert_eq(_choice(_battle([[Vector2i(2, 5), 10]], [[Vector2i(14, 5), 10, RANGED]], 3)), "move (10, 5)",
		"8 tiles short, MOV 4")


func test_a_shooter_beside_an_enemy_shoots_rather_than_step_away():
	assert_eq(_choice(_battle([[Vector2i(5, 5), 10]], [[Vector2i(6, 5), 1, RANGED_HERO]], 3)), "attack 2", "one action")


func test_a_boxed_in_shooter_shoots_anyway():
	var walls: Array[Vector2i] = [Vector2i(7, 4), Vector2i(7, 5), Vector2i(7, 6), Vector2i(6, 4), Vector2i(6, 6)]
	assert_eq(_choice(_battle([[Vector2i(5, 5), 10]], [[Vector2i(6, 5), 10, RANGED]], 3, walls)), "attack 2")


func test_without_shots_it_fights_hand_to_hand_for_its_one_action():
	var battle := _battle([[Vector2i(5, 5), 10]], [[Vector2i(9, 5), 10, RANGED]], 3)
	battle.stacks[3].shots_left = 0
	assert_eq(_choice(battle), "move (6, 5)")
	battle.stacks[3].anchor = Vector2i(6, 5)
	assert_eq(_choice(battle), "attack 2")


# --- Abilities ------------------------------------------------------------------------------

func test_an_ability_comes_with_a_free_attack_or_replaces_a_weaker_one():
	# Next to its target it has the action for Ember and still its free melee attack.
	var battle := _battle([[Vector2i(5, 5), 10]], [[Vector2i(6, 5), 10, _knows(&"ember")]], 3)
	assert_eq(_choice(battle), "ember 2")
	_take_turn(battle)
	assert_eq([battle.active_unit_id, _choice(battle)], [3, "attack 2"])
	# Ember by 10 = 20 damage. When it has to walk: damage 3 each = 30 (better), damage 1 each = 10 (worse).
	assert_eq(_choice(_battle([[Vector2i(5, 5), 10]], [[Vector2i(9, 5), 10, _knows(&"ember", {"traits":
		[Ids.TRAIT_NO_RETALIATION] as Array[StringName]})]], 3)), "move (6, 5), attack 2")
	battle = _battle([[Vector2i(5, 5), 10]], [[Vector2i(9, 5), 10, _knows(&"ember", {"dmg_min": 1, "dmg_max": 1})]], 3)
	assert_eq(_choice(battle), "ember 2")
	battle.stacks[3].ability_uses[&"ember"] = 0
	assert_eq(_choice(battle), "move (6, 5), attack 2", "no uses left")


func test_an_ability_is_used_on_the_way_to_a_far_target():
	assert_eq(_choice(_battle([[Vector2i(2, 5), 10]], [[Vector2i(14, 5), 10, _knows(&"ember")]], 3)), "ember 2",
		"one action: the ability first")
	var priced := _ability(&"ember").duplicate() as AbilityData
	priced.mana_cost = 2 # every hero's ability has a price; an enemy one does not pay it
	assert_eq(_choice(_battle([[Vector2i(2, 5), 10]], [[Vector2i(14, 5), 1, {"abilities": [priced] as Array[AbilityData]}.merged(
		{"kind": Ids.UNIT_KIND_CHAMPION, "gold_cost": 0})]], 3)), "move (10, 5), ember 2")


func test_a_heal_waits_until_all_of_it_is_needed():
	# Prayer by 10 = 20 HP.
	var battle := _battle([[Vector2i(0, 0), 10]], [[Vector2i(15, 0), 10, _knows(&"prayer_lesser")], [Vector2i(14, 5), 10]], 3)
	battle.deal_damage(battle.stacks[4], 19)
	assert_eq(_choice(battle), "move (11, 0)")
	battle.deal_damage(battle.stacks[4], 1)
	assert_eq(_choice(battle), "prayer_lesser 4")
	_take_turn(battle)
	assert_eq(battle.stacks[4].count, 10)


func test_shield_wall_goes_to_the_ally_in_danger():
	# Unit 3 cannot attack this turn. Unit 4 is next to the enemy; unit 5 is far away.
	var battle := _battle([[Vector2i(4, 5), 20]], [[Vector2i(14, 5), 10, _knows(&"shield_wall_lesser")],
		[Vector2i(5, 5), 10], [Vector2i(14, 9), 10]], 3)
	assert_eq(_choice(battle), "shield_wall_lesser 4")
	battle.stacks[4].statuses.apply(battle.stacks[4], &"resist_up", Ids.STAT_RESIST, 15, 1.0, 2)
	assert_eq(_choice(battle), "move (11, 4)", "it already has one")


func test_static_slows_the_enemy_that_hits_hardest():
	assert_eq(_choice(_battle([[Vector2i(0, 0), 10], [Vector2i(0, 2), 10, {"dmg_min": 6, "dmg_max": 6}]],
		[[Vector2i(14, 5), 10, _knows(&"static")]], 4)), "static 3")


func test_fire_breath_covers_enemies_and_spares_friends_and_itself():
	# Fire Breath by 1 = 15 to everything on 7 tiles. The user attacks for only 3.
	var dragon := _knows(&"fire_breath", {"hp": 100})
	var battle := _battle([[Vector2i(5, 5), 10], [Vector2i(7, 5), 10]], [[Vector2i(15, 0), 1, dragon], [Vector2i(5, 7), 10]], 4)
	assert_eq(_choice(battle), "fire_breath (6, 5)", "touches (5, 5) and (7, 5), not the friend at (5, 7)")
	# Standing between them it would burn too: with 15 HP left that would be its end.
	battle = _battle([[Vector2i(5, 5), 10], [Vector2i(7, 5), 10]], [[Vector2i(6, 5), 1, dragon]], 4)
	battle.deal_damage(battle.stacks[4], 85)
	var actions := BattleAI.choose_actions(battle, 4)
	assert_eq(actions[0].type, CombatAction.ABILITY)
	assert_false(BattleCards.area_targets(battle, actions[0].tile, 3).has(4))


func test_an_ability_not_allowed_in_the_arena_is_not_used():
	var caller := _knows(&"call_lightning", {"kind": Ids.UNIT_KIND_CHAMPION, "gold_cost": 0, "mag": 3})
	for arena: StringName in Ids.ARENAS:
		var battle := _battle([[Vector2i(0, 0), 10]], [[Vector2i(9, 0), 1, caller]], 3, [], [], arena)
		assert_eq(_choice(battle), "move (5, 0), %s" % ("call_lightning 2" if arena == Ids.ARENA_OVERWORLD else "defend"))


# --- The commander --------------------------------------------------------------------------

func test_the_commander_keeps_back_while_its_army_lives():
	var battle := _battle([[Vector2i(5, 0), 10]], [[Vector2i(12, 5), 10]], COMMANDER)
	assert_eq(_choice(battle), "defend", "it does not advance")
	battle.stacks[3].anchor = Vector2i(2, 11)
	assert_eq(_choice(battle), "defend", "the 30 it would get back is worth more than its 6")
	battle.stacks[3].has_retaliated = true
	assert_eq(_choice(battle), "attack 3", "a free hit")
	battle.stacks[3].anchor = Vector2i(12, 11)
	battle.deal_damage(battle.stacks[2], 1000)
	assert_eq(_choice(battle), "move (5, 11), defend", "alone, it has to fight")


func test_a_card_is_chosen_with_its_best_target_one_a_turn():
	# Fire Bolt (18 damage) goes where 18 HP are worth most; the stack with 1 creature has only 10.
	var battle := _battle([[Vector2i(0, 0), 10]], [[Vector2i(12, 5), 1], [Vector2i(12, 7), 10]], COMMANDER, [],
		[&"fire_bolt", &"mend"])
	battle.deal_damage(battle.stacks[2], 7)
	assert_eq(BattleAI.choose_card(battle), {"instance_id": 1, "target_id": 4, "target_tile": NO_TILE})
	assert_true(battle.play_card(1, 4).ok)
	assert_eq(BattleAI.choose_card(battle), {}, "one card a turn, although the Mend would help")
	battle = _battle([[Vector2i(0, 0), 10]], [[Vector2i(12, 5), 10]], COMMANDER, [], [&"mend"])
	assert_eq(BattleAI.choose_card(battle), {}, "nobody needs the Mend")
	battle.deal_damage(battle.stacks[2], 7)
	assert_eq(BattleAI.choose_card(battle), {"instance_id": 1, "target_id": 2, "target_tile": NO_TILE})


func test_the_strongest_card_is_chosen_whatever_it_costs():
	# Chain Lightning (3 mana, 20 damage and half to the other) gives more, Fire Bolt (2 mana, 18) gives more per mana.
	var battle := _battle([[Vector2i(0, 0), 10]], [[Vector2i(12, 5), 10], [Vector2i(12, 7), 1]], COMMANDER, [],
		[&"fire_bolt", &"chain_lightning"])
	assert_eq(BattleAI.choose_card(battle)["instance_id"], 2)
	# The same damage for less mana.
	var dear: CardData = _content.cards.get_by_id(&"fire_bolt").duplicate()
	dear.id = &"dear_bolt"
	dear.cost = 3
	battle = _battle([[Vector2i(0, 0), 10]], [[Vector2i(12, 5), 10]], COMMANDER, [], [dear, &"fire_bolt"])
	assert_eq(BattleAI.choose_card(battle)["instance_id"], 2)


func test_cards_that_do_nothing_are_kept():
	# Everybody is too far apart for damage buffs, unhurt, and the stack already has Haste.
	var battle := _battle([[Vector2i(0, 0), 10]], [[Vector2i(15, 5), 10]], COMMANDER, [],
		[&"battle_cry", &"battle_hymn", &"iron_hide", &"mend"])
	assert_eq(BattleAI.choose_card(battle), {})


func test_every_card_of_the_pool_finds_a_use():
	# In the middle of a fight, with every unit hurt: each card alone in the hand is played (Rally before the fight).
	for id: StringName in _content.cards.get_ids():
		var far := id == &"rally"
		var battle := _battle([[Vector2i(5, 5), 10]], [[Vector2i(15 if far else 6, 5), 10], [Vector2i(9, 5), 10]], COMMANDER, [],
			[id, id, id, id, id, id])
		battle.deal_damage(battle.stacks[2], 30)
		battle.deck.mana = 9 # enough for any card
		var choice := BattleAI.choose_card(battle)
		assert_false(choice.is_empty(), String(id))
		if not choice.is_empty():
			assert_eq(battle.play_card(choice["instance_id"], choice["target_id"], choice["target_tile"]).error,
				ActionResult.ERR_NONE, String(id))


func test_firestorm_never_fells_the_commander():
	var battle := _battle([[Vector2i(5, 0), 10]], [[Vector2i(2, 11), 10]], COMMANDER, [], [&"firestorm"])
	battle.deal_damage(battle.stacks[COMMANDER], 240)
	var choice := BattleAI.choose_card(battle)
	assert_false(BattleCards.area_targets(battle, choice["target_tile"], 3).has(COMMANDER), "14 damage, 10 HP left")


func test_a_draw_card_is_played_when_nothing_else_helps_and_the_deck_has_more():
	# Unhurt and far apart: Mend does nothing. 8 cards, so a hand of 5 can grow.
	var hands := {}
	for size: int in [2, 8]:
		var cards: Array = [&"quick_draw", &"mend", &"mend", &"mend", &"mend", &"mend", &"mend", &"mend"].slice(0, size)
		var battle := _battle([[Vector2i(0, 0), 10]], [[Vector2i(15, 5), 10]], COMMANDER, [], cards)
		while not battle.deck.hand.has(1):
			battle.apply_action(CombatAction.defend(battle.active_unit_id))
		hands[size] = BattleAI.choose_card(battle)
	assert_eq(hands[2], {}, "the whole deck is in hand every turn")
	assert_eq(hands[8], {"instance_id": 1, "target_id": NO_TARGET, "target_tile": NO_TILE})


# --- Contract -------------------------------------------------------------------------------

func test_deciding_changes_nothing_and_always_gives_the_same_answer():
	var battle := _battle([[Vector2i(5, 5), 10], [Vector2i(5, 7), 10, RANGED]], [[Vector2i(8, 5), 10, _knows(&"fire_breath")]], 4)
	var before := _snapshot(battle)
	var first := _choice(battle)
	assert_eq(_choice(battle), first)
	assert_eq(_snapshot(battle), before)
	battle = _battle([[Vector2i(5, 5), 10]], [[Vector2i(6, 5), 10]], COMMANDER, [], [&"firestorm", &"haste", &"quick_draw"])
	before = _snapshot(battle)
	assert_eq(BattleAI.choose_card(battle), BattleAI.choose_card(battle))
	assert_eq(_snapshot(battle), before)


func test_wrong_calls_are_refused():
	var battle := _battle([[Vector2i(5, 5), 10]], [[Vector2i(6, 5), 10]], 3, [], [&"haste"])
	assert_eq(BattleAI.choose_card(battle), {}, "not the commander's turn")
	assert_push_error_count(0)
	assert_eq(BattleAI.choose_actions(battle, 2), [] as Array[CombatAction])
	assert_push_error("unit 2 is not the active unit")
	assert_eq(BattleAI.choose_actions(null, 2), [] as Array[CombatAction])
	assert_push_error("battle is null")
	assert_eq(BattleAI.choose_card(null), {})
	assert_push_error("battle is null")
	battle.deal_damage(battle.stacks[COMMANDER], 1000)
	battle.deal_damage(battle.stacks[2], 1000)
	battle.apply_action(CombatAction.defend(3))
	assert_true(battle.is_battle_over)
	assert_eq(BattleAI.choose_actions(battle, 3), [] as Array[CombatAction])


# --- Never illegal --------------------------------------------------------------------------

func test_50_random_battles_without_an_illegal_action():
	# Unlike test_battle_sim_v2.gd, these are messy on purpose: units of made-up types (any size, speed, range,
	# traits and abilities) anywhere on a grid with many walls, some already hurt, out of shots or under effects,
	# and between turns some are moved about. Only the first 25 turns are played.
	var checked := {CombatAction.MOVE: 0, CombatAction.ATTACK: 0, CombatAction.ABILITY: 0, CombatAction.DEFEND: 0,
		CombatAction.END_TURN: 1000, &"card": 0}
	for seed_value in range(1, 51):
		var rng := _rng(5000 + seed_value)
		var battle := _random_battle(rng)
		for turn in 25:
			if battle.is_battle_over:
				break
			var label := "seed %d turn %d" % [seed_value, turn]
			var active := battle.active_unit_id
			var card := BattleAI.choose_card(battle)
			while not card.is_empty():
				checked[&"card"] += 1
				if not battle.play_card(card["instance_id"], card["target_id"], card["target_tile"]).ok:
					fail_test("%s: card %s refused" % [label, card])
					return
				card = BattleAI.choose_card(battle)
			if battle.is_battle_over or battle.active_unit_id != active:
				continue
			var actions := BattleAI.choose_actions(battle, active)
			if actions.is_empty() or actions.size() > 2 \
					or (actions.size() == 2 and actions[0].type != CombatAction.MOVE):
				fail_test("%s: not a turn: %s" % [label, actions.map(func(a: CombatAction) -> Dictionary: return a.to_dict())])
				return
			for action: CombatAction in actions:
				checked[action.type] += 1
				var error := battle.apply_action(action).error
				if error != ActionResult.ERR_NONE:
					fail_test("%s: %s refused (%s)" % [label, action.to_dict(), error])
					return
			_scatter(battle, rng, 1)
	for kind: StringName in checked:
		assert_gt(checked[kind], 100, "%s was tried often" % kind)
	gut.p("50 random battles: %s" % checked)


func _random_battle(rng: Rng) -> BattleState:
	var arena: StringName = Ids.ARENAS[rng.roll(0, 1)]
	var grid_size := _rules.get_battle_grid_size(arena)
	var config := BattleState.Setup.new()
	config.arena = arena
	config.rng = rng
	config.rules = _content.rules.duplicate()
	config.rules.starter_cards = _rules.starter_cards
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _rules)
	config.cards = _content.cards
	config.collection = CardCollection.new()
	var card_ids := _content.cards.get_ids()
	for i in 8:
		config.collection.add_card(card_ids[rng.roll(0, card_ids.size() - 1)])
	for i in rng.roll(1, 3):
		var placement := BattleState.Placement.new()
		placement.source = _random_stack(rng, StringName("hero_%d" % i), HERO, arena)
		placement.anchor = Vector2i(int(placement.source.type.size == 3), i * (2 if arena == Ids.ARENA_DUNGEON else 3) \
			+ int(placement.source.type.size == 3)) # as many rows as the biggest unit
		config.placements.append(placement)
	config.commander_anchor = Vector2i(0, grid_size.y - 2)
	for i in rng.roll(1, 4):
		config.enemies.append(_random_stack(rng, StringName("enemy_%d" % i), ENEMY, arena))
	var battle := BattleState.new()
	assert_true(battle.setup(config))
	for i in rng.roll(0, 25):
		var tile := Vector2i(rng.roll(0, grid_size.x - 1), rng.roll(0, grid_size.y - 1))
		if battle.get_stack_at(tile) == null:
			battle.grid.set_blocked(tile, true)
	assert_true(battle.start().ok)
	_scatter(battle, rng, battle.stacks.size())
	for stack: StackState in battle.stacks.values():
		stack.take_damage(rng.roll(0, stack.get_total_hp() / 2))
		if rng.chance(0.2):
			stack.shots_left = 0
		if rng.chance(0.3):
			stack.statuses.apply(stack, &"mov_down", Ids.STAT_MOV, -rng.roll(1, 9), 1.0, 3)
		if rng.chance(0.3):
			stack.statuses.apply(stack, &"ini_down", Ids.STAT_INI, -4, 1.0, 3)
			battle.sync_initiative(stack)
	return battle


func _random_stack(rng: Rng, id: StringName, side: StringName, arena: StringName) -> StackState:
	var fields := {"hp": rng.roll(1, 60), "atk": rng.roll(0, 20), "dmg_min": rng.roll(1, 5),
		"dmg_max": rng.roll(5, 9), "ini": rng.roll(4, 14), "mov": rng.roll(0, 9),
		"size": rng.roll(1, 3 if arena == Ids.ARENA_OVERWORLD else 2)}
	if rng.chance(0.35):
		fields.merge({"attack_range": rng.roll(2, 9), "shots": rng.roll(1, 6)})
	var traits: Array[StringName] = []
	for trait_id: StringName in Ids.TRAITS:
		if rng.chance(0.3):
			traits.append(trait_id)
	fields["traits"] = traits
	var abilities: Array[AbilityData] = []
	for ability_id: StringName in [&"shield_wall_lesser", &"prayer_lesser", &"ember", &"static", &"fire_breath", &"volley"]:
		if rng.chance(0.25):
			abilities.append(_ability(ability_id))
	fields["abilities"] = abilities
	return StackState.from_type(-1, _type(id, fields), side, rng.roll(1, 40))


## Puts `count` living units on random free places.
func _scatter(battle: BattleState, rng: Rng, count: int) -> void:
	var living := battle.get_stacks_on_side(HERO) + battle.get_stacks_on_side(ENEMY)
	for i in count:
		var stack: StackState = living[rng.roll(0, living.size() - 1)]
		var size := stack.type.size
		var anchor := Vector2i(rng.roll(0, battle.grid.width - size), rng.roll(0, battle.grid.height - size))
		if battle.grid.footprint_tiles(anchor, size).all(func(tile: Vector2i) -> bool:
				var there := battle.get_stack_at(tile)
				return not battle.grid.is_blocked(tile) and (there == null or there == stack)):
			stack.anchor = anchor
