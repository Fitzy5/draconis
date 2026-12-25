extends Node
## Autoload "WorldFilter": the dark, smeared, pixelated look over the 3D view of every scene (map, dungeon, battle), with
## numbers the player can change (LookPanel; L switches it on and off). Kept in `user://settings.cfg` between runs.
## It draws on a layer under every menu and HUD, so those stay sharp. Texts standing in the 3D world (Label3D: health,
## names, costs) are drawn by a second camera on top of the filter, so they stay readable too.
## Only a show: it changes no rule and no result.

signal changed

const PRESET_DIR := "res://data/visuals/screen_looks"
const DEFAULT_PRESET := &"wet_ink" ## The look of a new install. Change it here when camilo picks another.
const SETTINGS_PATH := "user://settings.cfg"
const SECTION := "look"
const SHADER := preload("res://src/scenes/common/world_filter.gdshader")
const UNDER_THE_HUD := -1 ## Canvas layer: over the 3D view, under the main menu (0) and the HUDs (1).
const TEXT_LAYER := 1 << 19 ## Visual layer of the 3D texts while they are drawn on top.
const WORLD_LAYER := 1

var presets: Array[ScreenLook] = []
var look := ScreenLook.new() ## The numbers in use. Change them with set_value or use_preset.
var enabled := true ## On in a new install; a player who switched it off keeps it off.

var _filter := ColorRect.new()
var _texts := SubViewport.new()
var _text_camera := Camera3D.new()
var _layer := CanvasLayer.new()
var _labels: Array[Label3D] = []
var _camera: Camera3D ## The scene's camera that currently leaves the texts out.
var _save_timer := Timer.new() ## A slider being dragged saves once, not at every step.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000 # after the cameras have moved
	for file in ResourceLoader.list_directory(PRESET_DIR):
		var preset := load(PRESET_DIR.path_join(file)) as ScreenLook
		if preset != null:
			presets.append(preset)
	presets.sort_custom(func(a: ScreenLook, b: ScreenLook) -> bool: return a.order < b.order)
	for preset in presets:
		if preset.id == DEFAULT_PRESET:
			look.copy_values(preset)
	_build()
	_load_settings()
	get_tree().node_added.connect(_on_node_added)
	_apply()


func set_enabled(on: bool) -> void:
	enabled = on
	_keep()


## `value` is a key of ScreenLook.VALUES. Moving a slider switches the filter on, so that it always does something.
func set_value(value: StringName, number: float) -> void:
	look.set(value, number)
	set_enabled(true)


func use_preset(preset: ScreenLook) -> void:
	look.copy_values(preset)
	set_enabled(true)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_L:
		set_enabled(not enabled)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d() if enabled else null
	if camera != _camera:
		if is_instance_valid(_camera):
			_camera.cull_mask |= TEXT_LAYER
		_camera = camera
		if _camera != null:
			_camera.cull_mask &= ~TEXT_LAYER
	_layer.visible = _camera != null
	_texts.render_target_update_mode = \
			SubViewport.UPDATE_ALWAYS if _camera != null else SubViewport.UPDATE_DISABLED
	if _camera == null:
		return
	_texts.size = Vector2i(get_viewport().get_visible_rect().size)
	_text_camera.global_transform = _camera.global_transform
	_text_camera.fov = _camera.fov
	_text_camera.near = _camera.near
	_text_camera.far = _camera.far
	for label in _labels:
		label.layers = TEXT_LAYER if _is_in_sight(label) else WORLD_LAYER


## The text camera sees no walls. A text that a wall may hide stays in the world while one is in the way.
func _is_in_sight(label: Label3D) -> bool:
	if label.no_depth_test or not label.is_visible_in_tree():
		return true
	var ray := PhysicsRayQueryParameters3D.create(_camera.global_position, label.global_position)
	return _camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _on_node_added(node: Node) -> void:
	if node is Label3D:
		_labels.append(node)
		node.tree_exiting.connect(_labels.erase.bind(node), CONNECT_ONE_SHOT)


func _build() -> void:
	_layer.layer = UNDER_THE_HUD
	add_child(_layer)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	_filter.material = material
	_filter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_filter)

	_texts.transparent_bg = true
	_texts.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_texts)
	_text_camera.cull_mask = TEXT_LAYER
	var environment := Environment.new() # its own, or it would draw the scene's sky and fog
	environment.background_mode = Environment.BG_CLEAR_COLOR
	_text_camera.environment = environment
	_texts.add_child(_text_camera)
	_text_camera.make_current()
	var texts_shown := TextureRect.new()
	texts_shown.texture = _texts.get_texture()
	texts_shown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texts_shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(texts_shown)

	_save_timer.one_shot = true
	_save_timer.wait_time = 0.4
	_save_timer.timeout.connect(_save_settings)
	add_child(_save_timer)


func _apply() -> void:
	for value in ScreenLook.VALUES:
		(_filter.material as ShaderMaterial).set_shader_parameter(value, look.get(value))


func _keep() -> void:
	_apply()
	_save_timer.start()
	changed.emit()


func _exit_tree() -> void:
	if not _save_timer.is_stopped():
		_save_settings()


## A missing file, or a value of the wrong kind, leaves the look of a new install.
func _load_settings() -> void:
	var config := ConfigFile.new()
	if not FileAccess.file_exists(SETTINGS_PATH) or config.load(SETTINGS_PATH) != OK:
		return
	enabled = config.get_value(SECTION, "enabled", true) == true
	for value in ScreenLook.VALUES:
		var number: Variant = config.get_value(SECTION, value, look.get(value))
		if number is float or number is int:
			look.set(value, clampf(number, ScreenLook.VALUES[value].x, ScreenLook.VALUES[value].y))


## Keeps whatever else is in the file (the volumes).
func _save_settings() -> void:
	var config := ConfigFile.new()
	if FileAccess.file_exists(SETTINGS_PATH):
		config.load(SETTINGS_PATH)
	config.set_value(SECTION, "enabled", enabled)
	for value in ScreenLook.VALUES:
		config.set_value(SECTION, value, look.get(value))
	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_warning("WorldFilter: could not save %s (%s)" % [SETTINGS_PATH, error_string(error)])
