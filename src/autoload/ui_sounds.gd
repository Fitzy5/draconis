extends Node
## Autoload "UiSounds" (M21-T6): the one place that gives every button and slider its sounds, so no screen has to.
## A button clicks and, under the mouse, hovers; a click on a greyed one is a refused action and sounds like one.
## Some buttons have their own sound (CLICKS, by node name). A button made in code can set the metadata CLICK_META or
## HOVER_META to another id, or to &"" for none. Panels sound their own opening and closing (FloatingPanel).

const CLICK_META := &"click_sound"
const HOVER_META := &"hover_sound"
const _HOOKED_META := &"has_ui_sounds"

## Node name -> click id; &"" where what the click does has a sound of its own.
const CLICKS: Dictionary[StringName, StringName] = {
	&"BackButton": &"back", &"Cancel": &"back", &"WalkOnButton": &"back",
	&"Fight": &"confirm", &"Ok": &"confirm", &"StepInButton": &"confirm", &"NewGameButton": &"confirm",
	&"ContinueButton": &"confirm",
	&"CloseButton": &"", &"EndDayButton": &"", &"Buy": &"", &"Equip": &"", &"Remove": &"",
	&"Give": &"", &"Take": &"",
}


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if not (node is BaseButton or node is Slider) or node.has_meta(_HOOKED_META):
		return
	node.set_meta(_HOOKED_META, true)
	if node is Slider:
		(node as Slider).value_changed.connect(func(_value: float) -> void:
			if (node as Slider).is_visible_in_tree():
				Audio.play(&"slider_tick"))
		return
	var button := node as BaseButton
	button.mouse_entered.connect(_on_hover.bind(button))
	button.pressed.connect(_on_pressed.bind(button))
	button.gui_input.connect(_on_input.bind(button))


func _on_hover(button: BaseButton) -> void:
	if not button.disabled:
		_play(button.get_meta(HOVER_META, &"hover"))


func _on_pressed(button: BaseButton) -> void:
	var usual: StringName = &"toggle" if button.toggle_mode else &"click"
	_play(button.get_meta(CLICK_META, CLICKS.get(StringName(button.name), usual)))


## A greyed button sends no `pressed`, so the click itself is heard here.
func _on_input(event: InputEvent, button: BaseButton) -> void:
	var click := event as InputEventMouseButton
	if button.disabled and click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		Audio.play(&"error")


func _play(id: StringName) -> void:
	if id != &"":
		Audio.play(id)
