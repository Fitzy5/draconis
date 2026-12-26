class_name InventoryScreen
extends FloatingPanel
## The inventory screen: who (the commander, a hero or a creature stack, picked at the top), then three sections side by side.
## - Equipment: that unit's stats and what it wears (the commander and the heroes have slots of their own), and under it the passives
##   found, which count for the whole party whoever is picked.
## - Inventory: the gear nobody wears that the one picked can use, with what wearing it would change.
## - Abilities: the commander's cards, a hero's own abilities, or what a stack has learned at its level-ups.
## Things move with a button, the commander's gear also by dragging. The reward panel opens it with the item found on top; the HUD's Inventory
## button, I or G open it too, also in a dungeon. The rules stay in CommanderState.
## Never opened in a battle.

## Gear moved: stats and the army's power may have changed.
signal inventory_changed

const COMMANDER := &"" ## The owner id of the commander; a hero's or a stack's is its unit type id.
const GEAR_KEY := "gear_item" ## Key of the drag data of a gear item: its id.
const ICON_SIZE := Vector2(32, 32)
const OWNER_PORTRAIT := 32
## Least widths of wrapped text: without one, a label measured before its first layout wraps at every letter and
## stretches the panel.
const DETAIL_WIDTH := 180.0
const TEXT_WIDTH := 300.0
const ICON_PATH := "res://art/ui/icons/%s.png"
const STAT_NAMES: Dictionary[StringName, String] = {
	Ids.STAT_HP: "HP", Ids.STAT_ATK: "ATK", Ids.STAT_RESIST: "RES", Ids.STAT_INI: "INI", Ids.STAT_MOV: "Speed",
	Ids.STAT_SPELL_POWER: "SP", Ids.STAT_KNOWLEDGE: "KN",
	Ids.STAT_MAG: "MAG",
}

## What the perks a hero's equipment can have do.
const PERK_TEXTS: Dictionary[StringName, String] = {
	SkillData.PERK_VS_HEXED: "+%d%% damage to hexed enemies",
	SkillData.PERK_MANA_PER_KILL: "%d mana for each stack it defeats on its turn",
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
		found_label.text = "Found: %s (%s)" % [_found.display_name, describe_bonuses(_found)]
	_refresh_owners()
	_refresh_equipment()
	_refresh_passives()
	_refresh_bag()
	_refresh_spells()


## The commander wears an item from the bag, in a free slot or in the place of a worn one.
func equip(item_id: StringName, instead_of: StringName = &"") -> bool:
	return _finish(game.commander.equip_gear(item_id, content.rules, instead_of), &"gear_equip")


## The commander takes off a worn item.
func unequip(item_id: StringName) -> bool:
	return _finish(game.commander.unequip_gear(item_id, content.rules), &"gear_equip")


## The picture of an item (GearData.icon and the like).
static func item_icon(icon: StringName) -> Texture2D:
	return load(ICON_PATH % icon) as Texture2D


## "+2 ATK, +1 SP", or "army +3 ATK" for a banner.
static func describe_bonuses(item: GearData) -> String:
	var parts: PackedStringArray = []
	for stat: StringName in item.bonuses:
		parts.append("+%d %s" % [item.bonuses[stat], STAT_NAMES[stat]])
	var text := ", ".join(parts)
	return "army " + text if item.is_for_army else text


## The hero shown wears an item from the bag.
func equip_hero(item_id: StringName) -> bool:
	return _finish(game.commander.equip_hero_gear(item_id, _hero(), content.rules), &"gear_equip")


## The hero shown takes off a worn item.
func unequip_hero(item_id: StringName) -> bool:
	return _finish(game.commander.unequip_hero_gear(item_id, _hero()), &"gear_equip")


## The stack shown wears an item from the bag.
func equip_stack(item: ArmyGearData) -> bool:
	return _finish(game.army.equip_gear(selected, item, content.rules), &"gear_equip")


## The stack shown takes an item off.
func unequip_stack(item: ArmyGearData) -> bool:
	return _finish(game.army.unequip_gear(selected, item), &"gear_equip")


## "+2 ATK, 25% cold damage on top", what a hero's item does.
static func describe_hero_gear(item: HeroGearData, rules: RulesConfig) -> String:
	var parts: PackedStringArray = []
	for stat in item.bonuses:
		parts.append("+%d %s" % [item.bonuses[stat], STAT_NAMES[stat]])
	if item.element != &"":
		parts.append("attacks do %d%% %s damage on top" % [roundi(rules.element_share * 100.0), item.element])
	for perk in item.perks:
		parts.append(PERK_TEXTS[perk] % item.perks[perk])
	if item.class_power_discount > 0:
		parts.append("class powers cost %d less mana" % item.class_power_discount)
	return ", ".join(parts)


## "For a Knight or Cleric", "For any hero".
static func describe_wearer(item: HeroGearData) -> String:
	var names: PackedStringArray = []
	for hero_class in item.hero_classes:
		names.append(hero_class.get_rank_name(1))
	return "For %s" % ("any hero" if names.is_empty() else "a " + " or ".join(names))


## What wearing an owned item in a free slot would change, e.g. "SP 8 → 10". A banner shows the army's bonus instead.
func describe_change(item: GearData) -> String:
	var stats := Ids.GEAR_ARMY_STATS if item.is_for_army else Ids.GEAR_COMMANDER_STATS
	var parts: PackedStringArray = []
	for stat in stats:
		var delta := item.get_bonus(stat)
		if delta == 0:
			continue
		if item.is_for_army:
			var now := game.commander.gear.get_army_bonus(stat)
			parts.append("Army %s +%d → +%d" % [STAT_NAMES[stat], now, now + delta])
		else:
			var now := _commander_value(stat)
			parts.append("%s %d → %d" % [STAT_NAMES[stat], now, now + delta])
	return "No change" if parts.is_empty() else ", ".join(parts)


## The hero shown, or null for the commander or a stack.
func _hero() -> StackState:
	return null if selected == COMMANDER else game.army.get_champion(selected)


## The creature stack shown, or null for the commander or a hero.
func _stack() -> StackState:
	return null if selected == COMMANDER else game.army.find_stack(selected)


## The commander's stat with gear (HP is the maximum).
func _commander_value(stat: StringName) -> int:
	var commander := game.commander
	match stat:
		Ids.STAT_HP:
			return commander.get_max_hp(content.rules)
		Ids.STAT_SPELL_POWER:
			return commander.get_spell_power()
		Ids.STAT_KNOWLEDGE:
			return commander.get_knowledge()
		_:
			return _type_value(BaseStats.raise(commander.type, commander), stat)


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
	var hero := _hero()
	var stats: PackedStringArray = []
	_clear(slot_box)
	if _stack() != null:
		_refresh_stack_equipment(_stack())
		return
	if hero == null:
		for stat in Ids.GEAR_COMMANDER_STATS:
			stats.append("%s\u00a0%d" % [STAT_NAMES[stat], _commander_value(stat)])
		for i in content.rules.equipment_slots:
			slot_box.add_child(_make_gear_slot(i))
		equipment_note.show()
		equipment_note.text = "A banner helps the whole army."
	else:
		var type := BaseStats.raise(hero.type, game.commander)
		stats.append("HP %d / %d" % [hero.get_total_hp(), type.hp])
		for stat in Ids.GEAR_ARMY_STATS:
			stats.append("%s\u00a0%d" % [STAT_NAMES[stat], _type_value(type, stat)])
		stats.append("MAG %d" % type.mag)
		for i in content.rules.equipment_slots:
			slot_box.add_child(_make_hero_slot(hero, i))
		var banners: PackedStringArray = []
		for item in game.commander.gear.equipped:
			if item.is_for_army:
				banners.append("%s (%s)" % [item.display_name, describe_bonuses(item)])
		equipment_note.visible = not banners.is_empty()
		equipment_note.text = "Counted here from the commander: %s." % ", ".join(banners)
	stats_label.text = "  ".join(stats)
	if hero != null:
		stats_label.text = "%s\n%s" % [_describe_class(hero.type), stats_label.text]


## The stats of a stack and its places for equipment, those it has yet to reach with their level.
func _refresh_stack_equipment(stack: StackState) -> void:
	var type := BaseStats.make_unit(stack, game.commander, content.rules).type
	var stats: PackedStringArray = ["HP %d each" % type.hp]
	for stat in Ids.GEAR_ARMY_STATS:
		stats.append("%s\u00a0%d" % [STAT_NAMES[stat], _type_value(type, stat)])
	stats_label.text = "%d × %s, level %d of %d\n%s" % [stack.count, stack.type.display_name, stack.get_level(content.rules),
		content.rules.unit_max_level, "  ".join(stats)]
	var places := stack.get_gear_places(content.rules)
	for i in maxi(content.rules.army_gear_levels.size(), stack.gear.size()):
		var opens := "Opens at level %d" % content.rules.army_gear_levels[i]
		if i >= stack.gear.size():
			slot_box.add_child(_make_row("Slot_%d" % (i + 1), null, "Slot %d" % (i + 1), "Empty" if i < places else opens, null))
			continue
		var item := stack.gear[i]
		var detail := UnitSheet.bonus_text(item.bonuses)
		slot_box.add_child(_make_row("Slot_%d" % (i + 1), item_icon(item.icon), item.display_name,
			detail if i < places else "%s. Does nothing until then" % opens, _button("Remove", unequip_stack.bind(item))))
	equipment_note.show()
	equipment_note.text = "A stack cannot wear the same item twice."


## "High Wizard, 420 of 3000 XP".
func _describe_class(type: UnitTypeData) -> String:
	var ranks := game.commander.hero_ranks
	var raised := BaseStats.raise(type, game.commander)
	var text := raised.get_class_title()
	if not type.hero_classes.is_empty() and ranks.get_rank(type) < HeroClassData.RANKS:
		text += ", %d of %d XP" % [ranks.xp.get(type.id, 0), type.hero_classes[0].rank_xp[ranks.get_rank(type)]]
	return text


func _make_gear_slot(index: int) -> PanelContainer:
	var worn := game.commander.gear.equipped
	var item := worn[index] if index < worn.size() else null
	var row := _make_slot(index, item.display_name if item != null else "", describe_bonuses(item) if item != null else "",
		item.icon if item != null else &"", unequip.bind(item.id) if item != null else Callable())
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_gear(row, item),
		func(_at: Vector2, data: Variant) -> bool: return _is_dragged_gear(data, false),
		func(_at: Vector2, data: Variant) -> void: equip(data[GEAR_KEY], item.id if item != null else &""))
	return row


func _make_hero_slot(hero: StackState, index: int) -> PanelContainer:
	var worn := game.commander.hero_gear.get_worn(hero.type.id)
	if index >= worn.size():
		return _make_slot(index)
	var item := worn[index]
	return _make_slot(index, item.display_name, describe_hero_gear(item, content.rules), item.icon, unequip_hero.bind(item.id))


## One equipment slot of the commander or a hero, empty without a name.
func _make_slot(index: int, item_name := "", detail := "", icon: StringName = &"", on_remove := Callable()) -> PanelContainer:
	var node_name := "Slot_%d" % (index + 1)
	if item_name.is_empty():
		return _make_row(node_name, null, "Slot %d" % (index + 1), "Empty", null)
	return _make_row(node_name, item_icon(icon), item_name, detail, _button("Remove", on_remove))


## Every skill learned at a level-up, then every passive found, each with its effect and in the order they came.
func _refresh_passives() -> void:
	_clear(passive_box)
	var found := game.commander.passives.found
	var learned := game.commander.skills.learned
	passives_heading.text = "Permanent bonuses: none yet" if found.is_empty() and learned.is_empty() else "Permanent bonuses"
	for skill in learned:
		var text := skill.description if skill.opens_tier == 0 else "%s. %s" % [skill.describe_opening(), skill.description]
		passive_box.add_child(_make_row("Skill_%s" % skill.id, TraitStar.STAR, skill.display_name, text, null,
			TraitStar.color_of(Ids.RARITY_LEGENDARY if skill.is_combo() else Ids.RARITY_COMMON)))
	for passive: PassiveData in found:
		var times := found[passive]
		passive_box.add_child(_make_row("Passive_%s" % passive.id, TraitStar.STAR,
			passive.display_name if times == 1 else "%s ×%d" % [passive.display_name, times],
			passive.description, null, TraitStar.color_of(passive.rarity)))


func _refresh_bag() -> void:
	_clear(bag_box)
	var hero := _hero()
	var hero_items := game.commander.hero_gear.get_bag()
	var shown := 0
	if _stack() != null:
		_refresh_army_bag(_stack())
		return
	if hero == null:
		for item in game.commander.gear.get_bag():
			bag_box.add_child(_make_item(item))
			shown += 1
		bag_note.text = "Nothing for the commander." if shown == 0 else _count_items(shown)
		if not hero_items.is_empty():
			bag_note.text += " %s for heroes: pick a hero above." % _count_items(hero_items.size())
		return
	for item in hero_items:
		if item.fits(hero.type):
			bag_box.add_child(_make_hero_item(item))
			shown += 1
	bag_note.text = "Nothing %s can wear yet." % hero.type.display_name if shown == 0 else _count_items(shown)


## The equipment for stacks that none of them wears.
func _refresh_army_bag(stack: StackState) -> void:
	var total := 0
	for item: ArmyGearData in game.army.gear_bag:
		var count := game.army.gear_bag[item]
		total += count
		var button := _equip_button(equip_stack.bind(item), stack.gear.size() < stack.get_gear_places(content.rules))
		button.disabled = not game.army.can_wear(stack, item, content.rules)
		bag_box.add_child(_make_row("Item_%s" % item.id, item_icon(item.icon),
			item.display_name if count == 1 else "%s ×%d" % [item.display_name, count],
			UnitSheet.bonus_text(item.bonuses), button))
	bag_note.text = "Nothing for stacks. The Equipment Shop at the base sells it." if total == 0 else _count_items(total)


static func _count_items(count: int) -> String:
	return "1 item" if count == 1 else "%d items" % count


func _make_hero_item(item: HeroGearData) -> PanelContainer:
	return _make_row("Item_%s" % item.id, item_icon(item.icon), item.display_name,
		"%s · %s" % [describe_wearer(item), describe_hero_gear(item, content.rules)],
		_equip_button(func() -> void: equip_hero(item.id),
			game.commander.hero_gear.get_worn(selected).size() < content.rules.equipment_slots))


## An item of the commander in the bag.
func _make_item(item: GearData) -> PanelContainer:
	var row := _make_row("Item_%s" % item.id, item_icon(item.icon), item.display_name, describe_change(item),
		_equip_button(equip.bind(item.id), game.commander.gear.equipped.size() < content.rules.equipment_slots))
	row.tooltip_text = describe_bonuses(item)
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_gear(row, item),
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


func _drag_gear(source: Control, item: GearData) -> Variant:
	if item == null or selected != COMMANDER:
		return null
	var preview := _make_row("Preview", item_icon(item.icon), item.display_name, "", null)
	preview.theme = theme
	source.set_drag_preview(preview)
	return {GEAR_KEY: item.id}


## True when some drag data is an item of the commander that is worn (or, with false, that is in the bag).
func _is_dragged_gear(data: Variant, is_worn: bool) -> bool:
	return data is Dictionary and data.has(GEAR_KEY) \
		and game.commander.gear.is_worn(game.commander.gear.find_item(data[GEAR_KEY])) == is_worn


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
