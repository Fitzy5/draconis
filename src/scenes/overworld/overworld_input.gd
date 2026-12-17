class_name OverworldInput
extends Node
## Mouse input for the overworld, as a two-click move: the first click on a tile previews the path and
## its stamina cost (green steps are paid for today, red ones are not); a second click on the same tile
## moves the party. A click on another tile moves the preview there. Right click or Escape cancels
## (Escape with no preview is left for the pause menu).
## It only asks OverworldState for paths and moves; rules stay in OverworldState.

signal preview_changed(preview: Dictionary) ## Empty dictionary when the preview is gone.
signal moved(result: ActionResult) ## After a second click tried to move the party.
signal message(text: String) ## Short feedback line for the HUD ("No path there", ...).

var view: OverworldView
## The current preview: {"tile": Vector2i, "path": Array[Vector2i], "cost": int, "affordable_steps": int,
## "reachable": bool (the whole path is paid for by today's stamina)}. Empty when there is none.
var preview: Dictionary = {}


func _unhandled_input(event: InputEvent) -> void:
	if view == null or view.state == null:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var tile := view.tile_at_screen(event.position)
			if tile != OverworldView.NO_TILE:
				click_tile(tile)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			clear_preview()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and not preview.is_empty():
		clear_preview()
		get_viewport().set_input_as_handled() # Esc with no preview opens the pause menu


## Handles a click on a tile: preview first, move on the second click on the same tile.
func click_tile(tile: Vector2i) -> void:
	var state := view.state
	if tile == state.party_tile:
		clear_preview()
		message.emit("The party is already there")
		return
	if not preview.is_empty() and preview["tile"] == tile:
		_move(tile)
		return
	_show_preview(tile)


func clear_preview() -> void:
	if preview.is_empty():
		return
	preview = {}
	preview_changed.emit(preview)


func _show_preview(tile: Vector2i) -> void:
	var result := view.state.preview_path(tile)
	var path: Array[Vector2i] = result["path"]
	if path.is_empty():
		clear_preview()
		message.emit("No path to that tile")
		return
	var cost: int = result["cost"]
	var affordable: int = result["affordable_steps"]
	preview = {"tile": tile, "path": path, "cost": cost, "affordable_steps": affordable,
		"reachable": cost <= view.state.stamina}
	preview_changed.emit(preview)
	if preview["reachable"]:
		message.emit("Cost %d. Click again to move." % cost)
	elif affordable == 0:
		message.emit("Cost %d, not enough stamina for the first step. End the day to recover." % cost)
	else:
		message.emit("Cost %d, only %d steps are affordable today. Click again to move that far." % [cost, affordable])


func _move(tile: Vector2i) -> void:
	var result := view.state.move_party(tile)
	clear_preview()
	moved.emit(result)
	if not result.ok:
		message.emit("Cannot move: %s" % result.error)
		return
	view.play_events(result.events)
	for event in result.events:
		if event["type"] == OverworldState.EVENT_MOVE_CUT:
			message.emit("Out of stamina, stopped short of the target")
		elif event["type"] == OverworldState.EVENT_OBJECT_REACHED and event["object_type"] == Ids.OBJECT_ENEMY_GROUP:
			message.emit("Enemies! To battle...")
		elif event["type"] == OverworldState.EVENT_RESOURCE_COLLECTED:
			message.emit("Collected %d %s" % [event["amount"], event["resource"]])
