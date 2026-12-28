class_name UnitFace
extends HBoxContainer
## The one look of a unit outside battle (M20-T5): its portrait, then a name (with its special traits, underlined) and a line of icons
## and numbers under it, for the rows of the Recruit panel. chip() is the small version for a stack in a list. The tooltip of both is the
## stat card (UnitCard).

const PORTRAIT_SIZE := Vector2(32, 32) ## Portraits are drawn at 32x32: show them at 32 or 64, never between.
const GONE_TINT := Color(0.55, 0.5, 0.5) ## Over the row of a unit that has fallen.

var _make_card: Callable ## Makes the stat card.


## A panel with a stat card as its tooltip. `tooltip_text` starts with the name; its other lines are the notes under the card.
class CardPanel:
	extends PanelContainer
	var make_card: Callable ## The notes -> the card.

	func _make_custom_tooltip(for_text: String) -> Object:
		return make_card.call(for_text.substr(for_text.get_slice("\n", 0).length()).strip_edges())


## `commander`: for what it adds to the stats on the card.
static func create(definition: UnitTypeData, detail: String, detail_node: String, rules: RulesConfig, commander: CommanderState) -> UnitFace:
	var face := UnitFace.new()
	var stack := StackState.from_type(-1, definition, Ids.SIDE_HERO, 1)
	face._make_card = func() -> Control:
		var card := UnitCard.hover(stack, rules, commander, "")
		card.count_badge.hide()
		return card
	face.tooltip_text = definition.display_name
	face.add_theme_constant_override("separation", 6)
	face.add_child(portrait(definition))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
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


func _make_custom_tooltip(_for_text: String) -> Object:
	return _make_card.call()


## Portrait, count and (with the commander, for the player's own army) level of one stack.
static func chip(stack: StackState, rules: RulesConfig, commander: CommanderState = null) -> CardPanel:
	var box := CardPanel.new()
	box.make_card = func(notes: String) -> Control: return UnitCard.hover(stack, rules, commander, notes)
	box.name = "Stack_%s" % stack.get_deploy_id()
	box.theme_type_variation = &"PanelRow"
	box.tooltip_text = stack.type.display_name
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	row.add_child(portrait(stack.type))
	row.add_child(_label("Count", str(stack.count) if stack.type.kind == Ids.UNIT_KIND_CREATURE else Glyph.HERO))
	if commander != null and stack.type.kind == Ids.UNIT_KIND_CREATURE:
		var level := _label("Level", ("%s Lv%d" % [UnitTiers.NUMERALS[stack.barracks_tier], stack.get_level(rules)]) if stack.barracks_tier > 1
			else "Lv%d" % stack.get_level(rules))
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
