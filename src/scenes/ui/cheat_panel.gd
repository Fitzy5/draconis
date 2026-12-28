class_name CheatPanel
extends FloatingPanel
## The box for typing a cheat code on the map (F1). Enter hands the text to Cheats; an unknown code stays in the box.

## A code changed the game; `text` says what it did.
signal cheated(text: String)

@onready var code_edit: LineEdit = %Code


func _ready() -> void:
	super()
	code_edit.text_submitted.connect(submit)
	code_edit.gui_input.connect(_on_code_input)


func open() -> void:
	code_edit.clear()
	open_panel()
	code_edit.grab_focus()
	code_edit.edit()


func submit(code: String) -> void:
	var text := Cheats.run(code, GameManager.game, GameManager.get_content())
	if text == "":
		Audio.play(&"error")
		code_edit.select_all()
		code_edit.edit.call_deferred() # Enter has ended the typing
		return
	close()
	cheated.emit(text)


## Esc and F1 close the box at once, also while typing.
func _on_code_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode in [KEY_ESCAPE, KEY_F1]:
		code_edit.accept_event()
		close()
