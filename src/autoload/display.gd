extends Node
## Autoload "Display": puts the player's DisplaySettings on the game window. In a window the resolution is the size of the
## window. In fullscreen the picture always fills the screen: the 3D view is drawn at the chosen resolution and stretched,
## while menus and texts are drawn at the screen's own, so they stay sharp.
## The project starts in fullscreen, which also makes the Godot editor run the game in its own window instead of in its
## Game tab, where the window could not be changed.

signal changed

var settings := DisplaySettings.new()
var _on_map := false ## The scene is the map, a dungeon or the town: larger menus.


func _ready() -> void:
	settings.load_file()
	_apply()
	if DisplayServer.get_name() != "headless": # tests lay the menus out in the project's 1280x720
		get_window().size_changed.connect(_scale_menus)
		SceneRouter.scene_changed.connect(func(scene: Node) -> void:
			_on_map = scene is OverworldView or SceneRouter.is_first_person(scene)
			_scale_menus())
		_scale_menus()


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


## Menus have a size of their own instead of growing with the window (DisplaySettings.ui_scale). The project's stretch
## makes 1280x720 fill the window; the factor takes that back.
func _scale_menus() -> void:
	var window := get_window()
	var stretch := minf(float(window.size.x) / window.content_scale_size.x, float(window.size.y) / window.content_scale_size.y)
	if stretch <= 0.0: # minimized
		return
	var factor := DisplaySettings.ui_scale(window.size, _on_map) / stretch
	if not is_equal_approx(window.content_scale_factor, factor):
		window.content_scale_factor = factor


## The whole screen, or what the taskbar and the frame of the window leave of it.
func _space() -> Vector2i:
	var window := get_window()
	if settings.fullscreen:
		return DisplayServer.screen_get_size(window.current_screen)
	return DisplayServer.screen_get_usable_rect(window.current_screen).size \
			- (window.get_size_with_decorations() - window.size)
