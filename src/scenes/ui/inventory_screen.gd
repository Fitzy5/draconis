class_name InventoryScreen
extends FloatingPanel
## The inventory screen: who (the commander, a hero or a creature stack, picked by portrait at the top), then three sections side by
## side, in icons and numbers; the tooltips have the words.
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
const ICON_SIZE := Vector2(16, 16)
const OWNER_PORTRAIT := 32
const ICON_PATH := "res://art/ui/icons/%s.png"

var game: GameState
var content: Content
var selected := COMMANDER ## Whose equipment and abilities are shown.
var _found: GearData ## The item a fight just gave; null when opened by hand.

@onready var found_label: IconLine = %Found
@onready var owner_box: HFlowContainer = %Owners
@onready var stats_line: IconLine = %Stats
@onready var who_label: Label = %Who
@onready var slot_box: VBoxContainer = %Slots
@onready var passives_heading: Control = %PassivesHeading
@onready var passive_box: VBoxContainer = %Passives
@onready var bag_note: IconLine = %BagNote
@onready var bag_scroll: ScrollContainer = %BagScroll
@onready var bag_box: VBoxContainer = %Bag
@onready var spell_note: IconLine = %SpellNote
@onready var spell_list: VBoxContainer = %SpellList
@onready var spell_tiles: HFlowContainer = %SpellTiles


func _ready() -> void:
	super()
	stats_line.wrap_at(0.0)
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
		found_label.show_text("Found: %s  %s" % [_found.display_name, UnitSheet.item_icons(_found, content.rules)], Color.TRANSPARENT,
			{_found.display_name: UnitSheet.break_lines(describe_item(_found, game, content.rules))} as Dictionary[String, String])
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


## What wearing an item as well would change for the unit shown, e.g. "+1" after the icon of ATK. Empty when no stat of its own changes.
func describe_change(item: GearData) -> String:
	var worn := game.get_worn(_wearer())
	var parts: PackedStringArray = []
	for stat in Ids.GEAR_STATS:
		var own := _own_value(stat)
		var more := worn + ([item] as Array[GearData])
		var delta := snappedf(GearState.atk_bonus(more, own) - GearState.atk_bonus(worn, own), 0.1) if stat == Ids.STAT_ATK \
			else float(GearState.total(more, stat, int(own)) - GearState.total(worn, stat, int(own)))
		if delta != 0.0:
			parts.append("%s%s%s" % [Glyph.STATS[stat], "+" if delta > 0.0 else "", UnitSheet.number(delta)])
	return " ".join(parts)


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
func _value(stat: StringName) -> float:
	if selected != COMMANDER:
		return _type_value(BaseStats.make_unit(game.army.find_unit(selected), game.commander, content.rules).type, stat)
	match stat:
		Ids.STAT_HP:
			return game.commander.get_max_hp(content.rules)
		Ids.STAT_MAG:
			return game.commander.get_spell_power()
	return _type_value(BaseStats.raise(game.commander.type, game.commander), stat)


## What the percentages of equipment are taken of.
func _own_value(stat: StringName) -> float:
	if Ids.GEAR_POINT_STATS.has(stat):
		return 0
	if _stack() != null:
		return float(UnitTiers.raise(_stack().type, _stack().barracks_tier, content.rules).get(stat))
	if _hero() != null:
		return float(game.commander.hero_ranks.raise(_hero().type).get(stat))
	match stat:
		Ids.STAT_HP:
			return game.commander.get_own_max_hp(content.rules)
		Ids.STAT_MAG:
			return game.commander.get_own_spell_power()
	return float(game.commander.skills.raise_commander(game.commander.type).get(stat))


## A stat of a stat block. RES is the resistance to physical damage, the lowest of the three types.
func _type_value(type: UnitTypeData, stat: StringName) -> float:
	if stat != Ids.STAT_RESIST:
		return float(type.get(stat))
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
	var button := _button("Owner_%s" % type.id, "", select.bind(owner_id))
	button.tooltip_text = type.display_name
	button.icon = Portraits.load_for(type.portrait)
	button.add_theme_constant_override("icon_max_width", OWNER_PORTRAIT)
	button.toggle_mode = true
	button.set_pressed_no_signal(owner_id == selected)
	return button


func _refresh_equipment() -> void:
	_clear(slot_box)
	var hero := _hero()
	var stack := _stack()
	if hero != null:
		who_label.text = "%s, %s" % [hero.type.display_name, _describe_class(hero.type)]
	elif stack == null:
		who_label.text = "%s, %s Lv %d" % [game.commander.type.display_name, game.commander.type.get_class_title(), game.commander.level]
	else:
		who_label.text = "%d× %s Lv %d/%d" % [stack.count, stack.type.display_name, stack.get_level(content.rules), content.rules.unit_max_level]
	var stats: PackedStringArray = []
	for stat in Ids.GEAR_STATS:
		if stat != Ids.STAT_MAG or stack == null:
			stats.append("%s%s%s" % [Glyph.STATS[stat], "%d/" % hero.get_total_hp() if stat == Ids.STAT_HP and hero != null else "",
				UnitSheet.number(_value(stat))])
	stats_line.show_text(" ".join(stats))
	var worn := game.get_worn(_wearer())
	var places := game.get_gear_places(_wearer(), content.rules)
	var shown := content.rules.army_gear_levels.size() if stack != null else places
	for i in maxi(shown, worn.size()):
		slot_box.add_child(_make_slot(i, worn[i] if i < worn.size() else null,
			"" if i < places else "%s Lv %d" % [Glyph.LOCK, content.rules.army_gear_levels[i]]))
	if selected == COMMANDER:
		return
	for item in game.get_worn(game.commander.type.id):
		if item.is_for_army:
			slot_box.add_child(_make_row("Banner_%s" % item.id, item_icon(item.icon), item.display_name,
				UnitSheet.item_icons(item, content.rules), "Worn by the commander, counts for the whole army", null))


## "High Wizard, 420/3000 XP".
func _describe_class(type: UnitTypeData) -> String:
	var ranks := game.commander.hero_ranks
	var raised := BaseStats.raise(type, game.commander)
	var text := raised.get_class_title()
	if not type.hero_classes.is_empty() and ranks.get_rank(type) < HeroClassData.RANKS:
		text += ", %d/%d XP" % [ranks.xp.get(type.id, 0), type.hero_classes[0].rank_xp[ranks.get_rank(type)]]
	return text


## One equipment slot of the unit shown. `closed`: when a slot that is not open yet does open.
func _make_slot(index: int, item: GearData, closed: String) -> PanelContainer:
	var node_name := "Slot_%d" % (index + 1)
	if item == null:
		var empty := _make_row(node_name, null, "", closed if closed != "" else "—", "An empty slot" if closed.is_empty() else "Opens at that level", null)
		if closed.is_empty():
			_take_drops(empty, null)
		return empty
	var row := _make_row(node_name, item_icon(item.icon), item.display_name,
		UnitSheet.item_icons(item, content.rules) if closed.is_empty() else closed,
		describe_item(item, game, content.rules) + ("" if closed.is_empty() else ". Does nothing until that level"),
		_button("Remove", "×", unequip.bind(item)))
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
	passives_heading.visible = not found.is_empty() or not learned.is_empty()
	for skill in learned:
		passive_box.add_child(_make_row("Skill_%s" % skill.id, TraitStar.STAR, skill.display_name, "",
			UnitSheet.skill_text(skill, game.commander, content.rules), null, TraitStar.color_of(rarity_of(skill))))
	for passive: PassiveData in found:
		var times := found[passive]
		passive_box.add_child(_make_row("Passive_%s" % passive.id, TraitStar.STAR, passive.display_name,
			"" if times == 1 else "×%d" % times, passive.description, null, TraitStar.color_of(passive.rarity)))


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
	bag_note.hint = "%d that %s can wear, %d for others" % [shown, type.display_name, total - shown]
	bag_note.show_text("%s %d/%d" % [Glyph.BAG, shown, total])


## An item in the bag.
func _make_item(item: GearData, count: int) -> PanelContainer:
	var worn := game.get_worn(_wearer())
	var button := _equip_button(equip.bind(item), worn.size() < game.get_gear_places(_wearer(), content.rules))
	if worn.has(item):
		button.disabled = true
		button.tooltip_text = "Worn already"
	var change := describe_change(item)
	var row := _make_row("Item_%s" % item.id, item_icon(item.icon),
		item.display_name if count == 1 else "%s ×%d" % [item.display_name, count],
		UnitSheet.item_icons(item, content.rules) if change.is_empty() else change,
		describe_item(item, game, content.rules), button)
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _drag_gear(row, item, false),
		_can_drop_in_bag, _drop_in_bag)
	return row


## The commander: every ability card, and which of them there are more of. A hero: its own abilities and their price. A stack:
## what it has learned at its level-ups.
func _refresh_spells() -> void:
	_clear(spell_list)
	_clear(spell_tiles)
	var hero := _hero()
	if _stack() != null:
		spell_note.hint = "It learns something at every level-up."
		var lines := UnitSheet.passive_lines(_stack().type) + UnitSheet.trait_lines(_stack(), content.rules)
		spell_note.show_text("★ %d" % lines.size())
		for line in lines:
			spell_list.add_child(_make_row("Ability", null, line.get_slice(":", 0), "", line, null))
		return
	if hero != null:
		var type := BaseStats.raise(hero.type, game.commander)
		var words := UnitSheet.hero_ability_lines(type, content.rules)
		spell_note.hint = "Its abilities use the same mana as your cards."
		var specials := UnitSheet.passive_lines(type)
		spell_note.show_text("★ %d" % (type.abilities.size() + specials.size()))
		for line in specials:
			spell_list.add_child(_make_row("Ability", null, line.get_slice(":", 0), "", line, null))
		for index in words.size():
			var is_shape := index >= type.abilities.size()
			var brief := "" if is_shape else UnitSheet.ability_brief(type.abilities[index], type, content.rules)
			spell_list.add_child(_make_row("Ability", null, words[index].get_slice(":", 0) if is_shape
				else type.abilities[index].display_name, brief.get_slice("  ", 1) + "  " + brief.get_slice("  ", 2), words[index], null))
		return
	var cards := game.collection
	var counts: Dictionary[StringName, int] = {}
	for instance_id in cards.get_instance_ids():
		var card_id := cards.get_card_id(instance_id)
		counts[card_id] = counts.get(card_id, 0) + 1
	spell_note.hint = ""
	spell_note.show_text("%s %d" % [Glyph.CARDS, cards.size()])
	var ids := counts.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for card_id: StringName in ids:
		var card := _card_of(CardFace.find_copy(cards, card_id))
		var tile := CardTile.create(card, card.display_name if card != null else String(card_id), game.commander.get_spell_power())
		tile.name = "Spell_%s" % card_id
		if counts[card_id] > 1:
			tile.add_count(str(counts[card_id]))
		spell_tiles.add_child(tile)


func _card_of(instance_id: int) -> CardData:
	return game.commander.skills.improve_card(
		content.cards.get_by_id(game.collection.get_card_id(instance_id)) as CardData, content.rules)



# --- Dragging -------------------------------------------------------------------------------


func _drag_gear(source: Control, item: GearData, is_worn: bool) -> Variant:
	if item == null:
		return null
	var preview := _make_row("Preview", item_icon(item.icon), item.display_name, "", "", null)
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


## One line: an icon (may be null), a name, what it does in icons (may be empty), and a button (may be null). `words` show
## over the name, or over the whole row when it has none.
func _make_row(node_name: String, icon: Texture2D, title_text: String, detail: String, words: String,
		button: Button, tint := Color.WHITE) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme_type_variation = &"PanelRow"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	if title_text == "":
		panel.tooltip_text = words
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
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
	var head := TermLabel.create(title_text,
		"" if title_text == "" or words == "" else UnitSheet.break_lines(words) if words.begins_with(title_text)
			else title_text + "\n" + UnitSheet.break_lines(words), "Title")
	head.clip_text = true # the whole of it is in the tooltip
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(head)
	if detail != "":
		var note := IconLine.create(detail, "Detail")
		row.add_child(note)
	if button != null:
		row.add_child(button)
	return panel


## Equip, off with the reason while no slot is free.
func _equip_button(on_pressed: Callable, has_free_slot: bool) -> Button:
	var button := _button("Equip", "+", on_pressed)
	button.disabled = not has_free_slot
	button.tooltip_text = "Equip" if has_free_slot else "No free slot: remove something first"
	return button


func _button(node_name: String, text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(22, 22)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button


func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
