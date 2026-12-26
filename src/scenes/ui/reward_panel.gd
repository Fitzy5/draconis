class_name RewardPanel
extends FloatingPanel
## What a won battle or a dungeon's chest gave (ROADMAP 4d.4, 4d.5): the encounter's closing text, gold and XP, and each find shown as itself.
## Everything in it is already in the game; the panel only shows it. StoryMenu puts it on screen.

## Equip was pressed on an item of the commander.
signal equip_pressed(item: GearData)

const ICON_SIZE := Vector2(32, 32) ## Icons are 16x16, portraits 32x32.
const FACTION_ICON: Texture2D = preload("res://art/ui/icons/banner.png")
## Least width of wrapped text: a label measured before its first layout wraps at every letter and stretches the panel.
const TEXT_WIDTH := 400.0

var loot: GameState.Loot
var game: GameState
var content: Content

@onready var text_label: Label = %Text
@onready var gains_label: Label = %Gains
@onready var finds: VBoxContainer = %Finds
@onready var continue_button: Button = %ContinueButton


func _ready() -> void:
	super()
	continue_button.pressed.connect(close)


func open(new_loot: GameState.Loot, new_game: GameState, new_content: Content) -> void:
	loot = new_loot
	game = new_game
	content = new_content
	refresh()
	open_panel()
	if not loot.gear_ids.is_empty() or not loot.hero_gear_ids.is_empty() or not loot.passive_ids.is_empty() or loot.champion_id != &"" or loot.faction != &"":
		Audio.play(&"gear_found")
	elif not loot.card_ids.is_empty():
		Audio.play(&"card_gained")
	else:
		Audio.play(&"chest_open")


## Rebuilds everything from the loot.
func refresh() -> void:
	var encounter := content.encounters.get_by_id(loot.encounter_id) as EncounterData if loot.encounter_id != &"" else null
	title = encounter.title if encounter != null else "Treasure" if loot.from_chest else "Victory"
	text_label.visible = encounter != null
	if encounter != null:
		text_label.text = encounter.get_closing_text(loot.champion_id)
	gains_label.visible = not loot.from_chest
	gains_label.text = "+%d gold" % loot.gold
	if loot.xp > 0:
		gains_label.text += "    +%d XP" % loot.xp
	for child in finds.get_children():
		finds.remove_child(child)
		child.queue_free()
	if loot.champion_id != &"":
		var champion := content.units.get_by_id(loot.champion_id) as UnitTypeData
		_add_row(Portraits.load_for(champion.portrait), champion.display_name,
			"%s. Joins the army" % BaseStats.raise(champion, game.commander).get_class_title())
	for champion_id in loot.promoted:
		var hero := BaseStats.raise(game.army.get_champion(champion_id).type, game.commander)
		_add_row(Portraits.load_for(hero.portrait), "%s: %s" % [hero.display_name, hero.get_class_title()],
			"\n".join(PackedStringArray(["New rank"]) + UnitSheet.hero_ability_lines(hero, content.rules)))
	if loot.faction != &"":
		var ally := FactionAllies.make_stack(loot.faction, content)
		_add_row(FACTION_ICON, FactionAllies.get_faction_name(loot.faction, content.rules),
			"New friends. They will send %s to the battle for %s." % [
				_count_text(ally.type, ally.count), Visuals.place_name(Ids.OBJECT_RED_CASTLE)])
	for card_id in loot.card_ids:
		_add_card(card_id)
	for gear_id in loot.gear_ids:
		_add_gear(content.gear.get_by_id(gear_id) as GearData)
	for gear_id in loot.hero_gear_ids:
		var item := content.hero_gear.get_by_id(gear_id) as HeroGearData
		_add_row(load(InventoryScreen.SLOT_ICONS[item.slot]) as Texture2D, item.display_name, "%s: %s. Give it to them in the inventory." % [
			InventoryScreen.describe_hero_slot(item), InventoryScreen.describe_hero_gear(item, content.rules)])
	for passive_id in loot.passive_ids:
		var passive := content.passives.get_by_id(passive_id) as PassiveData
		_add_row(TraitStar.STAR, passive.display_name, "Permanent: %s" % passive.description, null, TraitStar.color_of(passive.rarity))
	for type_id: StringName in loot.stack_levels:
		_add_stack_level(game.army.find_stack(type_id), loot.stack_levels[type_id])
	for type_id: StringName in loot.recovered:
		var type := content.units.get_by_id(type_id) as UnitTypeData
		_add_row(Portraits.load_for(type.portrait), _count_text(type, loot.recovered[type_id]), "Back on their feet")


func _add_stack_level(stack: StackState, level: int) -> void:
	var news := "Pick what they learn in the Army panel." if stack.has_open_trait(content.rules) \
		else "What they had learned works again."
	if content.rules.army_gear_levels.has(level):
		news += " They have room for one more piece of equipment."
	_add_row(Portraits.load_for(stack.type.portrait), "%s: level %d" % [stack.type.display_name, level], news)


func _add_card(card_id: StringName) -> void:
	var card := game.commander.skills.improve_card(content.cards.get_by_id(card_id) as CardData, content.rules)
	var face := CardFace.create(card, card.display_name)
	face.name = "Card_%s" % card_id
	face.add_note("Rarity", "%s ability card" % String(card.rarity).capitalize())
	face.add_text(card.description).custom_minimum_size.x = TEXT_WIDTH
	finds.add_child(face)


func _add_gear(item: GearData) -> void:
	var button := Button.new()
	button.name = "Equip"
	button.custom_minimum_size = Vector2(100, 40)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = game.commander.gear.get_equipped(item.slot) == item
	button.text = "Equipped" if button.disabled else "Equip"
	button.pressed.connect(equip_pressed.emit.bind(item))
	_add_row(load(InventoryScreen.SLOT_ICONS[item.slot]) as Texture2D, item.display_name,
		"%s: %s" % [InventoryScreen.SLOT_NAMES[item.slot], InventoryScreen.describe_bonuses(item)], button)


## A picture, a name with a muted line under it, and a button (may be null).
func _add_row(picture: Texture2D, head: String, detail: String, button: Button = null,
		tint := Color.WHITE) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var icon := TextureRect.new()
	icon.texture = picture
	icon.modulate = tint
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = ICON_SIZE
	row.add_child(icon)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var name_label := Label.new()
	name_label.text = head
	lines.add_child(name_label)
	var note := Label.new()
	note.text = detail
	note.theme_type_variation = &"MutedLabel"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = TEXT_WIDTH
	lines.add_child(note)
	if button != null:
		row.add_child(button)
	finds.add_child(panel)


## "12 Bowmen" would need plurals the data does not have: "12 × Bowman".
static func _count_text(type: UnitTypeData, count: int) -> String:
	return "%d × %s" % [count, type.display_name]
