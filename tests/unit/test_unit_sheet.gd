extends GutTest
## UnitSheet: the HP line, the stat rows and the buff and debuff lines of a unit in a battle.

var _content: Content
var _state: BattleState


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_state = BattleView.make_demo_state(Ids.ARENA_OVERWORLD, BattleView.DEMO_SEED, _content)
	assert_true(_state.start().ok)


func _find(unit_id: StringName) -> StackState:
	for stack: StackState in _state.stacks.values():
		if stack.type.id == unit_id:
			return stack
	return null


func _value(stack: StackState, label: String) -> UnitSheet.Row:
	for row in UnitSheet.rows(_state, stack):
		if row.label == label:
			return row
	return null


func test_hp_line_is_the_top_creature() -> void:
	var stack := _find(&"swordsman")
	var hp := stack.type.hp
	assert_eq(UnitSheet.hp_line(stack), Glyph.HP + "%d/%d" % [hp, hp])
	stack.take_damage(hp + 3)
	assert_eq(UnitSheet.hp_line(stack), Glyph.HP + "%d/%d" % [hp - 3, hp])
	assert_eq(_value(stack, "Creatures").value, "23 of 24")
	assert_eq(_value(stack, "Total HP").value, "%d/%d" % [23 * hp - 3, 24 * hp])


func test_champion_and_commander_have_their_own_rows() -> void:
	var knight := _find(&"knight")
	assert_null(_value(knight, "Creatures"))
	assert_eq(_value(knight, "Magic").value, str(knight.type.mag))
	var commander := _find(&"commander")
	assert_eq(_value(commander, "Level").value, "1")
	assert_eq(_value(commander, "Ability power").value, str(_state.commander.spell_power))
	assert_eq(UnitSheet.subtitle(commander), "Your commander, Knight")
	assert_eq(UnitSheet.subtitle(_find(&"goblin")), "Enemy creature stack")


func test_ranged_units_list_their_range() -> void:
	var bowman := _find(&"bowman")
	assert_eq(_value(bowman, "Range").value, str(bowman.type.attack_range))
	assert_eq(_value(_find(&"swordsman"), "Range").value, "1")


func test_changed_stats_show_the_base_value() -> void:
	var stack := _find(&"swordsman")
	stack.set_auras({}) # the commander beside it raises its ATK (4h)
	assert_eq(_value(stack, "Attack").change, 0)
	stack.statuses.apply(stack, &"atk_up", Ids.STAT_ATK, 4, 1.0, 3)
	stack.statuses.apply(stack, &"def_down", Ids.STAT_RESIST, -1, 1.0, 1)
	var attack := _value(stack, "Attack")
	assert_eq([attack.value, attack.base, attack.change], ["7.4", "3.4", 1])
	assert_eq(_value(stack, "Resists").value, "%s 54, %s 14" % [Glyph.SLASH, Glyph.PIERCING])


func test_each_damage_type_has_its_number_and_symbol() -> void:
	var stack := _find(&"swordsman")
	stack.type = stack.type.duplicate()
	stack.type.atk = 4.0
	stack.type.element = Ids.DAMAGE_FIRE
	stack.set_auras({})
	stack.count = 10
	stack.set_modifier(&"test", Ids.STAT_DAMAGE_PCT, 0, 1.5)
	assert_eq(UnitSheet.attack_brief(stack, _state.rules), "%s 4 %s + 1 %s" % [Glyph.ATK, Glyph.SLASH, Glyph.FIRE])
	assert_eq(UnitSheet.damage_text(stack, _state.rules), "Total damage 10 × 4 +50%%\n60 %s + 15 %s = 75" % [Glyph.SLASH, Glyph.FIRE])


func test_a_rules_text_shows_its_number_as_it_is_now() -> void:
	var skills := SkillState.new()
	var bolt := _content.cards.get_by_id(&"fire_bolt") as CardData
	assert_eq(UnitSheet.card_text(bolt, 2), "Deal 18 %s damage to an enemy." % Glyph.FIRE)
	skills.learn(_content.skills.get_by_id(&"deeper_burn") as SkillData)
	assert_eq(UnitSheet.card_text(skills.improve_card(bolt, _state.rules), 2), "Deal 24 %s damage to an enemy." % Glyph.FIRE)


func test_effects_list_buffs_and_debuffs_with_their_turns() -> void:
	var stack := _find(&"swordsman")
	stack.set_auras({}) # the commander beside it raises its ATK (4h)
	assert_eq(UnitSheet.effects(stack).size(), 0)
	stack.statuses.apply(stack, &"atk_up", Ids.STAT_ATK, 4, 1.0, 3)
	stack.statuses.apply(stack, &"damage_pct_down", Ids.STAT_DAMAGE_PCT, 0, 0.8, 1)
	stack.statuses.apply_defend(stack, _state.rules)
	var lines := UnitSheet.effects(stack)
	assert_eq([lines[0].text, lines[0].duration, lines[0].is_buff], ["ATK +4", "3 more turns", true])
	assert_eq([lines[1].text, lines[1].duration, lines[1].is_buff], ["Damage -20%", "1 more turn", false])
	assert_eq([lines[2].text, lines[2].duration, lines[2].is_buff],
		["Defend: Resistance +%d" % _state.rules.defend_resist, "until its next turn", true])


func test_split_says_what_it_does_until_it_is_used() -> void:
	var wolves := _find(&"wolf")
	wolves.anchor = Vector2i(10, 6) # room for the second half
	assert_eq(_value(wolves, "Traits").value, "Split")
	assert_eq(_value(wolves, "Split").value, "when hit, 2 stacks of 66%")
	_state.deal_damage(wolves, 1)
	assert_eq(_value(wolves, "Split").value, "done")
	assert_null(_value(_find(&"goblin"), "Split"))
