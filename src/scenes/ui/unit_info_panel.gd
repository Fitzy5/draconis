class_name UnitInfoPanel
extends PanelContainer
## One unit at a glance in battle (M20-T4): the one under the mouse (on the field or in the turn order bar), or
## else the one whose turn it is: its stat card (UnitCard), then what matters in its turn, in icons: initiative, speed, range,
## shots, how many of the next turns are its own, a dot for each action it has left, buffs and debuffs. The stat sheet (Alt + right click) has the full list. It only reads
## BattleState.

const MAX_EFFECTS := 6

var unit_id := -1 ## The unit shown.

@onready var card: UnitCard = %Card
@onready var turn_label: Label = %Turn
@onready var pace_line: IconLine = %Pace
@onready var turns_label: Label = %Turns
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
	card.show_unit(stack, state.rules, _get_level(state, stack), state.commander.get_spell_power() if commander else -1, true)
	turn_label.visible = stack.unit_id == state.active_unit_id
	turn_label.text = UnitSheet.actions_icons(state)
	turn_label.tooltip_text = "%s: %s" % ["Your turn" if stack.side == Ids.SIDE_HERO else "Enemy turn", UnitSheet.actions_line(state)]
	_show_pace(stack)
	var turns := state.preview_turns(TimelineBar.TURNS).count(stack.unit_id)
	turns_label.text = "%d of the next %d turns" % [turns, TimelineBar.TURNS]
	_show_effects(stack)
	if state.timeline.is_delayed(stack.unit_id):
		_add_line(Glyph.LATER, "Turn pushed back", Palette.shared().menu_bad)
	effects_box.visible = effects_box.get_child_count() > 0
	reset_size()


## Empty for enemies and allies: they have none.
func _get_level(state: BattleState, stack: StackState) -> String:
	if stack.side != Ids.SIDE_HERO or stack.faction != &"" or state.commander == null:
		return ""
	return UnitCard.level_text(stack, state.rules, state.commander)


func _show_pace(stack: StackState) -> void:
	var pace := "%s%d  %s%d  %s%s" % [Glyph.INI, stack.get_stat(Ids.STAT_INI), Glyph.SPEED, stack.get_stat(Ids.STAT_MOV),
		Glyph.RANGE, UnitSheet.range_text(stack)]
	if stack.type.is_ranged():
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
