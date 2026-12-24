class_name RecruitScreen
extends FloatingPanel
## Recruiting at the base (M12-T4, ROADMAP 4b.4.12): one row per creature type for sale with its price,
## how many are available, an amount to choose and a Buy button, then the army's stacks. GameManager opens
## it when the party visits the base; X or Esc closes it. Buying goes through Recruiting.buy, so the rules
## stay in src/core; this only shows the game and sends the order.

## A purchase went through: gold, stock and army changed.
signal recruited

const PORTRAIT_SIZE := Vector2(40, 40)
const ARMY_PORTRAIT_SIZE := Vector2(32, 32)
const ARMY_CHIP_WIDTH := 138.0

var game: GameState
var content: Content
var rows: Dictionary[StringName, PanelContainer] = {} ## Unit type id -> its row.
var _amounts: Dictionary[StringName, int] = {} ## Unit type id -> the amount chosen.

@onready var summary_label: Label = %Summary
@onready var row_box: VBoxContainer = %Rows
@onready var army_label: Label = %ArmyLabel
@onready var army_grid: GridContainer = %Army
@onready var message_label: Label = %Message


## Shows the base of a game, with every amount back at 1.
func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	_amounts.clear()
	message_label.text = ""
	_build_rows()
	refresh()
	open_panel()


## Updates the rows and the army to the game.
func refresh() -> void:
	if game == null or content == null:
		return
	var gold := game.overworld.get_resource(Ids.RESOURCE_GOLD)
	summary_label.text = "Gold %d" % gold
	for type_id: StringName in rows:
		_refresh_row(type_id)
	_refresh_army()


## The amount chosen on a type's row.
func get_amount(type_id: StringName) -> int:
	return _amounts.get(type_id, 1)


## The most of a type that can be bought now: limited by the stock and the gold; 0 when it cannot be bought
## at all (also for a new stack in a full army).
func get_max_amount(type_id: StringName) -> int:
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	if not Recruiting.is_for_sale(definition):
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
	var result := game.recruiting.buy(type_id, amount, game.army, game.overworld, content.units, content.rules)
	if not result.ok:
		message_label.text = "Cannot recruit: %s" % result.error
		return result
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	_amounts.erase(type_id)
	message_label.text = "Recruited %d × %s" % [amount, definition.display_name]
	refresh()
	recruited.emit()
	return result


## One row per type for sale, by tier and then price.
func _build_rows() -> void:
	for row: Control in rows.values():
		row.free()
	rows.clear()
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


func _refresh_row(type_id: StringName) -> void:
	var row := rows[type_id]
	var definition := content.units.get_by_id(type_id) as UnitTypeData
	var in_stock: int = game.recruiting.available.get(type_id, 0)
	var most := get_max_amount(type_id)
	var amount := clampi(get_amount(type_id), 1, maxi(1, most))
	_amounts[type_id] = amount
	var status := "%d gold · %d available" % [definition.gold_cost, in_stock]
	if most == 0:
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


func _refresh_army() -> void:
	for chip in army_grid.get_children():
		army_grid.remove_child(chip)
		chip.free()
	army_label.text = "Your army (%d / %d stacks)" % [game.army.stacks.size(), content.rules.army_max_stacks]
	for stack in game.army.stacks:
		army_grid.add_child(_make_chip(stack))


func _make_row(definition: UnitTypeData) -> PanelContainer:
	var type_id := definition.id
	var panel := PanelContainer.new()
	panel.name = "Row_%s" % type_id
	panel.theme_type_variation = &"PanelRow"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	row.add_child(_portrait(definition, PORTRAIT_SIZE))
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	lines.add_child(_label("Name", definition.display_name))
	var status := _label("Status", "")
	status.theme_type_variation = &"MutedLabel"
	lines.add_child(status)
	row.add_child(_button("Less", "−", func() -> void: set_amount(type_id, get_amount(type_id) - 1)))
	var amount := _label("Amount", "1")
	amount.custom_minimum_size = Vector2(36, 0)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(amount)
	row.add_child(_button("More", "+", func() -> void: set_amount(type_id, get_amount(type_id) + 1)))
	row.add_child(_button("Max", "Max", func() -> void: set_amount(type_id, get_max_amount(type_id))))
	var buy_button := _button("Buy", "Buy", func() -> void: buy(type_id))
	buy_button.icon = preload("res://art/ui/icons/plus.svg")
	row.add_child(buy_button)
	return panel


func _make_chip(stack: StackState) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.name = "Stack_%s" % stack.type.id
	chip.theme_type_variation = &"PanelRow"
	chip.custom_minimum_size = Vector2(ARMY_CHIP_WIDTH, 0)
	chip.tooltip_text = stack.type.display_name
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(row)
	row.add_child(_portrait(stack.type, ARMY_PORTRAIT_SIZE))
	var count := _label("Count", "× %d" % stack.count)
	row.add_child(count)
	return chip


func _portrait(definition: UnitTypeData, portrait_size: Vector2) -> TextureRect:
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.texture = Portraits.load_for(definition.portrait)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = portrait_size
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return portrait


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
