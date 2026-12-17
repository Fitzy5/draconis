class_name EncounterTrigger
extends Area3D
## Enemies standing in a dungeon (M6-T2): placeholder red capsules with their names over them, a faint red
## ring on the floor showing the zone, and an Area3D cylinder of the encounter's radius. When the first-person
## player (FpController) enters the zone, `touched` fires once with the encounter id; DungeonView then plays
## the transition and GameManager opens the battle. Which encounters exist and which are beaten is data and
## DungeonState: this node is built by DungeonView only for encounters that are not defeated.

signal touched(encounter_id: StringName)

const ENEMY_COLOR := Color(0.8, 0.18, 0.16)
const ZONE_COLOR := Color(0.9, 0.15, 0.1, 0.22)
const ENEMY_RADIUS := 0.3
const ENEMY_HEIGHT := 1.6

var encounter_id: StringName = &""
var radius: float = 1.0
var fired := false


## Builds the zone and the enemy figures. `enemy_names` are shown over the group (one capsule each).
func setup(new_id: StringName, enemy_names: PackedStringArray, zone_radius: float, height: float) -> void:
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
	ring.material_override = _material(ZONE_COLOR, true)
	ring.position = Vector3(0.0, 0.02, 0.0)
	add_child(ring)
	var count := enemy_names.size()
	var spread := minf(zone_radius * 0.45, 0.35 * count)
	for i in count:
		var body := MeshInstance3D.new()
		body.name = "Enemy_%d" % i
		var capsule := CapsuleMesh.new()
		capsule.radius = ENEMY_RADIUS
		capsule.height = ENEMY_HEIGHT
		body.mesh = capsule
		body.material_override = _material(ENEMY_COLOR, false)
		var angle := PI / 2.0 + TAU * i / count # a pair stands side by side across an east-west corridor
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * (spread if count > 1 else 0.0)
		body.position = offset + Vector3(0.0, ENEMY_HEIGHT / 2.0, 0.0)
		add_child(body)
	var label := Label3D.new()
	label.name = "Names"
	label.text = ", ".join(enemy_names)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(1.0, 0.55, 0.5)
	label.pixel_size = 0.008
	label.position = Vector3(0.0, ENEMY_HEIGHT + 0.5, 0.0)
	add_child(label)
	monitoring = true
	monitorable = false
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if fired or not body is FpController:
		return
	fired = true
	touched.emit(encounter_id)


func _material(color: Color, transparent: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if transparent:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
