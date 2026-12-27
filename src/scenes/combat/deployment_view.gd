class_name DeploymentView
extends Node3D
## The deployment screen before a battle (M11-T2): the battlefield with the enemies in place and the
## army in a floating panel. Drag units from the panel onto the blue zone, drag placed units (and the
## commander) to move them, drop one on the panel or right-click it to take it back. Fight begins the
## battle through GameState.begin_battle() and emits battle_ready. Auto (M11-T5) shows the odds instead,
## settles the battle with AutoCombat and emits auto_finished. The layout and its rules live in
## Deployment, and the formation the army starts in comes from GameState.tactics; this scene draws BattleState previews of it and turns the mouse into its calls.
##
## GameManager opens it (M11-T4) with open(). Opened on its own (F6) it sets up a new game against the map's
## first enemy group, or the first dungeon encounter when demo_arena is "dungeon", and Fight opens battle.tscn.

signal battle_ready(battle: BattleState) ## Set up and started; the game's encounter is pending.
## Settled by auto combat and the result read. The encounter is still pending: apply the battle's result.
signal auto_finished(battle: BattleState)

const BATTLE_SCENE := "res://src/scenes/combat/battle.tscn"
const TILE := BattleGridView.TILE
const DRAG_THRESHOLD := 8.0 ## Pixels the mouse moves before a press counts as a drag.
const EDGE_ROOM := 1.15 ## The camera stands this much farther back, so units in the first column are not cut by the window.
const GHOST_OFFSET := Vector2(14, 14)
## [PLACEHOLDER] look of the footprint under a dragged unit.
const DROP_OK_COLOR := Color(0.3, 1.0, 0.35, 0.65)
const DROP_REFUSED_COLOR := Color(1.0, 0.2, 0.15, 0.65)
## [PLACEHOLDER] preview fight when the scene is opened alone.
const DEMO_SEED := 1
const DEMO_GROUP_TILE := Vector2i(37, 27) ## The first guard (g1) of overworld_03.
const DEMO_ENTRANCE_TYPE := &"dungeon_entrance"

@export var demo_arena: StringName = Ids.ARENA_OVERWORLD ## Preview only: "overworld" or "dungeon".

var game: GameState
var content: Content
var source_id: Variant ## Enemy group object id or dungeon encounter id (GameState.begin_battle).
var enemy_ids: Array[StringName] = []
var deployment: Deployment
var preview: BattleState ## What is drawn now.
var _auto_battle: BattleState ## Settled by auto combat, until the result is read.

var _pressed := false ## A unit is held by the left button.
var _dragging := false ## It has moved far enough to be a drag.
var _held: StackState ## The held army unit, null when the commander is held.
var _held_commander := false
var _press_position := Vector2.ZERO
var _drop_marker: MeshInstance3D

@onready var grid_view: BattleGridView = $GridView
@onready var camera_rig: CombatCamera = $CombatCamera
@onready var camera: Camera3D = $CombatCamera/Pitch/Camera3D
@onready var army_panel: ArmyPanel = $Hud/Panels/ArmyPanel
@onready var hint_label: Label = $Hud/Hint
@onready var ghost: TextureRect = $Hud/Ghost
@onready var auto_panel: AutoPanel = $Hud/Panels/AutoPanel


func _ready() -> void:
	grid_view.animate = false
	grid_view.compact_labels = true # the names would cover the small units, so only the unit pointed at has one
	_drop_marker = MeshInstance3D.new()
	_drop_marker.name = "DropMarker"
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_marker.material_override = material
	WorldFilter.draw_over(_drop_marker)
	_drop_marker.hide()
	add_child(_drop_marker)
	army_panel.unit_pressed.connect(press_unit)
	army_panel.clear_pressed.connect(clear)
	army_panel.fight_pressed.connect(confirm)
	army_panel.auto_pressed.connect(open_auto)
	army_panel.formation_picked.connect(use_formation)
	auto_panel.confirmed.connect(resolve_auto)
	auto_panel.continued.connect(func() -> void: auto_finished.emit(_auto_battle))
	get_viewport().size_changed.connect(_clear_the_panel)
	if game == null:
		_open_demo()
	if game != null:
		_start()


## Sets the screen up for a fight. Call before adding the scene to the tree, or on it later.
func open(new_game: GameState, new_source_id: Variant, new_enemy_ids: Array[StringName],
		new_content: Content) -> void:
	_set_fight(new_game, new_source_id, new_enemy_ids, new_content)
	if is_node_ready():
		_start()


## The anchor a unit of this size would take if dropped at a screen position (the footprint centred nearest
## to the mouse that is on the grid), or BattleState.AUTO_ANCHOR off the grid.
func anchor_at(screen_position: Vector2, size: int) -> Vector2i:
	var point: Variant = ground_point(screen_position)
	if point == null:
		return BattleState.AUTO_ANCHOR
	var best := BattleState.AUTO_ANCHOR
	var best_distance := INF
	for y in preview.grid.height:
		for x in preview.grid.width:
			var distance := BattleGridView.footprint_center(Vector2i(x, y), size).distance_squared_to(point)
			if distance < best_distance and preview.grid.footprint_in_bounds(Vector2i(x, y), size):
				best = Vector2i(x, y)
				best_distance = distance
	return best


## The point of the floor under a screen position (Vector3), or null when it is off the grid.
func ground_point(screen_position: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	if preview == null or direction.y >= -0.0001:
		return null
	var point := origin + direction * (-origin.y / direction.y)
	return point if preview.grid.in_bounds(BattleGridView.world_to_tile(point)) else null


## Takes hold of an army unit (from its card or from the field).
func press_unit(unit: StackState, screen_position: Vector2) -> void:
	var reason := deployment.unavailable_reason(unit)
	if not reason.is_empty():
		army_panel.set_message("%s: %s." % [unit.type.display_name, reason.to_lower()])
		Audio.play(&"error")
		return
	_press(unit, false, screen_position)


## Moves the held unit: the footprint under the mouse turns green or red.
func drag_to(screen_position: Vector2) -> void:
	if not _pressed:
		return
	if not _dragging:
		if screen_position.distance_to(_press_position) < DRAG_THRESHOLD:
			return
		_dragging = true
		var type := _held_type()
		ghost.texture = Portraits.load_for(type.portrait)
		ghost.show()
	ghost.position = screen_position + GHOST_OFFSET
	var size := _held_type().size
	var anchor := anchor_at(screen_position, size)
	_drop_marker.visible = anchor != BattleState.AUTO_ANCHOR and not _over_panel(screen_position)
	if not _drop_marker.visible:
		return
	var problem := deployment.check_commander(anchor) if _held_commander \
		else deployment.check_place(_held, anchor)
	_drop_marker.mesh = HexMesh.footprint(size, TILE, 0.95)
	(_drop_marker.material_override as StandardMaterial3D).albedo_color = \
		DROP_OK_COLOR if problem.is_empty() else DROP_REFUSED_COLOR
	_drop_marker.position = BattleGridView.footprint_center(anchor, size) + Vector3(0.0, 0.08, 0.0)


## Lets the held unit go. A drop on a free tile of the zone deploys or moves it, a drop on the panel takes
## it back, anywhere else is refused and it stays where it was. True when the layout changed.
func release(screen_position: Vector2) -> bool:
	if not _pressed:
		return false
	drag_to(screen_position)
	var dragged := _dragging
	var unit := _held
	var commander_held := _held_commander
	var size := _held_type().size
	cancel_drag()
	if not dragged:
		return false
	if _over_panel(screen_position):
		return not commander_held and remove_unit(unit)
	var anchor := anchor_at(screen_position, size)
	if anchor == BattleState.AUTO_ANCHOR:
		army_panel.set_message("Drop units on the blue tiles.")
		Audio.play(&"error")
		return false
	return move_commander(anchor) if commander_held else place(unit, anchor)


func cancel_drag() -> void:
	_pressed = false
	_dragging = false
	_held = null
	_held_commander = false
	ghost.hide()
	_drop_marker.hide()


## Deploys or moves a unit; a refusal is explained in the panel.
func place(unit: StackState, anchor: Vector2i) -> bool:
	return _apply(deployment.place(unit, anchor), unit.type)


func move_commander(anchor: Vector2i) -> bool:
	return _apply(deployment.move_commander(anchor), deployment.commander.type)


func remove_unit(unit: StackState) -> bool:
	if not deployment.remove(unit):
		return false
	army_panel.set_message("")
	_redraw()
	Audio.play(&"back")
	return true


## Lines the army up in a formation and keeps it for the next battles. BY_HAND leaves the units where they are.
func use_formation(formation_id: StringName) -> void:
	cancel_drag()
	if not game.tactics.choose(formation_id, content):
		return
	game.tactics.apply(deployment, content)
	army_panel.show_formation(game.tactics, content)
	army_panel.set_message("")
	_redraw()
	Audio.play(&"unit_place")


func clear() -> void:
	deployment.clear()
	army_panel.set_message("")
	_redraw()


## Fight: begins the battle with this layout, starts it and emits battle_ready. Null (nothing changes) when
## nothing is deployed or the game refuses the battle.
func confirm() -> BattleState:
	var battle := _begin()
	if battle != null:
		battle_ready.emit(battle)
	return battle


## Auto: shows the odds for this layout. Nothing is begun and the game's dice are not rolled.
func open_auto() -> void:
	if not deployment.can_fight():
		return
	cancel_drag()
	var setup := deployment.make_setup()
	setup.collection = game.collection # the odds count the deck's card tiers
	setup.cards = content.cards
	var battle := BattleState.new()
	if not battle.setup(setup):
		army_panel.set_message("This battle cannot start.")
		return
	auto_panel.ask(AutoCombat.preview(battle))


## Resolve in the auto panel: begins the battle with this layout and settles it.
func resolve_auto() -> void:
	_auto_battle = _begin()
	if _auto_battle == null:
		auto_panel.close()
		return
	auto_panel.show_result(_auto_battle, AutoCombat.resolve(_auto_battle))


func _begin() -> BattleState:
	if not deployment.can_fight():
		return null
	var setup := game.begin_battle(source_id, enemy_ids, deployment.get_placements(), content,
		deployment.commander_anchor)
	if setup == null:
		army_panel.set_message("This battle cannot start.")
		return null
	var battle := BattleState.new()
	if not battle.setup(setup):
		game.cancel_encounter()
		army_panel.set_message("This battle cannot start.")
		return null
	battle.start()
	cancel_drag()
	set_process_input(false)
	set_process_unhandled_input(false)
	return battle


func _input(event: InputEvent) -> void:
	if not _pressed:
		return
	if event is InputEventMouseMotion:
		drag_to(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		# Not marked handled: the panel must see the release too, or it keeps the mouse.
		release(event.position)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel_drag()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if preview != null:
		grid_view.declutter_labels(camera)


func _unhandled_input(event: InputEvent) -> void:
	if deployment != null and event is InputEventMouseMotion:
		var pointed := _unit_at(event.position)
		var pointed_units: Array[int] = []
		if pointed != BattleGridView.NO_UNIT:
			pointed_units.append(pointed)
		grid_view.named = pointed_units
	if deployment == null or not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var unit_id := _placed_unit_at(event.position)
	if unit_id == BattleGridView.NO_UNIT:
		return
	var placements := deployment.get_placements()
	var unit: StackState = null
	if unit_id != BattleState.COMMANDER_UNIT_ID:
		unit = placements[unit_id - BattleState.COMMANDER_UNIT_ID - 1].source
	if event.button_index == MOUSE_BUTTON_LEFT:
		_press(unit, unit == null, event.position)
		get_viewport().set_input_as_handled()
	elif unit != null:
		remove_unit(unit)


## The commander's or a deployed unit's battle id under a screen position, or NO_UNIT (enemies too).
func _placed_unit_at(screen_position: Vector2) -> int:
	var unit_id := _unit_at(screen_position)
	if unit_id == BattleGridView.NO_UNIT or preview.stacks[unit_id].side != Ids.SIDE_HERO:
		return BattleGridView.NO_UNIT
	return unit_id


## The battle id of the unit of either side under a screen position, or NO_UNIT.
func _unit_at(screen_position: Vector2) -> int:
	var unit_id := grid_view.unit_at_ray(camera.project_ray_origin(screen_position),
		camera.project_ray_normal(screen_position))
	if unit_id == BattleGridView.NO_UNIT:
		var point: Variant = ground_point(screen_position)
		if point != null:
			var stack := preview.get_stack_at(BattleGridView.world_to_tile(point))
			unit_id = stack.unit_id if stack != null else BattleGridView.NO_UNIT
	return unit_id


func _press(unit: StackState, commander_held: bool, screen_position: Vector2) -> void:
	cancel_drag()
	_pressed = true
	_held = unit
	_held_commander = commander_held
	_press_position = screen_position


func _held_type() -> UnitTypeData:
	return deployment.commander.type if _held_commander else _held.type


func _over_panel(screen_position: Vector2) -> bool:
	return army_panel.visible and army_panel.get_global_rect().has_point(screen_position)


func _apply(problem: String, type: UnitTypeData) -> bool:
	if not problem.is_empty():
		army_panel.set_message(_explain(problem, type))
		Audio.play(&"error")
		return false
	army_panel.set_message("")
	_redraw()
	Audio.play(&"unit_place")
	return true


## BattleState's reason in the player's words: names instead of ids and no tile numbers.
func _explain(problem: String, type: UnitTypeData) -> String:
	if problem.contains(BattleState.TOO_MANY_STACKS):
		return "Only %d %s can fight here. Take one back first." % _count(deployment.get_stack_places(), "stack", "stacks")
	if problem.contains(BattleState.TOO_MANY_HEROES):
		return "Only %d %s can fight here. Take one back first." % _count(deployment.get_hero_places(), "hero", "heroes")
	if problem.contains("outside the deployment zone"):
		return "%s must stand on the blue tiles." % type.display_name
	if problem.contains("overlaps"):
		return "%s does not fit there: another unit is in the way." % type.display_name
	return "%s cannot stand there: %s." % [type.display_name, problem]


static func _count(amount: int, one: String, many: String) -> Array:
	return [amount, one if amount == 1 else many]


func _start() -> void:
	var arena := Ids.ARENA_DUNGEON if game.location == GameState.Location.DUNGEON else Ids.ARENA_OVERWORLD
	deployment = Deployment.create(arena, game.army, game.commander,
		GameState.make_enemy_stacks(enemy_ids, content), content.rules, game.get_allies(source_id, content))
	if deployment == null:
		return
	game.tactics.apply(deployment, content)
	army_panel.show_army(deployment)
	army_panel.show_formation(game.tactics, content)
	grid_view.place = game.get_battle_place(source_id)
	grid_view.arena_seed = BattleGridView.seed_for(source_id)
	PlaceSound.deployment(grid_view.place)
	_redraw()
	var field := BattleGridView.field_size(preview.grid)
	camera_rig.frame_grid(ceili(field.x), ceili(field.y))
	camera_rig.set_home_distance(camera_rig.distance * EDGE_ROOM)
	_clear_the_panel()
	hint_label.text = "Deploy your army, then press Fight. Point at a unit for its name. WASD moves the view, right-drag turns it, R resets."


func _set_fight(new_game: GameState, new_source_id: Variant, new_enemy_ids: Array[StringName],
		new_content: Content) -> void:
	game = new_game
	source_id = new_source_id
	enemy_ids = new_enemy_ids
	content = new_content


func _redraw() -> void:
	preview = deployment.make_preview()
	grid_view.build(preview)
	var zone: Array[Vector2i] = []
	for y in preview.grid.height:
		for x in content.rules.deploy_columns:
			if not preview.grid.is_blocked(Vector2i(x, y)):
				zone.append(Vector2i(x, y))
	grid_view.show_highlights(null, zone, [] as Array[StackState])
	army_panel.refresh()


## Shifts the camera so the grid is centred in the part of the window the panel leaves free.
func _clear_the_panel() -> void:
	if preview == null:
		return
	var window := get_viewport().get_visible_rect().size
	var taken := army_panel.size.x + FloatingPanel.MARGIN
	var units_per_pixel := 2.0 * camera_rig.distance * tan(deg_to_rad(camera.fov) * 0.5) / window.y
	camera.h_offset = taken * 0.5 * units_per_pixel


func _open_demo() -> void:
	var data := Content.load_default()
	var demo := GameState.new_game(data, GameState.default_starter_cards(data),
		DEMO_SEED)
	if demo == null:
		return
	var id := demo.overworld.get_object_at(DEMO_GROUP_TILE)
	if demo_arena != Ids.ARENA_DUNGEON:
		_set_fight(demo, id, EnemyArmy.ids_from(demo.overworld.objects[id]), data)
	else:
		for object_id: int in demo.overworld.objects:
			if demo.overworld.objects[object_id]["type"] != DEMO_ENTRANCE_TYPE:
				continue
			var layout := DungeonData.load_file(DungeonData.path_for(demo.get_dungeon_entrance(object_id)))
			demo.overworld.place_party(demo.overworld.objects[object_id]["tile"])
			if demo.enter_dungeon(object_id, layout):
				var encounter: Dictionary = layout.encounters[0]
				_set_fight(demo, encounter["id"], EnemyArmy.ids_from(encounter), data)
			break
	battle_ready.connect(_show_demo_battle)
	auto_finished.connect(_show_demo_battle)


func _show_demo_battle(battle: BattleState) -> void:
	var view := (load(BATTLE_SCENE) as PackedScene).instantiate() as BattleView
	view.state = battle
	add_sibling.call_deferred(view)
	if get_tree().current_scene == self:
		get_tree().set_deferred("current_scene", view)
	queue_free()
