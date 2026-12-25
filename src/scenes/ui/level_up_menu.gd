extends MenuOverlay
## Autoload "LevelUpMenu" (M12-T2): the level-up choice over whatever scene the battle returns to (overworld or
## dungeon), and after loading a save with a choice still pending. GameManager opens and drops it, and is told when the
## last choice is made, because a story moment may come next.

@onready var screen: LevelUpScreen = %LevelUpScreen


func _ready() -> void:
	super()
	screen.closed.connect(_on_chosen)


## Shows the game's oldest pending offer; nothing happens when there is none.
func open(game: GameState, content: Content) -> void:
	if game.commander.get_offer().is_empty():
		return
	_raise()
	screen.open(game, content)


## Takes the screen down without a choice (the game was dropped or replaced); the offer stays in that game.
func dismiss() -> void:
	if is_open():
		screen.hide()
		_lower()


func _on_chosen() -> void:
	_lower()
	GameManager.show_next_panel()
