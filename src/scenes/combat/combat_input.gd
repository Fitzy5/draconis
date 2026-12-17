class_name CombatInput
extends Node
## Mouse and key input for the hero whose turn it is in combat. It only reads CombatState through its
## queries and sends CombatAction objects to apply_action(); rules stay in CombatState.
##
## On a hero's turn (while nothing is animating) the view shows: a yellow tile under the active hero,
## blue tiles it can move to and red tiles under the enemies it can attack from where it stands.
## Hovering a blue tile draws the path the move would walk.
## Left click on a blue tile: the hero walks there (one move per turn, animated).
## Left click on an attackable enemy (its capsule or its tile): the hero attacks it, a floating number
## shows the damage, and the turn ends.
## Space: Wait (end the turn). F: Defend. Every other click does nothing: an empty tile out of reach,
## an enemy out of range, a hero, a wall, a click during an enemy's turn or while a unit is walking,
## and anything once the battle is over.
## Card play and the HUD come in M4-T4.

signal acted(result: ActionResult) ## After an action was sent to the state (ok or not).
signal message(text: String) ## Short feedback line for the hint bar.

const NO_TILE := Vector2i(-1, -1)

var view: CombatView
var hovered_tile := NO_TILE


func _unhandled_input(event: InputEvent) -> void:
	if view == null or view.state == null:
		return
	if event is InputEventMouseMotion:
		hover_tile(view.pick_tile(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var tile := view.pick_tile(event.position)
		if tile != NO_TILE:
			click_tile(tile)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE:
				end_turn_with(CombatAction.WAIT)
				get_viewport().set_input_as_handled()
			KEY_F:
				end_turn_with(CombatAction.DEFEND)
				get_viewport().set_input_as_handled()


## The hero who can take orders now: the active unit when it is a hero, the battle is on and nothing is
## animating or being played by the computer. Otherwise null.
func active_hero() -> UnitState:
	var state := view.state
	if state == null or state.is_over() or view.is_busy():
		return null
	var unit := state.get_active_unit()
	if unit == null or not unit.is_hero():
		return null
	return unit


## Handles a left click on a tile. Returns true when it sent an action the state accepted.
func click_tile(tile: Vector2i) -> bool:
	var hero := active_hero()
	if hero == null:
		return false
	var state := view.state
	var other := state.get_unit_at(tile)
	if other != null and other.side != hero.side:
		if state.get_attack_targets(hero.unit_id).has(other.unit_id):
			return _send(CombatAction.attack(hero.unit_id, other.unit_id))
		message.emit("%s is out of range" % other.data.display_name)
		return false
	if state.get_reachable_tiles(hero.unit_id).has(tile):
		return _send(CombatAction.move(hero.unit_id, tile))
	return false


## Ends the active hero's turn with WAIT or DEFEND. Does nothing when no hero can take orders.
func end_turn_with(action_type: StringName) -> bool:
	var hero := active_hero()
	if hero == null:
		return false
	match action_type:
		CombatAction.WAIT:
			return _send(CombatAction.wait(hero.unit_id))
		CombatAction.DEFEND:
			return _send(CombatAction.defend(hero.unit_id))
	push_error("CombatInput.end_turn_with: %s does not end a turn here" % action_type)
	return false


## The mouse is over this tile (NO_TILE when over nothing): redraws the path preview if it changed.
func hover_tile(tile: Vector2i) -> void:
	if tile == hovered_tile:
		return
	hovered_tile = tile
	refresh()


## Redraws the overlays for the current state.
func refresh() -> void:
	if view == null or view.state == null:
		return
	var state := view.state
	var none: Array[Vector2i] = []
	var active := state.get_active_unit()
	if active == null or state.is_over():
		view.grid_view.clear_highlights()
		return
	var hero := active_hero()
	if hero == null:
		# An enemy's turn or a walk in progress: only mark who is acting.
		view.grid_view.show_highlights(active.grid_pos, none, none)
		if not active.is_hero():
			message.emit("%s's turn" % active.data.display_name)
		return
	var reachable: Array[Vector2i] = []
	reachable.assign(state.get_reachable_tiles(hero.unit_id).keys())
	reachable.sort()
	var targets: Array[Vector2i] = []
	for unit_id: int in state.get_attack_targets(hero.unit_id):
		targets.append(state.units[unit_id].grid_pos)
	var path: Array[Vector2i] = none
	if reachable.has(hovered_tile):
		path = state.get_move_path(hero.unit_id, hovered_tile)
	view.grid_view.show_highlights(hero.grid_pos, reachable, targets, path)
	if reachable.is_empty() and targets.is_empty():
		message.emit("%s: nothing in reach. Space waits, F defends." % hero.data.display_name)
	else:
		message.emit("%s's turn: click a blue tile to move, a red one to attack. Space waits, F defends."
			% hero.data.display_name)


func _send(action: CombatAction) -> bool:
	var result := view.state.apply_action(action)
	acted.emit(result)
	if not result.ok:
		message.emit("Cannot do that: %s" % result.error)
	refresh()
	return result.ok
