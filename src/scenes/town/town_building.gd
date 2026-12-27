class_name TownBuilding
extends DungeonUsable
## One building of the town at its level, or the plot where it can be built, facing +z (TownShapes). E opens the base screen
## on it (TownView).

const SIGN_SIZE := Vector3(1.6, 2.0, 0.6)

var building_id: StringName = &""
var level := -1 ## 0 = not built.

var _prompt := ""


## Shows a building; does nothing when it already shows that level.
func show_building(building: BuildingData, new_level: int) -> void:
	if level == new_level:
		return
	building_id = building.id
	level = new_level
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var size: Vector3 = TownShapes.SIZES[building_id]
	if level == 0:
		_prompt = "E: build the %s" % building.display_name
		add_child(TownShapes.plot(size))
		_add_shape(SIGN_SIZE, Vector3(0.0, SIGN_SIZE.y / 2.0, size.z / 2.0))
	else:
		_prompt = "E: %s" % building.display_name
		if building.get_max_level() > 1:
			_prompt += ", level %d" % level
		add_child(TownShapes.building(building_id, level))
		_add_shape(size, Vector3(0.0, size.y / 2.0, 0.0))
	add_child(_make_name(building.display_name, size))


func get_prompt() -> String:
	return _prompt


func _make_name(text: String, size: Vector3) -> Label3D:
	var label := Label3D.new()
	label.name = "Name"
	label.text = text
	label.font_size = 48
	label.outline_size = 12
	label.pixel_size = 0.006 if level > 0 else 0.004
	label.modulate = Palette.shared().gold if level > 0 else Palette.shared().cloth_pale
	label.position = Vector3(0.0, TownShapes.NAME_HEIGHT if level > 0 else 1.5, size.z / 2.0 + (0.35 if level > 0 else 0.1))
	return label
