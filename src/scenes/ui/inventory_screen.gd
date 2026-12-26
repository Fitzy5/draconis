class_name InventoryScreen
extends FloatingPanel
## The inventory screen: who (the commander or a hero, picked at the top), then three sections side by side.
## - Equipment: that unit's stats and what it wears (only the commander has gear slots), and under it the passives
##   found, which count for the whole party whoever is picked.
## - Inventory: the gear nobody wears, with what wearing it would change.
## - Spells: the commander's deck, or a hero's spell slots and the spells that can go in them.
## Things move with a button or by dragging. The reward panel opens it with the item found on top; the HUD's Inventory
## button, I or G open it too, also in a dungeon. The rules stay in CommanderState and CardCollection.
## Never opened in a battle.

## Gear or spells moved: stats, the deck and the army's power may have changed.
signal inventory_changed

const COMMANDER := &"" ## The owner id of the commander; a hero's is its unit type id.
const GEAR_KEY := "gear_item" ## Key of the drag data of a gear item: its id.
const ICON_SIZE := Vector2(32, 32)
const OWNER_PORTRAIT := 32
## Least widths of wrapped text: without one, a label measured before its first layout wraps at every letter and
## stretches the panel.
const DETAIL_WIDTH := 180.0
const TEXT_WIDTH := 300.0
const SLOT_NAMES: Dictionary[StringName, String] = {
	Ids.GEAR_WEAPON: "Weapon", Ids.GEAR_ARMOR: "Armor", Ids.GEAR_BANNER: "Banner", Ids.GEAR_RELIC: "Relic",
}
const SLOT_ICONS: Dictionary[StringName, String] = {
	Ids.GEAR_WEAPON: "res://art/ui/icons/gear.png",
	Ids.GEAR_ARMOR: "res://art/ui/icons/army.png",
	Ids.GEAR_BANNER: "res://art/ui/icons/banner.png",
	Ids.GEAR_RELIC: "res://art/ui/icons/relic.png",
}
const STAT_NAMES: Dictionary[StringName, String] = {
	Ids.STAT_HP: "HP", Ids.STAT_ATK: "ATK", Ids.STAT_RESIST: "RES", Ids.STAT_INI: "INI", Ids.STAT_MOV: "Speed",
	Ids.STAT_SPELL_POWER: "SP", Ids.STAT_KNOWLEDGE: "KN",
}

var game: GameState
var content: Content
var selected := COMMANDER ## Whose equipment and spells are shown.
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
@onready var spell_slots: VBoxContainer = %SpellSlots
@onready var spell_note: Label = %SpellNote
@onready var spell_scroll: ScrollContainer = %SpellScroll
@onready var spell_list: VBoxContainer = %SpellList


func _ready() -> void:
	super()
	for label: Label in [stats_label, equipment_note, bag_note, spell_note]:
		label.custom_minimum_size.x = TEXT_WIDTH
	# The whole inventory column takes worn gear back, and the whole spell list takes a hero's spell back.
	for target: Control in [bag_scroll, bag_box]:
		target.set_drag_forwarding(Callable(), _can_drop_in_bag, _drop_in_bag)
	for target: Control in [spell_scroll, spell_list]:
		target.set_drag_forwarding(Callable(), _can_drop_in_spells, _drop_in_spells)


func open(new_game_state: GameState, new_content: Content, found: GearData = null) -> void:
	game = new_game_state
	content = new_content
	_found = found
	if found != null:
		selected = COMMANDER
	refresh()
	open_panel()


## Shows another unit's equipment and spells.
func select(owner_id: StringName) -> void:
	selected = owner_id
	refresh()


## Rebuilds everything from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	if _hero() == null:
		selected = COMMANDER # also when the hero shown has left the army
	found_label.visible = _found != null
	if _found != null:
		found_label.text = "Found: %s (%s)" % [_found.display_name, describe_bonuses(_found)]
	_refresh_owners()
	_refresh_equipment()
	_refresh_passives()
	_refresh_bag()
	_refresh_spells()


## The commander wears an item from the bag.
func equip(item_id: StringName) -> bool:
	return _finish(game.commander.equip_gear(item_id, content.rules), &"gear_equip")


## The commander takes off what is in a slot.
func unequip(slot: StringName) -> bool:
	return _finish(game.commander.unequip_gear(slot, content.rules), &"gear_equip")


## Gives a spell to the hero shown. With the hero's slots full, `replacing` goes back to the commander.
func give_spell(instance_id: int, replacing := -1) -> bool:
	return _finish(_hero() != null and game.collection.place_in_slot(
		instance_id, selected, content.rules.champion_card_slots, replacing), &"card_play")


## Takes a spell from its hero, back to the commander.
func take_spell(instance_id: int) -> bool:
	return _finish(game.collection.unslot_card(instance_id), &"card_play")


## "+2 ATK, +1 SP", or "army +3 ATK" for a banner.
static func describe_bonuses(item: GearData) -> String:
	var parts: PackedStringArray = []
	for stat: StringName in item.bonuses:
		parts.append("+%d %s" % [item.bonuses[stat], STAT_NAMES[stat]])
	var text := ", ".join(parts)
	return "army " + text if item.is_for_army() else text


## What wearing an owned item would change, e.g. "ATK 8 → 10". A banner shows the army's bonus instead.
func describe_change(item: GearData) -> String:
	var worn := game.commander.gear.get_equipped(item.slot)
	var stats := Ids.GEAR_ARMY_STATS if item.is_for_army() else Ids.GEAR_COMMANDER_STATS
	var parts: PackedStringArray = []
	for stat in stats:
		var delta := item.get_bonus(stat) - (worn.get_bonus(stat) if worn != null else 0)
		if delta == 0:
			continue
		if item.is_for_army():
			var now := game.commander.gear.get_army_bonus(stat)
			parts.append("Army %s +%d → +%d" % [STAT_NAMES[stat], now, now + delta])
		else:
			var now := _commander_value(stat)
			parts.append("%s %d → %d" % [STAT_NAMES[stat], now, now + delta])
	return "No change" if parts.is_empty() else ", ".join(parts)


## The hero shown, or null for the commander.
func _hero() -> StackState:
	return null if selected == COMMANDER else game.army.get_champion(selected)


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
	for hero in game.army.champions:
		owner_box.add_child(_make_owner(hero.type.id, hero.type))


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
	if hero == null:
		for stat in Ids.GEAR_COMMANDER_STATS:
			stats.append("%s\u00a0%d" % [STAT_NAMES[stat], _commander_value(stat)])
		for slot in Ids.GEAR_SLOTS:
			slot_box.add_child(_make_gear_slot(slot))
		equipment_note.text = "A banner helps the whole army."
	else:
		var type := BaseStats.raise(hero.type, game.commander)
		stats.append("HP %d / %d" % [hero.get_total_hp(), type.hp])
		for stat in Ids.GEAR_ARMY_STATS:
			stats.append("%s\u00a0%d" % [STAT_NAMES[stat], _type_value(type, stat)])
		stats.append("MAG %d" % type.mag)
		var banner := game.commander.gear.get_equipped(Ids.GEAR_BANNER)
		equipment_note.text = "Only the commander wears gear." if banner == null \
			else "Only the commander wears gear. The %s (%s) is counted here." % [
				banner.display_name, describe_bonuses(banner)]
	stats_label.text = "  ".join(stats)
	if hero != null:
		stats_label.text = "%s\n%s" % [_describe_class(hero.type), stats_label.text]


## "High Wizard, 420 of 3000 XP", then the powers of the class.
func _describe_class(type: UnitTypeData) -> String:
	var ranks := game.commander.hero_ranks
	var raised := BaseStats.raise(type, game.commander)
	var text := raised.get_class_title()
	if not type.hero_classes.is_empty() and ranks.get_rank(type) < HeroClassData.RANKS:
		text += ", %d of %d XP" % [ranks.xp.get(type.id, 0), type.hero_classes[0].rank_xp[ranks.get_rank(type)]]
	return "\n".join(PackedStringArray([text]) + UnitSheet.class_power_lines(raised, content.rules))


func _make_gear_slot(slot: StringName) -> PanelContainer:
	var item := game.commander.gear.get_equipped(slot)
	var row := _make_row("Slot_%s" % slot, _slot_icon(slot),
		item.display_name if item != null else SLOT_NAMES[slot],
		"%s · %s" % [SLOT_NAMES[slot], describe_bonuses(item)] if item != null else "Empty",
		_button("Remove", func() -> void: unequip(slot)) if item != null else null)
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_gear(row, item),
		func(_at: Vector2, data: Variant) -> bool: return _dragged_gear_slot(data) == slot,
		func(_at: Vector2, data: Variant) -> void: equip(data[GEAR_KEY]))
	return row


## Every passive found with its effect, in the order they were found.
func _refresh_passives() -> void:
	_clear(passive_box)
	var found := game.commander.passives.found
	passives_heading.text = "Passives" if not found.is_empty() else "Passives: none found yet"
	for passive: PassiveData in found:
		var times := found[passive]
		passive_box.add_child(_make_row("Passive_%s" % passive.id, null,
			passive.display_name if times == 1 else "%s ×%d" % [passive.display_name, times],
			passive.description, null))


func _refresh_bag() -> void:
	_clear(bag_box)
	var bag := game.commander.gear.get_bag()
	for item in bag:
		bag_box.add_child(_make_item(item))
	if bag.is_empty():
		bag_note.text = "Nothing here yet."
	else:
		bag_note.text = "%d %s nobody wears" % [bag.size(), "item" if bag.size() == 1 else "items"]


## An item of the bag. Only the commander can wear it, so with a hero shown it has no button.
func _make_item(item: GearData) -> PanelContainer:
	var for_commander := _hero() == null
	var row := _make_row("Item_%s" % item.id, _slot_icon(item.slot), item.display_name,
		describe_change(item) if for_commander else "%s · %s" % [SLOT_NAMES[item.slot], describe_bonuses(item)],
		_button("Equip", func() -> void: equip(item.id)) if for_commander else null)
	row.tooltip_text = "%s: %s" % [SLOT_NAMES[item.slot], describe_bonuses(item)]
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_gear(row, item),
		_can_drop_in_bag, _drop_in_bag)
	return row


## The commander: every spell of the deck. A hero: its slots, then the spells that can go in them.
func _refresh_spells() -> void:
	_clear(spell_slots)
	_clear(spell_list)
	var cards := game.collection
	var hero := _hero()
	var free: Array[StringName] = [] ## Kinds of card with a copy outside the heroes' slots.
	var free_count := 0
	for instance_id in cards.get_instance_ids():
		if cards.get_slot_owner(instance_id) != &"":
			continue
		free_count += 1
		if not free.has(cards.get_card_id(instance_id)):
			free.append(cards.get_card_id(instance_id))
	free.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var has_room := false
	if hero == null:
		var lent := cards.size() - free_count
		spell_note.text = "%d with the commander" % free_count
		if lent > 0:
			spell_note.text += ", %d with heroes" % lent
		if not game.army.champions.is_empty():
			spell_note.text += ". Pick a hero above to give them cards."
	else:
		var slotted := cards.get_slotted(selected)
		var slot_count := content.rules.champion_card_slots
		has_room = slotted.size() < slot_count
		for index in slot_count:
			spell_slots.add_child(_make_spell_slot(index, slotted[index] if index < slotted.size() else -1))
		spell_note.text = "The commander's ability cards" if has_room \
			else "The commander's ability cards. Drag one onto a slot to swap."
	for card_id in free:
		spell_list.add_child(_make_spell(card_id, hero != null, has_room))


func _make_spell_slot(index: int, instance_id: int) -> PanelContainer:
	var box: PanelContainer
	if instance_id == -1:
		box = _make_row("Empty", null, "Empty slot", "", null)
	else:
		var face := _make_face(instance_id)
		face.head.add_child(_button("Take", func() -> void: take_spell(instance_id)))
		box = face
	box.name = "SpellSlot_%d" % index
	box.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_spell(box, instance_id),
		func(_at: Vector2, data: Variant) -> bool:
			return game.collection.can_place_in_slot(
				CardFace.dragged(data), selected, content.rules.champion_card_slots, instance_id),
		func(_at: Vector2, data: Variant) -> void: give_spell(CardFace.dragged(data), instance_id))
	return box


func _make_spell(card_id: StringName, for_hero: bool, has_room: bool) -> PanelContainer:
	var copy := CardFace.free_copy(game.collection, card_id)
	var face := _make_face(copy)
	face.name = "Spell_%s" % card_id
	var count := game.collection.get_instance_ids().filter(func(id: int) -> bool:
		return game.collection.get_card_id(id) == card_id and game.collection.get_slot_owner(id) == &"").size()
	if count > 1:
		face.add_count("%d×" % count)
	if not for_hero:
		return face
	var give := _button("Give", func() -> void: give_spell(copy))
	give.disabled = not has_room
	face.head.add_child(give)
	face.mouse_default_cursor_shape = Control.CURSOR_DRAG
	face.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_spell(face, copy),
		_can_drop_in_spells, _drop_in_spells)
	return face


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
	if item == null or _hero() != null:
		return null
	var preview := _make_row("Preview", _slot_icon(item.slot), item.display_name, "", null)
	preview.theme = theme
	source.set_drag_preview(preview)
	return {GEAR_KEY: item.id}


## The slot of the item in some drag data, or &"" when it is not gear.
func _dragged_gear_slot(data: Variant) -> StringName:
	if not (data is Dictionary and data.has(GEAR_KEY)):
		return &""
	return game.commander.gear.find_item(data[GEAR_KEY]).slot


func _can_drop_in_bag(_at: Vector2, data: Variant) -> bool:
	var slot := _dragged_gear_slot(data)
	if slot == &"":
		return false
	var worn := game.commander.gear.get_equipped(slot)
	return worn != null and worn.id == data[GEAR_KEY]


func _drop_in_bag(_at: Vector2, data: Variant) -> void:
	unequip(_dragged_gear_slot(data))


func _drag_spell(source: Control, instance_id: int) -> Variant:
	if instance_id == -1:
		return null
	return CardFace.drag(source, instance_id, _card_of(instance_id), _card_name(instance_id), theme)


func _can_drop_in_spells(_at: Vector2, data: Variant) -> bool:
	return game != null and game.collection.get_slot_owner(CardFace.dragged(data)) != &""


func _drop_in_spells(_at: Vector2, data: Variant) -> void:
	take_spell(CardFace.dragged(data))


# --- Building blocks ------------------------------------------------------------------------


## An icon (may be null), a name with a muted line under it (may be empty), and a button (may be null).
func _make_row(node_name: String, icon: Texture2D, title_text: String, detail: String,
		button: Button) -> PanelContainer:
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


func _slot_icon(slot: StringName) -> Texture2D:
	return load(SLOT_ICONS[slot]) as Texture2D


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
