class_name GearScreen
extends FloatingPanel
## The commander's gear (M17-T4, ROADMAP 4c.5.4): the 4 slots, the bag, and under every item in the bag what
## wearing it would change. A chest opens it with the item found on top; the HUD's Gear button or G opens it too,
## also in a dungeon. Changes go through CommanderState.equip_gear / unequip_gear, so the rules stay in src/core.
## Never opened in a battle.

## What the commander wears changed.
signal gear_changed

const SLOT_NAMES: Dictionary[StringName, String] = {
	Ids.GEAR_WEAPON: "Weapon", Ids.GEAR_ARMOR: "Armor", Ids.GEAR_BANNER: "Banner", Ids.GEAR_RELIC: "Relic",
}
const STAT_NAMES: Dictionary[StringName, String] = {
	Ids.STAT_HP: "HP", Ids.STAT_ATK: "ATK", Ids.STAT_DEF: "DEF", Ids.STAT_INI: "INI", Ids.STAT_MOV: "MOV",
	Ids.STAT_SPELL_POWER: "SP", Ids.STAT_KNOWLEDGE: "KN",
}

var game: GameState
var content: Content
var _found: GearData ## The item a chest just gave; null when opened by hand.

@onready var found_label: Label = %Found
@onready var stats_label: Label = %Stats
@onready var slot_box: VBoxContainer = %Slots
@onready var bag_box: VBoxContainer = %Bag
@onready var empty_label: Label = %Empty


func open(new_game_state: GameState, new_content: Content, found: GearData = null) -> void:
	game = new_game_state
	content = new_content
	_found = found
	refresh()
	open_panel()


## Rebuilds everything from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	var commander := game.commander
	found_label.visible = _found != null
	if _found != null:
		found_label.text = "Found: %s (%s)" % [_found.display_name, describe_bonuses(_found)]
	var stats: PackedStringArray = []
	for stat in Ids.GEAR_COMMANDER_STATS:
		stats.append("%s %d" % [STAT_NAMES[stat], _commander_value(stat)])
	stats_label.text = "  ".join(stats)
	_clear(slot_box)
	for slot in Ids.GEAR_SLOTS:
		slot_box.add_child(_make_slot_row(slot))
	_clear(bag_box)
	var bag := commander.gear.get_bag()
	for item in bag:
		bag_box.add_child(_make_bag_row(item))
	empty_label.visible = bag.is_empty()


## Wears an item from the bag.
func equip(item_id: StringName) -> bool:
	if not game.commander.equip_gear(item_id, content.rules):
		Audio.play(&"error")
		return false
	Audio.play(&"gear_equip")
	_changed()
	return true


## Takes off what is in a slot.
func unequip(slot: StringName) -> bool:
	if not game.commander.unequip_gear(slot, content.rules):
		Audio.play(&"error")
		return false
	Audio.play(&"gear_equip")
	_changed()
	return true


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
			return int(commander.gear.raise_commander_type(commander.type).get(stat))


func _changed() -> void:
	refresh()
	gear_changed.emit()


func _make_slot_row(slot: StringName) -> PanelContainer:
	var item := game.commander.gear.get_equipped(slot)
	var title_text := "%s: %s" % [SLOT_NAMES[slot], item.display_name if item != null else "empty"]
	var detail := describe_bonuses(item) if item != null else ""
	var button: Button = null
	if item != null:
		button = _button("Remove", func() -> void: unequip(slot))
	return _make_row("Slot_%s" % slot, title_text, detail, button)


func _make_bag_row(item: GearData) -> PanelContainer:
	var title_text := "%s · %s (%s)" % [item.display_name, SLOT_NAMES[item.slot], describe_bonuses(item)]
	return _make_row("Item_%s" % item.id, title_text, describe_change(item),
		_button("Equip", func() -> void: equip(item.id)))


func _make_row(node_name: String, title_text: String, detail: String, button: Button) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var lines := VBoxContainer.new()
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
		lines.add_child(note)
	if button != null:
		row.add_child(button)
	return panel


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
