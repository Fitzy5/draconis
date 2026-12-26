extends GutTest
## M13-T3: the placeholder models on the overworld and the commander's HUD corner.

const OVERWORLD := preload("res://src/scenes/overworld/overworld.tscn")

var _view: OverworldView


func before_each() -> void:
	GameManager.end_game()
	assert_not_null(GameManager.new_game(7))
	_view = OVERWORLD.instantiate()
	add_child_autofree(_view)


func after_each() -> void:
	GameManager.end_game()


func _mesh_count(node: Node) -> int:
	return node.find_children("*", "MeshInstance3D", true, false).size()


func test_every_unit_type_has_a_model() -> void:
	var files := DirAccess.get_files_at("res://data/units")
	var checked := 0
	for file in files:
		if not file.trim_suffix(".remap").ends_with(".tres"):
			continue
		var type := load("res://data/units/" + file.trim_suffix(".remap")) as UnitTypeData
		var model := autofree(PrimitiveModels.unit(type.id)) as Node3D
		assert_gt(_mesh_count(model), 5, "%s has a model of its own" % type.id)
		assert_eq(model.get_meta("unit_id"), type.id)
		checked += 1
	assert_eq(checked, 31)
