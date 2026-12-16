extends Control
## Main menu placeholder. "New Game" does nothing yet (wired up in M8-T1).

@onready var new_game_button: Button = $CenterContainer/VBox/NewGameButton


func _ready() -> void:
	new_game_button.pressed.connect(_on_new_game_pressed)


func _on_new_game_pressed() -> void:
	pass # Intentionally empty until M8-T1; see ROADMAP.md.
