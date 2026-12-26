class_name EncounterTrigger
extends Area3D
## Enemies standing in a dungeon (M6-T2): their unit models, looking where the group looks, with their names over
## them, a faint red
## ring on the floor showing the zone, and an Area3D cylinder of the encounter's radius. When the first-person
## player (FpController) enters the zone, `touched` fires once with the encounter id; DungeonView then plays
## the transition and GameManager opens the battle. Which encounters exist and which are beaten is data and
## DungeonState: this node is built by DungeonView only for encounters that are not defeated.
## Where the group is and looks comes from its EnemyWatch: follow() shows it. show_losses() lets figures fall as their
## share of the group dies.

signal touched(encounter_id: StringName)

const ZONE_ALPHA := 0.16
## Unit models are sized for a tile of 1 world unit; these take them to the height of a person next to the player.
const MODEL_SCALE := 1.6
const LARGE_MODEL_SCALE := 2.3 ## For units of size 2.
const NAMES_HEIGHT := 2.4
const MAX_WALK_RATE := 2.5 ## The walk clip is not hurried more than this.
const FALLEN_SECONDS := 2.5 ## How long a fallen figure lies there.

var encounter_id: StringName = &""
var radius: float = 1.0
var fired := false
var _figures: Dictionary[StringName, Array] = {} ## Unit id -> the figures of that kind still standing.
var _figures_at_first: Dictionary[StringName, int] = {}


## Builds the zone and the enemy figures: one model per id in `enemy_ids`, with `enemy_names` over the group.
func setup(new_id: StringName, enemy_names: PackedStringArray, zone_radius: float, height: float,
		enemy_ids: Array = []) -> void:
	encounter_id = new_id
	radius = zone_radius
	name = "Encounter_%s" % new_id
	var shape := CollisionShape3D.new()
	shape.name = "Zone"
	var cylinder := CylinderShape3D.new()
	cylinder.radius = zone_radius
	cylinder.height = height
	shape.shape = cylinder
	shape.position = Vector3(0.0, height / 2.0, 0.0)
	add_child(shape)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var disc := CylinderMesh.new()
	disc.top_radius = zone_radius
	disc.bottom_radius = zone_radius
	disc.height = 0.02
	ring.mesh = disc
	ring.material_override = _material(Color(Palette.shared().enemy, ZONE_ALPHA))
	ring.position = Vector3(0.0, 0.08, 0.0)
	add_child(ring)
	var ids := enemy_ids.duplicate()
	ids.resize(enemy_names.size()) # a name without an id gets the plain stand-in figure
	var count := ids.size()
	var spread := EnemyWatch.figure_spread(count, zone_radius)
	for i in count:
		var figure := Node3D.new()
		figure.name = "Enemy_%d" % i
		var unit_id := StringName(str(ids[i]) if ids[i] != null else "")
		var model := ModelLibrary.unit(unit_id)
		var type := GameManager.get_content().units.get_by_id(unit_id) as UnitTypeData
		model.scale = Vector3.ONE * (LARGE_MODEL_SCALE if type != null and type.size > 1 else MODEL_SCALE)
		ModelLibrary.rest_off_screen(model)
		figure.add_child(model)
		var angle := PI / 2.0 + TAU * i / count # a pair stands side by side across an east-west corridor
		figure.position = Vector3(cos(angle), 0.0, sin(angle)) * spread
		add_child(figure)
		_figures.get_or_add(unit_id, []).append(figure)
		_figures_at_first[unit_id] = _figures_at_first.get(unit_id, 0) + 1
	var label := Label3D.new()
	label.name = "Names"
	label.text = ", ".join(enemy_names)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Palette.shared().enemy_light
	label.pixel_size = 0.008
	label.position = Vector3(0.0, NAMES_HEIGHT, 0.0)
	add_child(label)
	monitoring = true
	monitorable = false
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


## The red outline of an enemy, as on the map and in battle.
func _ready() -> void:
	for child in get_children():
		if child.name.begins_with("Enemy_"):
			WorldFilter.outline_unit(child, true)
			WorldFilter.hide_outline_behind_walls(child)


## Figures behind a wall stand still: every lamp near a moving one draws the shadows of its whole room again.
func _process(_delta: float) -> void:
	if get_viewport().get_camera_3d() == null:
		return
	for unit_id in _figures:
		for figure: Node3D in _figures[unit_id]:
			var is_seen: bool = WorldFilter.is_in_sight(figure.global_position + Vector3.UP * WorldFilter.CHEST_HEIGHT)
			figure.process_mode = Node.PROCESS_MODE_INHERIT if is_seen else Node.PROCESS_MODE_DISABLED


## Puts the group where it is now and turns its figures the way it looks. `speed`: metres per second while it walks.
func follow(watch: EnemyWatch, speed: float) -> void:
	position = watch.pos
	for unit_id in _figures:
		for figure: Node3D in _figures[unit_id]:
			figure.rotation.y = watch.yaw + PI # unit models face +z
			var model := figure.get_child(0) as ModelLibrary.UnitModel
			var clip := UnitLook.CLIP_WALK if watch.is_walking else UnitLook.CLIP_IDLE
			if model.current != clip and not (model.current == UnitLook.CLIP_HIT and not watch.is_walking):
				model.play(clip, _walk_rate(unit_id, model.scale.x, speed) if watch.is_walking else 1.0)


## Lets figures fall until as many of each kind stand as the share of it that is `left` of the `whole` army, rounded up.
## Without `is_seen` they are just gone. The others flinch.
func show_losses(whole: Array[StringName], left: Array[StringName], is_seen: bool) -> void:
	for unit_id in _figures:
		var standing := _figures[unit_id]
		var share := float(left.count(unit_id)) / maxi(1, whole.count(unit_id))
		while standing.size() > ceili(share * _figures_at_first[unit_id]):
			var figure: Node3D = standing.pop_back()
			if is_seen:
				_fall(figure)
			else:
				figure.free()
		if is_seen:
			for figure: Node3D in standing:
				(figure.get_child(0) as ModelLibrary.UnitModel).play(UnitLook.CLIP_HIT)


## The figure dies where it is, while the group may walk on or be gone.
func _fall(figure: Node3D) -> void:
	figure.name = "Fallen"
	figure.reparent(get_parent())
	figure.process_mode = Node.PROCESS_MODE_INHERIT
	(figure.get_child(0) as ModelLibrary.UnitModel).play(UnitLook.CLIP_DEATH)
	figure.create_tween().tween_callback(figure.queue_free).set_delay(FALLEN_SECONDS)


func _walk_rate(unit_id: StringName, model_scale: float, speed: float) -> float:
	var look := Visuals.shared().units.get_by_id(unit_id) as UnitLook
	if look == null or look.walk_metres_per_second <= 0.0:
		return 1.0
	return clampf(speed / (look.walk_metres_per_second * model_scale), 1.0, MAX_WALK_RATE)


func _on_body_entered(body: Node3D) -> void:
	if fired or not body is FpController:
		return
	fired = true
	touched.emit(encounter_id)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
