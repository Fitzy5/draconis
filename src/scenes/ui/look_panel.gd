class_name LookPanel
extends FloatingPanel
## The sliders of the filter over the 3D view, opened from the main menu and the pause menu. Not modal, so the world
## behind it is not dimmed and shows every change at once. It only shows WorldFilter's look and sends changes back.

@onready var on_box: CheckBox = %OnBox
@onready var presets: GridContainer = %Presets
@onready var frame_rate: Label = %FrameRate
@onready var sliders: Dictionary[StringName, HSlider] = {
	&"pixel_size": %PixelSizeSlider,
	&"smear": %SmearSlider,
	&"darkness": %DarknessSlider,
	&"muted": %MutedSlider,
	&"colors": %ColorsSlider,
}


func _ready() -> void:
	super._ready()
	for value in sliders:
		var ends := ScreenLook.VALUES[value]
		sliders[value].min_value = ends.x
		sliders[value].max_value = ends.y
		sliders[value].value_changed.connect(_on_slider_changed.bind(value))
	for preset in WorldFilter.presets:
		var button := Button.new()
		button.text = preset.display_name
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.pressed.connect(WorldFilter.use_preset.bind(preset))
		presets.add_child(button)
	on_box.toggled.connect(WorldFilter.set_enabled)
	opened.connect(refresh)
	WorldFilter.changed.connect(refresh)


## What the look costs on this computer.
func _process(_delta: float) -> void:
	if is_visible_in_tree():
		frame_rate.text = "Frames per second: %d" % roundi(Engine.get_frames_per_second())


## Shows the look as it is now, without saving it again. The preset with the same numbers is pressed in.
func refresh() -> void:
	on_box.set_pressed_no_signal(WorldFilter.enabled)
	for value in sliders:
		sliders[value].set_value_no_signal(WorldFilter.look.get(value))
		(sliders[value].get_parent().get_node("Value") as Label).text = str(roundi(sliders[value].value))
	for index in WorldFilter.presets.size():
		(presets.get_child(index) as Button).set_pressed_no_signal(
				WorldFilter.enabled and WorldFilter.look.has_same_values(WorldFilter.presets[index]))


func _on_slider_changed(number: float, value: StringName) -> void:
	WorldFilter.set_value(value, number)
