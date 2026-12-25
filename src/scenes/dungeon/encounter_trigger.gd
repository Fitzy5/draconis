class_name EncounterTrigger
extends Area3D
## Enemies standing in a dungeon (M6-T2): their unit models, turned to watch the player, with their names over
## them, a faint red
## ring on the floor showing the zone, and an Area3D cylinder of the encounter's radius. When the first-person
## player (FpController) enters the zone, `touched` fires once with the encounter id; DungeonView then plays
## the transition and GameManager opens the battle. Which encounters exist and which are beaten is data and
## DungeonState: this node is built by DungeonView only for encounters that are not defeated.

signal touched(encounter_id: StringName)

const ZONE_ALPHA := 0.16
## Unit models are sized for a tile of 1 world unit; these take them to the height of a person next to the player.
const MODEL_SCALE := 1.6
const LARGE_MODEL_SCALE := 2.3 ## For units of size 2.
const NAMES_HEIGHT := 2.4

var encounter_id: StringName = &""
var radius: float = 1.0
var fired := false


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
	var spread := minf(zone_radius * 0.6, 0.45 * count)
	for i in count:
		var figure := Node3D.new()
		figure.name = "Enemy_%d" % i
		var model := ModelLibrary.unit(StringName(str(ids[i]) if ids[i] != null else ""))
		var type := GameManager.get_content().units.get_by_id(StringName(str(ids[i]) if ids[i] != null else "")) as UnitTypeData
		model.scale = Vector3.ONE * (LARGE_MODEL_SCALE if type != null and type.size > 1 else MODEL_SCALE)
		figure.add_child(model)
		var angle := PI / 2.0 + TAU * i / count # a pair stands side by side across an east-west corridor
		figure.position = Vector3(cos(angle), 0.0, sin(angle)) * (spread if count > 1 else 0.0)
		add_child(figure)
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


## The figures turn to watch whoever is looking.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for child in get_children():
		if child is Node3D and child.name.begins_with("Enemy_"):
			var to := camera.global_position - (child as Node3D).global_position
			(child as Node3D).rotation.y = atan2(to.x, to.z) # unit models face +z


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
