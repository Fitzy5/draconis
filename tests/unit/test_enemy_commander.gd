extends GutTest
# Enemy commanders (M29-T1, ROADMAP 4k): a few spells with a few casts each, passives for the whole army, and what the
# player reads about them. The battles use the real units, without crits. Unit ids: 1 = the player's commander, then the
# placements, then the enemies.

const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY

var _content: Content
var _rules: RulesConfig


func before_all() -> void:
	_content = Content.load_default()
	_rules = _content.rules.duplicate()
	_rules.crit_chance = 0.0


func _stack(id: StringName, count: int, side: StringName) -> StackState:
	return StackState.from_type(-1, _content.units.get_by_id(id), side, count)


## 60 Swordsmen (unit 2) against a commander (unit 3) and `count` Swordsmen (unit 4).
func _battle(commander_id: StringName, count: int = 60) -> BattleState:
	var config := BattleState.Setup.new()
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander"), _rules)
	var placement := BattleState.Placement.new()
	placement.source = _stack(&"swordsman", 60, HERO)
	placement.anchor = Vector2i(2, 2)
	config.placements.append(placement)
	config.enemies.assign([_stack(commander_id, 1, ENEMY), _stack(&"swordsman", count, ENEMY)])
	config.rng = Rng.new()
	config.rng.set_seed(1)
	config.rules = _rules
	var battle := BattleState.new()
	assert_true(battle.setup(config))
	assert_true(battle.start().ok)
	return battle


func _run_to(battle: BattleState, unit_id: int) -> void:
	for i in 500:
		if battle.active_unit_id == unit_id:
			return
		battle.apply_action(CombatAction.end_turn(battle.active_unit_id))
	fail_test("unit %d never got a turn" % unit_id)


func test_guards_bosses_of_big_places_and_the_castle_have_one_commander() -> void:
	var armies: Dictionary[String, Dictionary] = {}
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 1)
	for object: Dictionary in game.overworld.objects.values():
		if object.has("guard") or object["type"] == Ids.OBJECT_RED_CASTLE:
			armies[str(object.get("guard", "castle"))] = object[EnemyArmy.KEY]
	for place: String in ["dungeon_01", "dungeon_02", "hollow_tower", "sunken_town", "burnt_town"]:
		for encounter in DungeonData.load_file("res://data/dungeons/%s.json" % place).encounters:
			if encounter.has("boss"):
				armies[place] = encounter[EnemyArmy.KEY]
	assert_eq(armies.size(), 13, "7 guards, the castle and 5 big places")
	for where in armies:
		var leaders := 0
		for id: Variant in armies[where]:
			if (_content.units.get_by_id(StringName(str(id))) as UnitTypeData).kind == Ids.UNIT_KIND_ENEMY_COMMANDER:
				leaders += int(armies[where][id])
		assert_eq(leaders, 1, where)


func test_a_spell_uses_the_whole_mag_and_its_casts_run_out() -> void:
	var battle := _battle(&"castle_lord")
	var target := battle.stacks[2]
	for i in 2:
		_run_to(battle, 3)
		var before := target.get_total_hp()
		assert_true(battle.apply_action(CombatAction.ability(3, &"fire_bolt", 2)).ok)
		assert_eq(before - target.get_total_hp(), 10 + 4 * 10, "Fire Bolt at MAG 10")
		assert_eq(battle.check_action(CombatAction.ability(3, &"dread", -1)), ActionResult.ERR_ALREADY_ACTED, "one cast a turn")
		battle.apply_action(CombatAction.end_turn(3))
	_run_to(battle, 3)
	assert_eq(battle.check_action(CombatAction.ability(3, &"fire_bolt", 2)), ActionResult.ERR_NO_USES_LEFT)
	assert_eq(battle.check_action(CombatAction.ability(3, &"dread", -1)), ActionResult.ERR_NONE, "the others are still there")


func test_passives_reach_the_whole_army_and_end_with_the_commander() -> void:
	var battle := _battle(&"red_captain")
	var def: int = battle.stacks[4].type.def
	assert_eq(battle.stacks[4].get_stat(Ids.STAT_DEF), def + 2, "Drilled Ranks")
	assert_eq(battle.stacks[2].get_stat(Ids.STAT_DEF), def, "not the player's")
	assert_true(TraitRules.has(battle.stacks[3], Ids.SPECIAL_ALWAYS_RETALIATES), "its second passive counts too")
	battle.deal_damage(battle.stacks[3], 10000)
	battle.apply_action(CombatAction.end_turn(battle.active_unit_id))
	assert_eq(battle.stacks[4].get_stat(Ids.STAT_DEF), def)
	assert_false(battle.is_battle_over, "the army fights on")


func test_the_ai_casts_within_the_limits_and_lets_its_army_go_first() -> void:
	for id: StringName in [&"goblin_chief", &"bone_caller", &"red_captain", &"storm_caller", &"red_magister",
			&"griffin_marshal", &"captain_harl", &"general_varga", &"chancellor_merrin", &"castle_lord"]:
		var battle := _battle(id, 200)
		for i in 1000:
			if battle.is_battle_over:
				break
			for action in BattleAI.choose_actions(battle, battle.active_unit_id):
				if i < 4 and action.unit_id == 3:
					assert_ne(action.type, CombatAction.MOVE, "%s lets its army go first" % id)
				assert_true(battle.apply_action(action).ok, "%s: a legal action" % id)
		assert_true(battle.is_battle_over, "%s: the battle ends" % id)
		var casts: Dictionary[StringName, int] = {}
		for event in battle.event_log:
			if event["type"] == BattleState.EVENT_ABILITY_USED and event["unit_id"] == 3:
				casts[event["ability_id"]] = casts.get(event["ability_id"], 0) + 1
		assert_false(casts.is_empty(), "%s casts" % id)
		for spell: AbilityData in battle.stacks[3].type.abilities:
			assert_lte(casts.get(spell.id, 0), spell.uses_per_battle, "%s: %s" % [id, spell.id])


func test_inspecting_shows_what_the_spells_do_and_the_casts_left() -> void:
	var battle := _battle(&"red_magister")
	_run_to(battle, 3)
	battle.apply_action(CombatAction.ability(3, &"fire_bolt", 2))
	assert_eq(UnitSheet.spell_lines(battle.stacks[3], _rules, true)[0],
		"Fire Bolt (1 of 2 casts left): Deal 42 fire damage to one of your units.")
	assert_eq(UnitSheet.passive_lines(battle.stacks[3].type)[0], "Burning Zeal: The whole army gets +3 ATK while it lives.")
	for type: UnitTypeData in _content.units.get_all():
		if type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER:
			var text := OverworldHud.describe_leader([type.id], _content)
			assert_string_contains(text, "Led by: " + type.display_name)
			assert_false(text.contains("{"), text)
