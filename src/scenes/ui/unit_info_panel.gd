class_name UnitInfoPanel
extends PanelContainer
## One unit at a glance in battle (M20-T4): the one under the mouse (on the field or in the turn order bar), or
## else the one whose turn it is. Portrait, HP, the main stats and its buffs and debuffs, worded by UnitSheet;
## the full list is on the stat sheet (Alt + right click). It only reads BattleState.

const MAX_EFFECTS := 6

var unit_id := -1 ## The unit shown.
var _fill := StyleBoxFlat.new()

@onready var portrait: TextureRect = %Portrait
@onready var name_label: Label = %Name
@onready var turn_label: Label = %Turn
@onready var actions_label: Label = %Actions
@onready var hp_bar: ProgressBar = %HpBar
@onready var hp_label: Label = %Hp
@onready var stats_label: Label = %Stats
@onready var special_label: Label = %Special
@onready var effects_box: VBoxContainer = %Effects


func _ready() -> void:
	hp_bar.add_theme_stylebox_override("fill", _fill)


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
	var creature := type.kind == Ids.UNIT_KIND_CREATURE
	portrait.texture = Portraits.load_for(type.portrait)
	var commander := type.kind == Ids.UNIT_KIND_COMMANDER and state.commander != null
	name_label.text = "%s%s" % ["%d " % stack.count if creature else "", type.display_name]
	if commander:
		name_label.text += "  Lv %d" % state.commander.level
	if stack.unit_id == state.active_unit_id:
		turn_label.text = "Your turn" if stack.side == Ids.SIDE_HERO else "Enemy turn"
	else:
		turn_label.text = UnitSheet.subtitle(stack)
	actions_label.visible = stack.unit_id == state.active_unit_id
	actions_label.text = UnitSheet.actions_line(state)
	_fill.bg_color = Palette.shared().player if stack.side == Ids.SIDE_HERO else Palette.shared().enemy
	hp_bar.max_value = type.hp
	hp_bar.value = stack.top_hp
	hp_label.text = "HP %d / %d" % [stack.top_hp, type.hp]
	var lines: PackedStringArray = []
	if stack.can_attack():
		lines.append("ATK %d" % stack.get_stat(Ids.STAT_ATK))
		lines.append("DMG %d-%d %s" % [type.dmg_min, type.dmg_max, type.damage_type])
		for part: StringName in [stack.get_element(state.rules), stack.get_shape(state.rules)]:
			if part != &"":
				lines[1] += ", %s" % part
	lines.append("INI %d   Speed %d" % [stack.get_stat(Ids.STAT_INI), stack.get_stat(Ids.STAT_MOV)])
	if stack.can_attack():
		lines.append("Range %s" % ("any" if stack.get_reach() == StackState.ANY_RANGE else str(stack.get_reach())))
	if type.is_ranged():
		lines[-1] += "   %d shots" % stack.shots_left
	if commander:
		lines.append("SP %d   KN %d" % [state.commander.get_spell_power(), state.commander.get_knowledge()])
	for weak: bool in [true, false]:
		var names := UnitSheet.resistance_text(stack, weak)
		if not names.is_empty():
			lines.append("%s %s" % ["Weak:" if weak else "Resists:", names])
	stats_label.text = "\n".join(lines)
	special_label.text = UnitSheet.special_line(type)
	if type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER:
		special_label.text = UnitSheet.commander_brief(stack)
	special_label.visible = not special_label.text.is_empty()
	_show_effects(stack)
	if state.timeline.is_delayed(stack.unit_id):
		_add_line("▼ Stalled: turn pushed back", Palette.shared().menu_bad)
	reset_size()


func _show_effects(stack: StackState) -> void:
	for child in effects_box.get_children():
		effects_box.remove_child(child)
		child.queue_free()
	var effects := UnitSheet.effects(stack)
	for i in mini(effects.size(), MAX_EFFECTS):
		var line := effects[i]
		_add_line("%s %s (%s)" % ["▲" if line.is_buff else "▼", line.text, line.brief],
			Palette.shared().menu_good if line.is_buff else Palette.shared().menu_bad)
	if effects.size() > MAX_EFFECTS:
		_add_line("+%d more" % (effects.size() - MAX_EFFECTS), Palette.shared().menu_text)


func _add_line(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	effects_box.add_child(label)
