class_name ArmyScreen
extends FloatingPanel
## The army panel of the overworld (M11-T6, ROADMAP 4b.4.13): every champion with its abilities and what they cost, and the
## creature stacks. A stack that reached a level has its new traits to pick from under them, one stack at a time.
## Opened from the overworld HUD (Army button or T). This only shows the game and sends the order.

## A stack picked a trait: the army's power changed.
signal army_changed

const ABILITY_WIDTH := 340.0
const NAME_WIDTH := 206.0
const TRAIT_SIZE := Vector2(180, 96)

var game: GameState
var content: Content

@onready var heading: Label = %Heading
@onready var champion_rows: VBoxContainer = %Rows
@onready var army_label: Label = %ArmyLabel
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
	heading.text = _describe_heroes()
	_clear(champion_rows)
	for champion in game.army.champions:
		champion_rows.add_child(_make_champion_row(champion))
	_refresh_army()


## "2 of 4 heroes can fight (1 in dungeons)": the hero places, never more than there are heroes.
func _describe_heroes() -> String:
	var heroes := game.army.champions.size()
	var outside := mini(game.commander.get_hero_places(Ids.ARENA_OVERWORLD, content.rules), heroes)
	var inside := mini(game.commander.get_hero_places(Ids.ARENA_DUNGEON, content.rules), heroes)
	var text := "%d of %d %s can fight" % [outside, heroes, "hero" if heroes == 1 else "heroes"]
	if inside != outside:
		text += " (%d in dungeons)" % inside
	return text + ". Their abilities use the same mana as your cards."


func _changed() -> void:
	Audio.play(&"card_play")
	refresh() # the old controls are only queued for deletion, so this is safe from their own signals
	army_changed.emit()


func _make_champion_row(champion: StackState) -> PanelContainer:
	var type := BaseStats.raise(champion.type, game.commander)
	var panel := PanelContainer.new()
	panel.name = "Champion_%s" % type.id
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var face := UnitFace.create(type, "HP %d · MAG %d" % [champion.top_hp, type.mag], "Stats", NAME_WIDTH)
	(face.find_child("Name", true, false) as Label).text = "%s, %s" % [type.display_name, type.get_class_title()]
	row.add_child(face)
	var abilities := _label("Abilities", "\n".join(UnitSheet.hero_ability_lines(type, content.rules)))
	abilities.theme_type_variation = &"MutedLabel"
	abilities.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	abilities.custom_minimum_size.x = ABILITY_WIDTH
	abilities.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(abilities)
	return panel


func _refresh_army() -> void:
	_clear(army_box)
	army_label.text = "Army (%d / %d stacks). Stealth %d on the map, %d in dungeons" % [
		game.army.stacks.size(), content.rules.army_max_stacks,
		roundi(game.army.get_stealth(game.commander, Ids.ARENA_OVERWORLD, content.rules)),
		roundi(game.army.get_stealth(game.commander, Ids.ARENA_DUNGEON, content.rules))]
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
	trait_title.text = "%s, level %d: pick one" % [stack.type.display_name, level]
	for unit_trait in stack.trait_offer:
		trait_choices.add_child(_make_trait_button(stack, unit_trait))


## The trait at the tier it would have, with its rarity and what it does in all.
func _make_trait_button(stack: StackState, unit_trait: UnitTraitData) -> Button:
	var tier := stack.traits.count(unit_trait) + 1
	var button := Button.new()
	button.name = "Trait_%s" % unit_trait.id
	button.text = "%s\n%s\n%s" % [unit_trait.get_tier_name(tier), String(unit_trait.rarity).capitalize(), unit_trait.get_text(tier)]
	TraitStar.put_on(button, unit_trait.rarity)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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


func _label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	return label
