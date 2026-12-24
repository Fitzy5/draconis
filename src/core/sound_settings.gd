class_name SoundSettings
extends RefCounted
## The player's volume settings (M21-T2), kept in a config file of their own, not in the save slots.
## A volume runs from 0 (silent) to 1 (the mix as it is); it scales the buses of the same entry in BUSES.

const PATH := "user://settings.cfg"
const SECTION := "sound"
const BUSES: Dictionary[StringName, Array] = {
	&"master": [&"Master"],
	&"music": [&"Music"],
	&"effects": [&"Effects", &"Interface"],
	&"background": [&"Background"],
}

var volumes: Dictionary[StringName, float] = {}
var muted := false


func _init() -> void:
	for id in BUSES:
		volumes[id] = 1.0


## A missing or broken file, or a value of the wrong kind, leaves the default.
func load_file(path: String = PATH) -> void:
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return
	for id in BUSES:
		var value: Variant = config.get_value(SECTION, id, volumes[id])
		if value is float or value is int:
			volumes[id] = clampf(value, 0.0, 1.0)
	var mute: Variant = config.get_value(SECTION, "muted", muted)
	if mute is bool:
		muted = mute


## Keeps whatever else is in the file.
func save_file(path: String = PATH) -> Error:
	var config := ConfigFile.new()
	if FileAccess.file_exists(path):
		config.load(path)
	for id in BUSES:
		config.set_value(SECTION, id, volumes[id])
	config.set_value(SECTION, "muted", muted)
	return config.save(path)
