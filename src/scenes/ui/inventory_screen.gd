class_name InventoryScreen
extends FloatingPanel
## The inventory screen: who (the commander, a hero or a creature stack, picked at the top), then three sections side by side.
## - Equipment: that unit's stats and what it wears, and under it the passives found, which count for the whole party
##   whoever is picked.
## - Inventory: the gear nobody wears that the one picked can use, with what wearing it would change.
## - Abilities: the commander's cards, a hero's own abilities, or what a stack has learned at its level-ups.
## Things move with a button or by dragging. The reward panel opens it with the item found on top; the HUD's Inventory
## button, I or G open it too, also in a dungeon. The rules stay in GameState.
## Never opened in a battle.

## Gear moved: stats and the army's power may have changed.
signal inventory_changed

const COMMANDER := &"" ## The owner id of the commander; a hero's or a stack's is its unit type id.
const GEAR_KEY := "gear_item" ## Keys of the drag data of a gear item: the GearData, and whether it is worn.
const WORN_KEY := "is_worn"
const ICON_SIZE := Vector2(32, 32)
const OWNER_PORTRAIT := 32
## Least widths of wrapped text: without one, a label measured before its first layout wraps at every letter and
## stretches the panel.
const DETAIL_WIDTH := 180.0
const TEXT_WIDTH := 300.0
const ICON_PATH := "res://art/ui/icons/%s.png"
const STAT_NAMES: Dictionary[StringName, String] = {
	Ids.STAT_HP: "HP", Ids.STAT_ATK: "ATK", Ids.STAT_RESIST: "RES", Ids.STAT_INI: "INI", Ids.STAT_MOV: "Speed",
	Ids.STAT_MAG: "Ability Power",
}

var game: GameState
var content: Content
var selected := COMMANDER ## Whose equipment and abilities are shown.
var _found: GearData ## The item a fight just gave; null when opened by hand.

@onready var found_label: Label = %Found
@onready var owner_box: HFlowContainer = %Owners
@onready var stats_label: Label = %Stats
@onready var slot_box: VBoxContainer = %Slots
@onready var equipment_note: Label = %EquipmentNote
@onready var passives_heading: Label = %PassivesHeading
@onready var passive_box: VBoxContainer = %Passives
@onready var bag_note: Label = %BagNote
@onready var bag_scroll: ScrollContainer = %BagScroll
@onready var bag_box: VBoxContainer = %Bag
@onready var spell_heading: Label = %SpellHeading
@onready var spell_note: Label = %SpellNote
@onready var spell_list: VBoxContainer = %SpellList


func _ready() -> void:
	super()
	for label: Label in [stats_label, equipment_note, bag_note, spell_note]:
		label.custom_minimum_size.x = TEXT_WIDTH
	# The whole inventory column takes worn gear back.
	for target: Control in [bag_scroll, bag_box]:
		target.set_drag_forwarding(Callable(), _can_drop_in_bag, _drop_in_bag)


func open(new_game_state: GameState, new_content: Content, found: GearData = null) -> void:
	game = new_game_state
	content = new_content
	_found = found
	if found != null:
		selected = COMMANDER
	refresh()
	open_panel()


## Shows another unit's equipment and abilities.
func select(owner_id: StringName) -> void:
	selected = owner_id
	refresh()


## Rebuilds everything from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	if _hero() == null and _stack() == null:
		selected = COMMANDER # also when the unit shown has left the army
	found_label.visible = _found != null
	if _found != null:
		found_label.text = "Found: %s (%s)" % [_found.display_name, UnitSheet.item_text(_found, content.rules)]
	_refresh_owners()
	_refresh_equipment()
	_refresh_passives()
	_refresh_bag()
	_refresh_spells()


## The unit shown wears an item from the bag, in a free slot or in the place of a worn one.
func equip(item: GearData, instead_of: GearData = null) -> bool:
	return _finish(game.equip_item(_wearer(), item, content.rules, instead_of), &"gear_equip")


## The unit shown takes off a worn item.
func unequip(item: GearData) -> bool:
	return _finish(game.unequip_item(_wearer(), item, content.rules), &"gear_equip")


## The picture of an item (GearData.icon).
static func item_icon(icon: StringName) -> Texture2D:
	return load(ICON_PATH % icon) as Texture2D


## "For anyone: +20% ATK".
static func describe_item(item: GearData, new_game_state: GameState, rules: RulesConfig) -> String:
	return "%s: %s" % [UnitSheet.wearer_text(item, new_game_state.commander), UnitSheet.item_text(item, rules)]


## What wearing an item as well would change for the unit shown, e.g. "ATK 5 → 6". Empty when no stat of its own changes.
func describe_change(item: GearData) -> String:
	var worn := game.get_worn(_wearer())
	var parts: PackedStringArray = []
	for stat in Ids.GEAR_STATS:
		var own := _own_value(stat)
		var delta := GearState.total(worn + ([item] as Array[GearData]), stat, own) - GearState.total(worn, stat, own)
		if delta != 0:
			var now := _value(stat)
			parts.append("%s %d → %d" % [STAT_NAMES[stat], now, now + delta])
	return ", ".join(parts)


## The type id of the unit shown.
func _wearer() -> StringName:
	return game.commander.type.id if selected == COMMANDER else selected


## The hero shown, or null for the commander or a stack.
func _hero() -> StackState:
	return null if selected == COMMANDER else game.army.get_champion(selected)


## The creature stack shown, or null for the commander or a hero.
func _stack() -> StackState:
	return null if selected == COMMANDER else game.army.find_stack(selected)


## A stat of the unit shown now (HP is the maximum, or that of one creature).
func _value(stat: StringName) -> int:
	if selected != COMMANDER:
		return _type_value(BaseStats.make_unit(game.army.find_unit(selected), game.commander, content.rules).type, stat)
	match stat:
		Ids.STAT_HP:
			return game.commander.get_max_hp(content.rules)
		Ids.STAT_MAG:
			return game.commander.get_spell_power()
	return _type_value(BaseStats.raise(game.commander.type, game.commander), stat)


## What the percentages of equipment are taken of.
func _own_value(stat: StringName) -> int:
	if Ids.GEAR_POINT_STATS.has(stat):
		return 0
	if _stack() != null:
		return int(_stack().type.get(stat))
	if _hero() != null:
		return int(game.commander.hero_ranks.raise(_hero().type).get(stat))
	match stat:
		Ids.STAT_HP:
			return game.commander.get_own_max_hp(content.rules)
		Ids.STAT_MAG:
			return game.commander.get_own_spell_power()
	return int(game.commander.skills.raise_commander(game.commander.type).get(stat))


## A stat of a stat block. RES is the resistance to physical damage, the lowest of the three types.
func _type_value(type: UnitTypeData, stat: StringName) -> int:
	if stat != Ids.STAT_RESIST:
		return int(type.get(stat))
	return Ids.PHYSICAL_TYPES.map(func(physical: StringName) -> int: return type.get_resistance(physical)).min()


func _finish(done: bool, sound: StringName) -> bool:
	Audio.play(sound if done else &"error")
	if done:
		refresh() # the old controls are only queued for deletion, so this is safe from their own signals
		inventory_changed.emit()
	return done


# --- Sections -------------------------------------------------------------------------------


func _refresh_owners() -> void:
	_clear(owner_box)
	owner_box.add_child(_make_owner(COMMANDER, game.commander.type))
	for unit in game.army.champions + game.army.stacks:
		owner_box.add_child(_make_owner(unit.type.id, unit.type))


func _make_owner(owner_id: StringName, type: UnitTypeData) -> Button:
	var button := _button(type.display_name, select.bind(owner_id))
	button.name = "Owner_%s" % type.id
	button.icon = Portraits.load_for(type.portrait)
	button.add_theme_constant_override("icon_max_width", OWNER_PORTRAIT)
	button.toggle_mode = true
	button.set_pressed_no_signal(owner_id == selected)
	return button


func _refresh_equipment() -> void:
	_clear(slot_box)
	var hero := _hero()
	var stack := _stack()
	var stats: PackedStringArray = []
	for stat in Ids.GEAR_STATS:
		if stat == Ids.STAT_HP:
			stats.append(("HP\u00a0%d / %d" % [hero.get_total_hp(), _value(stat)]) if hero != null else
				"HP\u00a0%d%s" % [_value(stat), " each" if stack != null else ""])
		elif stat != Ids.STAT_MAG or stack == null:
			stats.append("%s\u00a0%d" % [STAT_NAMES[stat], _value(stat)])
	stats_label.text = "  ".join(stats)
	if hero != null:
		stats_label.text = "%s\n%s" % [_describe_class(hero.type), stats_label.text]
	elif stack == null:
		stats_label.text = "%s, level %d\n%s" % [game.commander.type.get_class_title(), game.commander.level, stats_label.text]
	else:
		stats_label.text = "%d × %s, level %d of %d\n%s" % [stack.count, stack.type.display_name, stack.get_level(content.rules),
			content.rules.unit_max_level, stats_label.text]
	var worn := game.get_worn(_wearer())
	var places := game.get_gear_places(_wearer(), content.rules)
	var shown := content.rules.army_gear_levels.size() if stack != null else places
	for i in maxi(shown, worn.size()):
		slot_box.add_child(_make_slot(i, worn[i] if i < worn.size() else null,
			"" if i < places else "Opens at level %d" % content.rules.army_gear_levels[i]))
	var banners: PackedStringArray = []
	for item in game.get_worn(game.commander.type.id):
		if item.is_for_army:
			banners.append("%s (%s)" % [item.display_name, UnitSheet.item_text(item, content.rules)])
	equipment_note.show()
	equipment_note.text = "Nobody can wear the same item twice."
	if selected != COMMANDER and not banners.is_empty():
		equipment_note.text += " Counted here from the commander: %s." % ", ".join(banners)


## "High Wizard, 420 of 3000 XP".
func _describe_class(type: UnitTypeData) -> String:
	var ranks := game.commander.hero_ranks
	var raised := BaseStats.raise(type, game.commander)
	var text := raised.get_class_title()
	if not type.hero_classes.is_empty() and ranks.get_rank(type) < HeroClassData.RANKS:
		text += ", %d of %d XP" % [ranks.xp.get(type.id, 0), type.hero_classes[0].rank_xp[ranks.get_rank(type)]]
	return text


## One equipment slot of the unit shown. `closed` says when a slot that is not open yet does.
func _make_slot(index: int, item: GearData, closed: String) -> PanelContainer:
	var node_name := "Slot_%d" % (index + 1)
	if item == null:
		var empty := _make_row(node_name, null, "Slot %d" % (index + 1), "Empty" if closed.is_empty() else closed, null)
		if closed.is_empty():
			_take_drops(empty, null)
		return empty
	var detail := UnitSheet.item_text(item, content.rules) if closed.is_empty() else "%s. Does nothing until then" % closed
	var row := _make_row(node_name, item_icon(item.icon), item.display_name, detail, _button("Remove", unequip.bind(item)))
	_take_drops(row, item)
	return row


## A slot takes an item dragged from the bag, and gives its own.
func _take_drops(row: Control, item: GearData) -> void:
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_gear(row, item, true),
		func(_at: Vector2, data: Variant) -> bool: return _is_dragged_gear(data, false),
		func(_at: Vector2, data: Variant) -> void: equip(data[GEAR_KEY], item))


## The color of a skill's star: combos and the skills of the commander's class stand out.
static func rarity_of(skill: SkillData) -> StringName:
	if skill.is_combo():
		return Ids.RARITY_LEGENDARY
	return Ids.RARITY_RARE if skill.is_class_skill() else Ids.RARITY_COMMON


## Every skill learned at a level-up, then every passive found, each with its effect and in the order they came.
func _refresh_passives() -> void:
	_clear(passive_box)
	var found := game.commander.passives.found
	var learned := game.commander.skills.learned
	passives_heading.text = "Permanent bonuses: none yet" if found.is_empty() and learned.is_empty() else "Permanent bonuses"
	for skill in learned:
		var text := UnitSheet.skill_text(skill, game.commander, content.rules)
		passive_box.add_child(_make_row("Skill_%s" % skill.id, TraitStar.STAR, skill.display_name, text, null,
			TraitStar.color_of(rarity_of(skill))))
	for passive: PassiveData in found:
		var times := found[passive]
		passive_box.add_child(_make_row("Passive_%s" % passive.id, TraitStar.STAR,
			passive.display_name if times == 1 else "%s ×%d" % [passive.display_name, times],
			passive.description, null, TraitStar.color_of(passive.rarity)))


func _refresh_bag() -> void:
	_clear(bag_box)
	var shown := 0
	var total := 0
	var type := _hero().type if _hero() != null else (_stack().type if _stack() != null else game.commander.type)
	for item: GearData in game.army.gear_bag:
		var count := game.army.gear_bag[item]
		total += count
		if item.fits(type):
			shown += count
			bag_box.add_child(_make_item(item, count))
	bag_note.text = "Nothing %s can wear yet." % type.display_name if shown == 0 else "%s." % _count_items(shown)
	if total > shown:
		bag_note.text += " %s for others." % _count_items(total - shown)


static func _count_items(count: int) -> String:
	return "1 item" if count == 1 else "%d items" % count


## An item in the bag.
func _make_item(item: GearData, count: int) -> PanelContainer:
	var worn := game.get_worn(_wearer())
	var button := _equip_button(equip.bind(item), worn.size() < game.get_gear_places(_wearer(), content.rules))
	if worn.has(item):
		button.disabled = true
		button.tooltip_text = "Worn already"
	var change := describe_change(item)
	var text := UnitSheet.item_text(item, content.rules)
	var row := _make_row("Item_%s" % item.id, item_icon(item.icon),
		item.display_name if count == 1 else "%s ×%d" % [item.display_name, count],
		text if change.is_empty() else "%s\n%s" % [text, change], button)
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_gear(row, item, false),
		_can_drop_in_bag, _drop_in_bag)
	return row


## The commander: every ability card, and which of them there are more of. A hero: its own abilities and their price.
func _refresh_spells() -> void:
	_clear(spell_list)
	var hero := _hero()
	spell_heading.text = "Ability cards" if selected == COMMANDER else "Abilities"
	if _stack() != null:
		var learned := UnitSheet.trait_lines(_stack(), content.rules)
		spell_note.text = "Learned at its level-ups." if not learned.is_empty() else "It learns something at every level-up."
		for line in learned:
			var parts := line.split(": ", true, 1)
			spell_list.add_child(_make_row("Ability", null, parts[0], parts[1], null))
		return
	if hero != null:
		spell_note.text = "They use the same mana as your cards."
		for line in UnitSheet.hero_ability_lines(BaseStats.raise(hero.type, game.commander), content.rules):
			var parts := line.split(": ", true, 1)
			spell_list.add_child(_make_row("Ability", null, parts[0], parts[1], null))
		return
	var cards := game.collection
	var counts: Dictionary[StringName, int] = {}
	for instance_id in cards.get_instance_ids():
		var card_id := cards.get_card_id(instance_id)
		counts[card_id] = counts.get(card_id, 0) + 1
	spell_note.text = "%d with the commander" % cards.size()
	var ids := counts.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for card_id: StringName in ids:
		var face := _make_face(CardFace.find_copy(cards, card_id))
		face.name = "Spell_%s" % card_id
		if counts[card_id] > 1:
			face.add_count("%d×" % counts[card_id])
		spell_list.add_child(face)


## A card with its cost, name and rules text.
func _make_face(instance_id: int) -> CardFace:
	var card := _card_of(instance_id)
	var face := CardFace.create(card, _card_name(instance_id))
	face.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	if card != null:
		face.add_text(card.description).custom_minimum_size.x = TEXT_WIDTH
	return face


func _card_of(instance_id: int) -> CardData:
	return game.commander.skills.improve_card(
		content.cards.get_by_id(game.collection.get_card_id(instance_id)) as CardData, content.rules)


func _card_name(instance_id: int) -> String:
	var card := _card_of(instance_id)
	return card.display_name if card != null else String(game.collection.get_card_id(instance_id))


# --- Dragging -------------------------------------------------------------------------------


func _drag_gear(source: Control, item: GearData, is_worn: bool) -> Variant:
	if item == null:
		return null
	var preview := _make_row("Preview", item_icon(item.icon), item.display_name, "", null)
	preview.theme = theme
	source.set_drag_preview(preview)
	return {GEAR_KEY: item, WORN_KEY: is_worn}


## True when some drag data is an item that is worn (or, with false, that is in the bag).
func _is_dragged_gear(data: Variant, is_worn: bool) -> bool:
	return data is Dictionary and data.has(GEAR_KEY) and data[WORN_KEY] == is_worn


func _can_drop_in_bag(_at: Vector2, data: Variant) -> bool:
	return _is_dragged_gear(data, true)


func _drop_in_bag(_at: Vector2, data: Variant) -> void:
	unequip(data[GEAR_KEY])


# --- Building blocks ------------------------------------------------------------------------


## An icon (may be null), a name with a muted line under it (may be empty), and a button (may be null).
func _make_row(node_name: String, icon: Texture2D, title_text: String, detail: String,
		button: Button, tint := Color.WHITE) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme_type_variation = &"PanelRow"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	if icon != null:
		var picture := TextureRect.new()
		picture.texture = icon
		picture.modulate = tint
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = ICON_SIZE
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(picture)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var head := Label.new()
	head.name = "Title"
	head.text = title_text
	lines.add_child(head)
	if detail != "":
		var note := Label.new()
		note.name = "Detail"
		note.text = detail
		note.theme_type_variation = &"MutedLabel"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = DETAIL_WIDTH
		lines.add_child(note)
	if button != null:
		row.add_child(button)
	return panel


## Equip, off with the reason while no slot is free.
func _equip_button(on_pressed: Callable, has_free_slot: bool) -> Button:
	var button := _button("Equip", on_pressed)
	button.disabled = not has_free_slot
	if not has_free_slot:
		button.tooltip_text = "No free slot: remove something first"
	return button


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.name = text
	button.text = text
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button


func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
