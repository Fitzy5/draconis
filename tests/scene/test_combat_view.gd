extends GutTest
## Scene test for M4-T1: loads combat.tscn headless with a given CombatState and checks that the arena
## has one node per tile and one per unit, in the right place, with the right colour and name label.
## Battle: overworld arena (10 x 8 from default_rules.tres, asserted below), 3 heroes against 2 enemies,
## two blocked tiles. The third hero starts down, so CombatState keeps it off the grid.

const BLOCKED: Array[Vector2i] = [Vector2i(4, 1), Vector2i(5, 6)]

var _content: Content
var _state: CombatState
var _view: CombatView


func before_each() -> void:
	_content = Content.load_default()
	assert_true(_content.is_valid(), "content loads: %s" % [_content.errors])
	assert_eq(_content.rules.get_combat_grid_size(Ids.ARENA_OVERWORLD), Vector2i(10, 8), "overworld arena is 10 x 8")
	var config := CombatState.Setup.new()
	config.arena = Ids.ARENA_OVERWORLD
	var hero_ids: Array[StringName] = [&"knight", &"mage", &"cleric"]
	for i in hero_ids.size():
		config.heroes.append(UnitState.from_data(i + 1, _content.heroes.get_by_id(hero_ids[i]), Ids.SIDE_HERO))
	config.heroes[2].take_damage(config.heroes[2].current_hp) # starts the battle down
	config.enemies.append(_content.enemies.get_by_id(&"goblin") as EnemyData)
	config.enemies.append(_content.enemies.get_by_id(&"wolf") as EnemyData)
	config.blocked_tiles = BLOCKED
	config.rng = Rng.new()
	config.rng.set_seed(3)
	config.rules = _content.rules
	_state = CombatState.new()
	assert_true(_state.setup(config), "setup succeeds")
	_view = (load("res://src/scenes/combat/combat.tscn") as PackedScene).instantiate()
	_view.state = _state
	add_child_autofree(_view)


func test_one_node_per_tile():
	var tiles := _view.get_node("GridView/Tiles")
	assert_eq(tiles.get_child_count(), 80, "10 x 8 tiles")
	assert_eq(_view.grid_view.tile_nodes.size(), 80)
	for y in 8:
		for x in 10:
			var node := tiles.get_node_or_null("Tile_%d_%d" % [x, y]) as MeshInstance3D
			assert_not_null(node, "tile (%d, %d) has a node" % [x, y])
			if node == null:
				continue
			assert_eq(node.position.x, x + 0.5, "tile (%d, %d) x" % [x, y])
			assert_eq(node.position.z, y + 0.5, "tile (%d, %d) z" % [x, y])


func test_blocked_tiles_are_raised_and_floor_is_flat():
	var nodes := _view.grid_view.tile_nodes
	for tile: Vector2i in BLOCKED:
		var block := nodes[tile]
		assert_almost_eq((block.mesh as BoxMesh).size.y, GridView.BLOCKED_HEIGHT, 0.0001, "%s is a raised block" % tile)
		assert_eq((block.material_override as StandardMaterial3D).albedo_color, GridView.BLOCKED_COLOR)
		assert_gt(block.position.y, 0.0, "block rises above the floor")
	var floor_tile := nodes[Vector2i(0, 0)]
	assert_almost_eq((floor_tile.mesh as BoxMesh).size.y, GridView.TILE_THICKNESS, 0.0001, "floor tile is thin")
	assert_almost_eq(floor_tile.position.y + GridView.TILE_THICKNESS * 0.5, 0.0, 0.0001, "floor top is at y = 0")


func test_one_node_per_unit():
	var units := _view.get_node("GridView/Units")
	assert_eq(_state.units.size(), 5, "3 heroes + 2 enemies")
	assert_eq(units.get_child_count(), 5, "one node per unit")
	for unit_id: int in _state.units:
		assert_not_null(units.get_node_or_null("Unit_%d" % unit_id), "unit %d has a node" % unit_id)


func test_units_stand_on_their_tiles_with_side_colour_and_name():
	var placed := 0
	for unit_id: int in _state.units:
		var unit: UnitState = _state.units[unit_id]
		var node := _view.grid_view.unit_nodes[unit_id]
		var body := node.get_node("Body") as MeshInstance3D
		assert_true(body.mesh is CapsuleMesh, "unit %d is a capsule" % unit_id)
		var color := (body.material_override as StandardMaterial3D).albedo_color
		var expected := GridView.HERO_COLOR if unit.is_hero() else GridView.ENEMY_COLOR
		assert_eq(color, expected, "unit %d colour matches its side" % unit_id)
		var label := node.get_node("NameLabel") as Label3D
		assert_eq(label.text, unit.data.display_name, "unit %d label" % unit_id)
		assert_ne(label.text, "", "unit %d label is not empty" % unit_id)
		if unit.is_down:
			assert_eq(unit.grid_pos, CombatState.OFF_GRID)
			assert_false(node.visible, "a hero who starts down is hidden")
		else:
			placed += 1
			assert_true(node.visible, "unit %d is visible" % unit_id)
			assert_eq(GridView.world_to_tile(node.position), unit.grid_pos, "unit %d on its tile" % unit_id)
	assert_eq(placed, 4, "2 living heroes + 2 enemies on the grid")
	assert_gt(GridView.HERO_COLOR.b, GridView.HERO_COLOR.r, "heroes are blue")
	assert_gt(GridView.ENEMY_COLOR.r, GridView.ENEMY_COLOR.b, "enemies are red")


func test_unit_node_follows_a_move_in_the_state():
	assert_true(_state.start().ok)
	var active := _state.get_active_unit()
	var reachable := _state.get_reachable_tiles(active.unit_id)
	var start_tile := active.grid_pos
	var goal := start_tile
	for tile: Vector2i in reachable:
		if tile != start_tile:
			goal = tile
			break
	assert_ne(goal, start_tile, "the active unit can move somewhere")
	var result := _state.apply_action(CombatAction.move(active.unit_id, goal))
	assert_true(result.ok, "move accepted")
	assert_eq(GridView.world_to_tile(_view.grid_view.unit_nodes[active.unit_id].position), goal,
		"node moved with the state")


func test_showing_another_state_rebuilds_the_arena():
	var config := CombatState.Setup.new()
	config.arena = Ids.ARENA_DUNGEON
	config.heroes.append(UnitState.from_data(1, _content.heroes.get_by_id(&"rogue"), Ids.SIDE_HERO))
	config.enemies.append(_content.enemies.get_by_id(&"skeleton") as EnemyData)
	config.rng = Rng.new()
	config.rng.set_seed(1)
	config.rules = _content.rules
	var dungeon := CombatState.new()
	assert_true(dungeon.setup(config))
	var size := _content.rules.get_combat_grid_size(Ids.ARENA_DUNGEON)
	_view.show_state(dungeon)
	assert_eq(_view.get_node("GridView/Tiles").get_child_count(), size.x * size.y, "dungeon tile count")
	assert_eq(_view.get_node("GridView/Units").get_child_count(), 2, "dungeon unit count")
	assert_false(_state.event_added.is_connected(_view._on_event_added), "old state no longer drives the view")


func test_scene_opened_alone_builds_a_demo_battle():
	var demo: CombatView = (load("res://src/scenes/combat/combat.tscn") as PackedScene).instantiate()
	add_child_autofree(demo)
	assert_not_null(demo.state, "demo battle was set up")
	var size := demo.state.grid.width * demo.state.grid.height
	assert_eq(demo.grid_view.tile_nodes.size(), size)
	assert_eq(demo.grid_view.unit_nodes.size(), demo.state.units.size())
	assert_eq(demo.state.get_units_on_side(Ids.SIDE_HERO).size(), CombatView.DEMO_HEROES.size())
	assert_eq(demo.state.get_units_on_side(Ids.SIDE_ENEMY).size(), CombatView.DEMO_ENEMIES.size())
