class_name StatSheet
extends FloatingPanel
## The stat sheet of one unit in a battle (Alt + right click on it): its stats and the buffs and debuffs on
## it, as UnitSheet words them. An enemy commander also shows its passives and its spells with the casts left. The screen that owns it calls show_unit() and refresh().

const NO_EFFECTS := "No traits from cards or abilities"
const TEXT_WIDTH := 260.0
const COMMANDER_TEXT_WIDTH := 420.0 ## An enemy commander has more to read; wider, so the sheet fits the window.

var unit_id := -1 ## The unit on the sheet.
var _battle: BattleState

@onready var subtitle_label: Label = %Subtitle
@onready var stats_grid: GridContainer = %Stats
@onready var passives_title: Label = %PassivesTitle
@onready var special_label: Label = %Special
@onready var spells_title: Label = %SpellsTitle
@onready var spells_label: Label = %Spells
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
		if not row.traits.is_empty():
			name_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			stats_grid.add_child(_trait_list(row.traits))
			continue
		var value := _label(row.value if row.base.is_empty() else "%s (base %s)" % [row.value, row.base])
		value.name = "Value_%s" % row.label.validate_node_name()
		if row.change != 0:
			value.add_theme_color_override("font_color", Palette.shared().menu_good if row.change > 0 else Palette.shared().menu_bad)
		stats_grid.add_child(value)
	var leads := stack.type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER
	special_label.text = UnitSheet.STAR + ("\n" + UnitSheet.STAR).join(UnitSheet.passive_lines(stack.type)) if leads else UnitSheet.special_line(stack.type)
	spells_label.text = "\n".join(UnitSheet.spell_lines(stack, _battle.rules, true)) if leads else ""
	for part: Control in [passives_title, spells_title, spells_label]:
		part.visible = leads
	for text: Control in [special_label, spells_label]:
		text.custom_minimum_size.x = COMMANDER_TEXT_WIDTH if leads else TEXT_WIDTH
	special_label.visible = not special_label.text.is_empty()
	_clear(effects_box)
	var lines := UnitSheet.effects(stack)
	for line in lines:
		var label := _label("%s%s (%s)" % [line.get_mark(), line.text, line.duration])
		label.add_theme_color_override("font_color", Palette.shared().menu_good if line.is_buff else Palette.shared().menu_bad)
		effects_box.add_child(label)
	if lines.is_empty():
		var none := _label(NO_EFFECTS)
		none.theme_type_variation = &"MutedLabel"
		effects_box.add_child(none)
	reset_size()
	_keep_inside()


## One line per trait, with the star of its rarity.
func _trait_list(traits: Dictionary[String, StringName]) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.name = "Value_Traits"
	list.add_theme_constant_override("separation", 0)
	for trait_name in traits:
		var line := HBoxContainer.new()
		line.add_child(TraitStar.create(traits[trait_name]))
		line.add_child(_label(trait_name))
		list.add_child(line)
	return list


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
