class_name TownShapes
extends RefCounted
## What the town looks like from inside (TownView): its five buildings at each level, the plots of those that are not built,
## the palisade with its gate, the ground and the fire. Made of simple solids in palette colors (PlaceMesh), with a few
## props of the model packs. Buildings face +z with their foot in the middle. Display only: bodies are TownBuilding's.

## Building id -> the space it takes, in metres: width, height the player bumps into, depth.
const SIZES: Dictionary[StringName, Vector3] = {
	Ids.BUILDING_TOWN_HALL: Vector3(11.0, 4.0, 6.0),
	Ids.BUILDING_ARCANE_TOWER: Vector3(4.8, 4.0, 4.8),
	Ids.BUILDING_BARRACKS: Vector3(10.0, 4.0, 5.0),
	Ids.BUILDING_TEMPLE: Vector3(6.5, 4.0, 9.0),
	Ids.BUILDING_EQUIPMENT_SHOP: Vector3(7.5, 4.0, 5.0),
}
const NAME_HEIGHT := 2.75 ## Of the name board over the door.
const PROPS := "res://art/models/"
const HERE := Transform3D.IDENTITY


static func building(building_id: StringName, level: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Building"
	var mesh := PlaceMesh.new()
	var size := SIZES[building_id]
	match building_id:
		Ids.BUILDING_TOWN_HALL:
			_town_hall(mesh, root, size, level)
		Ids.BUILDING_ARCANE_TOWER:
			_arcane_tower(mesh, root, size, level)
		Ids.BUILDING_BARRACKS:
			_barracks(mesh, root, size, level)
		Ids.BUILDING_TEMPLE:
			_temple(mesh, root, size, level)
		Ids.BUILDING_EQUIPMENT_SHOP:
			_shop(mesh, root, size)
	root.add_child(mesh.instance("Walls"))
	return root


## Stakes and rope around the ground of a building to come, its timber, and a sign in front.
static func plot(size: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Plot"
	var mesh := PlaceMesh.new()
	var half := Vector3(size.x, 0.0, size.z) / 2.0
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			mesh.pole(HERE, Vector3(x * half.x, 0.0, z * half.z), 0.09, 0.07, 1.0, &"wood")
	for side: float in [-1.0, 1.0]:
		mesh.box(HERE, Vector3(0.0, 0.8, side * half.z), Vector3(size.x, 0.05, 0.05), &"straw")
		mesh.box(HERE, Vector3(side * half.x, 0.8, 0.0), Vector3(0.05, 0.05, size.z), &"straw")
	mesh.box(HERE, Vector3(0.0, 0.03, 0.0), Vector3(size.x - 0.6, 0.06, size.z - 0.6), &"dirt", PlaceMaterials.ROCK)
	for i in 3: # the first course of the wall
		mesh.box(HERE, Vector3((i - 1) * 1.1 - half.x * 0.4, 0.2, -half.z * 0.5), Vector3(1.0, 0.4, 0.5), &"stone_pale", PlaceMaterials.BLOCKS)
	mesh.box(HERE, Vector3(0.0, 0.9, half.z), Vector3(0.14, 1.8, 0.1), &"bark")
	mesh.box(HERE, Vector3(0.0, 1.5, half.z + 0.05), Vector3(1.7, 0.6, 0.08), &"wood")
	root.add_child(mesh.instance("Stakes"))
	_add_prop(root, "nature/log_stack.glb", 2.4, Vector3(half.x * 0.45, 0.0, -half.z * 0.2), 0.4)
	_add_prop(root, "props/wheelbarrow.gltf", 4.5, Vector3(-half.x * 0.4, 0.0, half.z * 0.35), 2.2)
	return root


# --- Buildings --------------------------------------------------------------------------------------------------------

## Timber frame on a stone foot. Level 2 has an upper floor, level 3 a bell tower with a gold tip.
static func _town_hall(mesh: PlaceMesh, root: Node3D, size: Vector3, level: int) -> void:
	var floors := 1 if level == 1 else 2
	var height := _house(mesh, size, floors, &"cloth_pale", &"stone_red")
	var front := Transform3D(Basis(), Vector3(0.0, 0.0, size.z / 2.0))
	for x: float in [-0.55, 0.55]:
		PlaceShell.add_house_door(mesh, front, x)
	mesh.box(front, Vector3(0.0, 0.1, 0.9), Vector3(4.4, 0.2, 1.8), &"stone_pale", PlaceMaterials.BLOCKS)
	for x: float in [-2.0, 2.0]: # the porch
		mesh.box(front, Vector3(x, 1.6, 1.6), Vector3(0.28, 3.2, 0.28), &"bark")
	mesh.box(front, Vector3(0.0, 3.25, 0.85), Vector3(4.8, 0.2, 2.0), &"stone_red", PlaceMaterials.BLOCKS)
	for x: float in [-4.4, -3.0, 3.0, 4.4]:
		PlaceShell.add_window(mesh, front, Vector3(x, 1.6, 0.0), &"torch_light")
	if floors > 1:
		for x: float in [-4.0, -2.0, 0.0, 2.0, 4.0]:
			PlaceShell.add_window(mesh, front, Vector3(x, 4.9, 0.0), &"torch_light")
	if level > 2:
		var foot := Vector3(0.0, height + 2.2, 0.0)
		mesh.box(HERE, foot, Vector3(2.4, 4.4, 2.4), &"cloth_pale")
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				mesh.box(HERE, foot + Vector3(x * 1.15, 0.0, z * 1.15), Vector3(0.25, 4.4, 0.25), &"bark")
		mesh.box(HERE, foot + Vector3(0.0, 1.0, 1.22), Vector3(1.3, 1.3, 0.1), &"gold", PlaceMesh.GLOWS)
		mesh.box(HERE, foot + Vector3(0.0, 1.2, 1.29), Vector3(0.1, 0.5, 0.05), &"bark")
		mesh.box(HERE, foot + Vector3(0.17, 1.0, 1.29), Vector3(0.4, 0.1, 0.05), &"bark")
		mesh.pole(HERE, foot + Vector3.UP * 2.2, 2.0, 0.0, 2.8, &"stone_red", PlaceMaterials.BLOCKS, 4)
		mesh.pole(HERE, foot + Vector3.UP * 4.8, 0.12, 0.0, 1.2, &"gold")
	for x: float in [-1.0, 1.0]:
		_add_prop(root, "res://src/scenes/overworld/places/lantern_banner.tscn", 2.0, Vector3(x * 3.4, 0.0, size.z / 2.0 + 1.6))


## A round stone tower, one floor higher with each level, with a crystal over its top.
static func _arcane_tower(mesh: PlaceMesh, root: Node3D, size: Vector3, level: int) -> void:
	var radius := size.x / 2.0 - 0.1
	var height := 3.6 + 3.0 * level
	mesh.pole(HERE, Vector3.ZERO, radius + 0.2, radius, 0.6, &"stone_dark", PlaceMaterials.BLOCKS, 12)
	mesh.pole(HERE, Vector3.ZERO, radius, radius * 0.78, height, &"stone_pale", PlaceMaterials.BLOCKS, 12)
	mesh.pole(HERE, Vector3.UP * (height - 0.1), radius * 0.8, radius * 1.05, 0.6, &"stone_dark", PlaceMaterials.BLOCKS, 12)
	for i in 12:
		if i % 2 == 0:
			var turn := Transform3D(Basis(Vector3.UP, TAU * i / 12.0), Vector3.ZERO)
			mesh.box(turn, Vector3(0.0, height + 0.8, radius * 0.92), Vector3(0.7, 0.7, 0.35), &"stone", PlaceMaterials.BLOCKS)
	for i in 3:
		var turn := Transform3D(Basis(Vector3.UP, TAU * i / 3.0), Vector3(0.0, height + 0.4, 0.0))
		mesh.box(turn, Vector3(0.0, 1.0, 0.75), Vector3(0.14, 2.2, 0.14), &"steel_dark", "", Vector3(-0.35, 0.0, 0.0))
	var crystal := Vector3.UP * (height + 2.3)
	var glow := &"magic_lightning"
	mesh.pole(HERE, crystal, 0.65, 0.0, 1.5, glow, PlaceMesh.GLOWS, 6)
	mesh.pole(Transform3D(Basis(Vector3.RIGHT, PI), crystal), Vector3.ZERO, 0.65, 0.0, 0.9, glow, PlaceMesh.GLOWS, 6)
	# The entrance stands out of the round wall.
	var front := Transform3D(Basis(), Vector3(0.0, 0.0, size.z / 2.0))
	mesh.box(front, Vector3(0.0, 1.55, -0.4), Vector3(2.0, 3.1, 0.8), &"stone", PlaceMaterials.BLOCKS)
	PlaceShell.add_house_door(mesh, front, 0.0)
	for x: float in [-0.8, 0.8]:
		mesh.box(front, Vector3(x, 1.9, 0.06), Vector3(0.16, 0.5, 0.16), glow, PlaceMesh.GLOWS)
	for storey in range(1, level + 1): # a ring of windows on each floor
		for i in 4:
			var turn := Transform3D(Basis(Vector3.UP, TAU * i / 4.0), Vector3.ZERO)
			var y := 1.8 + 3.0 * storey
			var out := radius * lerpf(1.0, 0.78, y / height)
			mesh.box(turn, Vector3(0.0, y, out - 0.05), Vector3(0.85, 1.5, 0.3), &"stone_dark")
			mesh.box(turn, Vector3(0.0, y, out), Vector3(0.5, 1.15, 0.3), glow, PlaceMesh.GLOWS)
	_add_light(root, glow, crystal, 5.0, 14.0)
	_add_light(root, glow, Vector3(0.0, 2.6, size.z / 2.0 + 1.0), 2.0, 6.0)


## A long house with weapons outside. Level 2 has a lookout on one end, level 3 also an upper floor.
static func _barracks(mesh: PlaceMesh, root: Node3D, size: Vector3, level: int) -> void:
	var height := _house(mesh, size, 2 if level > 2 else 1, &"wood", &"steel_dark")
	var front := Transform3D(Basis(), Vector3(0.0, 0.0, size.z / 2.0))
	PlaceShell.add_house_door(mesh, front, 0.0)
	for x: float in [-2.0, 2.0]:
		PlaceShell.add_window(mesh, front, Vector3(x, 1.6, 0.0), &"torch_light")
		if level > 2:
			PlaceShell.add_window(mesh, front, Vector3(x * 1.85, 4.9, 0.0), &"torch_light")
	for x: float in [-1.0, 1.0]: # shields beside the door
		mesh.box(front, Vector3(x * 1.05, 1.9, 0.1), Vector3(0.5, 0.6, 0.1), &"player")
		mesh.box(front, Vector3(x * 1.05, 1.9, 0.15), Vector3(0.12, 0.6, 0.06), &"gold")
	if level > 1:
		var at := Vector3(-size.x / 2.0 + 1.2, 0.0, 0.0)
		var top := height + 2.6
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				mesh.box(HERE, at + Vector3(x, top / 2.0 + 1.0, z), Vector3(0.24, top + 2.0, 0.24), &"bark")
		mesh.box(HERE, at + Vector3.UP * top, Vector3(2.8, 0.2, 2.8), &"wood")
		for side: float in [-1.0, 1.0]:
			mesh.box(HERE, at + Vector3(0.0, top + 0.5, side * 1.3), Vector3(2.8, 0.8, 0.12), &"wood")
			mesh.box(HERE, at + Vector3(side * 1.3, top + 0.5, 0.0), Vector3(0.12, 0.8, 2.8), &"wood")
		mesh.pole(HERE, at + Vector3.UP * (top + 2.0), 2.2, 0.0, 1.5, &"steel_dark", PlaceMaterials.BLOCKS, 4)
	_add_prop(root, "props/weaponrack.gltf", 6.0, Vector3(3.6, 0.0, size.z / 2.0 + 0.8))
	_add_prop(root, "props/bucket_arrows.gltf", 5.0, Vector3(-1.9, 0.0, size.z / 2.0 + 0.7))
	_add_prop(root, "props/target.gltf", 6.0, Vector3(-4.0, 0.0, size.z / 2.0 + 0.9))


## A stone church, its gable to the front, with pillars at the door. The bell tower grows with the level.
static func _temple(mesh: PlaceMesh, root: Node3D, size: Vector3, level: int) -> void:
	var height := 4.6
	mesh.box(HERE, Vector3.UP * height / 2.0, Vector3(size.x, height, size.z), &"stone_pale", PlaceMaterials.BLOCKS)
	mesh.box(HERE, Vector3.UP * 0.3, Vector3(size.x + 0.3, 0.6, size.z + 0.1), &"stone", PlaceMaterials.BLOCKS)
	var turned := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)
	mesh.roof(turned, Vector3.UP * height, Vector3(size.z + 0.5, 3.4, size.x + 0.9), &"player", &"stone_pale", PlaceMaterials.BLOCKS)
	var front := Transform3D(Basis(), Vector3(0.0, 0.0, size.z / 2.0))
	PlaceShell.add_house_door(mesh, front, 0.0)
	for x: float in [-1.0, 1.0]:
		mesh.pole(front, Vector3(x * 1.3, 0.0, 0.7), 0.26, 0.22, 3.2, &"cloth_pale", "", 9)
		mesh.pole(front, Vector3(x * 2.7, 0.0, 0.7), 0.26, 0.22, 3.2, &"cloth_pale", "", 9)
		for z: float in [-2.6, 0.0, 2.6]: # tall windows along both sides
			mesh.box(HERE, Vector3(x * size.x / 2.0, 2.5, z), Vector3(0.12, 2.4, 1.0), &"stone_dark")
			mesh.box(HERE, Vector3(x * size.x / 2.0, 2.5, z), Vector3(0.18, 2.1, 0.7), &"torch_light", PlaceMesh.GLOWS)
	mesh.box(front, Vector3(0.0, 3.35, 0.45), Vector3(6.4, 0.3, 1.3), &"stone_pale", PlaceMaterials.BLOCKS)
	mesh.pole(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), front.origin + Vector3(0.0, 5.7, 0.2)), Vector3.ZERO, 0.8, 0.8, 0.2, &"gold", "", 12)
	mesh.pole(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), front.origin + Vector3(0.0, 5.7, 0.3)), Vector3.ZERO, 0.62, 0.62, 0.15, &"torch_light", PlaceMesh.GLOWS, 12)
	var tower := 6.5 + 2.2 * level
	var at := Vector3(0.0, 0.0, -size.z / 2.0 + 1.4)
	mesh.box(HERE, at + Vector3.UP * tower / 2.0, Vector3(2.6, tower, 2.6), &"stone_pale", PlaceMaterials.BLOCKS)
	mesh.box(HERE, at + Vector3.UP * (tower - 1.2), Vector3(1.2, 1.5, 2.7), &"cloth_dark")
	mesh.box(HERE, at + Vector3.UP * (tower - 1.2), Vector3(0.7, 0.7, 2.75), &"gold")
	mesh.pole(HERE, at + Vector3.UP * tower, 2.0, 0.0, 3.2, &"player", PlaceMaterials.BLOCKS, 4)
	mesh.box(HERE, at + Vector3.UP * (tower + 3.7), Vector3(0.14, 1.4, 0.14), &"gold")
	mesh.box(HERE, at + Vector3.UP * (tower + 3.9), Vector3(0.7, 0.14, 0.14), &"gold")
	_add_light(root, &"torch_light", front.origin + Vector3(0.0, 2.6, 1.6), 2.5, 7.0)


## A shop front with a striped awning over its goods.
static func _shop(mesh: PlaceMesh, root: Node3D, size: Vector3) -> void:
	_house(mesh, size, 1, &"straw", &"brick")
	var front := Transform3D(Basis(), Vector3(0.0, 0.0, size.z / 2.0))
	PlaceShell.add_house_door(mesh, front, 0.0)
	for x: float in [-1.0, 1.0]:
		PlaceShell.add_window(mesh, front, Vector3(x * 2.2, 1.7, 0.0), &"torch_light")
		mesh.box(front, Vector3(x * 2.3, 0.85, 0.9), Vector3(2.2, 0.12, 0.9), &"wood") # the counters
		for leg: float in [-0.95, 0.95]:
			mesh.box(front, Vector3(x * 2.3 + leg, 0.4, 0.9), Vector3(0.12, 0.8, 0.8), &"bark")
		mesh.box(front, Vector3(x * 3.5, 1.2, 1.5), Vector3(0.12, 2.4, 0.12), &"bark")
	for i in 10:
		mesh.box(front, Vector3(-3.6 + 0.8 * i, 2.55, 0.8), Vector3(0.8, 0.06, 1.8), &"enemy" if i % 2 == 0 else &"cloth_pale", "",
			Vector3(0.2, 0.0, 0.0))
	mesh.box(front, Vector3(-2.7, 1.2, 0.9), Vector3(0.45, 0.6, 0.1), &"steel") # a shield, blades and bottles for sale
	mesh.box(front, Vector3(-2.7, 1.2, 0.97), Vector3(0.12, 0.5, 0.06), &"gold")
	for i in 3:
		mesh.box(front, Vector3(-2.1 + 0.25 * i, 0.94, 0.9), Vector3(0.08, 0.04, 0.8), &"steel")
		mesh.pole(front, Vector3(1.7 + 0.35 * i, 0.9, 0.9), 0.1, 0.04, 0.35, [&"magic_heal", &"magic_frost", &"magic_fire"][i], PlaceMesh.GLOWS)
	_add_prop(root, "dungeon/chest.gltf", 0.45, Vector3(2.9, 0.91, size.z / 2.0 + 0.9))
	_add_prop(root, "props/barrel.gltf", 5.0, Vector3(4.3, 0.0, size.z / 2.0 + 0.4))
	_add_prop(root, "props/crate_A_big.gltf", 5.0, Vector3(-4.4, 0.0, size.z / 2.0 + 0.3), 0.3)
	_add_light(root, &"torch_light", front.origin + Vector3(0.0, 2.2, 1.4), 2.0, 6.0)


## Walls, timber frame, foot and roof of a house as wide and deep as `size`. Returns the height of its walls.
static func _house(mesh: PlaceMesh, size: Vector3, floors: int, wall: StringName, roof: StringName) -> float:
	var height := 3.5 * floors
	mesh.box(HERE, Vector3.UP * height / 2.0, Vector3(size.x, height, size.z), wall, PlaceMaterials.ROCK)
	mesh.box(HERE, Vector3.UP * 0.35, Vector3(size.x + 0.2, 0.7, size.z + 0.04), &"stone", PlaceMaterials.BLOCKS)
	for storey in floors:
		mesh.box(HERE, Vector3.UP * (3.5 * (storey + 1) - 0.12), Vector3(size.x + 0.16, 0.24, size.z + 0.16), &"bark")
	var posts := int(size.x / 2.5)
	for i in posts + 1:
		mesh.box(HERE, Vector3((float(i) / posts - 0.5) * size.x, height / 2.0, 0.0), Vector3(0.22, height, size.z + 0.12), &"bark")
	for z: float in [-0.5, 0.0, 0.5]:
		mesh.box(HERE, Vector3(0.0, height / 2.0, z * size.z), Vector3(size.x + 0.12, height, 0.22) if z == 0.0
			else Vector3(0.22, height, 0.12), &"bark")
	mesh.roof(HERE, Vector3.UP * height, Vector3(size.x + 0.9, 2.8, size.z + 1.3), roof, wall, PlaceMaterials.BLOCKS)
	mesh.box(HERE, Vector3(size.x * 0.32, height + 1.9, -size.z * 0.2), Vector3(0.8, 3.0, 0.8), &"stone", PlaceMaterials.BLOCKS)
	return height


# --- The place around them --------------------------------------------------------------------------------------------

## The ground, the road, the palisade with its gate, and the trees behind it.
static func surroundings(half: float, piece: float, height: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Surroundings"
	_add_ground(root, "green_fields", Vector2.ONE * 160.0, Vector3(0.0, -0.06, 0.0))
	_add_ground(root, "camp", Vector2.ONE * half * 2.0, Vector3.ZERO)
	_add_ground(root, "town_street", Vector2(4.0, half + 10.0), Vector3(0.0, 0.02, half / 2.0 - 5.0))
	var mesh := PlaceMesh.new()
	var pieces := roundi(half * 2.0 / piece)
	for side in 4:
		var turn := Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3.ZERO)
		for i in pieces:
			var foot := turn * Transform3D(Basis(), Vector3((i + 0.5) * piece - half, 0.0, -half))
			if side == 2 and i == pieces / 2:
				var gate := PlaceShell.make_gate(piece, height)
				gate.transform = foot
				root.add_child(gate)
			else:
				PlaceShell.add_palisade(mesh, foot, piece, height, side * 100 + i)
	root.add_child(mesh.instance("Palisade"))
	for i in 44:
		var angle := TAU * i / 44.0
		var far := half * 1.55 + 3.5 * (i * 7 % 5)
		_add_prop(root, ["nature/tree_pineTallA.glb", "nature/tree_oak.glb", "nature/tree_pineRoundA.glb"][i % 3],
			6.0 + i * 5 % 4, Vector3(sin(angle) * far, 0.0, cos(angle) * far), i)
	for x: float in [-1.0, 1.0]:
		_add_prop(root, "res://src/scenes/overworld/places/lantern_banner.tscn", 2.0, Vector3(x * 3.2, 0.0, half - 1.2), PI)
		_add_prop(root, "props/crate_A_big.gltf", 5.0, Vector3(x * (half - 1.6), 0.0, half - 1.8), 0.3 * x)
		_add_prop(root, "props/barrel.gltf", 5.0, Vector3(x * (half - 3.0), 0.0, half - 1.4))
	return root


## The campfire with logs to sit on.
static func fireplace(at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Fire"
	root.position = at
	_add_prop(root, "nature/campfire_stones.glb", 3.0, Vector3.ZERO)
	_add_prop(root, "res://src/scenes/overworld/places/flame.tscn", 2.6, Vector3.ZERO)
	for x: float in [-1.0, 1.0]:
		_add_prop(root, "nature/log.glb", 2.4, Vector3(x * 2.1, 0.0, 1.2), x * 0.9)
	_add_light(root, &"torch_light", Vector3(0.0, 1.4, 0.0), 5.0, 11.0)
	Audio.attach_loop(&"torch_loop", root)
	return root


static func _add_ground(root: Node3D, picture: String, size: Vector2, at: Vector3) -> void:
	var plane := PlaneMesh.new()
	plane.size = size
	plane.material = PlaceMaterials.ground_on_model(picture)
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


## A scene, or a model under art/models/ (nature in the palette's colors).
static func _add_prop(root: Node3D, path: String, scale: float, at: Vector3, yaw := 0.0) -> void:
	var node := (load(path if path.begins_with("res://") else PROPS + path) as PackedScene).instantiate() as Node3D
	if path.begins_with("nature/"):
		PrimitiveModels.paint_nature(node)
	node.scale = Vector3.ONE * scale
	node.position = at
	node.rotation.y = yaw
	root.add_child(node)


static func _add_light(root: Node3D, color: StringName, at: Vector3, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Palette.color(color)
	light.light_energy = energy
	light.omni_range = reach
	light.position = at
	root.add_child(light)
