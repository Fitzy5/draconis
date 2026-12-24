class_name SoundPanel
extends FloatingPanel
## The volume settings (M21-T2), opened from the main menu and the pause menu: a slider per entry of
## SoundSettings.BUSES and a mute box. It only shows Audio's settings and sends changes back.

@onready var mute_box: CheckBox = %MuteBox
@onready var sliders: Dictionary[StringName, HSlider] = {
	&"master": %MasterSlider,
	&"music": %MusicSlider,
	&"effects": %EffectsSlider,
	&"background": %BackgroundSlider,
}


func _ready() -> void:
	super._ready()
	for id in sliders:
		sliders[id].value_changed.connect(_on_slider_changed.bind(id))
	mute_box.toggled.connect(Audio.set_muted)
	opened.connect(refresh)


## Shows the settings as they are now, without saving them again.
func refresh() -> void:
	for id in sliders:
		sliders[id].set_value_no_signal(Audio.settings.volumes[id] * 100.0)
		_show_percent(id)
	mute_box.set_pressed_no_signal(Audio.settings.muted)


func _on_slider_changed(value: float, id: StringName) -> void:
	Audio.set_volume(id, value / 100.0)
	_show_percent(id)


func _show_percent(id: StringName) -> void:
	var label := sliders[id].get_parent().get_node("Percent") as Label
	label.text = "%d%%" % roundi(sliders[id].value)
