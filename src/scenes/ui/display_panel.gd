class_name DisplayPanel
extends FloatingPanel
## Fullscreen or window, and the resolution; opened from the main menu and the pause menu. It only shows Display's
## settings and sends changes back.

@onready var fullscreen_box: CheckBox = %FullscreenBox
@onready var resolutions: GridContainer = %Resolutions


func _ready() -> void:
	super._ready()
	fullscreen_box.toggled.connect(Display.set_fullscreen)
	Display.changed.connect(refresh)
	opened.connect(refresh)


## Shows the settings as they are now, without saving them again.
func refresh() -> void:
	if not visible:
		return
	fullscreen_box.set_pressed_no_signal(Display.settings.fullscreen)
	var had_focus := false
	for old: Button in resolutions.get_children():
		had_focus = had_focus or old.has_focus()
		resolutions.remove_child(old)
		old.queue_free()
	var group := ButtonGroup.new()
	var current := Display.resolution()
	for size_choice in Display.choices():
		var button := Button.new()
		button.text = "%d x %d" % [size_choice.x, size_choice.y]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = size_choice == current
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 36.0
		button.pressed.connect(Display.set_height.bind(size_choice.y))
		resolutions.add_child(button)
		if had_focus and size_choice == current:
			button.grab_focus()
	reset_size()
