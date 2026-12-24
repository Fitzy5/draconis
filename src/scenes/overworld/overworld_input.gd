class_name OverworldInput
extends Node
## Mouse input for the overworld, as a two-click move to any point (M13-T2): the first click previews the
## path and its stamina cost (the line is green as far as today's stamina pays, red beyond); a second click
## on the same spot (or the same map object) walks there. A click elsewhere moves the preview there.
## Right click or Escape cancels (Escape with no preview is left for the pause menu).
## Clicks are ignored while the party is still walking into an enemy group or a dungeon entrance.
## It only asks OverworldState for paths and moves; rules stay in OverworldState.

signal preview_changed(preview: Dictionary) ## Empty dictionary when the preview is gone.
signal moved(result: ActionResult) ## After a second click tried to move the party.
signal message(text: String) ## Short feedback line for the HUD ("No path there", ...).

const CONFIRM_RADIUS := 0.4 ## A second click this close (world units) to the previewed point confirms it.

var view: OverworldView
## The current preview: OverworldState.preview_path_to's dictionary plus "reachable" (bool: today's stamina
## pays for the whole path). Empty when there is none.
var preview: Dictionary = {}


func _unhandled_input(event: InputEvent) -> void:
	if view == null or view.state == null:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var point := view.point_at_screen(event.position)
			if point != OverworldView.NO_POINT:
				click_point(point)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			clear_preview()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and not preview.is_empty():
		clear_preview()
		get_viewport().set_input_as_handled() # Esc with no preview opens the pause menu


## Handles a click on a ground point (world units): preview first, move on the second click.
func click_point(point: Vector2) -> void:
	if view.is_arriving():
		return
	var state := view.state
	# The party already stands on the base, the castle, a chest or a pedestal (a loaded save) and it is clicked:
	# visit, attack or take it, there is nowhere to walk.
	var clicked := state.object_near(point, state.nav.object_radius)
	if clicked != -1 and state.objects[clicked]["tile"] == state.get_party_tile():
		var reached: Signal
		match state.objects[clicked]["type"]:
			Ids.OBJECT_TOWN:
				reached = view.base_reached
			Ids.OBJECT_RED_CASTLE:
				reached = view.castle_reached
			Ids.OBJECT_GEAR_CHEST, Ids.OBJECT_CARD_PICKUP:
				reached = view.find_reached
		if not reached.is_null():
			clear_preview()
			message.emit("")
			reached.emit(clicked)
			return
	if not preview.is_empty() and _confirms(point):
		_move(preview["target"])
		return
	_show_preview(point, state)


## Clicks the middle of a tile, or the map object on it.
func click_tile(tile: Vector2i) -> void:
	var object_id := view.state.get_object_at(tile)
	click_point(view.state.get_object_pos(object_id) if object_id != -1 else OverworldState.tile_centre(tile))


func clear_preview() -> void:
	if preview.is_empty():
		return
	preview = {}
	preview_changed.emit(preview)


func _confirms(point: Vector2) -> bool:
	var object_id: int = preview["object_id"]
	if object_id != -1:
		return view.state.object_near(point, view.state.nav.object_radius) == object_id
	return point.distance_to(preview["target"]) <= CONFIRM_RADIUS


func _show_preview(point: Vector2, state: OverworldState) -> void:
	var result := state.preview_path_to(point)
	var path: PackedVector2Array = result["path"]
	if path.size() < 2:
		clear_preview()
		message.emit("The party is already there" if path.size() == 1 else "No path there")
		if path.size() != 1:
			Audio.play(&"error")
		return
	var cost: float = result["cost"]
	var affordable: PackedVector2Array = result["affordable"]
	result["reachable"] = affordable.size() >= 2 and affordable[-1].is_equal_approx(path[-1])
	preview = result
	preview_changed.emit(preview)
	var cost_text := OverworldHud.format_stamina(cost)
	if result["reachable"]:
		var battle := " Enemies are in the way: this starts a battle." if result["zone_object_id"] != -1 else ""
		message.emit("Cost %s. Click again to move.%s" % [cost_text, battle])
	elif affordable.size() < 2:
		Audio.play(&"out_of_stamina")
		message.emit("Cost %s, no stamina left. End the day to recover." % cost_text)
	else:
		message.emit("Cost %s, not all of it is affordable today. Click again to go as far as the green line." % cost_text)


func _move(target: Vector2) -> void:
	var result := view.state.move_party_to(target)
	clear_preview()
	moved.emit(result)
	if not result.ok:
		message.emit("Cannot move: %s" % result.error)
		Audio.play(&"out_of_stamina" if result.error == ActionResult.ERR_NOT_ENOUGH_STAMINA else &"error")
		return
	message.emit("") # the preview's "click again" line no longer applies
	view.play_events(result.events)
	for event in result.events:
		if event["type"] == OverworldState.EVENT_MOVE_STOPPED:
			message.emit("Out of stamina, stopped short of the target")
		elif event["type"] == OverworldState.EVENT_ENEMY_ZONE_ENTERED \
				or (event["type"] == OverworldState.EVENT_OBJECT_REACHED and event["object_type"] == Ids.OBJECT_ENEMY_GROUP):
			message.emit("Enemies! To battle...")
		elif event["type"] == OverworldState.EVENT_RESOURCE_COLLECTED:
			message.emit("Collected %d %s" % [event["amount"], event["resource"]])
