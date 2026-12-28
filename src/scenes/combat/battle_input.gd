class_name BattleInput
extends Node
## Mouse and key input for a battle (M11-T1). It only reads BattleState through its queries and sends
## CombatAction objects to apply_action(); rules stay in BattleState.
##
## Orders go to the active unit, except while BattleView plays it with BattleAI (the enemies in the game). In
## the preview battle (F6) whoever is at the mouse plays both sides. Every turn, a blue line shows where the active unit can go and red plates the enemies it can attack, while it has the actions for it. While the mouse
## is on an enemy it might attack, a line around the tiles in its range shows instead: green when that enemy is in range, red when not. Left click a
## tile inside the blue line to move (a big unit takes the reachable spot covering that tile that is centred closest to
## the click), left click a red enemy to attack it, Space waits, F defends (or ends the turn when no action is left), Enter ends the turn.
## While a card or ability is being aimed, the mouse names a unit (`picking`) or a tile (`picking_tile`, area
## cards) instead: left click picks it, right click cancels.
## While the field still plays the last order, a left click skips the rest of it.
## Alt + right click on any unit opens its stat sheet, at any time, also while aiming.

signal message(text: String) ## Short feedback line for the hint bar.
signal unit_pointed(unit_id: int) ## The unit under the mouse changed (NO_UNIT = none), picking or not.

signal unit_hovered(unit_id: int) ## While picking: the unit under the mouse, or BattleGridView.NO_UNIT.
signal unit_picked(unit_id: int)
signal pick_cancelled
signal tile_hovered(tile: Vector2i) ## While picking a tile: the one under the mouse, or BattleCards.NO_TILE.
signal tile_picked(tile: Vector2i)
## The mouse rests on an enemy the active unit could attack if it is in range (NO_UNIT when it leaves).
signal attack_aimed(unit_id: int, screen_position: Vector2)

const NO_SPOT := Vector2i(-1, -1)

var view: BattleView
var picking := false: ## A card or ability is waiting for its target unit.
	set(value):
		picking = value
		_picked_hover = BattleGridView.NO_UNIT
var picking_tile := false: ## An area card or ability is waiting for its centre.
	set(value):
		picking_tile = value
		_tile_hover = BattleCards.NO_TILE
var _tile_hover := BattleCards.NO_TILE
var _picked_hover := BattleGridView.NO_UNIT
var _hovered := NO_SPOT ## Hovered move destination (an anchor).
var _pointed := BattleGridView.NO_UNIT


func _unhandled_input(event: InputEvent) -> void:
	if view == null or view.state == null or view.auto_panel.visible:
		return
	if event is InputEventMouseMotion:
		var pointed := pointed_unit(event.position)
		if pointed != _pointed:
			_pointed = pointed
			unit_pointed.emit(pointed)
			refresh()
	if _is_sheet_click(event):
		var unit_id := pointed_unit(event.position)
		if unit_id != BattleGridView.NO_UNIT:
			view.open_stat_sheet(unit_id)
		get_viewport().set_input_as_handled()
		return
	if _is_left_click(event) and view.skip_animation():
		get_viewport().set_input_as_handled()
		return
	if (picking or picking_tile) and event is InputEventMouse:
		_pick_input(event)
		return
	if (picking or picking_tile) and event is InputEventKey and event.pressed \
			and event.physical_keycode in [KEY_SPACE, KEY_F, KEY_ENTER, KEY_KP_ENTER]:
		pick_cancelled.emit()
	if event is InputEventMouseMotion:
		var point: Variant = view.ground_point(event.position)
		if point != null:
			hover_point(point)
		attack_aimed.emit(aimed_enemy(), event.position)
	elif _is_left_click(event):
		if click_screen(event.position):
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE:
				end_turn_with(CombatAction.WAIT)
				get_viewport().set_input_as_handled()
			KEY_F:
				end_turn_with(CombatAction.DEFEND)
				get_viewport().set_input_as_handled()
			KEY_ENTER, KEY_KP_ENTER:
				end_turn_with(CombatAction.END_TURN)
				get_viewport().set_input_as_handled()


func _is_left_click(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT


func _is_sheet_click(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT and click.alt_pressed


## The unit at a screen position: its capsule, or the footprint under the mouse.
func pointed_unit(screen_position: Vector2) -> int:
	var unit_id := view.unit_at(screen_position)
	if unit_id != BattleGridView.NO_UNIT:
		return unit_id
	var point: Variant = view.ground_point(screen_position)
	if point == null:
		return BattleGridView.NO_UNIT
	var stack := view.state.get_stack_at(BattleGridView.world_to_tile(point))
	if stack == null or not view.grid_view.unit_nodes.has(stack.unit_id): # a new half that has not appeared yet
		return BattleGridView.NO_UNIT
	return stack.unit_id


func _pick_input(event: InputEventMouse) -> void:
	if event is InputEventMouseMotion and picking_tile:
		var tile := pointed_tile(event.position)
		if tile != _tile_hover:
			_tile_hover = tile
			tile_hovered.emit(tile)
	elif event is InputEventMouseMotion:
		var unit_id := pointed_unit(event.position)
		if unit_id != _picked_hover:
			_picked_hover = unit_id
			unit_hovered.emit(unit_id)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if picking_tile:
				var tile := pointed_tile(event.position)
				if tile != BattleCards.NO_TILE:
					tile_picked.emit(tile)
			else:
				var unit_id := pointed_unit(event.position)
				if unit_id != BattleGridView.NO_UNIT:
					unit_picked.emit(unit_id)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			pick_cancelled.emit()
			get_viewport().set_input_as_handled()


## The tile under a screen position, or BattleCards.NO_TILE off the grid.
func pointed_tile(screen_position: Vector2) -> Vector2i:
	var point: Variant = view.ground_point(screen_position)
	return BattleCards.NO_TILE if point == null else BattleGridView.world_to_tile(point)


## The living enemy under the mouse while the active unit can still attack this turn, in range or not; else NO_UNIT.
func aimed_enemy() -> int:
	var unit := ready_unit()
	var target: StackState = view.state.stacks.get(_pointed)
	if unit == null or target == null or target.is_dead() or target.side == unit.side \
			or view.state.check_use_left(CombatAction.ATTACK) != ActionResult.ERR_NONE:
		return BattleGridView.NO_UNIT
	return _pointed


## The unit that can take orders now: the active one, while nothing is being played and it is not the computer's.
## Otherwise null.
func ready_unit() -> StackState:
	if view.state == null or view.state.is_battle_over or view.is_busy() or view.is_ai_turn():
		return null
	return view.state.get_active_stack()


## A left click at a screen position: on an enemy's capsule it means that enemy, otherwise the ground under the mouse.
## The active unit and its friends may stand in front of a tile it can step to, and that tile is already marked there.
func click_screen(screen_position: Vector2) -> bool:
	var unit := ready_unit()
	if unit == null:
		return false
	var unit_id := view.unit_at(screen_position)
	if unit_id != BattleGridView.NO_UNIT and view.state.stacks[unit_id].side != unit.side:
		return click_unit(unit_id)
	var point: Variant = view.ground_point(screen_position)
	return point != null and click_point(point)


## A click on the ground: attacks the enemy standing there, or moves there.
func click_point(point: Vector3) -> bool:
	var unit := ready_unit()
	if unit == null:
		return false
	var other := view.state.get_stack_at(BattleGridView.world_to_tile(point))
	if other != null and other != unit:
		return click_unit(other.unit_id)
	var anchor := spot_for_point(point)
	if anchor == NO_SPOT:
		return false
	return _send(CombatAction.move(unit.unit_id, anchor))


## A click on a unit: attacks it when it is an enemy in reach.
func click_unit(unit_id: int) -> bool:
	var unit := ready_unit()
	if unit == null:
		return false
	var other: StackState = view.state.stacks.get(unit_id)
	if other == null or other.side == unit.side:
		return false
	var spent := UnitSheet.use_reason(view.state, CombatAction.ATTACK)
	if not spent.is_empty():
		message.emit("%s cannot attack: %s" % [unit.type.display_name, spent.to_lower()])
		return false
	if not view.state.get_attack_targets(unit.unit_id).has(unit_id):
		message.emit("%s is out of range" % other.type.display_name)
		Audio.play(&"error")
		return false
	return _send(CombatAction.attack(unit.unit_id, unit_id))


## WAIT or DEFEND for the active unit; DEFEND just ends the turn of one with no action left.
func end_turn_with(action_type: StringName) -> bool:
	var unit := ready_unit()
	if unit == null:
		return false
	match action_type:
		CombatAction.WAIT:
			if view.state.get_actions_left() == 0:
				message.emit("No action left to wait with: attack, or end the turn")
				return false
			return _send(CombatAction.wait(unit.unit_id))
		CombatAction.DEFEND:
			if view.state.get_actions_left() == 0:
				return _send(CombatAction.end_turn(unit.unit_id))
			return _send(CombatAction.defend(unit.unit_id))
		CombatAction.END_TURN:
			return _send(CombatAction.end_turn(unit.unit_id))
	push_error("BattleInput.end_turn_with: %s does not end a turn here" % action_type)
	return false


## The anchor the active unit would move to for a point on the ground, or NO_SPOT.
func spot_for_point(point: Vector3) -> Vector2i:
	var unit := ready_unit()
	if unit == null:
		return NO_SPOT
	return BattleGridView.anchor_for_point(point, _reachable_anchors(unit), unit.type.size)


func hover_point(point: Vector3) -> void:
	var spot := spot_for_point(point)
	if spot != _hovered:
		_hovered = spot
		refresh()


## Redraws the overlays and the hint for the current state.
func refresh() -> void:
	if view == null or view.state == null:
		return
	if picking or picking_tile:
		return # the card being aimed draws its own overlays
	var state := view.state
	var unit := ready_unit()
	if unit == null:
		view.grid_view.clear_highlights()
		return
	var covered: Dictionary[Vector2i, bool] = {}
	for tile in state.grid.footprint_tiles(unit.anchor, unit.type.size): # or the line would also go around the unit itself
		covered[tile] = true
	for anchor in _reachable_anchors(unit):
		for tile in state.grid.footprint_tiles(anchor, unit.type.size):
			covered[tile] = true
	var reachable: Array[Vector2i] = []
	reachable.assign(covered.keys())
	reachable.sort()
	var enemy_id := aimed_enemy()
	if enemy_id != BattleGridView.NO_UNIT:
		view.grid_view.show_attack_range(unit, state.stacks[enemy_id])
		return
	var targets: Array[StackState] = []
	for unit_id in state.get_attack_targets(unit.unit_id):
		targets.append(state.stacks[unit_id])
	var path: Array[Vector2i] = []
	if _hovered != NO_SPOT:
		path = state.get_move_path(unit.unit_id, _hovered)
	view.grid_view.show_highlights(unit, reachable, targets, path)


func _reachable_anchors(unit: StackState) -> Array[Vector2i]:
	var anchors: Array[Vector2i] = []
	anchors.assign(view.state.get_reachable_anchors(unit.unit_id).keys())
	anchors.sort()
	return anchors


func _send(action: CombatAction) -> bool:
	_hovered = NO_SPOT
	var result := view.state.apply_action(action)
	if not result.ok:
		message.emit("Cannot do that: %s" % result.error)
		Audio.play(&"error")
	refresh()
	return result.ok
