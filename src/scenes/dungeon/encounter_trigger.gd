class_name EncounterTrigger
extends Area3D
## Enemies standing in a dungeon (M6-T2): a DarkCloud each, looking where the group looks, with their names over
## them, a faint red ring on the floor showing the zone, and an Area3D cylinder of the encounter's radius. When the first-person
## player (FpController) enters the zone, `touched` fires once with the encounter id; DungeonView then plays
## the transition and GameManager opens the battle. Which encounters exist and which are beaten is data and
## DungeonState: this node is built by DungeonView only for encounters that are not defeated.
## Where the group is and looks comes from its EnemyWatch: follow() shows it. show_losses() lets figures blow away as
## their share of the group dies.

signal touched(encounter_id: StringName)

const ZONE_ALPHA := 0.1
const NAMES_HEIGHT := 2.1

var encounter_id: StringName = &""
var radius: float = 1.0
var fired := false
var _figures: Dictionary[StringName, Array] = {} ## Unit id -> the figures of that kind still standing.
var _figures_at_first: Dictionary[StringName, int] = {}


## Builds the zone and the enemy figures: one cloud per id in `enemy_ids`, with `enemy_names` over the group.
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
	ids.resize(enemy_names.size()) # a name without an id gets a small cloud
	var count := ids.size()
	var spread := EnemyWatch.figure_spread(count, zone_radius)
	for i in count:
		var unit_id := StringName(str(ids[i]) if ids[i] != null else "")
		var type := GameManager.get_content().units.get_by_id(unit_id) as UnitTypeData
		var figure := DarkCloud.create(true, type != null and type.size > 1)
		figure.name = "Enemy_%d" % i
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


## Puts the group where it is now and turns its figures the way it looks.
func follow(watch: EnemyWatch) -> void:
	position = watch.pos
	for unit_id in _figures:
		for figure: DarkCloud in _figures[unit_id]:
			figure.rotation.y = watch.yaw + PI # clouds look along +z


## Lets figures blow away until as many of each kind stand as the share of it that is `left` of the `whole` army, rounded up.
## Without `is_seen` they are just gone. The others flinch.
func show_losses(whole: Array[StringName], left: Array[StringName], is_seen: bool) -> void:
	for unit_id in _figures:
		var standing := _figures[unit_id]
		var share := float(left.count(unit_id)) / maxi(1, whole.count(unit_id))
		while standing.size() > ceili(share * _figures_at_first[unit_id]):
			var figure: DarkCloud = standing.pop_back()
			if is_seen:
				_fall(figure)
			else:
				figure.free()
		if is_seen:
			for figure: DarkCloud in standing:
				figure.flinch()


## The figure goes where it is, while the group may walk on or be gone.
func _fall(figure: DarkCloud) -> void:
	figure.name = "Fallen"
	figure.reparent(get_parent())
	figure.vanish()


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
