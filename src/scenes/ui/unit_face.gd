class_name UnitFace
extends HBoxContainer
## The one look of a unit outside battle (M20-T5): its portrait, then a name and a muted line under it. The
## champion rows of the army panel and the rows of the Recruit panel use it as it is; chip() is the small
## version for an army stack, shown by both panels.

const PORTRAIT_SIZE := Vector2(32, 32) ## Portraits are drawn at 32x32: show them at 32 or 64, never between.
const CHIP_PORTRAIT_SIZE := Vector2(32, 32)


## `name_width` 0 lets the text take the free space.
static func create(definition: UnitTypeData, detail: String, detail_node := "Detail",
		name_width := 0.0) -> UnitFace:
	var face := UnitFace.new()
	face.tooltip_text = UnitSheet.tooltip(definition, definition.display_name)
	face.add_theme_constant_override("separation", 8)
	face.add_child(_portrait(definition, PORTRAIT_SIZE))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	lines.custom_minimum_size = Vector2(name_width, 0)
	if name_width <= 0.0:
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		face.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	face.add_child(lines)
	lines.add_child(_label("Name", definition.display_name))
	var muted := _label(detail_node, detail)
	muted.theme_type_variation = &"MutedLabel"
	lines.add_child(muted)
	return face


## Portrait, count and (with the rules, for the player's own army) level of one stack; the name and the special trait are in the tooltip.
static func chip(stack: StackState, rules: RulesConfig = null) -> PanelContainer:
	var box := PanelContainer.new()
	box.name = "Stack_%s" % stack.type.id
	box.theme_type_variation = &"PanelRow"
	box.tooltip_text = UnitSheet.tooltip(stack.type, stack.type.display_name)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	row.add_child(_portrait(stack.type, CHIP_PORTRAIT_SIZE))
	row.add_child(_label("Count", "× %d" % stack.count))
	if rules != null:
		var level := _label("Level", "Lv %d" % stack.get_level(rules))
		level.theme_type_variation = &"MutedLabel"
		row.add_child(level)
		box.tooltip_text += "\n" + UnitSheet.level_line(stack, rules) + "\n" + UnitSheet.gear_line(stack, rules)
	return box


static func _portrait(definition: UnitTypeData, portrait_size: Vector2) -> TextureRect:
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.texture = Portraits.load_for(definition.portrait)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = portrait_size
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return portrait


static func _label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	return label
