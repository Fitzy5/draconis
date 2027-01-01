class_name OverworldView
extends Node3D
## Draws an OverworldState in 3D: a smooth ground with road and water (TerrainView) and its scenery
## (TerrainDressing), a placeholder model per map object and the commander on a horse for the party
## (ModelLibrary, M15-T2). It only displays state; all rules stay in OverworldState.
## The tiles are hexes that are not drawn: a point (x, y) of OverworldState is at world (x, 0, y), +x is east, +y is south.
## Clicks are handled by OverworldInput (path preview, second click moves); the HUD (OverworldHud)
## shows the commander, stamina, resources and the buttons, and a tooltip over map objects.
## Opened without a state (F6, or by SceneRouter), it asks GameManager for the running game (starting one if
## there is none); then walking into an enemy group's zone emits enemy_group_reached once the walk has ended, and
## GameManager opens the battle (M5-T4); stopping on a dungeon entrance emits dungeon_entrance_reached and
## GameManager opens the dungeon (M6-T1).

## Sent after the state changed (a move, End Day, a new state shown) so the HUD can refresh.
signal state_changed
## A line for the HUD about what is being shown right now (a chase, a strike, a battle that starts).
signal said(text: String)
## The party walked into an enemy group's zone (sent when the walk animation ends).
signal enemy_group_reached(object_id: int)
## Strikes killed a whole enemy group, so there is no battle (sent when the walk ends). GameManager shows the reward.
signal enemy_group_destroyed(loot: GameState.Loot)
## The party stopped on an encounter (sent when the walk ends, or on a click on the one it stands on). GameManager opens
## its panel (M22-T7).
signal encounter_reached(object_id: int)
## The party stopped on a landmark (sent when the walk ends). GameManager takes what it holds.
signal landmark_reached(object_id: int)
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
## End Day began a new day (sent before state_changed). GameManager restocks the base and pays the daily gold (GameState.on_new_day), or ends a game that is out of time.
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
	Ids.OBJECT_DUNGEON_ENTRANCE: Vector3(1.8, 1.2, 1.4),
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
## Icon over a landmark that holds something, by MapEvent kind.
const EVENT_MARKS: Dictionary[StringName, String] = {
	MapEvent.TREASURE: Glyph.GOLD, MapEvent.RECRUITS: Glyph.STACK, MapEvent.XP: "★",
}
const EVENT_MARK_HEIGHT := 1.9 ## Over the ground [PLACEHOLDER].
const GROUP_UNIT_SCALE := 1.3 ## A group's figure is drawn larger so it reads from the map camera.
const BIG_UNIT_GROWTH := 0.25 ## Extra size per footprint tile, so a dragon reads bigger than a goblin.
const BOB_HEIGHT := 0.07 ## The rider's walk bob.
const BOB_SPEED := 14.0
const BEACON_HEIGHT := 9.0 ## The red light over the city, seen from far off.
const PREVIEW_REACHABLE := Color(0.2, 0.9, 0.3, 0.8) ## Path step paid for by today's stamina.
const NOTICE_HEIGHT := 2.1 ## Of a group's NoticeMarker over the ground; more for a bigger figure [PLACEHOLDER].
const RANGE_PIECES := 96
const RANGE_WIDTH := 0.12
const STRIKE_LUNGE := 0.8 ## World units the rider rides at the group it strikes.
const STRIKE_SECONDS := 0.3 ## Until the blow lands.
const FALLEN_SECONDS := 1.1 ## How long the number of the fallen stays before the battle.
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
var _groups_tween: Tween ## Moves _walked on while _group_walks are shown.
var _group_walks: Dictionary[int, GroupWalk] = {} ## What the enemy groups do during the walk being shown.
var _walked := 0.0 ## World units of that walk shown so far.
var _fallen_group: Node3D ## A group the party's strike will kill at the end of the walk: gone from the state already.
var _striking := false ## The rider is striking a group.
var _pointed_root: Node3D ## Notice range and home of the group under the mouse.
var _pointed := [] ## Group and place _pointed_root was drawn for.
var _arriving := false ## Walking into an enemy group or entrance whose signal is still to come.
var _preview_root: Node3D
var _heard: Array = [] ## Region and base screen the music was last set for.

@onready var camera_rig: OverworldCamera = $OverworldCamera
@onready var mouse_input: OverworldInput = $OverworldInput
@onready var hud: OverworldHud = $OverworldHud
@onready var day_cycle: DayCycle = $DayCycle


func _ready() -> void:
	mouse_input.view = self
	mouse_input.preview_changed.connect(show_preview)
	hud.bind(self)
	if state == null:
		GameManager.attach_overworld(self)


## Ground position of a tile's centre.
static func tile_to_world(tile: Vector2i) -> Vector3:
	var centre := OverworldState.tile_centre(tile)
	return Vector3(centre.x, 0.0, centre.y)


static func world_to_tile(position: Vector3) -> Vector2i:
	return OverworldState.tile_of(Vector2(position.x, position.z))


## Draws a state. Rebuilds everything, puts the party marker where the party is and centres the camera on it.
func show_state(new_state: OverworldState) -> void:
	state = new_state
	for child in get_children():
		if child == _terrain_root or child == _scenery_root or child == _objects_root or child == _party_marker or child == _preview_root:
			child.queue_free()
	mouse_input.clear_preview()
	_end_group_walks()
	point_at_group(-1)
	_arriving = false
	_striking = false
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
	_scenery_root.add_child(ViewCulling.new(camera_rig.camera, _objects_root, _scenery_root))
	_party_marker = Node3D.new()
	_party_marker.name = "Party"
	add_child(_party_marker)
	_rider = ModelLibrary.unit(commander.type.id if commander != null else &"commander")
	_rider.scale = Vector3.ONE * GROUP_UNIT_SCALE
	_party_marker.add_child(_rider)
	WorldFilter.outline_unit(_rider, false) # the path preview starts here and must not cover it
	_party_marker.add_child(PrimitiveModels.base_ring(Palette.shared().player, 0.48))
	_party_marker.position = _stand_at(state.party_pos)
	_last_marker_pos = _party_marker.position
	refresh_objects()
	camera_rig.bounds = Rect2(0.0, 0.0, state.grid.width + 0.5, state.grid.height)
	camera_rig.focus_on(_party_marker.position)
	state_changed.emit()


## Redraws the map objects (call after a beaten enemy group or encounter has left). Models that would look the same
## stay and only get their place, flag and notice marker: building them again on every move froze the start of the walk.
func refresh_objects() -> void:
	var old := _object_nodes.duplicate()
	var own_power := _own_power(GameManager.get_content(), GameManager.game)
	_object_nodes.clear()
	for object_id: int in state.objects:
		var entry: Dictionary = state.objects[object_id]
		var node: Node3D = old.get(object_id)
		var model_key := _model_key(entry)
		if node != null and node.get_parent() == _objects_root and node.get_meta("model_key") == model_key:
			old.erase(object_id)
		else:
			node = _make_object(entry)
			node.set_meta("object_type", entry["type"])
			node.set_meta("model", String(node.name))
			node.set_meta("model_key", model_key)
			_objects_root.add_child(node)
			_outline_enemy(node)
			node.position = _stand_at(state.get_object_pos(object_id))
		_object_nodes[object_id] = node
		_show_threat(node, entry, own_power)
		if state.marches.has(object_id):
			if not _group_walks.has(object_id): # else _show_groups() moves it on from where it is seen now
				node.position = _stand_at(state.get_object_pos(object_id))
			node.remove_meta("mode") # what it did in an earlier walk is not news
			_show_notice(object_id)
	for node: Node3D in old.values():
		node.queue_free()
	_show_groups() # a walk that is still being shown goes on


## The enemy of a guard or an encounter has the red outline it has in battle, so it is found from afar.
func _outline_enemy(object: Node3D) -> void:
	var figure := object.get_node_or_null(^"Unit" if object.get_meta("object_type") == Ids.OBJECT_ENEMY_GROUP else ^"Enemy/Unit") as Node3D
	if figure != null:
		WorldFilter.outline_unit(figure, true)


## Everything the model of a map object is made from, except the flag of an enemy: with the same key it can stay.
func _model_key(entry: Dictionary) -> Array:
	var key := [entry["type"]]
	match entry["type"]:
		Ids.OBJECT_ENEMY_GROUP:
			key.append(EnemyArmy.ids_from(entry))
		Ids.OBJECT_ENCOUNTER:
			key.append(StringName(entry["encounter_id"]))
		Ids.OBJECT_LANDMARK:
			key.append(StringName(entry["landmark_id"]))
			key.append(MapEvent.open_kind(entry))
		Ids.OBJECT_DUNGEON_ENTRANCE:
			key.append(StringName(entry.get("dungeon_id", "")))
		_:
			key.append(Visuals.object_look_id(entry))
	if entry["type"] == Ids.OBJECT_TOWN and _is_running_game():
		key.append(Ids.BUILDINGS.map(GameManager.game.settlement.has_building))
	return key


## The flag of an enemy group or encounter in the colour of the threat it poses to an army of `own_power`. Without a
## running game there is nothing to compare with (own_power is below 0) and the flag is plain red.
func _show_threat(object: Node3D, entry: Dictionary, own_power: float) -> void:
	var enemy: Node3D
	match entry["type"]:
		Ids.OBJECT_ENEMY_GROUP:
			enemy = object
		Ids.OBJECT_ENCOUNTER:
			enemy = object.get_node(^"Enemy")
		_:
			return
	var color := Palette.shared().enemy
	if own_power >= 0.0:
		color = THREAT_COLORS[PowerRating.threat_label(enemy.get_meta("power"), own_power, GameManager.get_content().rules)]
	var flag := enemy.get_node_or_null(^"Flag") as Node3D
	if flag != null:
		if flag.get_meta("color") == color:
			return
		enemy.remove_child(flag)
		flag.queue_free()
	flag = PrimitiveModels.flag(color)
	flag.position = Vector3(-0.38, 0.0, -0.2)
	enemy.add_child(flag)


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
		Ids.OBJECT_TOWN:
			return _make_base(entry)
		Ids.OBJECT_LANDMARK:
			return _make_landmark(entry)
		_:
			return ModelLibrary.object(entry)


## The scenery, with an icon over it while there is something to take.
func _make_landmark(entry: Dictionary) -> Node3D:
	var landmark := ModelLibrary.object(entry)
	var kind := MapEvent.open_kind(entry)
	if kind != &"":
		var mark := _world_label(EVENT_MARKS[kind], Palette.shared().menu_accent)
		mark.name = "EventMark"
		landmark.add_child(mark)
		mark.position.y = EVENT_MARK_HEIGHT
	return landmark


## The player's base with the buildings that stand: its scene has a node named after each building that is bought.
func _make_base(entry: Dictionary) -> Node3D:
	var base := ModelLibrary.object(entry)
	if _is_running_game():
		for building_id in Ids.BUILDINGS:
			var part := base.find_child(building_id, true, false) as Node3D
			if part != null:
				part.visible = GameManager.game.settlement.has_building(building_id)
	return base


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
	beacon.position = Vector3(0.0, 4.5 + BEACON_HEIGHT * 0.5, -1.05) # from the spire of the castle inside the walls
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
	var marker := NoticeMarker.new(GameManager.get_content().rules)
	marker.position.y = NOTICE_HEIGHT + 0.5 * (footprint - 1)
	group.add_child(marker)
	return group


## An encounter (4d.4): its scene from data/visuals/encounters with the strongest enemy in it, marked like an enemy
## group. Without a look it is the enemy alone.
func _make_encounter(encounter_id: StringName) -> Node3D:
	var look := Visuals.shared().encounters.get_by_id(encounter_id) as EncounterLook
	var encounter := Node3D.new()
	encounter.name = "Encounter"
	encounter.add_child(ModelLibrary.scene(look))
	var enemy := _make_enemy(_encounter_enemies(encounter_id), look.enemy_scale if look != null else 1.0)
	encounter.add_child(enemy)
	if look != null:
		enemy.position = look.enemy_position
		enemy.get_node("Unit").rotation_degrees.y = look.enemy_turn
	return encounter


## The strongest of these units, `figure_scale` times its own size, with the red ring. _show_threat() adds the flag.
func _make_enemy(enemy_ids: Array, figure_scale: float) -> Node3D:
	var enemy := Node3D.new()
	enemy.name = "Enemy"
	enemy.set_meta("power", _enemy_power(enemy_ids, GameManager.get_content())) # counted once, it takes long
	var figure := ModelLibrary.unit(_strongest_of(enemy_ids))
	figure.scale *= figure_scale
	ModelLibrary.rest_off_screen(figure)
	enemy.add_child(figure)
	enemy.add_child(PrimitiveModels.base_ring(Palette.shared().enemy))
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
	var own := _own_power(content, game, allies)
	return &"" if own < 0.0 else PowerRating.threat_label(_enemy_power(enemy_ids, content), own, content.rules)


static func _enemy_power(enemy_ids: Array, content: Content) -> float:
	var ids: Array[StringName] = []
	ids.assign(enemy_ids)
	return PowerRating.group_power(GameState.make_enemy_stacks(ids, content), content.rules)


## The power of the player's army on the map; below 0 without a game.
static func _own_power(content: Content, game: GameState, allies: Array[StackState] = []) -> float:
	if game == null or game.commander == null:
		return -1.0
	return PowerRating.army_power(game.army, game.commander, game.collection.get_average_tier(content.cards), content.rules,
		Ids.ARENA_OVERWORLD, allies)


func _process(delta: float) -> void:
	_play_place_sound()
	_show_groups()
	if _rider == null or not is_instance_valid(_rider) or _striking:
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
	_end_group_walks()
	_group_walks = GroupWalk.read(events, state)
	var battle: Dictionary = {} ## Its enemy_zone_entered event.
	var strike: Dictionary = {} ## The party's group_struck event.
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
				battle = event
			OverworldState.EVENT_GROUP_STRUCK:
				strike = event
			OverworldState.EVENT_GROUP_DESTROYED:
				_fallen_group = _object_nodes.get(event["object_id"])
				_object_nodes.erase(event["object_id"])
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
		_walk_groups(_length_of(points))
		if stopped_short:
			_move_tween.finished.connect(Audio.play.bind(&"out_of_stamina"))
		if not reached.is_null():
			_arriving = true
			_move_tween.finished.connect(_arrive.bind(reached, reached_id, battle, strike))
		elif _crosses_regions(points):
			_move_tween.finished.connect(region_crossed.emit)
	elif not reached.is_null(): # a battle on End Day: nobody walks, and the button's own work ends first
		_arriving = true
		var chaser: GroupWalk = _group_walks.get(reached_id)
		_group_walks.clear() # the others are where the new day finds them
		if chaser != null and chaser.has_moved():
			_group_walks[reached_id] = chaser
			_walk_groups(chaser.use_own_length())
			_groups_tween.finished.connect(_arrive.bind(reached, reached_id, battle, strike))
		else:
			_arrive.bind(reached, reached_id, battle, strike).call_deferred()
	refresh_objects()
	state_changed.emit()


## The walk has ended at something: the strike is shown, if there was one, then the signal goes out.
func _arrive(reached: Signal, reached_id: Variant, battle: Dictionary, strike: Dictionary) -> void:
	_end_group_walks(strike.is_empty())
	if not strike.is_empty():
		await _show_strike(strike)
	elif not battle.is_empty():
		match battle["cause"]:
			OverworldState.CAUSE_SEEN:
				said.emit("They have seen you! To battle...")
			OverworldState.CAUSE_CHASE:
				said.emit("They caught you! To battle...")
			_:
				said.emit("Enemies! To battle...")
	_arriving = false
	reached.emit(reached_id)


## The rider rides at the group and strikes, and the number of the fallen rises over it.
func _show_strike(strike: Dictionary) -> void:
	var fallen := 0
	for count: int in strike["killed"].values():
		fallen += count
	var left: int = strike["left"]
	var group := _fallen_group if _fallen_group != null else _object_nodes[strike["object_id"]]
	var way := group.position - _party_marker.position
	way.y = 0.0
	_striking = true
	_rider.position.y = 0.0
	_turn(_rider, way)
	(_rider as ModelLibrary.UnitModel).play(UnitLook.CLIP_ATTACK)
	Audio.play(&"swing_sword")
	var ride := create_tween()
	ride.tween_property(_rider, "position", way.limit_length(STRIKE_LUNGE), STRIKE_SECONDS).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await ride.finished
	if not is_instance_valid(group): # drawn anew meanwhile (the threat flags follow the army)
		group = _object_nodes[strike["object_id"]]
	(group.get_node("Unit") as ModelLibrary.UnitModel).play(UnitLook.CLIP_HIT if left > 0 else UnitLook.CLIP_DEATH)
	Audio.play(&"hit_slash")
	said.emit("You strike first: %d fall, %d left. To battle..." % [fallen, left] if left > 0 else "You strike first: all %d fall" % fallen)
	var number := _world_label("%d fall" % fallen, Palette.shared().menu_accent)
	number.pixel_size *= 1.6
	group.add_child(number)
	group.get_node("Notice").hide() # the number takes its place
	number.position.y = NOTICE_HEIGHT * 0.7
	var back := create_tween().set_parallel()
	back.tween_property(_rider, "position", Vector3.ZERO, STRIKE_SECONDS * 2.0)
	back.tween_property(number, "position:y", NOTICE_HEIGHT * 1.4, FALLEN_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	await back.finished
	if is_instance_valid(number):
		number.queue_free()
	_striking = false
	_drop_fallen_group()


## Shows _group_walks while the party walks `length` world units.
func _walk_groups(length: float) -> void:
	_walked = 0.0
	_groups_tween = create_tween()
	_groups_tween.tween_property(self, "_walked", length, STEP_SECONDS * length)
	_groups_tween.finished.connect(_end_group_walks.bind(false))


## Puts the groups where they are at this moment of the walk being shown.
func _show_groups() -> void:
	for object_id in _group_walks:
		var walk := _group_walks[object_id]
		var group: Node3D = _object_nodes.get(object_id, _fallen_group)
		if group == null:
			continue
		var marker := group.get_node("Notice") as NoticeMarker
		var march: EnemyMarch = state.marches.get(object_id)
		var mode := walk.mode_at(_walked)
		_announce_chase(group, mode)
		marker.show_notice(walk.meter_at(_walked, march.meter.value if march != null else 0.0), mode)
		if not walk.has_moved():
			continue
		var place := _stand_at(walk.position_at(_walked))
		var figure := group.get_node("Unit") as ModelLibrary.UnitModel
		_turn(figure, place - group.position)
		group.position = place
		var clip := UnitLook.CLIP_WALK if walk.is_moving(_walked) else UnitLook.CLIP_IDLE
		if figure.current != clip:
			figure.play(clip)


## The marker of a group as the state has it now.
func _show_notice(object_id: int) -> void:
	var march := state.marches[object_id]
	(_object_nodes[object_id].get_node("Notice") as NoticeMarker).show_notice(march.meter.value, march.mode)


func _announce_chase(group: Node3D, mode: EnemyMarch.Mode) -> void:
	var before: EnemyMarch.Mode = group.get_meta("mode", mode)
	group.set_meta("mode", mode)
	if mode == before:
		return
	if mode == EnemyMarch.Mode.CHASING:
		Audio.play(&"turn_enemy")
		said.emit("They are after you!")
	elif before == EnemyMarch.Mode.CHASING:
		said.emit("They gave up the chase")


## The walk has been shown: the groups stand where the state has them.
func _end_group_walks(drop_fallen := true) -> void:
	if _groups_tween != null and _groups_tween.is_valid():
		_groups_tween.kill()
	_walked = INF
	_show_groups()
	for object_id in _group_walks:
		if _object_nodes.has(object_id) and state.marches.has(object_id):
			_show_notice(object_id)
	_group_walks.clear()
	if drop_fallen:
		_drop_fallen_group()


func _drop_fallen_group() -> void:
	if _fallen_group != null:
		_fallen_group.queue_free()
		_fallen_group = null


static func _turn(model: Node3D, way: Vector3) -> void:
	if Vector2(way.x, way.z).length_squared() > 0.000001:
		model.rotation.y = atan2(way.x, way.z)


static func _length_of(points: PackedVector2Array) -> float:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	return length


## Shows how far the enemy group under the mouse notices the party, and its home while it is away from it. -1 for none.
func point_at_group(object_id: int) -> void:
	var march: EnemyMarch = state.marches.get(object_id) if state != null else null
	var wanted := [object_id, _object_nodes[object_id].position] if march != null and _object_nodes.has(object_id) else []
	if wanted == _pointed:
		return
	_pointed = wanted
	if _pointed_root != null:
		_pointed_root.queue_free()
		_pointed_root = null
	if wanted.is_empty():
		return
	_pointed_root = Node3D.new()
	_pointed_root.name = "PointedGroup"
	add_child(_pointed_root)
	var centre := Vector2(wanted[1].x, wanted[1].z)
	_pointed_root.add_child(_range_ring(centre, GameManager.get_content().rules.notice_range[EnemyMarch.MAP],
		NoticeMarker.color_of(march.mode)))
	if march.pos.distance_to(march.home) >= 1.5: # closer, the label would cover the group
		var color := NoticeMarker.color_of(EnemyMarch.Mode.GOING_HOME)
		_pointed_root.add_child(_range_ring(march.home, 0.5, color))
		var label := _world_label("Home", color)
		_pointed_root.add_child(label)
		label.position = _stand_at(march.home) + Vector3(0.0, 0.8, 0.0)


## Where a map object is seen right now (a group may still be walking there), in world units.
func get_object_spot(object_id: int) -> Vector2:
	var node: Node3D = _object_nodes.get(object_id)
	return Vector2(node.position.x, node.position.z) if node != null else state.get_object_pos(object_id)


## True while enemy groups are seen walking.
func is_showing_walk() -> bool:
	return not _group_walks.is_empty()


func get_party_spot() -> Vector2:
	return Vector2(_party_marker.position.x, _party_marker.position.z)


## The color of the flag over an enemy group.
func get_threat_color(object_id: int) -> Color:
	var flag := _object_nodes[object_id].get_node_or_null(^"Flag") if _object_nodes.has(object_id) else null
	return flag.get_meta("color", Palette.shared().enemy) if flag != null else Palette.shared().enemy


## A thin circle that follows the ground, over the filter.
func _range_ring(centre: Vector2, radius: float, color: Color) -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	var material := _preview_material(color)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
	for i in RANGE_PIECES + 1:
		var out := Vector2.from_angle(TAU * i / RANGE_PIECES)
		var height := _terrain_root.height_at(centre + out * radius) + 0.08
		for edge: float in [radius - RANGE_WIDTH, radius]:
			var point := centre + out * edge
			mesh.surface_add_vertex(Vector3(point.x, height, point.y))
	mesh.surface_end()
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	WorldFilter.draw_over(ring)
	return ring


## The signal for the party standing on an object of this type; a null Signal for one where nothing happens.
func arrival_signal(object_type: StringName) -> Signal:
	match object_type:
		Ids.OBJECT_ENEMY_GROUP:
			return enemy_group_reached
		Ids.OBJECT_ENCOUNTER:
			return encounter_reached
		Ids.OBJECT_LANDMARK:
			return landmark_reached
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
	var result := GameManager.game.end_day(GameManager.get_content()) if _is_running_game() else state.end_day(rules, commander)
	if result.ok:
		mouse_input.clear_preview()
		_end_group_walks()
		day_started.emit(state.day)
		if _is_running_game() and GameManager.game.is_out_of_time(rules):
			return result # the game over screen is taking over
		day_cycle.play()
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
	var notice_color := NoticeMarker.color_of(EnemyMarch.Mode.AT_HOME)
	for point: Vector2 in preview["notice_points"]:
		_preview_root.add_child(_range_ring(point, 0.3, notice_color))
		var sign := _world_label(NoticeMarker.SIGNS[EnemyMarch.Mode.AT_HOME], notice_color)
		_preview_root.add_child(sign)
		sign.position = _stand_at(point) + Vector3(0.0, 0.7, 0.0)
	var label := _world_label(Glyph.STAMINA + "%s" % OverworldHud.format_stamina(preview["cost"]), color)
	label.name = "CostLabel"
	_preview_root.add_child(label)
	label.position = _stand_at(end) + Vector3(0.0, 1.6, 0.0)


func _world_label(text: String, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 64
	label.pixel_size = 0.01
	label.outline_size = 16
	label.modulate = color
	return label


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
