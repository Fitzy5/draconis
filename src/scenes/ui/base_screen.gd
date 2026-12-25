class_name BaseScreen
extends FloatingPanel
## The base (ROADMAP 4g), opened from anywhere on the overworld while the camera shows the base. Four tabs:
##   Upgrades: per unit type the two paths with their level and the price of the next one. Works from anywhere.
##   Recruit (M12-T4, 4b.4.12): creatures for sale and the army's stacks. Only buys while the party is at the base.
##   Magic weapons, Magic armor: per unit type the elements that the mage towers of free settlements put on it. Work from anywhere.
## Orders go through GameState.buy_upgrade, buy_magic and recruit, so the rules stay in src/core; this only shows the game.

## A purchase went through: gold, and the stock, army or upgrades changed.
signal bought

const PIP_SIZE := Vector2(12, 8)
const STAT_NAMES: Dictionary[StringName, String] = {
	Ids.STAT_ATK: "+%d ATK", Ids.STAT_RESIST: "+%d resistance", Ids.STAT_HP_PCT: "+%d%% HP", Ids.STAT_INI: "+%d INI",
	Ids.STAT_MOV: "+%d Speed"}

var game: GameState
var content: Content
var rows: Dictionary[StringName, PanelContainer] = {} ## Unit type id -> its row on Recruit.
var upgrade_rows: Dictionary[StringName, PanelContainer] = {} ## Unit type id -> its row on Upgrades.
## One of Ids.MAGIC_ITEMS -> {unit type id: its row on that tab}.
var magic_rows: Dictionary[StringName, Dictionary] = {Ids.MAGIC_WEAPON: {}, Ids.MAGIC_ARMOR: {}}
var party_pos := Vector2.ZERO ## Where the party stood when the screen opened: walking on closes it.
var _amounts: Dictionary[StringName, int] = {} ## Unit type id -> the amount chosen.

@onready var summary_label: Label = %Summary
@onready var upgrades_tab: Button = %UpgradesTab
@onready var recruit_tab: Button = %RecruitTab
@onready var upgrades_page: Control = %UpgradesPage
@onready var upgrade_box: VBoxContainer = %UpgradeRows
@onready var recruit_page: Control = %RecruitPage
@onready var weapons_tab: Button = %WeaponsTab
@onready var weapons_page: Control = %WeaponsPage
@onready var armors_tab: Button = %ArmorsTab
@onready var armors_page: Control = %ArmorsPage
@onready var magic_boxes: Dictionary[StringName, VBoxContainer] = {
	Ids.MAGIC_WEAPON: %WeaponRows, Ids.MAGIC_ARMOR: %ArmorRows}
@onready var row_box: VBoxContainer = %Rows
@onready var army_label: Label = %ArmyLabel
@onready var army_grid: HFlowContainer = %Army
@onready var message_label: Label = %Message


func _ready() -> void:
	super()
	for tab: Button in [upgrades_tab, recruit_tab, weapons_tab, armors_tab]:
		tab.pressed.connect(show_tab.bind(tab))


## Shows the base of a game, with every amount back at 1. It opens on Recruit when the party is there, else on Upgrades.
func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	_amounts.clear()
	message_label.text = ""
	party_pos = game.overworld.party_pos
	_build_rows()
	show_tab(recruit_tab if game.get_base_at_party() != -1 else upgrades_tab)
	refresh()
	open_panel()


func show_tab(tab: Button) -> void:
	var pages: Dictionary[Button, Control] = {
		upgrades_tab: upgrades_page, recruit_tab: recruit_page, weapons_tab: weapons_page, armors_tab: armors_page}
	for other in pages:
		pages[other].visible = other == tab
		other.set_pressed_no_signal(other == tab)
	message_label.text = ""
	if tab == recruit_tab and game.get_base_at_party() == -1:
		message_label.text = "Walk to the base to recruit"
	elif tab == weapons_tab or tab == armors_tab:
		message_label.text = "Units use magic items from level %d. A new element replaces the old one." % content.rules.unit_weapon_level


## "Gold 250 · +100 a day for 2 more days".
static func describe_income(state: GameState, rules: RulesConfig) -> String:
	var days := state.progress.paid_days_left
	if days < 1:
		return "Win a fight to be paid every day again"
	return "+%d a day for %d more %s" % [rules.income_per_day, days, "day" if days == 1 else "days"]


## What a level gives in total: "+6 resistance, +12% HP".
static func describe_level(path: UpgradePathData, level: int) -> String:
	var parts: PackedStringArray = []
	for stat in Ids.UPGRADE_STATS:
		if path.get_bonus(level, stat) > 0:
			parts.append(STAT_NAMES[stat] % path.get_bonus(level, stat))
	return ", ".join(parts)


## Updates the rows and the army to the game.
func refresh() -> void:
	if game == null or content == null:
		return
	var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	summary_label.text = "Gold %d · %s" % [gold, describe_income(game, content.rules)]
	for type_id: StringName in upgrade_rows:
		_refresh_upgrades(type_id)
	for item in Ids.MAGIC_ITEMS:
		for type_id: StringName in magic_rows[item]:
			_refresh_magic(item, type_id)
	for type_id: StringName in rows:
		_refresh_row(type_id)
	_refresh_army()


## The amount chosen on a type's row.
func get_amount(type_id: StringName) -> int:
	return _amounts.get(type_id, 1)


## The most of a type that can be bought now: limited by the stock and the gold; 0 away from the base and when it cannot be bought
## at all (also for a new stack in a full army).
func get_max_amount(type_id: StringName) -> int:
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	if not Recruiting.is_for_sale(definition) or game.get_base_at_party() == -1:
		return 0
	if game.army.find_stack(type_id) == null and game.army.stacks.size() >= content.rules.army_max_stacks:
		return 0
	var in_stock: int = game.recruiting.available.get(type_id, 0)
	if definition.gold_cost <= 0:
		return in_stock
	@warning_ignore("integer_division")
	var affordable := game.overworld.get_resource(Ids.RESOURCE_GOLD) / definition.gold_cost
	return mini(in_stock, affordable)


## Chooses an amount for a type, kept between 1 and the most that can be bought.
func set_amount(type_id: StringName, amount: int) -> void:
	_amounts[type_id] = clampi(amount, 1, maxi(1, get_max_amount(type_id)))
	_refresh_row(type_id)


## Buys the chosen amount of a type.
func buy(type_id: StringName) -> ActionResult:
	var amount := get_amount(type_id)
	var result := game.recruit(type_id, amount, content)
	if not result.ok:
		message_label.text = "Cannot recruit: %s" % result.error
		Audio.play(&"error")
		return result
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	_amounts.erase(type_id)
	message_label.text = "Recruited %d × %s" % [amount, definition.display_name]
	refresh()
	Audio.play(&"recruit")
	bought.emit()
	return result


## Buys the next level of a path for a type.
func buy_upgrade(type_id: StringName, path: UpgradePathData) -> ActionResult:
	var result := game.buy_upgrade(type_id, path.id, content)
	if not result.ok:
		message_label.text = "Cannot upgrade: %s" % result.error
		Audio.play(&"error")
		return result
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	message_label.text = "%s: %s level %d" % [definition.display_name, path.display_name, result.events[0]["level"]]
	refresh()
	Audio.play(&"gear_equip")
	bought.emit()
	return result


## Buys the next level of a magic weapon or armor for a type.
func buy_magic(item: StringName, type_id: StringName, element: StringName) -> ActionResult:
	var result := game.buy_magic(item, type_id, element, content)
	if not result.ok:
		message_label.text = "Cannot buy it: %s" % result.error
		Audio.play(&"error")
		return result
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	message_label.text = "%s: %s %s level %d" % [definition.display_name, element, item, result.events[0]["level"]]
	refresh()
	Audio.play(&"gear_equip")
	bought.emit()
	return result


## One row per type for sale on each tab, by tier and then price; on the others the types in the army come first.
func _build_rows() -> void:
	for row: Control in rows.values() + upgrade_rows.values() \
			+ magic_rows[Ids.MAGIC_WEAPON].values() + magic_rows[Ids.MAGIC_ARMOR].values():
		row.free()
	rows.clear()
	upgrade_rows.clear()
	for item in Ids.MAGIC_ITEMS:
		magic_rows[item].clear()
	var for_sale: Array[UnitTypeData] = []
	for resource in content.units.get_all():
		var definition := resource as UnitTypeData
		if Recruiting.is_for_sale(definition):
			for_sale.append(definition)
	for_sale.sort_custom(func(a: UnitTypeData, b: UnitTypeData) -> bool:
		return a.tier < b.tier if a.tier != b.tier else a.gold_cost < b.gold_cost)
	for definition in for_sale:
		var row := _make_row(definition)
		row_box.add_child(row)
		rows[definition.id] = row
	var in_army := for_sale.filter(func(type: UnitTypeData) -> bool: return game.army.find_stack(type.id) != null)
	var others := for_sale.filter(func(type: UnitTypeData) -> bool: return game.army.find_stack(type.id) == null)
	for definition: UnitTypeData in in_army + others:
		var row := _make_upgrade_row(definition)
		upgrade_box.add_child(row)
		upgrade_rows[definition.id] = row
		for item in Ids.MAGIC_ITEMS:
			var magic_row := _make_magic_row(item, definition)
			magic_boxes[item].add_child(magic_row)
			magic_rows[item][definition.id] = magic_row


func _refresh_row(type_id: StringName) -> void:
	var row := rows[type_id]
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	var in_stock: int = game.recruiting.available.get(type_id, 0)
	var most := get_max_amount(type_id)
	var amount := clampi(get_amount(type_id), 1, maxi(1, most))
	_amounts[type_id] = amount
	var status := "%d gold · %d available" % [definition.gold_cost, in_stock]
	if most == 0 and game.get_base_at_party() != -1:
		if in_stock == 0:
			status += " · sold out"
		elif game.army.find_stack(type_id) == null and game.army.stacks.size() >= content.rules.army_max_stacks:
			status += " · army full"
		else:
			status += " · not enough gold"
	(row.find_child("Status", true, false) as Label).text = status
	(row.find_child("Amount", true, false) as Label).text = str(amount)
	(row.find_child("Less", true, false) as Button).disabled = amount <= 1
	(row.find_child("More", true, false) as Button).disabled = amount >= most
	(row.find_child("Max", true, false) as Button).disabled = amount >= most
	var buy_button := row.find_child("Buy", true, false) as Button
	buy_button.disabled = most == 0
	buy_button.tooltip_text = "Recruit %d for %d gold" % [amount, Recruiting.price(definition, amount)]


func _refresh_upgrades(type_id: StringName) -> void:
	var row := upgrade_rows[type_id]
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	var stack := game.army.find_stack(type_id)
	(row.find_child("Owned", true, false) as Label).text = "%d in the army" % stack.count if stack != null else "None yet"
	for path in _paths():
		var level := game.commander.upgrades.get_level(type_id, path)
		var price := game.commander.upgrades.next_price(definition, path, content.rules)
		var pips := row.find_child("Pips_%s" % path.id, true, false).get_children()
		for i in pips.size():
			(pips[i] as ColorRect).color = Palette.shared().menu_accent if i < level else Palette.shared().menu_line
		var button := row.find_child("Buy_%s" % path.id, true, false) as Button
		var is_done := level == UpgradePathData.LEVELS
		button.text = "Done" if is_done else str(price)
		button.disabled = is_done or price > game.overworld.get_resource(Ids.RESOURCE_GOLD)
		var lines: PackedStringArray = [path.description]
		if level > 0:
			lines.append("Now: %s" % describe_level(path, level))
		if not is_done:
			lines.append("Level %d: %s for %d gold" % [level + 1, describe_level(path, level + 1), price])
		button.tooltip_text = "\n".join(lines)


func _refresh_magic(item: StringName, type_id: StringName) -> void:
	var row := magic_rows[item][type_id] as PanelContainer
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	var rules := content.rules
	var upgrades := game.commander.upgrades
	var stack := game.army.find_stack(type_id)
	var level := upgrades.get_magic_level(item, type_id)
	var parts: PackedStringArray = ["None yet" if stack == null else "Level %d" % stack.get_level(rules)]
	if level > 0:
		parts.append(_magic_effect(item, upgrades.get_magic_element(item, type_id), level))
	(row.find_child("Owned", true, false) as Label).text = " · ".join(parts)
	for element: StringName in rules.settlement_elements.values():
		var button := row.find_child("Buy_%s" % element, true, false) as Button
		var price := upgrades.next_magic_price(item, definition, element, rules)
		var taught := game.overworld.is_element_taught(element, rules)
		button.text = "%s\n%s" % [String(element).capitalize(), "Done" if price == 0 else str(price)]
		button.disabled = price == 0 or not taught or price > game.overworld.get_resource(Ids.RESOURCE_GOLD)
		if not taught:
			button.tooltip_text = "Free %s to buy this" % game.overworld.find_teacher(element, rules).get("name", "a settlement")
		elif price == 0:
			button.tooltip_text = "This is at its best"
		else:
			button.tooltip_text = "%s for %d gold" % [
				_magic_effect(item, element, upgrades.next_magic_level(item, type_id, element)), price]


## "fire damage +25%" or "fire resistance +20".
func _magic_effect(item: StringName, element: StringName, level: int) -> String:
	if item == Ids.MAGIC_WEAPON:
		return "%s damage +%d%%" % [element, roundi(content.rules.magic_weapon_shares[level - 1] * 100.0)]
	return "%s resistance +%d" % [element, content.rules.magic_armor_resists[level - 1]]


func _paths() -> Array:
	var paths := content.upgrades.get_all()
	paths.sort_custom(func(a: UpgradePathData, b: UpgradePathData) -> bool: return a.order < b.order)
	return paths


func _refresh_army() -> void:
	for chip in army_grid.get_children():
		army_grid.remove_child(chip)
		chip.free()
	army_label.text = "Your army (%d / %d stacks)" % [game.army.stacks.size(), content.rules.army_max_stacks]
	for stack in game.army.stacks:
		army_grid.add_child(UnitFace.chip(stack, content.rules))


func _make_upgrade_row(definition: UnitTypeData) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Upgrades_%s" % definition.id
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	row.add_child(UnitFace.create(definition, "", "Owned"))
	for path: UpgradePathData in _paths():
		var lines := VBoxContainer.new()
		lines.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lines.add_child(_label("Path", path.display_name))
		var pips := HBoxContainer.new()
		pips.name = "Pips_%s" % path.id
		pips.add_theme_constant_override("separation", 3)
		for i in UpgradePathData.LEVELS:
			var pip := ColorRect.new()
			pip.custom_minimum_size = PIP_SIZE
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pips.add_child(pip)
		lines.add_child(pips)
		row.add_child(lines)
		var button := _button("Buy_%s" % path.id, "", buy_upgrade.bind(definition.id, path))
		button.icon = preload("res://art/ui/icons/gold.png")
		button.custom_minimum_size.x = 86
		row.add_child(button)
	return panel


func _make_magic_row(item: StringName, definition: UnitTypeData) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Magic_%s_%s" % [item, definition.id]
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	row.add_child(UnitFace.create(definition, "", "Owned"))
	for element: StringName in content.rules.settlement_elements.values():
		var button := _button("Buy_%s" % element, "", buy_magic.bind(item, definition.id, element))
		button.custom_minimum_size.x = 86
		row.add_child(button)
	return panel


func _make_row(definition: UnitTypeData) -> PanelContainer:
	var type_id := definition.id
	var panel := PanelContainer.new()
	panel.name = "Row_%s" % type_id
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	row.add_child(UnitFace.create(definition, "", "Status"))
	row.add_child(_button("Less", "−", func() -> void: set_amount(type_id, get_amount(type_id) - 1)))
	var amount := _label("Amount", "1")
	amount.custom_minimum_size = Vector2(36, 0)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(amount)
	row.add_child(_button("More", "+", func() -> void: set_amount(type_id, get_amount(type_id) + 1)))
	row.add_child(_button("Max", "Max", func() -> void: set_amount(type_id, get_max_amount(type_id))))
	var buy_button := _button("Buy", "Buy", func() -> void: buy(type_id))
	buy_button.icon = preload("res://art/ui/icons/plus.png")
	row.add_child(buy_button)
	return panel


func _label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	return label


func _button(node_name: String, text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(32, 32)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button
