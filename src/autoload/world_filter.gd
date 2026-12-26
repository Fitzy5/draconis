extends Node
## Autoload "WorldFilter": the dark, muted look in fine pixels over the 3D view of every scene (map, dungeon, battle), with
## numbers the player can change (LookPanel; L switches it on and off). Kept in `user://settings.cfg` between runs.
## It draws on a layer under every menu and HUD, so those stay sharp. Texts standing in the 3D world (Label3D: health,
## names, costs) are drawn by a second camera on top of the filter, so they stay readable too.
## The same way it draws the marks on the ground given to draw_over() (grid, reach, targets, path) and an outline around
## every unit given to outline_unit(), in the color of its side (field_marks.gdshader). Units cover the marks.
## Only a show: it changes no rule and no result.

signal changed

const PRESET_DIR := "res://data/visuals/screen_looks"
const DEFAULT_PRESET := &"fine_pixels" ## The look of a new install. Change it here for another.
const SETTINGS_PATH := "user://settings.cfg"
const SECTION := "look"
const LOOK_VERSION := 2 ## Raised when the game gets a new look of its own: every player then starts from it once.
const SHADER := preload("res://src/scenes/common/world_filter.gdshader")
const MARKS_SHADER := preload("res://src/scenes/common/field_marks.gdshader")
const MAP_SOFTENING := "res://data/visuals/map_softening.tres"
const SOFT_CAMERA := &"soft_filter" ## Group of the cameras that see the look softened: the one of the map.
const UNDER_THE_HUD := -1 ## Canvas layer: over the 3D view, under the main menu (0) and the HUDs (1).
const TEXT_LAYER := 1 << 19 ## Visual layer of the 3D texts while they are drawn on top.
const MARKS_LAYER := 1 << 18 ## Visual layer of the marks on the ground.
const SILHOUETTE_LAYER := 1 << 17 ## Visual layer of the flat copies of the units that the outlines are made from.
const OVER_LAYERS := TEXT_LAYER | MARKS_LAYER | SILHOUETTE_LAYER ## What the scene's camera leaves out.
const WORLD_LAYER := 1
const ONLY_WITH_FILTER := &"only_with_filter" ## Group of the nodes that are hidden while the filter is off.
const ON_THE_GROUND := &"over_filter" ## Group of the marks given to draw_over().
const WALLS_MASK := 1 ## Collision layer of what can hide a figure.
const CHEST_HEIGHT := 1.0 ## Where a figure is looked at to know whether a wall hides it.
const THING_GREEN := 77 ## Green of the silhouette of a thing (lever, chest): smeared like the rest of the scene.
const UNIT_NUMBERS := 60 ## Units told apart on one screen; then the numbers start over.

var presets: Array[ScreenLook] = []
var look := ScreenLook.new() ## The numbers in use. Change them with set_value or use_preset.
var softening: FilterSoftening ## What is left on the map of a look without a softening of its own.
var enabled := true ## On in a new install; a player who switched it off keeps it off.

var _filter := ColorRect.new()
var _marks := ColorRect.new()
var _overlays: Array[SubViewport] = [] ## Silhouettes, marks and texts: each has one camera, a copy of the scene's.
var _marks_view: SubViewport ## The one of _overlays with the marks: at rest while there are none, as on most of the map.
var _texts_view: SubViewport ## The one of _overlays with the texts.
var _marks_seen := true ## There were marks in the last frame, so its picture has something in it.
var _last_number := 0
var _layer := CanvasLayer.new()
var _labels: Array[Label3D] = []
var _behind_walls: Array[Node3D] = [] ## Outlined models that a wall may hide.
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
	softening = load(MAP_SOFTENING)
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


## Draws a mesh lying on the ground over the filter, and under the units.
func draw_over(mesh: MeshInstance3D) -> void:
	mesh.layers = MARKS_LAYER
	mesh.add_to_group(ON_THE_GROUND)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A mark that would be in the way in the clear picture: hidden while the filter is off.
func show_only_with_filter(node: Node3D) -> void:
	node.add_to_group(ONLY_WITH_FILTER)
	node.visible = _camera != null


## Gives a unit's model an outline over the filter. Call it when the model is complete and in the tree. The result is
## for set_active(). A character is also smeared less than the scene (ScreenLook.character_smear); a thing is not.
func outline_unit(model: Node3D, is_enemy: bool, is_character := true) -> StandardMaterial3D:
	_last_number = _last_number % UNIT_NUMBERS + 1
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color8(_last_number * 4, 255 if is_enemy else (0 if is_character else THING_GREEN), 0)
	for source: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var copy := MeshInstance3D.new()
		copy.name = "Silhouette"
		copy.mesh = source.mesh
		copy.material_override = material
		copy.layers = SILHOUETTE_LAYER
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		source.add_child(copy)
		var skeleton := source.get_node_or_null(source.skeleton) as Skeleton3D
		if source.skin != null and skeleton != null:
			copy.skin = source.skin
			copy.skeleton = copy.get_path_to(skeleton)
		show_only_with_filter(copy)
	return material


## For a model in a place with walls: its outline is hidden while a wall is in the way.
func hide_outline_behind_walls(model: Node3D) -> void:
	_behind_walls.append(model)
	model.tree_exiting.connect(_behind_walls.erase.bind(model), CONNECT_ONE_SHOT)


## The unit whose turn it is has a second, pale outline around the first.
func set_active(outline: StandardMaterial3D, active: bool) -> void:
	outline.albedo_color.b = 1.0 if active else 0.0


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_L:
		set_enabled(not enabled)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d() if enabled else null
	if camera != _camera:
		if is_instance_valid(_camera):
			_camera.cull_mask |= OVER_LAYERS
		_camera = camera
		if _camera != null:
			_camera.cull_mask &= ~OVER_LAYERS
		get_tree().set_group(ONLY_WITH_FILTER, &"visible", _camera != null)
		_apply()
		for overlay in _overlays:
			overlay.render_target_update_mode = \
					SubViewport.UPDATE_ALWAYS if _camera != null else SubViewport.UPDATE_DISABLED
	_layer.visible = _camera != null
	if _camera == null:
		return
	var has_marks := get_tree().get_nodes_in_group(ON_THE_GROUND).any(
		func(mark: MeshInstance3D) -> bool: return mark.is_visible_in_tree())
	_marks_view.render_target_update_mode = \
			SubViewport.UPDATE_ALWAYS if has_marks or _marks_seen else SubViewport.UPDATE_DISABLED
	_marks_seen = has_marks # one more picture after the last mark has gone, without it
	var window := get_window()
	for overlay in _overlays:
		# In real pixels: the texts always sharp, the others like the 3D view itself.
		var share := 1.0 if overlay == _texts_view else window.scaling_3d_scale
		overlay.size = Vector2i((window.size * share).round())
		var copy := overlay.get_camera_3d()
		copy.global_transform = _camera.global_transform
		copy.fov = _camera.fov
		copy.near = _camera.near
		copy.far = _camera.far
		copy.h_offset = _camera.h_offset
		copy.v_offset = _camera.v_offset
	for label in _labels:
		label.layers = TEXT_LAYER if _is_in_sight(label) else WORLD_LAYER
	for model in _behind_walls:
		_show_outline(model, is_in_sight(model.global_position + Vector3.UP * CHEST_HEIGHT))


## The text camera sees no walls. A text that a wall may hide stays in the world while one is in the way.
func _is_in_sight(label: Label3D) -> bool:
	if label.no_depth_test or not label.is_visible_in_tree():
		return true
	return is_in_sight(label.global_position)


## No wall between the camera and the point.
func is_in_sight(point: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, point, WALLS_MASK)
	return camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _show_outline(model: Node3D, shown: bool) -> void:
	for copy: MeshInstance3D in model.find_children("Silhouette", "MeshInstance3D", true, false):
		copy.layers = SILHOUETTE_LAYER if shown else 0


func _on_node_added(node: Node) -> void:
	if node is Label3D:
		_labels.append(node)
		node.tree_exiting.connect(_labels.erase.bind(node), CONNECT_ONE_SHOT)


func _build() -> void:
	_layer.layer = UNDER_THE_HUD
	add_child(_layer)
	_add_shader_rect(_filter, SHADER)
	_add_shader_rect(_marks, MARKS_SHADER)
	var marks_material := _marks.material as ShaderMaterial
	var silhouettes := _add_overlay(SILHOUETTE_LAYER).get_texture()
	marks_material.set_shader_parameter(&"silhouettes", silhouettes)
	(_filter.material as ShaderMaterial).set_shader_parameter(&"silhouettes", silhouettes)
	var marks := _add_overlay(MARKS_LAYER)
	_marks_view = marks
	marks.msaa_3d = Viewport.MSAA_4X # thin grid lines
	marks_material.set_shader_parameter(&"marks", marks.get_texture())
	marks_material.set_shader_parameter(&"player_color", Palette.shared().outline_player)
	marks_material.set_shader_parameter(&"enemy_color", Palette.shared().outline_enemy)
	marks_material.set_shader_parameter(&"active_color", Palette.shared().outline_active)

	var texts_shown := TextureRect.new()
	_texts_view = _add_overlay(TEXT_LAYER)
	texts_shown.texture = _texts_view.get_texture()
	texts_shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE # its pixels are those of the window, not of the menus
	texts_shown.stretch_mode = TextureRect.STRETCH_SCALE
	texts_shown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texts_shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(texts_shown)

	_save_timer.one_shot = true
	_save_timer.wait_time = 0.4
	_save_timer.timeout.connect(_save_settings)
	add_child(_save_timer)


func _add_shader_rect(rect: ColorRect, shader: Shader) -> void:
	var material := ShaderMaterial.new()
	material.shader = shader
	rect.material = material
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(rect)


## A see-through picture of one visual layer of the world.
func _add_overlay(visual_layer: int) -> SubViewport:
	var overlay := SubViewport.new()
	overlay.transparent_bg = true
	overlay.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(overlay)
	var camera := Camera3D.new()
	camera.cull_mask = visual_layer
	var environment := Environment.new() # its own, or it would draw the scene's sky and fog
	environment.background_mode = Environment.BG_CLEAR_COLOR
	camera.environment = environment
	overlay.add_child(camera)
	camera.make_current()
	_overlays.append(overlay)
	return overlay


func _apply() -> void:
	for value in ScreenLook.VALUES:
		(_filter.material as ShaderMaterial).set_shader_parameter(value, _shown_value(value))
	(_filter.material as ShaderMaterial).set_shader_parameter(&"character_smear", look.character_smear)
	(_marks.material as ShaderMaterial).set_shader_parameter(&"pixel_size", _shown_value(&"pixel_size"))


func _shown_value(value: StringName) -> float:
	var soft := is_instance_valid(_camera) and _camera.is_in_group(SOFT_CAMERA)
	if not soft:
		return look.get(value)
	return (look.map_softening if look.map_softening != null else softening).apply_to(look, value)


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
	if config.get_value(SECTION, "version", 1) != LOOK_VERSION:
		return
	enabled = config.get_value(SECTION, "enabled", true) == true
	# The ready-made look the numbers started from.
	var preset_id: Variant = config.get_value(SECTION, "preset", "")
	look.id = &""
	look.map_softening = null
	for preset in presets:
		if preset_id is String and preset.id == StringName(preset_id):
			look.copy_values(preset)
	for value in ScreenLook.VALUES:
		var number: Variant = config.get_value(SECTION, value, look.get(value))
		if number is float or number is int:
			look.set(value, clampf(number, ScreenLook.VALUES[value].x, ScreenLook.VALUES[value].y))
	if look.id == &"":
		for preset in presets:
			if preset.has_same_values(look):
				look.copy_values(preset)


## Keeps whatever else is in the file (the volumes).
func _save_settings() -> void:
	var config := ConfigFile.new()
	if FileAccess.file_exists(SETTINGS_PATH):
		config.load(SETTINGS_PATH)
	config.set_value(SECTION, "version", LOOK_VERSION)
	config.set_value(SECTION, "enabled", enabled)
	config.set_value(SECTION, "preset", String(look.id))
	for value in ScreenLook.VALUES:
		config.set_value(SECTION, value, look.get(value))
	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_warning("WorldFilter: could not save %s (%s)" % [SETTINGS_PATH, error_string(error)])
