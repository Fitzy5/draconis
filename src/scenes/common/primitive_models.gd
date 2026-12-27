class_name PrimitiveModels
extends RefCounted
## Placeholder 3D models (M13-T3), built from simple parts and the few Kenney CC0 pieces in art/models.
## Every model is a Node3D standing on y = 0 and facing +z. Display only: nothing here knows any rules.
## ModelLibrary (M15-T2) is the lookup screens use; these are its fallback.
## All looks are [PLACEHOLDER].

const NATURE := "res://art/models/nature/"
const CASTLE := "res://art/models/castle/"

const CHAMPION_SCALE := 1.15
## Palette colors of the Nature Kit's materials in a place on the map, by a part of their name. The first that fits.
const NATURE_COLORS: Dictionary[String, StringName] = {
	"leafsFall": &"straw", "leaf": &"leaf_fields", "grass": &"grass_tuft", "Bark": &"bark", "wood": &"wood",
	"stone": &"stone_pale", "dirt": &"dirt", "colorRedDark": &"straw", "colorRed": &"cloth_pale",
}

## Two-legged units: palette colors of the body, head (skin) and hat, the weapon and the color its blade or tip glows in,
## size, champion (gold trim).
const HUMANOIDS: Dictionary[StringName, Dictionary] = {
	&"swordsman": {"body": &"steel_dark", "hat": &"helm", "weapon": &"sword"},
	&"knight": {"body": &"steel", "hat": &"helm", "weapon": &"sword", "champion": true},
	&"bowman": {"body": &"leather", "hat": &"hood", "weapon": &"bow"},
	&"archer": {"body": &"leaf_forest", "hat": &"hood", "weapon": &"bow", "champion": true},
	&"skirmisher": {"body": &"bark", "hat": &"hood", "weapon": &"daggers"},
	&"rogue": {"body": &"cloth_dark", "hat": &"hood", "weapon": &"daggers", "champion": true},
	&"goblin": {"body": &"leather", "skin": &"goblin_skin", "hat": &"hood", "hat_color": &"goblin_skin",
		"weapon": &"daggers", "scale": 0.7},
	&"battle_mage": {"body": &"cloth_dark", "hat": &"pointed", "weapon": &"staff", "glow": &"magic_fire"},
	&"mage": {"body": &"water", "hat": &"pointed", "weapon": &"staff", "glow": &"magic_fire", "champion": true},
	&"acolyte": {"body": &"stone_pale", "hat": &"hood", "weapon": &"staff", "glow": &"magic_heal"},
	&"cleric": {"body": &"cloth_pale", "hat": &"pointed", "weapon": &"staff", "glow": &"magic_heal", "champion": true},
	&"storm_shaman": {"body": &"stone_dark", "hat": &"horns", "weapon": &"staff", "glow": &"magic_lightning"},
	&"shaman": {"body": &"fur", "hat": &"horns", "weapon": &"staff", "glow": &"magic_lightning", "champion": true},
	&"skeleton": {"body": &"bone", "skin": &"bone", "hat": &"none", "weapon": &"sword"},
	&"cultist": {"body": &"stone_red", "hat": &"hood", "weapon": &"staff", "glow": &"magic_fire"},
}


## The model of a unit type id. An id without a look of its own gets a plain grey figure.
static func unit(unit_id: StringName) -> Node3D:
	var model: Node3D
	match unit_id:
		&"commander", &"commander_cleric", &"commander_ranger", &"commander_rogue", &"commander_wizard":
			model = rider()
		&"wolf":
			model = _beast(Palette.shared().stone_dark, 0.8, false)
		&"cave_bear":
			model = _beast(Palette.shared().fur, 1.2, true)
		&"dragon":
			model = _dragon()
		&"griffin":
			model = _griffin()
		&"hydra":
			model = _hydra()
		_:
			model = _humanoid(HUMANOIDS.get(unit_id, {"body": &"steel", "hat": &"none", "weapon": &"none"}))
	model.name = "Unit"
	model.set_meta("unit_id", unit_id)
	return model


## The commander: a knight with a banner on a horse.
static func rider() -> Node3D:
	var model := Node3D.new()
	model.name = "Rider"
	var coat := Palette.shared().cloth_pale
	for x: float in [-0.12, 0.12]:
		for z: float in [-0.24, 0.24]:
			_box(model, Vector3(0.09, 0.32, 0.09), Vector3(x, 0.16, z), coat.darkened(0.25))
	_box(model, Vector3(0.34, 0.28, 0.66), Vector3(0.0, 0.44, 0.0), coat)
	_box(model, Vector3(0.18, 0.36, 0.18), Vector3(0.0, 0.66, 0.34), coat, Vector3(0.5, 0.0, 0.0))
	_box(model, Vector3(0.18, 0.18, 0.34), Vector3(0.0, 0.82, 0.48), coat)
	for x: float in [-0.06, 0.06]:
		_cone(model, 0.04, 0.1, Vector3(x, 0.96, 0.4), coat.darkened(0.25))
	_box(model, Vector3(0.06, 0.34, 0.08), Vector3(0.0, 0.72, 0.24), Palette.shared().cloth_dark, Vector3(0.5, 0.0, 0.0)) # mane
	_box(model, Vector3(0.08, 0.34, 0.08), Vector3(0.0, 0.42, -0.38), Palette.shared().cloth_dark, Vector3(0.35, 0.0, 0.0)) # tail
	_box(model, Vector3(0.38, 0.08, 0.34), Vector3(0.0, 0.6, -0.04), Palette.shared().player) # saddle cloth
	for x: float in [-0.2, 0.2]:
		_box(model, Vector3(0.08, 0.26, 0.12), Vector3(x, 0.52, 0.0), Palette.shared().steel.darkened(0.3))
	_box(model, Vector3(0.28, 0.32, 0.2), Vector3(0.0, 0.8, -0.04), Palette.shared().steel)
	_box(model, Vector3(0.3, 0.06, 0.22), Vector3(0.0, 0.7, -0.04), Palette.shared().gold)
	_ball(model, 0.11, Vector3(0.0, 1.06, -0.04), Palette.shared().skin)
	_cylinder(model, 0.125, 0.1, Vector3(0.0, 1.15, -0.04), Palette.shared().steel)
	_cone(model, 0.05, 0.14, Vector3(0.0, 1.27, -0.04), Palette.shared().player)
	_cylinder(model, 0.018, 1.0, Vector3(0.21, 1.05, -0.08), Palette.shared().wood) # banner pole
	_box(model, Vector3(0.02, 0.24, 0.34), Vector3(0.21, 1.42, -0.26), Palette.shared().player)
	_ball(model, 0.04, Vector3(0.21, 1.58, -0.08), Palette.shared().gold)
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


## Gives a Nature Kit model the colors of the palette.
static func paint_nature(body: Node3D) -> void:
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var material_name := part.mesh.surface_get_material(surface).resource_name
			for pattern in NATURE_COLORS:
				if material_name.contains(pattern):
					var color := Palette.color(NATURE_COLORS[pattern])
					part.set_surface_override_material(surface, PlaceMaterials.nature(part.mesh.surface_get_material(surface), color, color, color))
					break


## A flat oval of ground, `size` wide and deep, just above the map's own. It is as easy to see in the shadow as the road.
static func ground_patch(color_name: StringName, size: Vector2) -> MeshInstance3D:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.47
	disc.bottom_radius = 0.5
	disc.height = 0.05
	disc.radial_segments = 24
	disc.rings = 0
	var material := YardMaterial.new()
	material.color_name = color_name
	material.radius = disc.top_radius
	disc.material = material
	var patch := MeshInstance3D.new()
	patch.name = "Ground"
	patch.mesh = disc
	patch.scale = Vector3(size.x, 1.0, size.y)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return patch


## A flag on a pole; the cloth has the given colour.
static func flag(color: Color) -> Node3D:
	var model := Node3D.new()
	model.name = "Flag"
	model.set_meta("color", color)
	_cylinder(model, 0.025, 1.25, Vector3(0.0, 0.625, 0.0), Palette.shared().wood)
	var cloth := _box(model, Vector3(0.38, 0.24, 0.03), Vector3(0.2, 1.11, 0.0), color)
	cloth.name = "Cloth"
	_glow(cloth)
	_ball(model, 0.045, Vector3(0.0, 1.27, 0.0), Palette.shared().gold)
	return model


## The home base: a keep with four towers and walls (Kenney Castle Kit).
static func keep() -> Node3D:
	var model := Node3D.new()
	model.name = "Keep"
	var height := 0.0
	for piece: String in ["tower-square-base", "tower-square-mid-windows", "tower-square-top-roof-high"]:
		_kit(model, CASTLE + piece + ".glb", Vector3(0.0, height, 0.0), 0.62)
		height += 0.9 # both lower pieces are 1.45 units tall
	for x: float in [-0.55, 0.55]:
		for z: float in [-0.55, 0.55]:
			_kit(model, CASTLE + "tower-hexagon-base.glb", Vector3(x, 0.0, z), 0.42)
			_kit(model, CASTLE + "tower-hexagon-roof.glb", Vector3(x, 0.79, z), 0.42)
	for side: float in [-1.0, 1.0]:
		_kit(model, CASTLE + "wall.glb", Vector3(side * 0.55, 0.0, 0.0), 0.34)
		_kit(model, CASTLE + "wall.glb", Vector3(0.0, 0.0, side * 0.55), 0.34, PI * 0.5)
	var banner := _kit(model, CASTLE + "flag.glb", Vector3(0.0, 3.2, 0.0), 0.6)
	banner.name = "Banner"
	return model


## A dungeon entrance: the Nature Kit cave mouth in a mound of rocks.
static func cave() -> Node3D:
	var model := Node3D.new()
	model.name = "Cave"
	_box(model, Vector3(0.62, 0.66, 0.1), Vector3(0.0, 0.33, 0.14), Palette.shared().cloth_dark) # the dark behind the arch
	_kit(model, NATURE + "cliff_cave_stone.glb", Vector3(0.0, 0.0, -0.22), 1.0)
	_kit(model, NATURE + "stone_tallA.glb", Vector3(0.0, 0.0, -0.2), 0.95)
	_kit(model, NATURE + "stone_largeA.glb", Vector3(-0.55, 0.0, 0.1), 0.6, 0.7)
	_kit(model, NATURE + "stone_largeA.glb", Vector3(0.55, 0.0, 0.1), 0.55, -0.5)
	paint_nature(model)
	for x: float in [-0.62, 0.62]: # so that it is found from afar
		var torch := WorldLight.make_torch(3.5)
		torch.position = Vector3(x, 0.72, 0.4)
		model.add_child(torch)
	return model


static func _humanoid(look: Dictionary) -> Node3D:
	var model := Node3D.new()
	var body := Palette.color(look["body"])
	var skin := Palette.color(look.get("skin", &"skin"))
	var glow := Palette.color(look.get("glow", &"magic_physical"))
	var champion: bool = look.get("champion", false)
	for x: float in [-0.08, 0.08]:
		_box(model, Vector3(0.11, 0.24, 0.13), Vector3(x, 0.12, 0.0), body.darkened(0.45))
	_box(model, Vector3(0.32, 0.34, 0.2), Vector3(0.0, 0.41, 0.0), body)
	for x: float in [-0.21, 0.21]:
		_box(model, Vector3(0.09, 0.3, 0.11), Vector3(x, 0.41, 0.0), body.darkened(0.15))
	_ball(model, 0.13, Vector3(0.0, 0.71, 0.0), skin)
	for x: float in [-0.045, 0.045]:
		_box(model, Vector3(0.03, 0.03, 0.02), Vector3(x, 0.73, 0.125), Palette.shared().cloth_dark)
	var hat_color := Palette.color(look["hat_color"]) if look.has("hat_color") else body.darkened(0.2)
	match look["hat"]:
		&"helm":
			_cylinder(model, 0.15, 0.1, Vector3(0.0, 0.82, 0.0), Palette.shared().steel.darkened(0.15))
			_box(model, Vector3(0.04, 0.08, 0.24), Vector3(0.0, 0.9, 0.0), body.lightened(0.2))
		&"hood":
			_cone(model, 0.17, 0.22, Vector3(0.0, 0.86, -0.02), hat_color)
		&"pointed":
			_cylinder(model, 0.2, 0.03, Vector3(0.0, 0.81, 0.0), hat_color)
			_cone(model, 0.12, 0.32, Vector3(0.0, 0.98, 0.0), hat_color)
		&"horns":
			for x: float in [-0.12, 0.12]:
				_cone(model, 0.045, 0.2, Vector3(x, 0.87, 0.0), Palette.shared().bone, Vector3(0.0, 0.0, -x * 5.0))
	match look["weapon"]:
		&"sword":
			_glow(_box(model, Vector3(0.05, 0.42, 0.1), Vector3(0.27, 0.6, 0.08), glow))
			_box(model, Vector3(0.14, 0.04, 0.1), Vector3(0.27, 0.4, 0.08), Palette.shared().wood)
			_box(model, Vector3(0.05, 0.3, 0.24), Vector3(-0.29, 0.43, 0.03), body.lightened(0.15))
		&"daggers":
			for x: float in [-0.27, 0.27]:
				_glow(_box(model, Vector3(0.05, 0.06, 0.26), Vector3(x, 0.3, 0.14), glow))
		&"bow":
			for y: float in [-1.0, 1.0]:
				_glow(_box(model, Vector3(0.05, 0.28, 0.06), Vector3(0.28, 0.45 + y * 0.13, 0.08), glow,
					Vector3(y * -0.4, 0.0, 0.0)))
			_box(model, Vector3(0.01, 0.52, 0.01), Vector3(0.28, 0.45, 0.03), Palette.shared().bone)
			_box(model, Vector3(0.12, 0.3, 0.1), Vector3(0.0, 0.5, -0.16), Palette.shared().wood) # quiver
		&"staff":
			_cylinder(model, 0.02, 0.86, Vector3(0.28, 0.45, 0.06), Palette.shared().wood)
			_glow(_ball(model, 0.1, Vector3(0.28, 0.93, 0.06), glow))
	if champion:
		_box(model, Vector3(0.34, 0.05, 0.22), Vector3(0.0, 0.3, 0.0), Palette.shared().gold)
		for x: float in [-0.21, 0.21]:
			_ball(model, 0.075, Vector3(x, 0.57, 0.0), Palette.shared().gold)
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
		_glow(_box(model, Vector3(0.05, 0.05, 0.02), Vector3(x * 0.8, 0.6, 0.505), Palette.shared().glow_eyes))
	if not heavy:
		_box(model, Vector3(0.1, 0.1, 0.34), Vector3(0.0, 0.5, -0.44), fur, Vector3(0.45, 0.0, 0.0))
	model.scale = Vector3.ONE * size
	return model


static func _dragon() -> Node3D:
	var scales := Palette.shared().stone_red
	var model := _beast(scales, 1.0, true)
	_box(model, Vector3(0.18, 0.42, 0.18), Vector3(0.0, 0.7, 0.34), scales, Vector3(0.4, 0.0, 0.0))
	_box(model, Vector3(0.22, 0.2, 0.36), Vector3(0.0, 0.94, 0.5), scales.lightened(0.1))
	for x: float in [-1.0, 1.0]:
		_cone(model, 0.045, 0.22, Vector3(x * 0.09, 1.1, 0.38), Palette.shared().bone, Vector3(-0.6, 0.0, 0.0))
		_box(model, Vector3(0.6, 0.03, 0.34), Vector3(x * 0.46, 0.84, -0.06), scales.darkened(0.25),
			Vector3(0.0, 0.0, x * 0.55))
	_box(model, Vector3(0.14, 0.14, 0.5), Vector3(0.0, 0.34, -0.52), scales, Vector3(-0.2, 0.0, 0.0))
	_cone(model, 0.1, 0.2, Vector3(0.0, 0.3, -0.84), Palette.shared().bone, Vector3(-PI * 0.5, 0.0, 0.0))
	model.scale = Vector3.ONE * 1.25
	return model


static func _griffin() -> Node3D:
	var lion := Palette.shared().straw
	var model := _beast(lion, 1.0, false)
	var feather := Palette.shared().bone
	_ball(model, 0.17, Vector3(0.0, 0.66, 0.4), feather)
	_cone(model, 0.07, 0.18, Vector3(0.0, 0.62, 0.6), Palette.shared().gold, Vector3(PI * 0.5, 0.0, 0.0))
	for x: float in [-1.0, 1.0]:
		_box(model, Vector3(0.48, 0.04, 0.3), Vector3(x * 0.37, 0.72, -0.04), feather, Vector3(0.0, 0.0, x * 0.65))
	model.scale = Vector3.ONE * 1.15
	return model


static func _hydra() -> Node3D:
	var model := Node3D.new()
	var hide := Palette.shared().hide
	_ball(model, 0.34, Vector3(0.0, 0.26, -0.06), hide, 0.75)
	for i: int in [-1, 0, 1]:
		var lift := 0.14 if i == 0 else 0.0
		_box(model, Vector3(0.11, 0.5 + lift, 0.11), Vector3(i * 0.22, 0.6 + lift * 0.5, 0.1), hide,
			Vector3(0.25, 0.0, -i * 0.45))
		var head := Vector3(i * 0.36, 0.88 + lift, 0.22)
		_box(model, Vector3(0.18, 0.15, 0.26), head, hide.lightened(0.15))
		for x: float in [-0.05, 0.05]:
			_glow(_box(model, Vector3(0.05, 0.05, 0.02), head + Vector3(x, 0.03, 0.135), Palette.shared().glow_eyes))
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
	mesh.material = matte(color)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = position
	return part


static func _glow(part: MeshInstance3D) -> void:
	var mesh := part.mesh as PrimitiveMesh
	mesh.material = glowing((mesh.material as StandardMaterial3D).albedo_color)


## Worn and without shine.
static func matte(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material


## Shown in its full color whatever the light. Strong emission would turn white under the filter.
static func glowing(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
