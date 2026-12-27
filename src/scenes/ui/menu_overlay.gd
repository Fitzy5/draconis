class_name MenuOverlay
extends CanvasLayer
## A layer of modal panels over whatever scene is on screen (LevelUpMenu, StoryMenu). While it is up the tree is paused,
## so nothing walks or takes keys behind it, the mouse is free and the pause menu stays shut (PauseMenu.can_open).

var pause_tree := true ## Pause the scene tree while open (tests may turn it off).


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()


func is_open() -> bool:
	return visible


func _raise() -> void:
	show()
	if pause_tree:
		get_tree().paused = true
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _lower() -> void:
	hide()
	if pause_tree:
		get_tree().paused = false
	if SceneRouter.capture_mouse and is_instance_valid(SceneRouter.current) and SceneRouter.is_first_person(SceneRouter.current):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED # back to mouse look
