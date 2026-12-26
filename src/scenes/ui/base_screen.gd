class_name BaseScreen
extends FloatingPanel
## The base (ROADMAP 4g), opened from anywhere on the overworld while the camera shows the base. The first tab has every
## building with its price; each building that stands adds a tab of its own:
##   Barracks (M12-T4, 4b.4.12): creatures for sale and the army's stacks. Only buys while the party is at the base.
##   Forge: per unit type the two upgrade paths with their level and the price of the next one. Works from anywhere.
##   Equipment Shop: items for the stacks, bought for the one picked at the top. Works from anywhere.
## Orders go through GameState.build, recruit, buy_upgrade and buy_army_gear, so the rules stay in src/core; this only shows the game.

## A purchase went through: gold, and the buildings, stock, army, equipment or upgrades changed.
signal bought

const PIP_SIZE := Vector2(12, 8)
const GOLD_ICON: Texture2D = preload("res://art/ui/icons/gold.png")

var game: GameState
var content: Content
var rows: Dictionary[StringName, PanelContainer] = {} ## Unit type id -> its row on Recruit.
var upgrade_rows: Dictionary[StringName, PanelContainer] = {} ## Unit type id -> its row on Upgrades.
var building_rows: Dictionary[StringName, PanelContainer] = {} ## Building id -> its row on Buildings.
var gear_rows: Dictionary[StringName, PanelContainer] = {} ## Army gear id -> its row on Equipment Shop.
var gear_buyer: StringName = &"" ## Unit type id of the stack the shop sells to.
var party_pos := Vector2.ZERO ## Where the party stood when the screen opened: walking on closes it.
var _amounts: Dictionary[StringName, int] = {} ## Unit type id -> the amount chosen.

@onready var summary_label: Label = %Summary
@onready var buildings_tab: Button = %BuildingsTab
@onready var upgrades_tab: Button = %UpgradesTab
@onready var shop_tab: Button = %ShopTab
@onready var recruit_tab: Button = %RecruitTab
@onready var buildings_page: Control = %BuildingsPage
@onready var building_box: VBoxContainer = %BuildingRows
@onready var shop_page: Control = %ShopPage
@onready var buyer_box: HFlowContainer = %Buyers
@onready var buyer_label: Label = %BuyerLabel
@onready var gear_box: VBoxContainer = %GearRows
@onready var upgrades_page: Control = %UpgradesPage
@onready var upgrade_box: VBoxContainer = %UpgradeRows
@onready var recruit_page: Control = %RecruitPage
@onready var row_box: VBoxContainer = %Rows
@onready var army_label: Label = %ArmyLabel
@onready var army_grid: HFlowContainer = %Army
@onready var message_label: Label = %Message


func _ready() -> void:
	super()
	for tab: Button in _pages():
		tab.pressed.connect(show_tab.bind(tab))


## Shows the base of a game, with every amount back at 1. It opens on Barracks when the party is there, else on the
## Forge, or on Buildings without one.
func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	_amounts.clear()
	message_label.text = ""
	party_pos = game.overworld.party_pos
	_build_rows()
	if game.get_base_at_party() != -1:
		show_tab(recruit_tab)
	else:
		show_tab(upgrades_tab if game.settlement.has_building(Ids.BUILDING_FORGE) else buildings_tab)
	refresh()
	open_panel()


func show_tab(tab: Button) -> void:
	var pages := _pages()
	for other in pages:
		pages[other].visible = other == tab
		other.set_pressed_no_signal(other == tab)
	message_label.text = ""
	if tab == recruit_tab and game.get_base_at_party() == -1:
		message_label.text = "Walk to the base to recruit"


## Tab -> its page.
func _pages() -> Dictionary[Button, Control]:
	return {buildings_tab: buildings_page, recruit_tab: recruit_page, upgrades_tab: upgrades_page, shop_tab: shop_page}


## "Gold 250 · +100 a day for 2 more days".
static func describe_income(state: GameState, rules: RulesConfig) -> String:
	var days := state.progress.paid_days_left
	if days < 1:
		return "Win a fight to be paid every day again"
	return "+%d a day for %d more %s" % [rules.income_per_day, days, "day" if days == 1 else "days"]


## Updates the rows and the army to the game.
func refresh() -> void:
	if game == null or content == null:
		return
	var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	summary_label.text = "Gold %d · %s" % [gold, describe_income(game, content.rules)]
	_refresh_buildings()
	_refresh_shop()
	for type_id: StringName in upgrade_rows:
		_refresh_upgrades(type_id)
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


## Builds a building.
func build(building_id: StringName) -> ActionResult:
	var result := game.build(building_id, content)
	if not result.ok:
		message_label.text = "Cannot build: %s" % result.error
		Audio.play(&"error")
		return result
	refresh()
	message_label.text = "%s built" % (content.buildings.get_by_id(building_id) as BuildingData).display_name
	Audio.play(&"recruit")
	bought.emit()
	return result


## Buys a piece of equipment for the stack picked.
func buy_gear(item_id: StringName) -> ActionResult:
	var result := game.buy_army_gear(item_id, gear_buyer, content)
	if not result.ok:
		message_label.text = "Cannot buy: %s" % result.error
		Audio.play(&"error")
		return result
	var item := content.army_gear.get_by_id(item_id) as ArmyGearData
	var is_worn: bool = result.events[0]["worn_by"] != &""
	message_label.text = "%s: %s" % [item.display_name, "the %s stack wears it" % _buyer().type.display_name if is_worn
		else "in the Inventory, for any stack with a slot for it"]
	refresh()
	Audio.play(&"gear_equip")
	bought.emit()
	return result


func pick_buyer(type_id: StringName) -> void:
	gear_buyer = type_id
	refresh()


func _buyer() -> StackState:
	return game.army.find_stack(gear_buyer)


## One row per building and piece of equipment, and per type for sale on Barracks and Forge, by tier and then price; on the others the types in the army come first.
func _build_rows() -> void:
	for row: Control in rows.values() + upgrade_rows.values() + building_rows.values() + gear_rows.values():
		row.free()
	rows.clear()
	upgrade_rows.clear()
	building_rows.clear()
	gear_rows.clear()
	for building: BuildingData in _sorted(content.buildings, func(a: BuildingData, b: BuildingData) -> bool: return a.order < b.order):
		building_rows[building.id] = _make_offer_row(building_box, "Building_%s" % building.id, building.display_name,
			building.description, null, build.bind(building.id))
	for item: ArmyGearData in _sorted(content.army_gear, _comes_first):
		gear_rows[item.id] = _make_offer_row(gear_box, "Gear_%s" % item.id, item.display_name,
			UnitSheet.bonus_text(item.bonuses), load(InventoryScreen.SLOT_ICONS[item.slot]) as Texture2D, buy_gear.bind(item.id))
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


## Equipment by kind, then the cheap ones first.
static func _comes_first(a: ArmyGearData, b: ArmyGearData) -> bool:
	return a.tier < b.tier if a.slot == b.slot else Ids.ARMY_GEAR_KINDS.find(a.slot) < Ids.ARMY_GEAR_KINDS.find(b.slot)


static func _sorted(catalog: DataCatalog, order: Callable) -> Array:
	var all := catalog.get_all()
	all.sort_custom(order)
	return all


## The buildings, and a tab for each one that stands.
func _refresh_buildings() -> void:
	var tabs: Dictionary[StringName, Button] = {Ids.BUILDING_BARRACKS: recruit_tab, Ids.BUILDING_FORGE: upgrades_tab,
		Ids.BUILDING_EQUIPMENT_SHOP: shop_tab}
	for building_id in building_rows:
		var building := content.buildings.get_by_id(building_id) as BuildingData
		var stands := game.settlement.has_building(building_id)
		tabs[building_id].visible = stands
		tabs[building_id].text = building.display_name
		_refresh_price(building_rows[building_id], building.price, "Built" if stands else "")


func _refresh_shop() -> void:
	for button in buyer_box.get_children():
		buyer_box.remove_child(button)
		button.queue_free() # it may be the one just clicked
	if _buyer() == null:
		gear_buyer = game.army.stacks[0].type.id if not game.army.stacks.is_empty() else &""
	for stack in game.army.stacks:
		var button := _button("Buyer_%s" % stack.type.id, stack.type.display_name, pick_buyer.bind(stack.type.id))
		button.icon = Portraits.load_for(stack.type.portrait)
		button.add_theme_constant_override("icon_max_width", int(UnitFace.PORTRAIT_SIZE.x))
		button.toggle_mode = true
		button.set_pressed_no_signal(stack.type.id == gear_buyer)
		buyer_box.add_child(button)
	var buyer := _buyer()
	buyer_label.text = "" if buyer == null else UnitSheet.gear_line(buyer, content.rules)
	for level in content.rules.army_gear_levels:
		if buyer != null and level > buyer.get_level(content.rules):
			buyer_label.text += ". Next slot at level %d" % level
			break
	for item_id in gear_rows:
		var item := content.army_gear.get_by_id(item_id) as ArmyGearData
		_refresh_price(gear_rows[item_id], item.price)
		var in_bag: int = game.army.gear_bag.get(item, 0)
		var detail := UnitSheet.bonus_text(item.bonuses)
		if in_bag > 0:
			detail += " · %d in the Inventory" % in_bag
		if buyer != null and buyer.gear.has(item):
			detail += " · worn"
		(gear_rows[item_id].find_child("Detail", true, false) as Label).text = detail


## The button of an offer: its price, or `done` when there is nothing to buy any more.
func _refresh_price(row: PanelContainer, price: int, done := "") -> void:
	var button := row.find_child("Buy", true, false) as Button
	button.text = str(price) if done.is_empty() else done
	button.icon = GOLD_ICON if done.is_empty() else null
	button.disabled = not done.is_empty() or price > game.overworld.get_resource(Ids.RESOURCE_GOLD)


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
			lines.append("Now: %s" % UnitSheet.bonus_text(path.level_bonuses[level - 1]))
		if not is_done:
			lines.append("Level %d: %s for %d gold" % [level + 1, UnitSheet.bonus_text(path.level_bonuses[level]), price])
		button.tooltip_text = "\n".join(lines)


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


## A row with an icon (may be null), a name with a muted line under it, and a button with a price (_refresh_price).
func _make_offer_row(box: Container, node_name: String, title_text: String, detail: String, icon: Texture2D,
		on_pressed: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	if icon != null:
		var picture := TextureRect.new()
		picture.texture = icon
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = UnitFace.PORTRAIT_SIZE
		row.add_child(picture)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_child(_label("Title", title_text))
	var note := _label("Detail", detail)
	note.theme_type_variation = &"MutedLabel"
	lines.add_child(note)
	row.add_child(lines)
	var button := _button("Buy", "", on_pressed)
	button.custom_minimum_size.x = 86
	row.add_child(button)
	box.add_child(panel)
	return panel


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
		button.icon = GOLD_ICON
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
