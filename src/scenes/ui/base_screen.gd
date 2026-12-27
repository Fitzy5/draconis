class_name BaseScreen
extends FloatingPanel
## The town (ROADMAP 4g), opened from anywhere on the overworld while the camera shows the base. The first tab has every
## building with its level and the price of the next one; the others are what the buildings that stand are for:
##   Recruit (the Town Hall; M12-T4, 4b.4.12): creatures for sale and the army's stacks. Only buys while the party is at the base.
##   Arcane Tower, Barracks, Temple: ability cards for Jan. Work from anywhere.
##   Shop: random equipment for Jan, heroes and stacks, which goes to the inventory. Works from anywhere.
## At the base a button leads into the town on foot (TownView), whose buildings open this screen too (show_building).
## Orders go through GameState.build, recruit, buy_card and buy_item, so the rules stay in src/core; this only shows the game.

## A purchase went through: gold, and the buildings, stock, army, equipment or cards changed.
signal bought
## The player wants to walk around the town (TownView).
signal walk_in_pressed

const PRICE_WIDTH := 64.0
const ICON_SIZE := Vector2(16, 16)

var game: GameState
var content: Content
var rows: Dictionary[StringName, PanelContainer] = {} ## Unit type id -> its row on Recruit.
var building_rows: Dictionary[StringName, PanelContainer] = {} ## Building id -> its row on Town.
var card_tiles: Dictionary[StringName, CardTile] = {} ## Card id -> its tile in the building shown.
var item_rows: Dictionary[StringName, PanelContainer] = {} ## Item id -> its row in the shop.
var card_seller: StringName = &"" ## The building whose cards are shown.
var can_walk_in := true ## Offers the walk through the town; off in the town itself.
var party_pos := Vector2.ZERO ## Where the party stood when the screen opened: walking on closes it.
var _amounts: Dictionary[StringName, int] = {} ## Unit type id -> the amount chosen.

@onready var summary_line: IconLine = %Summary
@onready var walk_button: Button = %WalkButton
@onready var buildings_tab: Button = %BuildingsTab
@onready var card_tabs: Dictionary[StringName, Button] = {Ids.BUILDING_ARCANE_TOWER: %ArcaneTowerTab,
	Ids.BUILDING_BARRACKS: %BarracksTab, Ids.BUILDING_TEMPLE: %TempleTab}
@onready var shop_tab: Button = %ShopTab
@onready var recruit_tab: Button = %RecruitTab
@onready var buildings_page: Control = %BuildingsPage
@onready var building_box: VBoxContainer = %BuildingRows
@onready var shop_page: Control = %ShopPage
@onready var shop_note: IconLine = %ShopNote
@onready var gear_box: VBoxContainer = %GearRows
@onready var cards_page: Control = %CardsPage
@onready var card_box: HFlowContainer = %CardTiles
@onready var recruit_page: Control = %RecruitPage
@onready var row_box: VBoxContainer = %Rows
@onready var army_label: IconLine = %ArmyLabel
@onready var army_grid: HFlowContainer = %Army
@onready var message_label: Label = %Message


func _ready() -> void:
	super()
	walk_button.pressed.connect(walk_in_pressed.emit)
	for tab: Button in _pages():
		tab.pressed.connect(show_tab.bind(tab))


## Shows the base of a game, with every amount back at 1. It opens on Recruit when the party is there, else on
## Town.
func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	_amounts.clear()
	message_label.text = ""
	party_pos = game.overworld.party_pos
	walk_button.visible = can_walk_in and game.get_base_at_party() != -1
	_build_rows()
	show_tab(recruit_tab if game.get_base_at_party() != -1 else buildings_tab)
	refresh()
	open_panel()


## Shows what a building is for, or the Town tab, where it can be built, while it does not stand.
func show_building(building_id: StringName) -> void:
	var tabs := card_tabs.merged({Ids.BUILDING_TOWN_HALL: recruit_tab, Ids.BUILDING_EQUIPMENT_SHOP: shop_tab})
	show_tab(tabs[building_id] if game.settlement.has_building(building_id) else buildings_tab)


func show_tab(tab: Button) -> void:
	var pages := _pages()
	for page: Control in pages.values():
		page.visible = page == pages[tab] # the buildings with cards share one
	for other in pages:
		other.set_pressed_no_signal(other == tab)
	title = tab.tooltip_text.get_slice(":", 0) # the tabs themselves are only icons
	if card_tabs.values().has(tab):
		card_seller = card_tabs.find_key(tab)
		_refresh_cards()
	message_label.text = ""
	if tab == recruit_tab and game.get_base_at_party() == -1:
		message_label.text = "Walk to the base to recruit"


## Tab -> its page.
func _pages() -> Dictionary[Button, Control]:
	var pages: Dictionary[Button, Control] = {buildings_tab: buildings_page, recruit_tab: recruit_page, shop_tab: shop_page}
	for tab: Button in card_tabs.values():
		pages[tab] = cards_page
	return pages


## "+150 a day": what the town brings.
static func describe_income(state: GameState, rules: RulesConfig) -> String:
	return "+%d a day" % state.get_income(rules)


## "Lv 1  50 +150": the level of the town, the gold, and what a day brings.
static func describe_town(state: GameState, rules: RulesConfig) -> String:
	return "%sLv %d  %s%d +%d" % [Glyph.HOME, state.settlement.get_town_level(), Glyph.GOLD,
		state.overworld.get_resource(Ids.RESOURCE_GOLD), state.get_income(rules)]


## Updates the rows and the army to the game.
func refresh() -> void:
	if game == null or content == null:
		return
	summary_line.hint = "Town level, gold, and what a day brings"
	summary_line.show_text(describe_town(game, content.rules))
	_refresh_buildings()
	_refresh_cards()
	_refresh_shop()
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
	if not Recruiting.is_for_sale(definition) or game.get_base_at_party() == -1 or not game.is_unlocked(definition, content.rules):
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


## Builds a building or improves it.
func build(building_id: StringName) -> ActionResult:
	var result := game.build(building_id, content)
	if not result.ok:
		message_label.text = "Cannot build: %s" % result.error
		Audio.play(&"error")
		return result
	refresh()
	message_label.text = "%s: level %d" % [(content.buildings.get_by_id(building_id) as BuildingData).display_name, result.events[0]["level"]]
	Audio.play(&"recruit")
	bought.emit()
	return result


## Buys an ability card from the building shown.
func buy_card(card_id: StringName) -> ActionResult:
	var result := game.buy_card(card_seller, card_id, content)
	if not result.ok:
		message_label.text = "Cannot buy: %s" % result.error
		Audio.play(&"error")
		return result
	refresh()
	message_label.text = "%s is one of your ability cards now" % (content.cards.get_by_id(card_id) as CardData).display_name
	Audio.play(&"recruit")
	bought.emit()
	return result


## Buys an item from the shop.
func buy_item(item_id: StringName) -> ActionResult:
	var result := game.buy_item(item_id, content)
	if not result.ok:
		message_label.text = "Cannot buy: %s" % result.error
		Audio.play(&"error")
		return result
	refresh()
	message_label.text = "%s is in the Inventory" % (content.gear.get_by_id(item_id) as GearData).display_name
	Audio.play(&"gear_equip")
	bought.emit()
	return result


## One row per building, and per type for sale on Recruit, by tier and then price.
func _build_rows() -> void:
	for row: Control in rows.values() + building_rows.values():
		row.free()
	rows.clear()
	building_rows.clear()
	for building: BuildingData in _sorted(content.buildings, func(a: BuildingData, b: BuildingData) -> bool: return a.order < b.order):
		building_rows[building.id] = _make_offer_row(building_box, "Building_%s" % building.id, building.display_name,
			"", UnitSheet.break_lines(building.description), null, build.bind(building.id))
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


static func _sorted(catalog: DataCatalog, order: Callable) -> Array:
	var all := catalog.get_all()
	all.sort_custom(order)
	return all


## The buildings, and a tab for each one that stands. The Town Hall's is Recruit, always there.
func _refresh_buildings() -> void:
	var tabs := card_tabs.merged({Ids.BUILDING_EQUIPMENT_SHOP: shop_tab})
	for building_id in building_rows:
		var building := content.buildings.get_by_id(building_id) as BuildingData
		var level := game.settlement.get_level(building_id)
		if tabs.has(building_id):
			tabs[building_id].visible = level > 0
			tabs[building_id].tooltip_text = "%s: %s" % [building.display_name, building.description]
		var row := building_rows[building_id]
		var most := building.get_max_level()
		var pips := row.find_child("Pips", true, false) as Label
		pips.text = "●".repeat(level)
		pips.tooltip_text = "Level %d of %d" % [level, most]
		var detail := ""
		var done := ""
		if level == most:
			done = Glyph.OK
		else:
			detail = _describe_next_level(building, level + 1)
			if building.get_needed_town_level(level + 1) > game.settlement.get_town_level():
				done = Glyph.LOCK
		(row.find_child("Detail", true, false) as IconLine).show_text(detail)
		_refresh_price(row, game.settlement.next_price(building), done)


## What the next level of a building brings, or the Town Hall it waits for.
func _describe_next_level(building: BuildingData, level: int) -> String:
	var needed := building.get_needed_town_level(level)
	if needed > game.settlement.get_town_level():
		return "Needs %s%d" % [Glyph.HOME, needed]
	if building.id == Ids.BUILDING_TOWN_HALL:
		return "%s+%d a day  %stier %d" % [Glyph.GOLD, content.rules.town_income[level - 1], Glyph.STACK,
			content.rules.town_unit_tiers[level - 1]]
	return "%stier %d" % [Glyph.CARDS, level] if not building.trees.is_empty() else "%s+%d" % [Glyph.BAG, content.rules.shop_size] if building.id == Ids.BUILDING_EQUIPMENT_SHOP else ""


## The cards of the building shown, those the commander cannot use yet too.
func _refresh_cards() -> void:
	_clear(card_box)
	card_tiles.clear()
	if not game.settlement.has_building(card_seller):
		return
	for card in game.get_cards_for_sale(card_seller, content):
		var tile := CardTile.create(game.commander.skills.improve_card(card, content.rules), card.display_name,
			game.commander.get_spell_power())
		tile.name = "Card_%s" % card.id
		tile.add_hint("Tier %d" % card.tier)
		var owned := game.collection.count_of(card.id)
		if owned > 0:
			tile.add_count(str(owned))
		if not game.commander.skills.can_use(card, content.rules):
			tile.lock("Locked until a level-up opens it: %s" % card.describe_kind())
		tile.lines.add_child(_button("Buy", "", buy_card.bind(card.id)))
		card_box.add_child(tile)
		card_tiles[card.id] = tile
		_refresh_price(tile, content.rules.card_prices[card.tier - 1])


func _refresh_shop() -> void:
	_clear(gear_box)
	item_rows.clear()
	if not game.settlement.has_building(Ids.BUILDING_EQUIPMENT_SHOP):
		return
	var days := maxi(game.settlement.stock_day + content.rules.shop_days - game.overworld.day, 1)
	shop_note.hint = "New stock in %d %s. A higher town level brings better items." % [days, "day" if days == 1 else "days"]
	shop_note.show_text("%s%d" % [Glyph.DAYS, days])
	for item_id in game.settlement.stock:
		var item := content.gear.get_by_id(item_id) as GearData
		if ItemPool.is_taken(item, game):
			continue # found in a fight since
		var row := _make_offer_row(gear_box, "Item_%s" % item_id, item.display_name,
			("%s  %s" % [UnitSheet.wearer_icons(item, game.commander), UnitSheet.item_icons(item, content.rules)]).strip_edges(),
			UnitSheet.break_lines(InventoryScreen.describe_item(item, game, content.rules)), InventoryScreen.item_icon(item.icon), buy_item.bind(item_id))
		item_rows[item_id] = row
		_refresh_price(row, ItemPool.price(item, content.rules))


static func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free() # it may hold the button just clicked


## The button of an offer: its price, or `done` when there is nothing to buy any more.
func _refresh_price(row: Control, price: int, done := "") -> void:
	var button := row.find_child("Buy", true, false) as Button
	button.text = "%s%d" % [Glyph.GOLD, price] if done.is_empty() else done
	button.disabled = not done.is_empty() or price > game.overworld.get_resource(Ids.RESOURCE_GOLD)


func _refresh_row(type_id: StringName) -> void:
	var row := rows[type_id]
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	var in_stock: int = game.recruiting.available.get(type_id, 0)
	var most := get_max_amount(type_id)
	var amount := clampi(get_amount(type_id), 1, maxi(1, most))
	_amounts[type_id] = amount
	var status := "%s%d  %s%d" % [Glyph.GOLD, definition.gold_cost, Glyph.BAG, in_stock]
	if not game.is_unlocked(definition, content.rules):
		status = "%s%d  %shigher %s" % [Glyph.GOLD, definition.gold_cost, Glyph.LOCK, Glyph.HOME]
	elif most == 0 and game.get_base_at_party() != -1:
		if in_stock == 0:
			status += "  sold out"
		elif game.army.find_stack(type_id) == null and game.army.stacks.size() >= content.rules.army_max_stacks:
			status += "  army full"
		else:
			status += "  too dear"
	(row.find_child("Status", true, false) as IconLine).show_text(status)
	(row.find_child("Amount", true, false) as Label).text = str(amount)
	(row.find_child("Less", true, false) as Button).disabled = amount <= 1
	(row.find_child("More", true, false) as Button).disabled = amount >= most
	(row.find_child("Max", true, false) as Button).disabled = amount >= most
	var buy_button := row.find_child("Buy", true, false) as Button
	buy_button.disabled = most == 0
	buy_button.text = "%s%d" % [Glyph.GOLD, Recruiting.price(definition, amount)]
	buy_button.tooltip_text = "Recruit %d for %d gold" % [amount, Recruiting.price(definition, amount)]


func _refresh_army() -> void:
	for chip in army_grid.get_children():
		army_grid.remove_child(chip)
		chip.free()
	army_label.show_text("%s %d/%d" % [Glyph.STACK, game.army.stacks.size(), content.rules.army_max_stacks])
	for stack in game.army.stacks:
		army_grid.add_child(UnitFace.chip(stack, content.rules))


## One line: an icon (may be null), a name, dots for a level, what it brings in icons, and a button with a price (_refresh_price).
## `words` is the tooltip.
func _make_offer_row(box: Container, node_name: String, title_text: String, detail: String, words: String, icon: Texture2D,
		on_pressed: Callable) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme_type_variation = &"PanelRow"
	panel.tooltip_text = words
	var row := HBoxContainer.new()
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
	row.add_child(_label("Title", title_text))
	var pips := _label("Pips", "")
	pips.theme_type_variation = &"AccentLabel"
	pips.mouse_filter = Control.MOUSE_FILTER_PASS
	pips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(pips)
	row.add_child(IconLine.create(detail, "Detail"))
	var button := _button("Buy", "", on_pressed)
	button.custom_minimum_size.x = PRICE_WIDTH
	row.add_child(button)
	box.add_child(panel)
	return panel


func _make_row(definition: UnitTypeData) -> PanelContainer:
	var type_id := definition.id
	var panel := PanelContainer.new()
	panel.name = "Row_%s" % type_id
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	panel.add_child(row)
	row.add_child(UnitFace.create(definition, "", "Status"))
	row.add_child(_button("Less", "−", func() -> void: set_amount(type_id, get_amount(type_id) - 1)))
	var amount := _label("Amount", "1")
	amount.custom_minimum_size = Vector2(26, 0)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(amount)
	row.add_child(_button("More", "+", func() -> void: set_amount(type_id, get_amount(type_id) + 1)))
	row.add_child(_button("Max", "»", func() -> void: set_amount(type_id, get_max_amount(type_id))))
	(row.get_node("Max") as Button).tooltip_text = "As many as possible"
	var buy_button := _button("Buy", "", func() -> void: buy(type_id))
	buy_button.custom_minimum_size.x = PRICE_WIDTH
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
	button.custom_minimum_size = Vector2(24, 24)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button
