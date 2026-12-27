class_name ArmyScreen
extends FloatingPanel
## The army panel of the overworld (M11-T6, ROADMAP 4b.4.13): every champion with its abilities and what they cost, and the
## creature stacks. A stack that reached a level has its new traits to pick from under them, one stack at a time.
## Opened from the overworld HUD (Army button or T). This only shows the game and sends the order.

## A stack picked a trait: the army's power changed.
signal army_changed

const TRAIT_SIZE := Vector2(150, 48)

var game: GameState
var content: Content

@onready var heading: IconLine = %Heading
@onready var champion_rows: GridContainer = %Rows
@onready var army_label: IconLine = %ArmyLabel
@onready var army_box: HFlowContainer = %Army
@onready var trait_pick: Control = %TraitPick
@onready var trait_title: Label = %TraitTitle
@onready var trait_choices: HBoxContainer = %TraitChoices


func _ready() -> void:
	super()
	(%AutoPick as Button).pressed.connect(auto_pick)


func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	refresh()
	open_panel()


## Rebuilds everything from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	_show_heroes()
	_clear(champion_rows)
	for champion in game.army.champions:
		champion_rows.add_child(_make_champion_card(champion))
	_refresh_army()


## "2/4 1": the hero places, never more than there are heroes, and those in dungeons if they are fewer.
func _show_heroes() -> void:
	var heroes := game.army.champions.size()
	var outside := mini(game.commander.get_hero_places(Ids.ARENA_OVERWORLD, content.rules), heroes)
	var inside := mini(game.commander.get_hero_places(Ids.ARENA_DUNGEON, content.rules), heroes)
	heading.hint = "Heroes that can fight at once"
	heading.show_text("%s %d/%d%s" % [Glyph.HERO, outside, heroes, "" if inside == outside else "  %s%d" % [Glyph.DUNGEON, inside]])


func _changed() -> void:
	Audio.play(&"card_play")
	refresh() # the old controls are only queued for deletion, so this is safe from their own signals
	army_changed.emit()


## A hero: portrait, name, hit points and power, and one line of icons for each ability.
func _make_champion_card(champion: StackState) -> PanelContainer:
	var type := BaseStats.raise(champion.type, game.commander)
	var panel := PanelContainer.new()
	panel.name = "Champion_%s" % type.id
	panel.theme_type_variation = &"PanelRow"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)
	var face := UnitFace.create(type, "%s%d/%d  %s%d" % [Glyph.HP, champion.top_hp, type.hp, Glyph.POWER, type.mag], "Stats")
	face.tooltip_text = "%s, %s" % [type.display_name, type.get_class_title()]
	box.add_child(face)
	var abilities := VBoxContainer.new()
	abilities.name = "Abilities"
	abilities.add_theme_constant_override("separation", 0)
	box.add_child(abilities)
	var words := UnitSheet.hero_ability_lines(type, content.rules)
	for index in words.size():
		var text := UnitSheet.ability_brief(type.abilities[index], type, content.rules) if index < type.abilities.size() \
			else words[index].get_slice(":", 0) # its attack shape
		abilities.add_child(IconLine.create(text, "Ability", "", UnitSheet.terms([words[index]])))
	return panel


func _refresh_army() -> void:
	_clear(army_box)
	army_label.hint = "Stacks, and the stealth of the army on the map and in dungeons"
	army_label.show_text("%s %d/%d  %s%d  %s%s%d" % [Glyph.STACK, game.army.stacks.size(), content.rules.army_max_stacks,
		Glyph.STEALTH, roundi(game.army.get_stealth(game.commander, Ids.ARENA_OVERWORLD, content.rules)),
		Glyph.DUNGEON, Glyph.STEALTH, roundi(game.army.get_stealth(game.commander, Ids.ARENA_DUNGEON, content.rules))])
	for stack in game.army.stacks:
		army_box.add_child(UnitFace.chip(stack, content.rules))
	_refresh_trait_pick()


## The first stack with a trait to pick, or null.
func get_picking_stack() -> StackState:
	for stack in game.army.stacks:
		if stack.has_open_trait(content.rules) and not stack.trait_offer.is_empty():
			return stack
	return null


func _refresh_trait_pick() -> void:
	_clear(trait_choices)
	var stack := get_picking_stack()
	trait_pick.visible = stack != null
	if stack == null:
		return
	var level := stack.traits.size() + 2
	trait_title.text = "%s Lv %d: pick one" % [stack.type.display_name, level]
	for unit_trait in stack.trait_offer:
		trait_choices.add_child(_make_trait_button(stack, unit_trait))


## The trait at the tier it would have; the color of the star is its rarity, and what it does in all shows over its name.
func _make_trait_button(stack: StackState, unit_trait: UnitTraitData) -> Button:
	var tier := stack.traits.count(unit_trait) + 1
	var button := Button.new()
	button.name = "Trait_%s" % unit_trait.id
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(lines)
	var star := TraitStar.create(unit_trait.rarity)
	star.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lines.add_child(star)
	var title_label := TermLabel.create(unit_trait.get_tier_name(tier), "%s\n%s" % [
		UnitSheet.break_lines(unit_trait.get_text(tier)), String(unit_trait.rarity).capitalize()])
	title_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lines.add_child(title_label)
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = TRAIT_SIZE
	button.pressed.connect(pick_trait.bind(stack.type.id, unit_trait.id))
	return button


func pick_trait(type_id: StringName, trait_id: StringName) -> void:
	if game.pick_trait(type_id, trait_id, content):
		_changed()


## Picks every open trait of the stack on show.
func auto_pick() -> void:
	var stack := get_picking_stack()
	if stack != null:
		game.auto_pick_traits(stack.type.id, content)
		_changed()


func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
