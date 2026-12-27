class_name UnitFace
extends HBoxContainer
## The one look of a unit outside battle (M20-T5): its portrait, then a name (with its special traits, underlined) and a line of icons and numbers under it. The
## champion rows of the army panel and the rows of the Recruit panel use it as it is; chip() is the small
## version for an army stack, shown by both panels.

const PORTRAIT_SIZE := Vector2(32, 32) ## Portraits are drawn at 32x32: show them at 32 or 64, never between.
const GONE_TINT := Color(0.55, 0.5, 0.5) ## Over the row of a unit that has fallen.


## `name_width` 0 lets the text take the free space.
static func create(definition: UnitTypeData, detail: String, detail_node := "Detail",
		name_width := 0.0) -> UnitFace:
	var face := UnitFace.new()
	face.tooltip_text = definition.display_name
	face.add_theme_constant_override("separation", 6)
	face.add_child(portrait(definition))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	lines.custom_minimum_size = Vector2(name_width, 0)
	if name_width <= 0.0:
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		face.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	face.add_child(lines)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(_label("Name", definition.display_name))
	if not definition.get_specials().is_empty():
		var specials := IconLine.create("", "Specials")
		specials.show_text(UnitSheet.special_names(definition), Palette.shared().menu_text_muted,
			UnitSheet.terms(UnitSheet.passive_lines(definition)))
		heading.add_child(specials)
	lines.add_child(heading)
	lines.add_child(IconLine.create(detail, detail_node))
	return face


## Portrait, count and (with the rules, for the player's own army) level of one stack; the name and the special trait are in the tooltip.
static func chip(stack: StackState, rules: RulesConfig = null) -> PanelContainer:
	var box := PanelContainer.new()
	box.name = "Stack_%s" % stack.type.id
	box.theme_type_variation = &"PanelRow"
	box.tooltip_text = UnitSheet.tooltip(stack.type, stack.type.display_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	row.add_child(portrait(stack.type))
	row.add_child(_label("Count", str(stack.count) if stack.type.kind == Ids.UNIT_KIND_CREATURE else Glyph.HERO))
	if rules != null:
		var level := _label("Level", "Lv%d" % stack.get_level(rules))
		level.theme_type_variation = &"MutedLabel"
		row.add_child(level)
		box.tooltip_text += "\n" + UnitSheet.level_line(stack, rules) + "\n" + UnitSheet.gear_line(stack, rules)
	return box


static func portrait(definition: UnitTypeData) -> TextureRect:
	var picture := TextureRect.new()
	picture.name = "Portrait"
	picture.texture = Portraits.load_for(definition.portrait)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = PORTRAIT_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


static func _label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	return label
