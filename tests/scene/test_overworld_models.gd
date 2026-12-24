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


func _objects_of(object_type: StringName) -> Array[int]:
	var found: Array[int] = []
	for object_id: int in _view.state.objects:
		if _view.state.objects[object_id]["type"] == object_type:
			found.append(object_id)
	return found


func _node_of(object_id: int) -> Node3D:
	return _view._object_nodes[object_id]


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
	assert_eq(checked, 21)


func test_every_object_on_the_map_has_its_model() -> void:
	var names := {Ids.OBJECT_TOWN: "Keep", Ids.OBJECT_DUNGEON_ENTRANCE: "Cave",
		Ids.OBJECT_CARD_PICKUP: "CardPedestal", Ids.OBJECT_RESOURCE_PILE: "Pile",
		Ids.OBJECT_ENEMY_GROUP: "EnemyGroup"}
	for object_type: StringName in names:
		var ids := _objects_of(object_type)
		assert_false(ids.is_empty(), "the map has a %s" % object_type)
		for object_id in ids:
			var node := _node_of(object_id)
			assert_eq(node.get_meta("model"), names[object_type])
			assert_gt(_mesh_count(node), 1)
	for resource: StringName in Ids.RESOURCES:
		var pile := autofree(PrimitiveModels.pile(resource)) as Node3D
		assert_gt(_mesh_count(pile), 1, "%s pile" % resource)
		assert_eq(pile.get_meta("resource"), resource)
	var chest := autofree(PrimitiveModels.chest()) as Node3D
	assert_gt(_mesh_count(chest), 3)


func test_enemy_group_shows_its_strongest_unit_and_a_threat_flag() -> void:
	var weak := _view.state.add_object(Ids.OBJECT_ENEMY_GROUP, _view.state.get_party_tile() + Vector2i(1, 0),
		{"enemies": [&"goblin"]})
	var deadly := _view.state.add_object(Ids.OBJECT_ENEMY_GROUP, _view.state.get_party_tile() + Vector2i(2, 0),
		{"enemies": [&"goblin", &"dragon", &"dragon", &"dragon", &"dragon", &"dragon", &"dragon", &"dragon",
			&"dragon", &"dragon", &"dragon", &"dragon", &"dragon", &"dragon", &"dragon", &"dragon"]})
	assert_ne(weak, -1)
	assert_ne(deadly, -1)
	_view.refresh_objects()
	assert_eq(_node_of(deadly).get_node("Unit").get_meta("unit_id"), &"dragon")
	assert_eq(_node_of(weak).get_node("Flag").get_meta("color"),
		OverworldView.THREAT_COLORS[PowerRating.THREAT_WEAK])
	assert_eq(_node_of(deadly).get_node("Flag").get_meta("color"),
		OverworldView.THREAT_COLORS[PowerRating.THREAT_DEADLY])


func test_party_is_a_rider_that_stands_on_the_ground_after_walking() -> void:
	var marker := _view.get_node("Party") as Node3D
	var rider := marker.get_node("Rider") as Node3D
	var goal := _view.state.party_pos + Vector2(1.0, 0.0)
	var result := _view.state.move_party_to(goal)
	assert_true(result.ok)
	_view.play_events(result.events)
	_view._process(0.1) # one frame of the walk, however fast this machine is
	assert_gt(rider.position.y, 0.0, "bobs while walking")
	await wait_seconds(OverworldView.STEP_SECONDS + 0.3)
	assert_eq(rider.position.y, 0.0, "still when standing")
	assert_almost_eq(rider.rotation.y, PI * 0.5, 0.05, "faces east, the way it walked")


func test_terrain_has_trees_rocks_and_water() -> void:
	var scenery := _view.get_node("Scenery")
	var counts := {}
	for tile: Vector2i in _view.state.terrain:
		var kind := _view.state.terrain[tile]
		counts[kind] = counts.get(kind, 0) + 1
	var trees := 0
	for holder: MultiMeshInstance3D in scenery.get_node("Trees").get_children():
		trees += holder.multimesh.instance_count
	assert_between(trees, counts[Ids.TERRAIN_FOREST], counts[Ids.TERRAIN_FOREST] * 2)
	var rocks := 0
	for holder: MultiMeshInstance3D in scenery.get_node("Rocks").get_children():
		rocks += holder.multimesh.instance_count
	assert_eq(rocks, counts[Ids.TERRAIN_MOUNTAIN])
	assert_eq((scenery.get_node("Water") as MultiMeshInstance3D).multimesh.instance_count,
		counts[Ids.TERRAIN_WATER])


func test_hud_shows_the_commander() -> void:
	var game := GameManager.game
	var max_hp := game.commander.get_max_hp(GameManager.get_content().rules)
	var hud := _view.hud
	assert_true(hud.commander_panel.visible)
	assert_eq(hud.commander_portrait.texture.resource_path, "res://art/portraits/commander.png")
	assert_eq(hud.commander_level_label.text, "Level 1")
	assert_eq(hud.commander_hp_label.text, "HP %d / %d" % [max_hp, max_hp])
	assert_eq(hud.stamina_label.text, "Stamina %s / %d" % [OverworldHud.format_stamina(_view.state.stamina),
		OverworldNav.daily_stamina(game.army, GameManager.get_content().rules)])
