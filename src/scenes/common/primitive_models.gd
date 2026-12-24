class_name PrimitiveModels
extends RefCounted
## Placeholder 3D models (M13-T3), built from simple parts and the few Kenney CC0 pieces in art/models.
## Every model is a Node3D standing on y = 0 and facing +z. Display only: nothing here knows any rules.
## ModelLibrary (M15-T2) is the lookup screens use; these are its fallback.
## All looks are [PLACEHOLDER].

const NATURE := "res://art/models/nature/"
const CASTLE := "res://art/models/castle/"

const SKIN := Color(0.93, 0.74, 0.6)
const BONE := Color(0.88, 0.86, 0.76)
const STEEL := Color(0.66, 0.69, 0.76)
const WOOD := Color(0.45, 0.29, 0.15)
const GOLD := Color(0.98, 0.79, 0.22)
const DARK := Color(0.14, 0.12, 0.16)
const PLAYER_BLUE := Color(0.2, 0.45, 0.95)
const ENEMY_RED := Color(0.85, 0.14, 0.12)
const CHAMPION_SCALE := 1.15

## Two-legged units: body colour, head colour (skin), hat, hat colour, weapon, size, champion (gold trim).
const HUMANOIDS: Dictionary[StringName, Dictionary] = {
	&"swordsman": {"body": Color(0.35, 0.45, 0.65), "hat": &"helm", "weapon": &"sword"},
	&"knight": {"body": STEEL, "hat": &"helm", "weapon": &"sword", "champion": true},
	&"bowman": {"body": Color(0.3, 0.45, 0.25), "hat": &"hood", "weapon": &"bow"},
	&"archer": {"body": Color(0.22, 0.52, 0.28), "hat": &"hood", "weapon": &"bow", "champion": true},
	&"skirmisher": {"body": Color(0.4, 0.3, 0.24), "hat": &"hood", "weapon": &"daggers"},
	&"rogue": {"body": Color(0.22, 0.2, 0.28), "hat": &"hood", "weapon": &"daggers", "champion": true},
	&"goblin": {"body": Color(0.45, 0.33, 0.2), "skin": Color(0.45, 0.7, 0.28), "hat": &"hood",
		"hat_color": Color(0.3, 0.45, 0.18), "weapon": &"daggers", "scale": 0.7},
	&"battle_mage": {"body": Color(0.35, 0.22, 0.6), "hat": &"pointed", "weapon": &"staff"},
	&"mage": {"body": Color(0.16, 0.28, 0.7), "hat": &"pointed", "weapon": &"staff", "champion": true},
	&"acolyte": {"body": Color(0.92, 0.9, 0.84), "hat": &"hood", "weapon": &"staff"},
	&"cleric": {"body": Color(0.96, 0.94, 0.88), "hat": &"pointed", "weapon": &"staff", "champion": true},
	&"storm_shaman": {"body": Color(0.3, 0.45, 0.55), "hat": &"horns", "weapon": &"staff"},
	&"shaman": {"body": Color(0.55, 0.38, 0.22), "hat": &"horns", "weapon": &"staff", "champion": true},
	&"skeleton": {"body": Color(0.7, 0.68, 0.6), "skin": BONE, "hat": &"none", "weapon": &"sword"},
	&"cultist": {"body": Color(0.45, 0.06, 0.1), "hat": &"hood", "weapon": &"staff"},
}


## The model of a unit type id. An id without a look of its own gets a plain grey figure.
static func unit(unit_id: StringName) -> Node3D:
	var model: Node3D
	match unit_id:
		&"commander":
			model = rider()
		&"wolf":
			model = _beast(Color(0.45, 0.45, 0.5), 0.8, false)
		&"cave_bear":
			model = _beast(Color(0.38, 0.24, 0.15), 1.2, true)
		&"dragon":
			model = _dragon()
		&"griffin":
			model = _griffin()
		&"hydra":
			model = _hydra()
		_:
			model = _humanoid(HUMANOIDS.get(unit_id, {"body": STEEL, "hat": &"none", "weapon": &"none"}))
	model.name = "Unit"
	model.set_meta("unit_id", unit_id)
	return model


## The commander: a knight with a banner on a horse.
static func rider() -> Node3D:
	var model := Node3D.new()
	model.name = "Rider"
	var coat := Color(0.55, 0.32, 0.16)
	for x: float in [-0.12, 0.12]:
		for z: float in [-0.24, 0.24]:
			_box(model, Vector3(0.09, 0.32, 0.09), Vector3(x, 0.16, z), coat.darkened(0.25))
	_box(model, Vector3(0.34, 0.28, 0.66), Vector3(0.0, 0.44, 0.0), coat)
	_box(model, Vector3(0.18, 0.36, 0.18), Vector3(0.0, 0.66, 0.34), coat, Vector3(0.5, 0.0, 0.0))
	_box(model, Vector3(0.18, 0.18, 0.34), Vector3(0.0, 0.82, 0.48), coat)
	for x: float in [-0.06, 0.06]:
		_cone(model, 0.04, 0.1, Vector3(x, 0.96, 0.4), coat.darkened(0.25))
	_box(model, Vector3(0.06, 0.34, 0.08), Vector3(0.0, 0.72, 0.24), DARK, Vector3(0.5, 0.0, 0.0)) # mane
	_box(model, Vector3(0.08, 0.34, 0.08), Vector3(0.0, 0.42, -0.38), DARK, Vector3(0.35, 0.0, 0.0)) # tail
	_box(model, Vector3(0.38, 0.08, 0.34), Vector3(0.0, 0.6, -0.04), PLAYER_BLUE) # saddle cloth
	for x: float in [-0.2, 0.2]:
		_box(model, Vector3(0.08, 0.26, 0.12), Vector3(x, 0.52, 0.0), STEEL.darkened(0.3))
	_box(model, Vector3(0.28, 0.32, 0.2), Vector3(0.0, 0.8, -0.04), STEEL)
	_box(model, Vector3(0.3, 0.06, 0.22), Vector3(0.0, 0.7, -0.04), GOLD)
	_ball(model, 0.11, Vector3(0.0, 1.06, -0.04), SKIN)
	_cylinder(model, 0.125, 0.1, Vector3(0.0, 1.15, -0.04), STEEL)
	_cone(model, 0.05, 0.14, Vector3(0.0, 1.27, -0.04), PLAYER_BLUE)
	_cylinder(model, 0.018, 1.0, Vector3(0.21, 1.05, -0.08), WOOD) # banner pole
	_box(model, Vector3(0.02, 0.24, 0.34), Vector3(0.21, 1.42, -0.26), PLAYER_BLUE)
	_ball(model, 0.04, Vector3(0.21, 1.58, -0.08), GOLD)
	return model


## A flat ring on the ground in a side colour.
static func base_ring(color: Color, radius: float = 0.4) -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.07
	torus.outer_radius = radius
	var ring := _part(torus, color, Vector3(0.0, 0.03, 0.0))
	ring.name = "Ring"
	ring.scale = Vector3(1.0, 0.4, 1.0)
	return ring


## A flat oval of ground, `size` wide and deep, just above the map's own.
static func ground_patch(color: Color, size: Vector2) -> MeshInstance3D:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.47
	disc.bottom_radius = 0.5
	disc.height = 0.05
	disc.radial_segments = 14
	disc.rings = 0
	var patch := _part(disc, color, Vector3.ZERO)
	patch.name = "Ground"
	patch.scale = Vector3(size.x, 1.0, size.y)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return patch


## A flag on a pole; the cloth has the given colour.
static func flag(color: Color) -> Node3D:
	var model := Node3D.new()
	model.name = "Flag"
	model.set_meta("color", color)
	_cylinder(model, 0.025, 1.25, Vector3(0.0, 0.625, 0.0), WOOD)
	var cloth := _box(model, Vector3(0.38, 0.24, 0.03), Vector3(0.2, 1.11, 0.0), color)
	cloth.name = "Cloth"
	_ball(model, 0.045, Vector3(0.0, 1.27, 0.0), GOLD)
	return model


## The home base: a keep with four towers and walls (Kenney Castle Kit).
static func keep() -> Node3D:
	var model := Node3D.new()
	model.name = "Keep"
	var height := 0.0
	for piece: String in ["tower-square-base", "tower-square-mid-windows", "tower-square-top-roof-high"]:
		_kit(model, CASTLE + piece + ".glb", Vector3(0.0, height, 0.0), 0.62)
		height += 0.62 # both lower pieces are one unit tall
	for x: float in [-0.55, 0.55]:
		for z: float in [-0.55, 0.55]:
			_kit(model, CASTLE + "tower-hexagon-base.glb", Vector3(x, 0.0, z), 0.42)
			_kit(model, CASTLE + "tower-hexagon-roof.glb", Vector3(x, 0.55, z), 0.42)
	for side: float in [-1.0, 1.0]:
		_kit(model, CASTLE + "wall.glb", Vector3(side * 0.55, 0.0, 0.0), 0.34)
		_kit(model, CASTLE + "wall.glb", Vector3(0.0, 0.0, side * 0.55), 0.34, PI * 0.5)
	var banner := _kit(model, CASTLE + "flag.glb", Vector3(0.0, 1.95, 0.0), 0.6)
	banner.name = "Banner"
	return model


## A dungeon entrance: the Nature Kit cave mouth in a mound of rocks.
static func cave() -> Node3D:
	var model := Node3D.new()
	model.name = "Cave"
	_box(model, Vector3(0.62, 0.66, 0.1), Vector3(0.0, 0.33, 0.14), DARK) # the dark behind the arch
	_kit(model, NATURE + "cliff_cave_stone.glb", Vector3(0.0, 0.0, -0.22), 1.0)
	_kit(model, NATURE + "stone_tallA.glb", Vector3(0.0, 0.0, -0.2), 0.95)
	_kit(model, NATURE + "stone_largeA.glb", Vector3(-0.55, 0.0, 0.1), 0.6, 0.7)
	_kit(model, NATURE + "stone_largeA.glb", Vector3(0.55, 0.0, 0.1), 0.55, -0.5)
	return model


## A treasure chest with a little gold showing (stands next to the card pedestal and the gold pile).
static func chest() -> Node3D:
	var model := Node3D.new()
	model.name = "Chest"
	_box(model, Vector3(0.42, 0.22, 0.28), Vector3(0.0, 0.11, 0.0), WOOD)
	_box(model, Vector3(0.42, 0.08, 0.28), Vector3(0.0, 0.33, -0.12), WOOD.lightened(0.15), Vector3(-0.9, 0.0, 0.0))
	for x: float in [-0.15, 0.15]:
		_box(model, Vector3(0.05, 0.23, 0.29), Vector3(x, 0.115, 0.0), GOLD.darkened(0.2))
	_box(model, Vector3(0.34, 0.06, 0.2), Vector3(0.0, 0.23, 0.0), GOLD)
	_box(model, Vector3(0.07, 0.08, 0.02), Vector3(0.0, 0.17, 0.15), GOLD)
	return model


## A resource pile: coins and a chest for gold, stacked logs for wood, sacks and pumpkins for food.
static func pile(resource: StringName) -> Node3D:
	var model := Node3D.new()
	match resource:
		Ids.RESOURCE_WOOD:
			_kit(model, NATURE + "log_stack.glb", Vector3(-0.08, 0.0, 0.0), 0.9)
			_kit(model, NATURE + "log_stack.glb", Vector3(0.22, 0.0, 0.05), 0.65, 0.4)
		Ids.RESOURCE_FOOD:
			for spot: Vector3 in [Vector3(-0.16, 0.0, -0.06), Vector3(0.08, 0.0, -0.16)]:
				_ball(model, 0.15, spot + Vector3(0.0, 0.14, 0.0), Color(0.78, 0.66, 0.44))
				_cone(model, 0.07, 0.12, spot + Vector3(0.0, 0.32, 0.0), Color(0.68, 0.56, 0.36))
			_kit(model, NATURE + "crop_pumpkin.glb", Vector3(0.14, 0.0, 0.14), 0.7)
			_kit(model, NATURE + "crop_pumpkin.glb", Vector3(-0.12, 0.0, 0.18), 0.5, 1.0)
		_:
			var coins := chest()
			coins.position = Vector3(-0.05, 0.0, -0.1)
			model.add_child(coins)
			for spot: Vector3 in [Vector3(0.22, 0.0, 0.12), Vector3(0.06, 0.0, 0.18), Vector3(0.26, 0.0, -0.06)]:
				for level in 3:
					_cylinder(model, 0.07, 0.03, spot + Vector3(0.0, 0.02 + level * 0.035, 0.0), GOLD)
	model.name = "Pile"
	model.set_meta("resource", resource)
	return model


## A card floating over a stone pedestal.
static func card_pedestal() -> Node3D:
	var model := Node3D.new()
	model.name = "CardPedestal"
	var stone := Color(0.62, 0.6, 0.58)
	_cylinder(model, 0.22, 0.08, Vector3(0.0, 0.04, 0.0), stone.darkened(0.2))
	_cylinder(model, 0.13, 0.3, Vector3(0.0, 0.23, 0.0), stone)
	_cylinder(model, 0.18, 0.06, Vector3(0.0, 0.41, 0.0), stone)
	var floating := Bobber.new()
	floating.name = "Card"
	floating.position = Vector3(0.0, 0.78, 0.0)
	model.add_child(floating)
	_box(floating, Vector3(0.28, 0.4, 0.03), Vector3.ZERO, GOLD)
	for z: float in [-0.018, 0.018]:
		_box(floating, Vector3(0.22, 0.33, 0.005), Vector3(0.0, 0.0, z), Color(0.55, 0.25, 0.75))
		_ball(floating, 0.05, Vector3(0.0, 0.02, z), Color(0.95, 0.9, 1.0), 0.15)
	return model


static func _humanoid(look: Dictionary) -> Node3D:
	var model := Node3D.new()
	var body: Color = look["body"]
	var skin: Color = look.get("skin", SKIN)
	var champion: bool = look.get("champion", false)
	for x: float in [-0.08, 0.08]:
		_box(model, Vector3(0.11, 0.24, 0.13), Vector3(x, 0.12, 0.0), body.darkened(0.45))
	_box(model, Vector3(0.32, 0.34, 0.2), Vector3(0.0, 0.41, 0.0), body)
	for x: float in [-0.21, 0.21]:
		_box(model, Vector3(0.09, 0.3, 0.11), Vector3(x, 0.41, 0.0), body.darkened(0.15))
	_ball(model, 0.13, Vector3(0.0, 0.71, 0.0), skin)
	for x: float in [-0.045, 0.045]:
		_box(model, Vector3(0.03, 0.03, 0.02), Vector3(x, 0.73, 0.125), DARK)
	var hat_color: Color = look.get("hat_color", body.darkened(0.2))
	match look["hat"]:
		&"helm":
			_cylinder(model, 0.15, 0.1, Vector3(0.0, 0.82, 0.0), STEEL.darkened(0.15))
			_box(model, Vector3(0.04, 0.08, 0.24), Vector3(0.0, 0.9, 0.0), body.lightened(0.2))
		&"hood":
			_cone(model, 0.17, 0.22, Vector3(0.0, 0.86, -0.02), hat_color)
		&"pointed":
			_cylinder(model, 0.2, 0.03, Vector3(0.0, 0.81, 0.0), hat_color)
			_cone(model, 0.12, 0.32, Vector3(0.0, 0.98, 0.0), hat_color)
		&"horns":
			for x: float in [-0.12, 0.12]:
				_cone(model, 0.045, 0.2, Vector3(x, 0.87, 0.0), BONE, Vector3(0.0, 0.0, -x * 5.0))
	match look["weapon"]:
		&"sword":
			_box(model, Vector3(0.04, 0.42, 0.08), Vector3(0.27, 0.6, 0.08), STEEL.lightened(0.2))
			_box(model, Vector3(0.14, 0.04, 0.1), Vector3(0.27, 0.4, 0.08), WOOD)
			_box(model, Vector3(0.05, 0.3, 0.24), Vector3(-0.29, 0.43, 0.03), body.lightened(0.15))
		&"daggers":
			for x: float in [-0.27, 0.27]:
				_box(model, Vector3(0.03, 0.04, 0.22), Vector3(x, 0.3, 0.12), STEEL.lightened(0.2))
		&"bow":
			for y: float in [-1.0, 1.0]:
				_box(model, Vector3(0.04, 0.28, 0.04), Vector3(0.28, 0.45 + y * 0.13, 0.08), WOOD,
					Vector3(y * -0.4, 0.0, 0.0))
			_box(model, Vector3(0.01, 0.52, 0.01), Vector3(0.28, 0.45, 0.03), BONE)
			_box(model, Vector3(0.12, 0.3, 0.1), Vector3(0.0, 0.5, -0.16), WOOD) # quiver
		&"staff":
			_cylinder(model, 0.02, 0.86, Vector3(0.28, 0.45, 0.06), WOOD)
			_ball(model, 0.07, Vector3(0.28, 0.93, 0.06), GOLD if champion else body.lightened(0.35))
	if champion:
		_box(model, Vector3(0.34, 0.05, 0.22), Vector3(0.0, 0.3, 0.0), GOLD)
		for x: float in [-0.21, 0.21]:
			_ball(model, 0.075, Vector3(x, 0.57, 0.0), GOLD)
	model.scale = Vector3.ONE * float(look.get("scale", CHAMPION_SCALE if champion else 1.0))
	return model


## A four-legged animal: wolf or bear.
static func _beast(fur: Color, size: float, heavy: bool) -> Node3D:
	var model := Node3D.new()
	var thick := 0.14 if heavy else 0.08
	for x: float in [-0.13, 0.13]:
		for z: float in [-0.2, 0.2]:
			_box(model, Vector3(thick, 0.24, thick), Vector3(x, 0.12, z), fur.darkened(0.3))
	_box(model, Vector3(0.44 if heavy else 0.3, 0.38 if heavy else 0.26, 0.64), Vector3(0.0, 0.4, 0.0), fur)
	_box(model, Vector3(0.3 if heavy else 0.24, 0.26, 0.24), Vector3(0.0, 0.56, 0.38), fur.lightened(0.08))
	_box(model, Vector3(0.12, 0.11, 0.16), Vector3(0.0, 0.51, 0.55), fur.darkened(0.2))
	for x: float in [-0.08, 0.08]:
		if heavy:
			_ball(model, 0.06, Vector3(x * 1.3, 0.72, 0.34), fur)
		else:
			_cone(model, 0.05, 0.14, Vector3(x, 0.75, 0.34), fur.darkened(0.15))
		_box(model, Vector3(0.035, 0.035, 0.02), Vector3(x * 0.8, 0.6, 0.505), GOLD)
	if not heavy:
		_box(model, Vector3(0.1, 0.1, 0.34), Vector3(0.0, 0.5, -0.44), fur, Vector3(0.45, 0.0, 0.0))
	model.scale = Vector3.ONE * size
	return model


static func _dragon() -> Node3D:
	var scales := Color(0.62, 0.1, 0.12)
	var model := _beast(scales, 1.0, true)
	_box(model, Vector3(0.18, 0.42, 0.18), Vector3(0.0, 0.7, 0.34), scales, Vector3(0.4, 0.0, 0.0))
	_box(model, Vector3(0.22, 0.2, 0.36), Vector3(0.0, 0.94, 0.5), scales.lightened(0.1))
	for x: float in [-1.0, 1.0]:
		_cone(model, 0.045, 0.22, Vector3(x * 0.09, 1.1, 0.38), BONE, Vector3(-0.6, 0.0, 0.0))
		_box(model, Vector3(0.6, 0.03, 0.34), Vector3(x * 0.46, 0.84, -0.06), scales.darkened(0.25),
			Vector3(0.0, 0.0, x * 0.55))
	_box(model, Vector3(0.14, 0.14, 0.5), Vector3(0.0, 0.34, -0.52), scales, Vector3(-0.2, 0.0, 0.0))
	_cone(model, 0.1, 0.2, Vector3(0.0, 0.3, -0.84), BONE, Vector3(-PI * 0.5, 0.0, 0.0))
	model.scale = Vector3.ONE * 1.25
	return model


static func _griffin() -> Node3D:
	var lion := Color(0.75, 0.55, 0.25)
	var model := _beast(lion, 1.0, false)
	var feather := Color(0.93, 0.9, 0.82)
	_ball(model, 0.17, Vector3(0.0, 0.66, 0.4), feather)
	_cone(model, 0.07, 0.18, Vector3(0.0, 0.62, 0.6), GOLD, Vector3(PI * 0.5, 0.0, 0.0))
	for x: float in [-1.0, 1.0]:
		_box(model, Vector3(0.48, 0.04, 0.3), Vector3(x * 0.37, 0.72, -0.04), feather, Vector3(0.0, 0.0, x * 0.65))
	model.scale = Vector3.ONE * 1.15
	return model


static func _hydra() -> Node3D:
	var model := Node3D.new()
	var hide := Color(0.2, 0.5, 0.4)
	_ball(model, 0.34, Vector3(0.0, 0.26, -0.06), hide, 0.75)
	for i: int in [-1, 0, 1]:
		var lift := 0.14 if i == 0 else 0.0
		_box(model, Vector3(0.11, 0.5 + lift, 0.11), Vector3(i * 0.22, 0.6 + lift * 0.5, 0.1), hide,
			Vector3(0.25, 0.0, -i * 0.45))
		var head := Vector3(i * 0.36, 0.88 + lift, 0.22)
		_box(model, Vector3(0.18, 0.15, 0.26), head, hide.lightened(0.15))
		for x: float in [-0.05, 0.05]:
			_box(model, Vector3(0.035, 0.035, 0.02), head + Vector3(x, 0.03, 0.135), GOLD)
	_cone(model, 0.14, 0.5, Vector3(0.0, 0.12, -0.56), hide.darkened(0.2), Vector3(-PI * 0.5, 0.0, 0.0))
	model.scale = Vector3.ONE * 1.1
	return model


## An instance of a kit model, scaled and turned around the up axis.
static func _kit(parent: Node3D, path: String, position: Vector3, size: float, turn: float = 0.0) -> Node3D:
	var node := (load(path) as PackedScene).instantiate() as Node3D
	parent.add_child(node)
	node.position = position
	node.scale = Vector3.ONE * size
	node.rotation.y = turn
	return node


static func _box(parent: Node3D, size: Vector3, position: Vector3, color: Color,
		turn := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, color, position, turn)


static func _ball(parent: Node3D, radius: float, position: Vector3, color: Color,
		flatten: float = 1.0) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0 * flatten
	mesh.radial_segments = 12
	mesh.rings = 6
	return _add(parent, mesh, color, position)


static func _cylinder(parent: Node3D, radius: float, height: float, position: Vector3,
		color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	return _add(parent, mesh, color, position)


static func _cone(parent: Node3D, radius: float, height: float, position: Vector3, color: Color,
		turn := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	return _add(parent, mesh, color, position, turn)


static func _add(parent: Node3D, mesh: PrimitiveMesh, color: Color, position: Vector3,
		turn := Vector3.ZERO) -> MeshInstance3D:
	var part := _part(mesh, color, position)
	part.rotation = turn
	parent.add_child(part)
	return part


static func _part(mesh: PrimitiveMesh, color: Color, position: Vector3) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = position
	return part
