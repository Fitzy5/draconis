class_name TacticsScreen
extends FloatingPanel
## The tactics panel of the overworld: the formation the army takes at the start of every battle. On the left the ready-made
## formations and the player's own, on the right how the army stands in the chosen one, on the map or in a dungeon. In the
## player's own formations units are dragged to their places. Opened from the overworld HUD (Tactics button or F).
## The rules are ArmyTactics'; this only shows them.

const BUTTON_SIZE := Vector2(210, 34)
const ARENA_NAMES: Dictionary[StringName, String] = {Ids.ARENA_OVERWORLD: "On the map", Ids.ARENA_DUNGEON: "In a dungeon"}
const HAND_TEXT := "You place every unit yourself before each battle."
const OWN_TEXT := "Drag units to their places, and off the field to leave them out."
const COPY_TEXT := "To move units, pick one of your own formations: a new one starts as a copy of this one."

var game: GameState
var content: Content
var arena: StringName = Ids.ARENA_OVERWORLD ## Whose field is shown.
var deployment: Deployment ## The army in the chosen formation, as shown.

@onready var formation_list: VBoxContainer = %Formations
@onready var own_list: VBoxContainer = %OwnFormations
@onready var arena_buttons: HBoxContainer = %Arenas
@onready var formation_title: Label = %FormationTitle
@onready var description: Label = %Description
@onready var board: FormationBoard = %Board
@onready var reserve: Control = %Reserve
@onready var reserve_box: VBoxContainer = %ReserveUnits
@onready var note: Label = %Note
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
		own_list.add_child(_make_choice(own_id, "" if tactics.own.has(own_id) else "Starts as a copy of the chosen formation"))
	_clear(arena_buttons)
	for shown in Ids.ARENAS:
		arena_buttons.add_child(_make_button("Arena_%s" % shown, ARENA_NAMES[shown], shown == arena, show_arena.bind(shown)))
	var is_own := ArmyTactics.is_own(tactics.chosen)
	var by_hand := tactics.chosen == ArmyTactics.BY_HAND
	formation_title.text = ArmyTactics.get_formation_name(tactics.chosen, content)
	description.text = HAND_TEXT
	if is_own:
		description.text = OWN_TEXT
	elif not by_hand:
		description.text = (content.formations.get_by_id(tactics.chosen) as FormationData).description
	board.show_layout(deployment, is_own)
	note.text = "" if by_hand or is_own else COPY_TEXT
	forget_button.visible = is_own
	_refresh_reserve(is_own)


func _make_choice(formation_id: StringName, tip: String) -> Button:
	var text := ArmyTactics.get_formation_name(formation_id, content)
	if ArmyTactics.is_own(formation_id) and not game.tactics.own.has(formation_id):
		text = "New: %s" % text.to_lower()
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
		var row := PanelContainer.new()
		row.name = "Reserve_%s" % unit.type.id
		row.theme_type_variation = &"PanelRow"
		var detail := reason
		if reason.is_empty():
			detail = "Hero" if unit.type.kind == Ids.UNIT_KIND_CHAMPION else "× %d" % unit.count
		var face := UnitFace.create(unit.type, detail)
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(face)
		row.tooltip_text = face.tooltip_text
		var can_drag := can_edit and reason.is_empty()
		if can_drag:
			row.mouse_default_cursor_shape = Control.CURSOR_DRAG
		row.set_drag_forwarding(
			func(_at: Vector2) -> Variant:
				return FormationBoard.start_drag(row, unit.type.id, unit.type) if can_drag else null,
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
