extends CanvasLayer
## Autoload "LevelUpMenu" (M12-T2): the level-up choice over whatever scene the battle returns to (overworld or
## dungeon), and after loading a save with a choice still pending. GameManager opens and drops it. The tree is
## paused while it is up, so nothing walks or takes keys behind it, and the pause menu stays shut until the
## choice is made. Tests set `pause_tree` off.

var pause_tree := true ## Pause the scene tree while open (tests turn it off).

@onready var screen: LevelUpScreen = %LevelUpScreen


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	screen.closed.connect(_leave)


func is_open() -> bool:
	return visible


## Shows the game's oldest pending offer; nothing happens when there is none.
func open(game: GameState, content: Content) -> void:
	if game.commander.get_offer().is_empty():
		return
	show()
	if pause_tree:
		get_tree().paused = true
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	screen.open(game, content)


## Takes the screen down without a choice (the game was dropped or replaced); the offer stays in that game.
func dismiss() -> void:
	if is_open():
		screen.close()


func _leave() -> void:
	hide()
	if pause_tree:
		get_tree().paused = false
	if SceneRouter.capture_mouse and SceneRouter.current is DungeonView:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED # back to mouse look
