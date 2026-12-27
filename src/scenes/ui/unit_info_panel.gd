class_name UnitInfoPanel
extends PanelContainer
## One unit at a glance in battle (M20-T4): the one under the mouse (on the field or in the turn order bar), or
## else the one whose turn it is. Portrait, a bar with its HP (of the whole stack) in the color of its side, a dot for each action it has left, and its
## stats, weak spots, buffs and debuffs in icons (Glyph). The tooltips have the words, and the stat sheet (Alt + right click)
## the full list. It only reads BattleState.

const MAX_EFFECTS := 6

var unit_id := -1 ## The unit shown.

@onready var portrait: TextureRect = %Portrait
@onready var name_label: Label = %Name
@onready var turn_label: Label = %Turn
@onready var hp_bar: StatBar = %HpBar
@onready var stats_line: IconLine = %Stats
@onready var pace_line: IconLine = %Pace
@onready var weak_line: IconLine = %Weak
@onready var resist_line: IconLine = %Resists
@onready var special_label: IconLine = %Special
@onready var effects_box: HFlowContainer = %Effects


## Shows `shown_id`, or the active unit when it names no living one.
func show_unit(state: BattleState, shown_id := -1) -> void:
	var stack: StackState = state.stacks.get(shown_id)
	if stack == null or stack.is_dead():
		stack = state.get_active_stack()
	visible = stack != null and not state.is_battle_over
	if not visible:
		unit_id = -1
		return
	unit_id = stack.unit_id
	var type := stack.type
	var commander := type.kind == Ids.UNIT_KIND_COMMANDER and state.commander != null
	portrait.texture = Portraits.load_for(type.portrait)
	name_label.text = "%s%s" % ["%d× " % stack.count if type.kind == Ids.UNIT_KIND_CREATURE else "", type.display_name]
	if commander:
		name_label.text += " %d" % state.commander.level
	name_label.tooltip_text = UnitSheet.subtitle(stack)
	turn_label.visible = stack.unit_id == state.active_unit_id
	turn_label.text = UnitSheet.actions_icons(state)
	turn_label.tooltip_text = "%s: %s" % ["Your turn" if stack.side == Ids.SIDE_HERO else "Enemy turn", UnitSheet.actions_line(state)]
	hp_bar.set_fill(Palette.shared().player if stack.side == Ids.SIDE_HERO else Palette.shared().enemy)
	hp_bar.show_amount(stack.get_total_hp(), stack.start_count * type.hp)
	if type.kind == Ids.UNIT_KIND_CREATURE:
		hp_bar.tooltip_text = "Hit points of the whole stack\nThe first creature: %s" % UnitSheet.hp_line(stack)
	_show_stats(state, stack, commander)
	weak_line.show_text(UnitSheet.resistance_icons(stack, true), Palette.shared().menu_bad)
	resist_line.show_text(UnitSheet.resistance_icons(stack, false), Palette.shared().menu_good)
	weak_line.visible = weak_line.plain != ""
	resist_line.visible = resist_line.plain != ""
	var specials := UnitSheet.special_names(type)
	var lines := UnitSheet.passive_lines(type)
	if type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER:
		specials = UnitSheet.commander_brief(stack)
		lines += UnitSheet.spell_lines(stack, state.rules, true)
	special_label.show_text(specials, Palette.shared().menu_text_muted, UnitSheet.terms(lines))
	special_label.visible = specials != ""
	_show_effects(stack)
	if state.timeline.is_delayed(stack.unit_id):
		_add_line(Glyph.LATER, "Turn pushed back", Palette.shared().menu_bad)
	effects_box.visible = effects_box.get_child_count() > 0
	reset_size()


func _show_stats(state: BattleState, stack: StackState, commander: bool) -> void:
	var type := stack.type
	var hits := "%s%d  %s%d-%d" % [Glyph.ATK, stack.get_stat(Ids.STAT_ATK), Glyph.DAMAGE_TYPES[type.damage_type],
		type.dmg_min, type.dmg_max]
	if stack.get_element(state.rules) != &"":
		hits += " +" + Glyph.DAMAGE_TYPES[stack.get_element(state.rules)]
	stats_line.hint = "Attack shape: %s" % stack.get_shape(state.rules) if stack.get_shape(state.rules) != &"" else ""
	if commander:
		hits += "  %s%d" % [Glyph.POWER, state.commander.get_spell_power()]
	stats_line.show_text(hits)
	var pace := "%s%d  %s%d  %s%s" % [Glyph.INI, stack.get_stat(Ids.STAT_INI), Glyph.SPEED, stack.get_stat(Ids.STAT_MOV),
		Glyph.RANGE, UnitSheet.range_text(stack)]
	if type.is_ranged():
		pace += "  %s%d" % [Glyph.SHOTS, stack.shots_left]
	pace_line.show_text(pace)


func _show_effects(stack: StackState) -> void:
	for child in effects_box.get_children():
		effects_box.remove_child(child)
		child.queue_free()
	var effects := UnitSheet.effects(stack)
	for i in mini(effects.size(), MAX_EFFECTS):
		var line := effects[i]
		_add_line(line.icons, "%s%s (%s)" % [line.get_mark(), line.text, line.duration],
			Palette.shared().menu_good if line.is_buff else Palette.shared().menu_bad)
	if effects.size() > MAX_EFFECTS:
		_add_line("+%d" % (effects.size() - MAX_EFFECTS), "More on the stat sheet", Palette.shared().menu_text)


func _add_line(text: String, words: String, color: Color) -> void:
	var line := IconLine.create(text, "Effect", words)
	line.show_text(text, color)
	effects_box.add_child(line)
