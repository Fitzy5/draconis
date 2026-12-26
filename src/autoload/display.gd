extends Node
## Autoload "Display": puts the player's DisplaySettings on the game window. In a window the resolution is the size of the
## window. In fullscreen the picture always fills the screen: the 3D view is drawn at the chosen resolution and stretched,
## while menus and texts are drawn at the screen's own, so they stay sharp.
## The project starts in fullscreen, which also makes the Godot editor run the game in its own window instead of in its
## Game tab, where the window could not be changed.

signal changed

var settings := DisplaySettings.new()


func _ready() -> void:
	settings.load_file()
	_apply()


func set_fullscreen(on: bool) -> void:
	settings.fullscreen = on
	_keep()


func set_height(height: int) -> void:
	settings.height = height
	_keep()


func choices() -> Array[Vector2i]:
	return settings.choices(_space())


func resolution() -> Vector2i:
	return settings.resolution(_space())


func _keep() -> void:
	_apply()
	var error := settings.save_file()
	if error != OK:
		push_warning("Display: could not save the settings (%s)" % error_string(error))
	changed.emit()


func _apply() -> void:
	if DisplayServer.get_name() == "headless": # there is no window to change
		return
	var window := get_window()
	if settings.fullscreen:
		window.mode = Window.MODE_FULLSCREEN
		window.scaling_3d_scale = float(resolution().y) / _space().y
		return
	window.mode = Window.MODE_WINDOWED # first: the room for a window depends on its frame
	window.scaling_3d_scale = 1.0
	window.size = resolution()
	var room := DisplayServer.screen_get_usable_rect(window.current_screen)
	var frame := window.get_size_with_decorations()
	var corner := window.position - window.get_position_with_decorations()
	window.position = room.position + ((room.size - frame) / 2).max(Vector2i.ZERO) + corner


## The whole screen, or what the taskbar and the frame of the window leave of it.
func _space() -> Vector2i:
	var window := get_window()
	if settings.fullscreen:
		return DisplayServer.screen_get_size(window.current_screen)
	return DisplayServer.screen_get_usable_rect(window.current_screen).size \
			- (window.get_size_with_decorations() - window.size)
