class_name ClassPanel
extends FloatingPanel
## The choice of the commander's class before a new game: one card per commander of `data/units` (Content.get_commanders)
## with its portrait, how it plays (HeroClassData.commander_text) and its stats. A click on one picks it; the X or Esc goes
## back to the main menu.

signal commander_chosen(commander_id: StringName)

const CARD_SIZE := Vector2(228, 372)
const PORTRAIT := 96

@onready var classes: HBoxContainer = %Classes


func open(content: Content) -> void:
	for old in classes.get_children():
		classes.remove_child(old)
		old.queue_free()
	for type in content.get_commanders():
		classes.add_child(_make_card(type, content.rules))
	open_panel()
	get_button(content.rules.starter_commander).grab_focus()


## The card of a commander, by its unit type id.
func get_button(commander_id: StringName) -> Button:
	return classes.get_node("Class_%s" % commander_id) as Button


func _make_card(type: UnitTypeData, rules: RulesConfig) -> Button:
	var button := Button.new()
	button.name = "Class_%s" % type.id
	button.custom_minimum_size = CARD_SIZE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.set_meta(UiSounds.HOVER_META, &"card_hover")
	button.pressed.connect(func() -> void: commander_chosen.emit(type.id))
	var lines := VBoxContainer.new()
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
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
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(heading)
	var text := _label(type.hero_classes[0].commander_text)
	text.theme_type_variation = &"MutedLabel"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lines.add_child(text)
	lines.add_child(_label(_describe_stats(type, rules)))
	return button


static func _describe_stats(type: UnitTypeData, rules: RulesConfig) -> String:
	var reach := "melee" if not type.is_ranged() else "range %d" % type.attack_range
	return "HP %d\nAttack %d, %s\nDamage %d-%d %s\nAbility Power %d\nInitiative %d\nSpeed %d" % [type.hp, type.atk, reach,
		type.dmg_min, type.dmg_max, type.damage_type, rules.commander_start_spell_power + type.mag, type.ini, type.mov]


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
