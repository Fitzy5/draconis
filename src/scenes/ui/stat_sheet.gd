class_name StatSheet
extends FloatingPanel
## The stat sheet of one unit in a battle (Alt + right click on it): its stats and the buffs and debuffs on
## it, as UnitSheet words them. The screen that owns it calls show_unit() and refresh().

const BUFF_COLOR := Color(0.55, 0.9, 0.5)
const DEBUFF_COLOR := Color(1.0, 0.5, 0.45)
const NO_EFFECTS := "No buffs or debuffs"

var unit_id := -1 ## The unit on the sheet.
var _battle: BattleState

@onready var subtitle_label: Label = %Subtitle
@onready var stats_grid: GridContainer = %Stats
@onready var special_label: Label = %Special
@onready var effects_box: VBoxContainer = %Effects


func show_unit(battle: BattleState, new_unit_id: int) -> void:
	if battle == null or not battle.stacks.has(new_unit_id):
		return
	_battle = battle
	unit_id = new_unit_id
	open_panel()
	refresh()


## Rereads the unit, for a sheet left open while the battle goes on.
func refresh() -> void:
	if not visible or _battle == null:
		return
	var stack: StackState = _battle.stacks[unit_id]
	if stack.is_dead():
		close()
		return
	title = stack.type.display_name
	subtitle_label.text = UnitSheet.subtitle(stack)
	_clear(stats_grid)
	for row in UnitSheet.rows(_battle, stack):
		var name_label := _label(row.label)
		name_label.theme_type_variation = &"MutedLabel"
		stats_grid.add_child(name_label)
		var value := _label(row.value if row.base.is_empty() else "%s (base %s)" % [row.value, row.base])
		value.name = "Value_%s" % row.label.validate_node_name()
		if row.change != 0:
			value.add_theme_color_override("font_color", BUFF_COLOR if row.change > 0 else DEBUFF_COLOR)
		stats_grid.add_child(value)
	special_label.text = UnitSheet.special_line(stack.type)
	special_label.visible = not special_label.text.is_empty()
	_clear(effects_box)
	var lines := UnitSheet.effects(stack)
	for line in lines:
		var label := _label("%s %s (%s)" % ["▲" if line.is_buff else "▼", line.text, line.duration])
		label.add_theme_color_override("font_color", BUFF_COLOR if line.is_buff else DEBUFF_COLOR)
		effects_box.add_child(label)
	if lines.is_empty():
		var none := _label(NO_EFFECTS)
		none.theme_type_variation = &"MutedLabel"
		effects_box.add_child(none)
	reset_size()
	_keep_inside()


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
