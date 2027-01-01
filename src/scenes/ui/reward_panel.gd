class_name RewardPanel
extends FloatingPanel
## What a won battle, a dungeon's chest or an event on the map gave (ROADMAP 4d.4, 4d.5): XP, and everything else
## that is already in the game. After a battle it ends in a choice between the random find and gold, and closes only when
## one is taken (GameState.choose_loot). StoryMenu puts it on screen.

## The find or the gold was taken; it is in the game and in `loot`.
signal loot_chosen(loot: GameState.Loot)

const ICON_SIZE := Vector2(32, 32) ## Icons are 16x16, portraits 32x32.
const FACTION_ICON: Texture2D = preload("res://art/ui/icons/banner.png")
## Least width of wrapped text: a label measured before its first layout wraps at every letter and stretches the panel.
const TEXT_WIDTH := 330.0
const GOLD_ICON: Texture2D = preload("res://art/ui/icons/gold.png")
const XP_ICON: Texture2D = preload("res://art/ui/icons/star.png")

var loot: GameState.Loot
var game: GameState
var content: Content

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
	if not loot.gear_ids.is_empty() or loot.offer_kind == Ids.REWARD_GEAR or loot.champion_id != &"" or loot.faction != &"":
		Audio.play(&"gear_found")
	elif not loot.card_ids.is_empty() or loot.offer_kind == Ids.REWARD_CARD:
		Audio.play(&"card_gained")
	else:
		Audio.play(&"chest_open")


## Rebuilds everything from the loot.
func refresh() -> void:
	var encounter := content.encounters.get_by_id(loot.encounter_id) as EncounterData if loot.encounter_id != &"" else null
	title = MapEvent.TITLES[loot.event] if loot.event != &"" else MapEvent.TITLES[encounter.event] if encounter != null \
		else MapEvent.TITLES[MapEvent.TREASURE] if loot.from_chest else "Victory"
	gains_label.visible = loot.xp > 0
	gains_label.text = "+%d XP" % loot.xp
	for child in finds.get_children():
		finds.remove_child(child)
		child.queue_free()
	if loot.event != &"" and loot.gold > 0:
		_add_row(GOLD_ICON, "%d gold" % loot.gold, "")
	for type_id in loot.recruits:
		var recruit := content.units.get_by_id(type_id) as UnitTypeData
		_add_row(Portraits.load_for(recruit.portrait), _count_text(recruit, loot.recruits[type_id]), "joined your army")
	if loot.champion_id != &"":
		var champion := content.units.get_by_id(loot.champion_id) as UnitTypeData
		_add_row(Portraits.load_for(champion.portrait), champion.display_name,
			"%s, joins you" % BaseStats.raise(champion, game.commander).get_class_title())
	for champion_id in loot.promoted:
		var hero := BaseStats.raise(game.army.get_champion(champion_id).type, game.commander)
		_add_row(Portraits.load_for(hero.portrait), "%s: %s" % [hero.display_name, hero.get_class_title()],
			"\n".join(hero.abilities.map(func(ability: AbilityData) -> String:
				return UnitSheet.ability_brief(ability, hero, content.rules))),
			"", null, UnitSheet.terms(UnitSheet.hero_ability_lines(hero, content.rules)))
	if loot.faction != &"":
		var ally := FactionAllies.make_stack(loot.faction, content)
		_add_row(FACTION_ICON, FactionAllies.get_faction_name(loot.faction, content.rules),
			"Will send %s to %s" % [
				_count_text(ally.type, ally.count), Visuals.place_name(Ids.OBJECT_RED_CASTLE)])
	for card_id in loot.card_ids:
		_add_card(content.cards.get_by_id(card_id) as CardData)
	for gear_id in loot.gear_ids:
		_add_gear(content.gear.get_by_id(gear_id) as GearData)
	for stack_id: StringName in loot.stack_levels:
		_add_stack_level(game.army.find_stack(stack_id), loot.stack_levels[stack_id])
	for stack_id: StringName in loot.recovered:
		var type := content.units.get_by_id(Army.type_of_id(stack_id)) as UnitTypeData
		_add_row(Portraits.load_for(type.portrait), _count_text(type, loot.recovered[stack_id]), "back on their feet")
	_add_choice()


## The last rows: the find and the gold, each with its button. Without a choice there is Continue instead.
func _add_choice() -> void:
	var is_choice := game.pending_loot == loot
	closable = not is_choice
	close_button.visible = closable
	continue_button.visible = not is_choice
	if not is_choice:
		return
	var heading := Label.new()
	heading.text = "Choose one"
	heading.theme_type_variation = &"AccentLabel"
	finds.add_child(heading)
	var take := _make_button("TakeLoot", "Take", false)
	match loot.offer_kind:
		Ids.REWARD_CARD:
			_add_card(loot.offer_item as CardData, take)
		Ids.REWARD_GEAR:
			_add_gear(loot.offer_item as GearData, take)
		Ids.REWARD_XP:
			_add_row(XP_ICON, "+%d XP" % loot.offer_xp, "", "", take)
	_add_row(GOLD_ICON, "%d gold" % loot.offer_gold, "", "",
		_make_button("TakeGold", "Take", true))


func _make_button(node_name: String, text: String, take_gold: bool) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(64, 28)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(choose.bind(take_gold))
	return button


## Takes the gold or the find, and closes.
func choose(take_gold: bool) -> void:
	if game.pending_loot != loot or not game.choose_loot(take_gold, content):
		return
	loot_chosen.emit(loot)
	close()


func _add_stack_level(stack: StackState, level: int) -> void:
	var news: PackedStringArray = []
	if stack.has_open_trait(content.rules):
		news.append("★ to pick in the Army panel")
	if content.rules.army_gear_levels.has(level):
		news.append("%s+1 slot" % Glyph.BAG)
	_add_row(Portraits.load_for(stack.type.portrait), "%s Lv %d" % [stack.type.display_name, level], "  ".join(news))


func _add_card(found: CardData, button: Button = null) -> void:
	var card := game.commander.skills.improve_card(found, content.rules)
	var face := CardFace.create(card, card.display_name, "Name", CardFace.Picture.BESIDE, game.commander.get_spell_power())
	face.name = "Card_%s" % found.id
	face.name_label.words += "\n%s, tier %d" % [String(card.rarity).capitalize(), card.tier]
	if button != null:
		face.head.add_child(button)
	finds.add_child(face)


func _add_gear(item: GearData, button: Button = null) -> void:
	_add_row(InventoryScreen.item_icon(item.icon), item.display_name,
		("%s  %s" % [UnitSheet.wearer_icons(item, game.commander), UnitSheet.item_icons(item, content.rules)]).strip_edges(),
		InventoryScreen.describe_item(item, game, content.rules), button)


## A picture, a name, a line in icons under it (may be empty), and a button (may be null). `words` show over the name, `terms` over
## the names in the line.
func _add_row(picture: Texture2D, head: String, detail: String, words := "", button: Button = null,
		terms: Dictionary[String, String] = {}) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var icon := TextureRect.new()
	icon.texture = picture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = ICON_SIZE
	row.add_child(icon)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	lines.add_child(TermLabel.create(head, UnitSheet.break_lines(words)))
	if detail != "":
		lines.add_child(IconLine.create(detail, "Detail", "", terms).wrap_at(TEXT_WIDTH))
	if button != null:
		row.add_child(button)
	finds.add_child(panel)


## "12 Bowmen" would need plurals the data does not have: "12 × Bowman".
static func _count_text(type: UnitTypeData, count: int) -> String:
	return "%d × %s" % [count, type.display_name]
