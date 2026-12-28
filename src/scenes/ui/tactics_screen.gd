class_name TacticsScreen
extends FloatingPanel
## The tactics panel of the overworld: the formation the army takes at the start of every battle. On the left the ready-made
## formations and the player's own (their tooltips say what they do), on the right how the army stands in the chosen one, on the map or in a dungeon. In the
## player's own formations units are dragged to their places. Opened from the overworld HUD (Tactics button or F).
## The rules are ArmyTactics'; this only shows them.

const BUTTON_SIZE := Vector2(140, 24)
const ARENA_WIDTH := 36.0
const ARENA_NAMES: Dictionary[StringName, String] = {Ids.ARENA_OVERWORLD: "On the map", Ids.ARENA_DUNGEON: "In a dungeon"}
const HAND_TEXT := "You place every unit yourself before each battle."
const OWN_TEXT := "Drag units to their places, and off the field to leave them out."
const ARENA_ICONS: Dictionary[StringName, String] = {Ids.ARENA_OVERWORLD: Glyph.MAP, Ids.ARENA_DUNGEON: Glyph.DUNGEON}

var game: GameState
var content: Content
var arena: StringName = Ids.ARENA_OVERWORLD ## Whose field is shown.
var deployment: Deployment ## The army in the chosen formation, as shown.

@onready var formation_list: VBoxContainer = %Formations
@onready var own_list: VBoxContainer = %OwnFormations
@onready var arena_buttons: HBoxContainer = %Arenas
@onready var board: FormationBoard = %Board
@onready var reserve: Control = %Reserve
@onready var reserve_box: HFlowContainer = %ReserveUnits
@onready var forget_button: Button = %Forget


func _ready() -> void:
	super()
	board.unit_dropped.connect(move_unit)
	forget_button.pressed.connect(forget)
	for target: Control in [reserve, reserve_box]:
		target.set_drag_forwarding(Callable(), _can_drop_in_reserve, _drop_in_reserve)


func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	refresh()
	open_panel()


## Rebuilds everything from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	var plan := Deployment.create_plan(arena, game.army, game.commander, content.rules)
	if plan == null:
		return
	deployment = plan
	var tactics := game.tactics
	tactics.apply(deployment, content)
	_clear(formation_list)
	formation_list.add_child(_make_choice(ArmyTactics.BY_HAND, HAND_TEXT))
	for formation in content.get_formations():
		formation_list.add_child(_make_choice(formation.id, formation.description))
	_clear(own_list)
	for own_id in ArmyTactics.OWN_IDS:
		own_list.add_child(_make_choice(own_id, OWN_TEXT if tactics.own.has(own_id) else "Starts as a copy of the chosen formation"))
	_clear(arena_buttons)
	for shown in Ids.ARENAS:
		var button := _make_button("Arena_%s" % shown, ARENA_ICONS[shown], shown == arena, show_arena.bind(shown))
		button.tooltip_text = ARENA_NAMES[shown]
		button.custom_minimum_size.x = ARENA_WIDTH
		arena_buttons.add_child(button)
	var is_own := ArmyTactics.is_own(tactics.chosen)
	board.show_layout(deployment, is_own)
	forget_button.visible = is_own
	_refresh_reserve(is_own)


func _make_choice(formation_id: StringName, tip: String) -> Button:
	var text := ArmyTactics.get_formation_name(formation_id, content)
	if ArmyTactics.is_own(formation_id) and not game.tactics.own.has(formation_id):
		text = "+ " + text
	var button := _make_button("Formation_%s" % (formation_id if formation_id != ArmyTactics.BY_HAND else &"by_hand"), text,
		game.tactics.chosen == formation_id, choose.bind(formation_id))
	button.custom_minimum_size = BUTTON_SIZE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.tooltip_text = tip
	return button


static func _make_button(node_name: String, text: String, is_chosen: bool, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	if is_chosen:
		button.theme_type_variation = &"ChosenButton"
	button.pressed.connect(action)
	return button


## The units of the army that do not fight in this formation.
func _refresh_reserve(can_edit: bool) -> void:
	_clear(reserve_box)
	for unit in deployment.get_units():
		if deployment.is_deployed(unit):
			continue
		var reason := deployment.unavailable_reason(unit)
		var row := UnitFace.chip(unit, deployment.rules, deployment.commander)
		row.name = "Reserve_%s" % unit.get_deploy_id()
		if not reason.is_empty():
			row.tooltip_text += "\n" + reason
			row.modulate = UnitFace.GONE_TINT
		var can_drag := can_edit and reason.is_empty()
		if can_drag:
			row.mouse_default_cursor_shape = Control.CURSOR_DRAG
		row.set_drag_forwarding(
			func(_at: Vector2) -> Variant:
				return FormationBoard.start_drag(row, unit.get_deploy_id(), unit.type) if can_drag else null,
			_can_drop_in_reserve, _drop_in_reserve)
		reserve_box.add_child(row)


## Chooses a formation for the next battles. An own one that does not exist yet starts as a copy of the chosen one.
func choose(formation_id: StringName) -> void:
	if ArmyTactics.is_own(formation_id):
		game.tactics.start_own(formation_id, game.army, game.commander, content)
	game.tactics.choose(formation_id, content)
	Audio.play(&"card_play")
	refresh()


func show_arena(new_arena: StringName) -> void:
	arena = new_arena
	refresh()


## Puts a unit, or the commander, on a place of the player's own formation.
func move_unit(key: StringName, anchor: Vector2i) -> void:
	var problem := deployment.move_commander(anchor) if key == ArmyTactics.COMMANDER \
		else deployment.place(game.army.find_unit(key), anchor)
	if problem.is_empty():
		_store()


func forget() -> void:
	game.tactics.forget_own(game.tactics.chosen)
	Audio.play(&"back")
	refresh()


func _can_drop_in_reserve(_at: Vector2, data: Variant) -> bool:
	return board.editable and FormationBoard.is_unit(data) and data[FormationBoard.UNIT_KEY] != ArmyTactics.COMMANDER


func _drop_in_reserve(_at: Vector2, data: Variant) -> void:
	if deployment.remove(game.army.find_unit(data[FormationBoard.UNIT_KEY])):
		_store()


func _store() -> void:
	game.tactics.store_own(game.tactics.chosen, deployment)
	Audio.play(&"unit_place")
	refresh()


func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
