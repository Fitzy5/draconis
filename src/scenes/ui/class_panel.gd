class_name ClassPanel
extends FloatingPanel
## The choice of the commander's class before a new game: one card per commander of `data/units` (Content.get_commanders)
## with its portrait, how it plays (HeroClassData.commander_text) and its stats in icons. A click on one picks it; the X or Esc goes
## back to the main menu.

signal commander_chosen(commander_id: StringName)

const CARD_WIDTH := 188.0
const PADDING := 8
const REST_HEIGHT := 156.0 ## Of a card without its text: portrait, name and two lines of stats.
const PORTRAIT := 64

@onready var classes: HBoxContainer = %Classes


func open(content: Content) -> void:
	for old in classes.get_children():
		classes.remove_child(old)
		old.queue_free()
	for type in content.get_commanders():
		classes.add_child(_make_card(type, content.rules))
	# All as high as the one with the longest text.
	var longest := 0.0
	for card in classes.get_children():
		longest = maxf(longest, CardFace.text_height(card.get_node("Lines/Text"), CARD_WIDTH - PADDING * 2.0))
	for card: Control in classes.get_children():
		card.custom_minimum_size = Vector2(CARD_WIDTH, REST_HEIGHT + longest)
	open_panel()
	get_button(content.rules.starter_commander).grab_focus()


## The card of a commander, by its unit type id.
func get_button(commander_id: StringName) -> Button:
	return classes.get_node("Class_%s" % commander_id) as Button


func _make_card(type: UnitTypeData, rules: RulesConfig) -> Button:
	var button := Button.new()
	button.name = "Class_%s" % type.id
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.set_meta(UiSounds.HOVER_META, &"card_hover")
	button.pressed.connect(func() -> void: commander_chosen.emit(type.id))
	var lines := VBoxContainer.new()
	lines.name = "Lines"
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, PADDING)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(lines)
	var portrait := TextureRect.new()
	portrait.texture = Portraits.load_for(type.portrait)
	portrait.custom_minimum_size = Vector2(PORTRAIT, PORTRAIT)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(portrait)
	var heading := _label(type.get_class_title())
	heading.theme_type_variation = &"PanelTitle"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(heading)
	var text := _label(type.hero_classes[0].commander_text)
	text.name = "Text"
	text.theme_type_variation = &"MutedLabel"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lines.add_child(text)
	for stats in _describe_stats(type, rules):
		var line := IconLine.create(stats, "Stats")
		line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lines.add_child(line)
	return button


static func _describe_stats(type: UnitTypeData, rules: RulesConfig) -> PackedStringArray:
	return ["%s%d  %s%s  %s%d" % [Glyph.HP, type.hp, Glyph.ATK, UnitSheet.number(type.atk), Glyph.POWER, rules.commander_start_spell_power + type.mag],
		"%s %s  %s%d  %s%d  %s%d" % [Glyph.DAMAGE_TYPES[type.damage_type], type.damage_type, Glyph.RANGE, type.attack_range,
			Glyph.INI, type.ini, Glyph.SPEED, type.mov]]


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
