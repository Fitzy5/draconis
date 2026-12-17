extends Control
## Game over screen (party wiped). Load Last Save stays disabled until saves exist (M7); Main Menu ends the
## game. M8-T1 finishes this screen.

@onready var load_button: Button = %LoadButton
@onready var menu_button: Button = %MenuButton


func _ready() -> void:
	load_button.disabled = true
	load_button.tooltip_text = "Saving and loading arrive in M7"
	menu_button.pressed.connect(GameManager.quit_to_main_menu)
