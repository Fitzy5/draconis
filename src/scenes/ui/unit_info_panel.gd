class_name UnitInfoPanel
extends PanelContainer
## One unit at a glance in battle (M20-T4): its stat card (UnitCard), then what matters in its turn, in icons: initiative, speed,
## range, shots, how many of the next turns are its own and a dot for each action it has left. BattleView has two: the unit whose
## turn it is, in the corner, and beside the pointer the one under the mouse while Alt is held. The stat sheet (Alt + right click)
## has the full list. It only reads BattleState.

var unit_id := -1 ## The unit shown.

@onready var card: UnitCard = %Card
@onready var turn_label: Label = %Turn
@onready var pace_line: IconLine = %Pace
@onready var turns_label: Label = %Turns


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
	card.show_unit(stack, state.rules, _get_level(state, stack), state.commander.get_spell_power() if commander else -1, true,
		state.timeline.is_delayed(stack.unit_id))
	turn_label.visible = stack.unit_id == state.active_unit_id
	turn_label.text = UnitSheet.actions_icons(state)
	turn_label.tooltip_text = "%s: %s" % ["Your turn" if stack.side == Ids.SIDE_HERO else "Enemy turn", UnitSheet.actions_line(state)]
	_show_pace(stack)
	var turns := state.preview_turns(TimelineBar.TURNS).count(stack.unit_id)
	turns_label.text = "%d of the next %d turns" % [turns, TimelineBar.TURNS]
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
