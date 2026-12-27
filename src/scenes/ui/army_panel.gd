class_name ArmyPanel
extends FloatingPanel
## The army on the deployment screen (M11-T2): one card per stack, champion and ally, to be dragged onto the
## battlefield, with Fight, Auto and Clear. It only shows a Deployment and reports presses; DeploymentView does
## the dragging. It cannot be closed (the battle has to be fought) and does not dim the field behind it,
## because units are dragged onto it.

signal unit_pressed(unit: StackState, screen_position: Vector2) ## Left button down on a card.
signal clear_pressed
signal fight_pressed
signal auto_pressed
signal formation_picked(formation_id: StringName) ## ArmyTactics.BY_HAND for none.

const CARD_SIZE := Vector2(190, 56)
const PORTRAIT_SIZE := Vector2(32, 32)
const UNAVAILABLE_TINT := Color(1.0, 1.0, 1.0, 0.4)

var deployment: Deployment
var cards: Dictionary[StringName, PanelContainer] = {} ## Deploy id (the unit type, or an ally's faction) -> its card.
var _formations: Array[StringName] = [] ## What the arrows go through.
var _formation_index := 0

@onready var summary_label: Label = %Summary
@onready var formation_label: Label = %Formation
@onready var message_label: Label = %Message
@onready var card_grid: GridContainer = %Cards
@onready var clear_button: Button = %Clear
@onready var fight_button: Button = %Fight
@onready var auto_button: Button = %Auto


func _ready() -> void:
	super._ready()
	clear_button.pressed.connect(clear_pressed.emit)
	fight_button.pressed.connect(fight_pressed.emit)
	auto_button.pressed.connect(auto_pressed.emit)
	(%PreviousFormation as Button).pressed.connect(_step_formation.bind(-1))
	(%NextFormation as Button).pressed.connect(_step_formation.bind(1))


## Builds the cards for a layout's army and opens the panel.
func show_army(new_deployment: Deployment) -> void:
	deployment = new_deployment
	for card: Control in cards.values():
		card.free()
	cards.clear()
	for unit in deployment.get_units():
		var card := _make_card(unit)
		card_grid.add_child(card)
		cards[unit.get_deploy_id()] = card
	message_label.text = "Drag units onto the blue tiles. Right-click one to take it back."
	refresh()
	open_panel()


## Shows the chosen formation; the arrows beside it go through all there are.
func show_formation(tactics: ArmyTactics, content: Content) -> void:
	_formations = [ArmyTactics.BY_HAND]
	_formations.append_array(tactics.get_choices(content))
	_formation_index = _formations.find(tactics.chosen)
	formation_label.text = ArmyTactics.get_formation_name(tactics.chosen, content)


func _step_formation(step: int) -> void:
	formation_picked.emit(_formations[posmod(_formation_index + step, _formations.size())])


## Updates the cards, the count and the Fight button to the layout.
func refresh() -> void:
	summary_label.text = "Stacks %d / %d    Heroes %d / %d" % [deployment.get_deployed_stacks(),
		deployment.get_stack_places(), deployment.get_deployed_heroes(), deployment.get_hero_places()]
	if not deployment.allies.is_empty():
		summary_label.text += "    Allies %d / %d" % [deployment.get_deployed_allies(), deployment.allies.size()]
	for unit in deployment.get_units():
		var card := cards[unit.get_deploy_id()]
		var reason := deployment.unavailable_reason(unit)
		var deployed := deployment.is_deployed(unit)
		var status := card.find_child("Status", true, false) as Label
		if not reason.is_empty():
			status.text = reason
		elif deployed:
			status.text = "Deployed"
		elif unit.type.kind == Ids.UNIT_KIND_CHAMPION:
			status.text = BaseStats.raise(unit.type, deployment.commander).get_class_title()
		else:
			status.text = "× %d" % unit.count
		var unit_hp := BaseStats.make_unit(unit, deployment.commander, deployment.rules).get_total_hp()
		card.tooltip_text = UnitSheet.tooltip(unit.type,
			"%s\n%d HP" % [FactionAllies.unit_label(unit, deployment.rules), unit_hp])
		card.modulate = Color.WHITE if reason.is_empty() else UNAVAILABLE_TINT
		card.self_modulate = Palette.shared().menu_accent if deployed else Color.WHITE
	clear_button.disabled = deployment.get_deployed_count() == 0
	fight_button.disabled = not deployment.can_fight()
	auto_button.disabled = fight_button.disabled


func set_message(text: String) -> void:
	message_label.text = text


func _make_card(unit: StackState) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Card_%s" % unit.get_deploy_id()
	card.theme_type_variation = &"PanelRow"
	card.custom_minimum_size = CARD_SIZE
	card.mouse_default_cursor_shape = Control.CURSOR_DRAG
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.texture = Portraits.load_for(unit.type.portrait)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = PORTRAIT_SIZE
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(portrait)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var name_label := Label.new()
	name_label.name = "Name"
	# An ally goes by its faction, so it is not taken for the army's own stack; the portrait and tooltip show the unit.
	name_label.text = unit.type.display_name if unit.faction == &"" \
		else FactionAllies.get_faction_name(unit.faction, deployment.rules)
	lines.add_child(name_label)
	var status := Label.new()
	status.name = "Status"
	status.theme_type_variation = &"MutedLabel"
	lines.add_child(status)
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			unit_pressed.emit(unit, event.global_position))
	return card
