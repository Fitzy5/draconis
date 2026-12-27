class_name UnitCard
extends VBoxContainer
## The stat card of a unit, as camilo drew it (2026-12-27): name and level; the portrait with the count of the stack on its corner;
## beside it attack with its damage type, hit points of one creature, Ability Power, and an underlined "Resist" that lists the
## resistances under the mouse; then the underlined names of all its skills and traits, each with its text under the mouse.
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
	skills_line = IconLine.create("", "Skills").wrap_at(WIDTH)
	abilities.add_child(skills_line)


## `power`: its Ability Power, when that is not a stat of its type (the commander).
func show_unit(stack: StackState, rules: RulesConfig, level := "", power := -1, in_battle := false) -> void:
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
	skills_line.show_text(", ".join(skills.keys()), Palette.shared().menu_text_muted, skills)
	skills_line.visible = not skills.is_empty()
