class_name OverworldView
extends Node3D
## Draws an OverworldState in 3D: a smooth ground with road and water (TerrainView) and its scenery
## (TerrainDressing), a placeholder model per map object and the commander on a horse for the party
## (ModelLibrary, M15-T2). It only displays state; all rules stay in OverworldState.
## Tile (x, y) is drawn on the ground at world (x + 0.5, 0, y + 0.5): +x is east, +y is south.
## The party and the objects stand at their float positions (free movement, M13-T2).
## Clicks are handled by OverworldInput (path preview, second click moves); the HUD (OverworldHud)
## shows the commander, stamina, resources and the buttons, and a tooltip over map objects.
## Opened without a state (F6, or by SceneRouter), it asks GameManager for the running game (starting one if
## there is none); then walking into an enemy group's zone emits enemy_group_reached once the walk has ended, and
## GameManager opens the battle (M5-T4); stopping on a dungeon entrance emits dungeon_entrance_reached and
## GameManager opens the dungeon (M6-T1).

## Sent after the state changed (a move, End Day, a new state shown) so the HUD can refresh.
signal state_changed
## The party walked into an enemy group's zone (sent when the walk animation ends).
signal enemy_group_reached(object_id: int)
## Strikes killed a whole enemy group, so there is no battle (sent when the walk ends). GameManager shows the reward.
signal enemy_group_destroyed(loot: GameState.Loot)
## The party stopped on an encounter (sent when the walk ends, or on a click on the one it stands on). GameManager opens
## its panel (M22-T7).
signal encounter_reached(object_id: int)
## A walk led into another region and has ended without reaching anything: a story moment may be due.
signal region_crossed
## The party stopped on a dungeon entrance (sent when the walk animation ends).
signal dungeon_entrance_reached(object_id: int)
## The party stopped on the base (sent when the walk ends, or on a click on the base it stands on).
## GameManager heals there and opens the base screen (M12-T4).
signal base_reached(object_id: int)
## The party stopped on the red castle (sent when the walk ends, or on a click on the castle it stands on).
## GameManager starts the final battle there when the castle is ready (M17-T5).
signal castle_reached(object_id: int)
## End Day began a new day (sent before state_changed). GameManager restocks the base and pays the daily gold (GameState.on_new_day).
signal day_started(day: int)

const NO_TILE := Vector2i(-1, -1) ## Returned by tile_at_screen when no tile is hit.
const NO_POINT := Vector2(-1.0, -1.0) ## Returned by point_at_screen when the map is not hit.
const STEP_SECONDS := 0.18 ## How long the party marker takes for one world unit.
const STEP_SOUND_EVERY := 1.2 ## World units walked from one step sound to the next.
## Ground with a step sound of its own; every other ground sounds like grass.
const STEP_SOUNDS: Dictionary[StringName, StringName] = {&"road": &"step_road", &"swamp": &"step_mud"}
const WALK_SAMPLE := 0.25 ## The walk and the path line follow the ground in pieces at most this long.
const PATH_WIDTH := 0.16
const BASE_DISTANCE := 7.0 ## Camera distance while the base screen is open [PLACEHOLDER].

## Box a click on a map object is tested against [PLACEHOLDER]; it stands on the object's ground point.
const PICK_SIZE: Dictionary[StringName, Vector3] = {
	Ids.OBJECT_ENEMY_GROUP: Vector3(0.7, 0.9, 0.7),
	Ids.OBJECT_DUNGEON_ENTRANCE: Vector3(1.1, 0.95, 0.8),
	Ids.OBJECT_TOWN: Vector3(2.8, 1.2, 2.6),
	Ids.OBJECT_RED_CASTLE: Vector3(4.6, 2.2, 4.8),
	Ids.OBJECT_ENCOUNTER: Vector3(1.8, 1.1, 1.6),
	Ids.OBJECT_LANDMARK: Vector3(1.8, 1.1, 1.6),
}
## Flag over an enemy group, by PowerRating.THREAT_* against the player's army [PLACEHOLDER].
const THREAT_COLORS: Dictionary[StringName, Color] = {
	PowerRating.THREAT_WEAK: Color(0.25, 0.8, 0.3), PowerRating.THREAT_EVEN: Color(0.98, 0.85, 0.2),
	PowerRating.THREAT_STRONG: Color(0.98, 0.5, 0.1), PowerRating.THREAT_DEADLY: Color(0.85, 0.1, 0.1),
}
const GROUP_UNIT_SCALE := 1.3 ## A group's figure is drawn larger so it reads from the map camera.
const BIG_UNIT_GROWTH := 0.25 ## Extra size per footprint tile, so a dragon reads bigger than a goblin.
const BOB_HEIGHT := 0.07 ## The rider's walk bob.
const BOB_SPEED := 14.0
const BEACON_HEIGHT := 9.0 ## The red light over the city, seen from far off.
const PREVIEW_REACHABLE := Color(0.2, 0.9, 0.3, 0.8) ## Path step paid for by today's stamina.
const PREVIEW_UNREACHABLE := Color(0.95, 0.2, 0.2, 0.8) ## Path step beyond today's stamina.

var state: OverworldState
var rules: RulesConfig
var army := Army.new() ## Sets the daily stamina. The game's army when attached to GameManager.
var commander: CommanderState ## Their passives add daily stamina. The game's commander when attached, else null.

var _terrain_root: TerrainView
var _scenery_root: Node3D ## Trees, rocks and plants (TerrainDressing).
var _objects_root: Node3D
var _object_nodes: Dictionary[int, Node3D] = {}
var _party_marker: Node3D
var _rider: Node3D ## Child of the marker: bobs and turns while walking; the marker only moves.
var _walk_time := 0.0
var _since_step := 0.0 ## World units walked since the last step sound.
var _last_marker_pos := Vector3.ZERO
var _move_tween: Tween
var _arriving := false ## Walking into an enemy group or entrance whose signal is still to come.
var _preview_root: Node3D
var _heard: Array = [] ## Region and base screen the music was last set for.

@onready var camera_rig: OverworldCamera = $OverworldCamera
@onready var mouse_input: OverworldInput = $OverworldInput
@onready var hud: OverworldHud = $OverworldHud


func _ready() -> void:
	mouse_input.view = self
	mouse_input.preview_changed.connect(show_preview)
	hud.bind(self)
	if state == null:
		GameManager.attach_overworld(self)


## Ground position of a tile's centre.
static func tile_to_world(tile: Vector2i) -> Vector3:
	return Vector3(tile.x + 0.5, 0.0, tile.y + 0.5)


static func world_to_tile(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x), floori(position.z))


## Draws a state. Rebuilds everything, puts the party marker where the party is and centres the camera on it.
func show_state(new_state: OverworldState) -> void:
	state = new_state
	for child in get_children():
		if child == _terrain_root or child == _scenery_root or child == _objects_root or child == _party_marker or child == _preview_root:
			child.queue_free()
	mouse_input.clear_preview()
	_arriving = false
	_terrain_root = TerrainView.build(state)
	add_child(_terrain_root)
	_objects_root = Node3D.new()
	_objects_root.name = "Objects"
	add_child(_objects_root)
	var keep_clear: Array[Vector2] = []
	for object_id: int in state.objects:
		keep_clear.append(state.get_object_pos(object_id))
	_scenery_root = Node3D.new()
	_scenery_root.name = "Scenery"
	add_child(_scenery_root)
	TerrainDressing.build(_scenery_root, _terrain_root, keep_clear)
	_party_marker = Node3D.new()
	_party_marker.name = "Party"
	add_child(_party_marker)
	_rider = ModelLibrary.unit(&"commander")
	_rider.scale = Vector3.ONE * GROUP_UNIT_SCALE
	_party_marker.add_child(_rider)
	WorldFilter.outline_unit(_rider, false) # the path preview starts here and must not cover it
	_party_marker.add_child(PrimitiveModels.base_ring(Palette.shared().player, 0.48))
	_party_marker.position = _stand_at(state.party_pos)
	_last_marker_pos = _party_marker.position
	refresh_objects()
	camera_rig.bounds = Rect2(0.0, 0.0, state.grid.width, state.grid.height)
	camera_rig.focus_on(_party_marker.position)
	state_changed.emit()


## Redraws the map objects (call after a beaten enemy group or encounter has left). Scenes that would look the same
## stay: building them all on every move would make the walk stutter.
func refresh_objects() -> void:
	var old := _object_nodes.duplicate()
	_object_nodes.clear()
	for object_id: int in state.objects:
		var entry: Dictionary = state.objects[object_id]
		var node: Node3D = old.get(object_id)
		if node != null and _can_stay(node, entry):
			old.erase(object_id)
			_object_nodes[object_id] = node
			continue
		node = _make_object(entry)
		node.set_meta("object_type", entry["type"])
		node.set_meta("model", String(node.name))
		_objects_root.add_child(node)
		_outline_enemy(node)
		node.position = _stand_at(state.get_object_pos(object_id))
		_object_nodes[object_id] = node
	for node: Node3D in old.values():
		node.queue_free()


## The enemy of a guard or an encounter has the red outline it has in battle, so it is found from afar.
func _outline_enemy(object: Node3D) -> void:
	var figure := object.get_node_or_null(^"Unit" if object.get_meta("object_type") == Ids.OBJECT_ENEMY_GROUP else ^"Enemy/Unit") as Node3D
	if figure != null:
		WorldFilter.outline_unit(figure, true)


## Landmarks never change, and of an encounter only the threat does.
func _can_stay(node: Node3D, entry: Dictionary) -> bool:
	if node.get_parent() != _objects_root:
		return false # drawn for an earlier state
	match entry["type"]:
		Ids.OBJECT_LANDMARK:
			return true
		Ids.OBJECT_ENCOUNTER:
			return node.get_meta("threat") == _encounter_threat(entry["encounter_id"])
	return false


func _encounter_threat(encounter_id: StringName) -> StringName:
	return threat_of(_encounter_enemies(encounter_id), GameManager.get_content(), GameManager.game)


func _encounter_enemies(encounter_id: StringName) -> Array[StringName]:
	var definition := GameManager.get_content().encounters.get_by_id(encounter_id) as EncounterData
	return EnemyArmy.ids_from({EnemyArmy.KEY: definition.army})


## The model of one map object.
func _make_object(entry: Dictionary) -> Node3D:
	match entry["type"]:
		Ids.OBJECT_ENEMY_GROUP:
			return _make_enemy_group(EnemyArmy.ids_from(entry))
		Ids.OBJECT_RED_CASTLE:
			return _make_castle(entry)
		Ids.OBJECT_ENCOUNTER:
			return _make_encounter(entry["encounter_id"])
		_:
			return ModelLibrary.object(entry)


## The city the last battle is fought for (red_castle in the rules), with a light that shows it from far off.
func _make_castle(entry: Dictionary) -> Node3D:
	var castle := Node3D.new()
	castle.name = "RedCastle" # the object type; its name on screen comes from the look
	castle.add_child(ModelLibrary.object(entry))
	castle.add_child(_castle_beacon())
	return castle


## A soft red shaft of light over the city's castle. It ignores fog, so the goal stands out at any distance.
func _castle_beacon() -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.45
	mesh.bottom_radius = 0.2
	mesh.height = BEACON_HEIGHT
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := _preview_material(Color(Palette.shared().enemy, 0.45))
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	mesh.material = material
	var beacon := MeshInstance3D.new()
	beacon.name = "Beacon"
	beacon.mesh = mesh
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.position = Vector3(0.0, 1.6 + BEACON_HEIGHT * 0.5, -1.05) # over the castle inside the walls
	return beacon


## The region the party marker is in right now (it lags behind the state while walking), and its name. Empty on a
## map without regions.
func get_marker_region_name() -> String:
	if state == null or _party_marker == null:
		return ""
	var tile := OverworldState.tile_of(Vector2(_party_marker.position.x, _party_marker.position.z))
	return state.region_names.get(state.region_at(tile), "")


## Music and noise of the region the party marker is in, or the base's music while its screen is open (M21-T3).
## Only for the running game: the map behind the menus (MapBackdrop) is silent. Named on a change only, so a scene
## that is on its way out does not take the music back from the next one.
func _play_place_sound() -> void:
	if GameManager.game == null or state != GameManager.game.overworld or _party_marker == null:
		return
	var tile := OverworldState.tile_of(Vector2(_party_marker.position.x, _party_marker.position.z))
	var heard := [state.region_at(tile), hud.base_screen.visible]
	if heard == _heard:
		return
	_heard = heard
	if heard[1]:
		PlaceSound.recruit(heard[0])
	else:
		PlaceSound.explore(heard[0])


## The strongest unit of the group on a red ring, with a flag in the colour of the threat it poses.
func _make_enemy_group(enemy_ids: Array) -> Node3D:
	var strongest := _strongest_of(enemy_ids)
	var footprint: int = (GameManager.get_content().units.get_by_id(strongest) as UnitTypeData).size
	var group := _make_enemy(enemy_ids, GROUP_UNIT_SCALE * (1.0 + BIG_UNIT_GROWTH * (footprint - 1)))
	group.name = "EnemyGroup"
	return group


## An encounter (4d.4): its scene from data/visuals/encounters with the strongest enemy in it, marked like an enemy
## group. Without a look it is the enemy alone.
func _make_encounter(encounter_id: StringName) -> Node3D:
	var look := Visuals.shared().encounters.get_by_id(encounter_id) as EncounterLook
	var encounter := Node3D.new()
	encounter.name = "Encounter"
	encounter.set_meta("threat", _encounter_threat(encounter_id))
	encounter.add_child(ModelLibrary.scene(look))
	var enemy := _make_enemy(_encounter_enemies(encounter_id), look.enemy_scale if look != null else 1.0)
	encounter.add_child(enemy)
	if look != null:
		enemy.position = look.enemy_position
		enemy.get_node("Unit").rotation_degrees.y = look.enemy_turn
	return encounter


## The strongest of these units, `figure_scale` times its own size, with the red ring and the threat flag.
## Without a running game there is nothing to compare with and the flag is plain red.
func _make_enemy(enemy_ids: Array, figure_scale: float) -> Node3D:
	var threat := threat_of(enemy_ids, GameManager.get_content(), GameManager.game)
	var enemy := Node3D.new()
	enemy.name = "Enemy"
	var figure := ModelLibrary.unit(_strongest_of(enemy_ids))
	figure.scale *= figure_scale
	enemy.add_child(figure)
	enemy.add_child(PrimitiveModels.base_ring(Palette.shared().enemy))
	var flag := PrimitiveModels.flag(Palette.shared().enemy if threat == &"" else THREAT_COLORS[threat])
	flag.position = Vector3(-0.38, 0.0, -0.2)
	enemy.add_child(flag)
	return enemy


func _strongest_of(enemy_ids: Array) -> StringName:
	var content := GameManager.get_content()
	var strongest: StringName = enemy_ids[0]
	var best := -1
	for enemy_id: StringName in enemy_ids:
		var creature := PowerRating.creature_power(content.units.get_by_id(enemy_id) as UnitTypeData, content.rules)
		if creature > best:
			best = creature
			strongest = enemy_id
	return strongest


## The PowerRating.THREAT_* of an enemy group against the player's army (the flag colour and the tooltip),
## or &"" when there is no game to compare with. `allies`: stacks that would help in this fight.
static func threat_of(enemy_ids: Array, content: Content, game: GameState,
		allies: Array[StackState] = []) -> StringName:
	if game == null or game.commander == null:
		return &""
	var power := 0.0
	for enemy_id: StringName in enemy_ids:
		power += PowerRating.creature_power(content.units.get_by_id(enemy_id) as UnitTypeData, content.rules)
	var own := PowerRating.army_power(game.army, game.commander, 1.0, game.collection.get_slot_counts(), content.rules,
		Ids.ARENA_OVERWORLD, allies)
	return PowerRating.threat_label(power, own, content.rules)


func _process(delta: float) -> void:
	_play_place_sound()
	if _rider == null or not is_instance_valid(_rider):
		return
	var walking := _move_tween != null and _move_tween.is_running()
	var clip := UnitLook.CLIP_WALK if walking else UnitLook.CLIP_IDLE
	var rider_model := _rider as ModelLibrary.UnitModel
	if rider_model.current != clip:
		rider_model.play(clip)
	if walking:
		_walk_time += delta
		_rider.position.y = absf(sin(_walk_time * BOB_SPEED)) * BOB_HEIGHT
		var step := _party_marker.position - _last_marker_pos
		if Vector2(step.x, step.z).length_squared() > 0.000001:
			_rider.rotation.y = atan2(step.x, step.z)
		_sound_step(Vector2(step.x, step.z).length())
	else:
		_rider.position.y = 0.0
	_last_marker_pos = _party_marker.position


## A step on the ground under the party, each time it has walked far enough.
func _sound_step(walked: float) -> void:
	_since_step += walked
	if _since_step < STEP_SOUND_EVERY:
		return
	_since_step = 0.0
	var tile := OverworldState.tile_of(Vector2(_party_marker.position.x, _party_marker.position.z))
	Audio.play(STEP_SOUNDS.get(state.terrain.get(tile, &""), &"step_grass"))


## Walks the party marker along the path of a move's party_moved event and makes the camera follow it.
## Events of other types only decide which signal follows the walk. The state is already final; this only
## animates.
func play_events(events: Array[Dictionary]) -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	var path := PackedVector2Array()
	var reached := Signal() ## Sent with reached_id when the walk ends; null when it ends at nothing.
	var reached_id: Variant = -1 ## Or the loot of a destroyed group.
	var stopped_short := false ## Out of stamina: heard when the walk ends.
	for event in events:
		match event["type"]:
			OverworldState.EVENT_PARTY_MOVED:
				path = event["path"]
			OverworldState.EVENT_MOVE_STOPPED:
				stopped_short = true
			OverworldState.EVENT_ENEMY_ZONE_ENTERED:
				reached = enemy_group_reached
				reached_id = event["object_id"]
			OverworldState.EVENT_GROUP_DESTROYED:
				reached = enemy_group_destroyed
				reached_id = event["loot"]
			OverworldState.EVENT_OBJECT_REACHED:
				reached = arrival_signal(event["object_type"])
				reached_id = event["object_id"]
	var points := _ground_points(path)
	if points.size() >= 2:
		_move_tween = create_tween()
		_party_marker.position = _stand_at(points[0])
		_last_marker_pos = _party_marker.position
		for i in range(1, points.size()):
			_move_tween.tween_property(_party_marker, "position", _stand_at(points[i]),
				STEP_SECONDS * points[i - 1].distance_to(points[i]))
		camera_rig.follow(_party_marker)
		if stopped_short:
			_move_tween.finished.connect(Audio.play.bind(&"out_of_stamina"))
		if not reached.is_null():
			_arriving = true
			_move_tween.finished.connect(func() -> void:
				_arriving = false
				reached.emit(reached_id))
		elif _crosses_regions(points):
			_move_tween.finished.connect(region_crossed.emit)
	elif not reached.is_null(): # a battle on End Day: nobody walks, and the button's own work ends first
		_arriving = true
		(func() -> void:
			_arriving = false
			reached.emit(reached_id)).call_deferred()
	refresh_objects()
	state_changed.emit()


## The signal for the party standing on an object of this type; a null Signal for one where nothing happens.
func arrival_signal(object_type: StringName) -> Signal:
	match object_type:
		Ids.OBJECT_ENEMY_GROUP:
			return enemy_group_reached
		Ids.OBJECT_ENCOUNTER:
			return encounter_reached
		Ids.OBJECT_DUNGEON_ENTRANCE:
			return dungeon_entrance_reached
		Ids.OBJECT_TOWN:
			return base_reached
		Ids.OBJECT_RED_CASTLE:
			return castle_reached
	return Signal()


func _crosses_regions(points: PackedVector2Array) -> bool:
	var first := state.region_at(OverworldState.tile_of(points[0]))
	for point in points:
		if state.region_at(OverworldState.tile_of(point)) != first:
			return true
	return false


## Glides the camera to the base for its screen, into the middle of what a panel on the left `covered` pixels wide leaves
## free. OverworldCamera.leave_place() goes back.
func show_base(covered: float) -> void:
	for object_id: int in state.objects:
		if state.objects[object_id]["type"] == Ids.OBJECT_TOWN:
			camera_rig.show_place(_stand_at(state.get_object_pos(object_id)), BASE_DISTANCE, covered)
			return


## True while the party is walking into an enemy group or a dungeon entrance: no new move until it arrives.
func is_arriving() -> bool:
	return _arriving


## Ends the day (new day, full stamina) and refreshes the HUD; a group that was chasing the party may catch it. Fails like
## OverworldState.end_day, and while the party walks into a battle.
func end_day() -> ActionResult:
	if _arriving:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var result := GameManager.game.end_day(GameManager.get_content()) if _is_running_game() else state.end_day(army, rules, commander)
	if result.ok:
		mouse_input.clear_preview()
		day_started.emit(state.day)
		if result.events[-1]["type"] == OverworldState.EVENT_ENEMY_ZONE_ENTERED:
			play_events(result.events)
		else: # a walk that is still being shown goes on
			refresh_objects()
			state_changed.emit()
	return result


## Moves the party: in the running game the enemy groups move too (GameState.move_party).
func move_party(target: Vector2) -> ActionResult:
	return GameManager.game.move_party(target, GameManager.get_content()) if _is_running_game() else state.move_party_to(target)


## False for a map shown without a game (the demo scene, tests).
func _is_running_game() -> bool:
	return GameManager.game != null and state == GameManager.game.overworld


## Draws the path preview of an OverworldInput preview: a line along the path, green as far as today's
## stamina pays for it and red beyond, a ring on the target and the total cost over it.
## An empty preview removes the drawing.
func show_preview(preview: Dictionary) -> void:
	if _preview_root != null:
		remove_child(_preview_root)
		_preview_root.queue_free()
		_preview_root = null
	if preview.is_empty():
		return
	_preview_root = Node3D.new()
	_preview_root.name = "PathPreview"
	add_child(_preview_root)
	var path: PackedVector2Array = preview["path"]
	var affordable: PackedVector2Array = preview["affordable"]
	var beyond := PackedVector2Array([affordable[-1]])
	beyond.append_array(path.slice(affordable.size() - 1))
	_draw_line(affordable, PREVIEW_REACHABLE, "Reachable")
	_draw_line(beyond, PREVIEW_UNREACHABLE, "Beyond")
	var color := PREVIEW_REACHABLE if preview["reachable"] else PREVIEW_UNREACHABLE
	var end := path[-1]
	var ring := MeshInstance3D.new()
	ring.name = "Target"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.24
	torus.outer_radius = 0.34
	torus.material = _preview_material(color)
	ring.mesh = torus
	WorldFilter.draw_over(ring)
	_preview_root.add_child(ring)
	ring.position = _stand_at(end) + Vector3(0.0, 0.06, 0.0)
	var label := Label3D.new()
	label.name = "CostLabel"
	label.text = "Cost %s" % OverworldHud.format_stamina(preview["cost"])
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 64
	label.pixel_size = 0.01
	label.outline_size = 16
	label.modulate = color
	_preview_root.add_child(label)
	label.position = _stand_at(end) + Vector3(0.0, 1.6, 0.0)


## Tile under a screen position, or (-1, -1) when the ray misses the ground or the map.
func tile_at_screen(screen_position: Vector2) -> Vector2i:
	var point := point_at_screen(screen_position)
	return NO_TILE if point == NO_POINT else OverworldState.tile_of(point)


## Ground point (world units) under a screen position: the position of a map object when its box is under
## the cursor, else where the ray meets the ground. NO_POINT when it misses the map.
func point_at_screen(screen_position: Vector2) -> Vector2:
	if state == null:
		return NO_POINT
	var camera := camera_rig.camera
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	if direction.y >= -0.0001:
		return NO_POINT
	var clicked := object_at_screen(screen_position)
	if clicked != -1:
		return state.get_object_pos(clicked)
	var point := _terrain_root.raycast(origin, direction, NO_POINT)
	return point if point != NO_POINT and state.grid.in_bounds(OverworldState.tile_of(point)) else NO_POINT


## Id of the nearest map object whose box is under a screen position, or -1.
func object_at_screen(screen_position: Vector2) -> int:
	if state == null:
		return -1
	var camera := camera_rig.camera
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	var nearest := INF
	var found := -1
	for object_id: int in _object_nodes:
		var size: Vector3 = PICK_SIZE[state.objects[object_id]["type"]]
		var bounds := AABB(_object_nodes[object_id].position - Vector3(size.x, 0.0, size.z) * 0.5, size)
		var hit: Variant = bounds.intersects_ray(origin, direction)
		if hit != null and origin.distance_to(hit) < nearest:
			nearest = origin.distance_to(hit)
			found = object_id
	return found


## The path with extra points so no piece is longer than WALK_SAMPLE.
func _ground_points(path: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in path.size():
		if i > 0:
			var pieces := ceili(path[i - 1].distance_to(path[i]) / WALK_SAMPLE)
			for piece in range(1, pieces):
				points.append(path[i - 1].lerp(path[i], float(piece) / pieces))
			if pieces == 0:
				continue
		points.append(path[i])
	return points


## A flat ribbon along a path, lying on the ground. Draws nothing for a path without length.
func _draw_line(path: PackedVector2Array, color: Color, line_name: String) -> void:
	var points := _ground_points(path)
	if points.size() < 2:
		return
	var line := Node3D.new()
	line.name = line_name
	_preview_root.add_child(line)
	var material := _preview_material(color)
	for i in range(1, points.size()):
		var a := _stand_at(points[i - 1])
		var b := _stand_at(points[i])
		var height := maxf(a.y, b.y) + 0.04
		a.y = height
		b.y = height
		var mesh := BoxMesh.new()
		mesh.size = Vector3(PATH_WIDTH, 0.04, a.distance_to(b) + PATH_WIDTH * 0.5)
		mesh.material = material
		var piece := MeshInstance3D.new()
		piece.mesh = mesh
		WorldFilter.draw_over(piece)
		line.add_child(piece)
		piece.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5)


func _preview_material(color: Color) -> StandardMaterial3D:
	var material := _material(color)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


## A point on top of the ground.
func _stand_at(point: Vector2) -> Vector3:
	return Vector3(point.x, _terrain_root.height_at(point), point.y)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
