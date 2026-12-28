class_name UnitCard
extends VBoxContainer
## The stat card of a unit, as camilo drew it (2026-12-27): name and level; the portrait with the count of the stack on its corner;
## beside it attack with its damage type, hit points of one creature, Ability Power, and an underlined "Resist" that lists the
## resistances under the mouse; then the underlined names of the skills it can use, of what is good for it (its traits and buffs) and
## of what is bad for it (debuffs), each with its text under the mouse.
## The army panel and the battle (UnitInfoPanel) show it on a panel; elsewhere it is the tooltip of a portrait (hover()).

const WIDTH := 162.0
const PORTRAIT_SIZE := Vector2(64, 64)

var name_label: Label
var level_label: Label
var picture: TextureRect
var count_badge: PanelContainer
var attack_line: IconLine
var hp_line: IconLine
var power_line: IconLine
var resist_label: TermLabel
var skills_line: IconLine
var good_line: IconLine
var bad_line: IconLine


## The card of a unit of the player's army with what the `commander` adds, or of any other unit as it is (null).
static func create(source: StackState, rules: RulesConfig, commander: CommanderState = null) -> UnitCard:
	var card := UnitCard.new()
	var stack := source if commander == null else BaseStats.make_unit(source, commander, rules)
	card.show_unit(stack, rules, "" if commander == null else level_text(source, rules, commander))
	return card


## The card as a tooltip, with `notes` under it.
static func hover(source: StackState, rules: RulesConfig, commander: CommanderState, notes: String) -> UnitCard:
	var card := create(source, rules, commander)
	card.theme = preload("res://art/ui/theme.tres")
	if notes != "":
		var label := Label.new()
		label.text = notes
		label.theme_type_variation = &"MutedLabel"
		card.add_child(label)
	return card


## "Lv 3": of a stack, of the commander, or the rank of a hero in its class.
static func level_text(stack: StackState, rules: RulesConfig, commander: CommanderState) -> String:
	match stack.type.kind:
		Ids.UNIT_KIND_CREATURE:
			return "Lv %d" % stack.get_level(rules)
		Ids.UNIT_KIND_COMMANDER:
			return "Lv %d" % commander.level
	return "Lv %d" % commander.hero_ranks.get_rank(stack.type)


func _init() -> void:
	name = "UnitCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	add_theme_constant_override("separation", 3)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)
	name_label = Label.new()
	name_label.name = "Name"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true # the whole of it is in the tooltip
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	head.add_child(name_label)
	level_label = Label.new()
	level_label.name = "Level"
	level_label.theme_type_variation = &"AccentLabel"
	head.add_child(level_label)

	var body := HBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 8)
	add_child(body)
	picture = TextureRect.new()
	picture.name = "Portrait"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = PORTRAIT_SIZE
	picture.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(picture)
	count_badge = CardTile.corner_badge("Count", "", &"")
	picture.add_child(count_badge)
	count_badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT, true)
	count_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	count_badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var stats := VBoxContainer.new()
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_theme_constant_override("separation", 0)
	body.add_child(stats)
	attack_line = IconLine.create("", "Attack")
	hp_line = IconLine.create("", "HP")
	power_line = IconLine.create("", "Power")
	resist_label = TermLabel.create("Resist", "", "Resist")
	for line: Control in [attack_line, hp_line, power_line, resist_label]:
		stats.add_child(line)

	var abilities := VBoxContainer.new()
	abilities.name = "Abilities"
	abilities.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(abilities)
	abilities.add_theme_constant_override("separation", 0)
	skills_line = _add_section(abilities, "Skills", Palette.shared().menu_accent)
	good_line = _add_section(abilities, "Positive", Palette.shared().menu_good)
	bad_line = _add_section(abilities, "Negative", Palette.shared().menu_bad)


## A heading with a line of names under it.
func _add_section(box: VBoxContainer, title: String, color: Color) -> IconLine:
	var section := VBoxContainer.new()
	section.name = title
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.add_theme_constant_override("separation", 0)
	box.add_child(section)
	var heading := Label.new()
	heading.name = "Heading"
	heading.text = title
	heading.add_theme_color_override("font_color", color)
	section.add_child(heading)
	var line := IconLine.create("", "Names").wrap_at(WIDTH)
	section.add_child(line)
	return line


## Hides the whole section when there are no names. Two of the same name share one tooltip.
func _show_section(line: IconLine, names: PackedStringArray, words: Dictionary[String, String]) -> void:
	line.show_text(", ".join(names), Palette.shared().menu_text, words)
	(line.get_parent() as Control).visible = not names.is_empty()


## `power`: its Ability Power, when that is not a stat of its type (the commander). `is_delayed`: its turn was pushed back.
func show_unit(stack: StackState, rules: RulesConfig, level := "", power := -1, in_battle := false,
		is_delayed := false) -> void:
	var type := stack.type
	name_label.text = type.display_name
	name_label.tooltip_text = "%s\n%s" % [type.display_name, UnitSheet.subtitle(stack)]
	level_label.text = level
	picture.texture = Portraits.load_for(type.portrait)
	count_badge.visible = type.kind == Ids.UNIT_KIND_CREATURE and stack.count > 0
	(count_badge.get_node("Count") as Label).text = str(stack.count)
	attack_line.hint = UnitSheet.attack_text(stack, rules)
	attack_line.show_text(UnitSheet.attack_brief(stack, rules))
	hp_line.hint = "" if type.kind != Ids.UNIT_KIND_CREATURE or not in_battle else "The whole stack: %d/%d" % [
		stack.get_total_hp(), stack.start_count * type.hp]
	hp_line.show_text(UnitSheet.hp_brief(stack))
	power_line.show_text("%s %d" % [Glyph.POWER, type.mag if power < 0 else power])
	resist_label.words = UnitSheet.resistance_list(stack)
	var skills := UnitSheet.skills(stack, rules, in_battle)
	_show_section(skills_line, skills.keys(), skills)
	var traits := UnitSheet.card_traits(stack, rules, is_delayed)
	for line: IconLine in [good_line, bad_line]:
		var names: PackedStringArray = []
		var words: Dictionary[String, String] = {}
		for card_trait in traits:
			if card_trait.is_good == (line == good_line):
				names.append(card_trait.name)
				words[card_trait.name] = card_trait.words if not words.has(card_trait.name) \
					else words[card_trait.name] + "\n" + card_trait.words
		_show_section(line, names, words)
