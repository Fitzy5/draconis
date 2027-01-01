class_name DungeonLook
extends RefCounted
## What a place entered in first person is dressed with (M18-T4, M28-T7, M32-T4): the floor, walls, props and light of each
## of the 8 looks, and where they go. The walls are built by PlaceShell; doors, banners and props are KayKit pieces. Display
## only: DungeonView builds the collision bodies, this adds what is seen.
## Everything is picked from the cell numbers, so a dungeon looks the same on every visit.

const PATH := "res://art/models/dungeon/%s.gltf"
const MODEL_CELL := 4.0 ## A floor tile and a wall piece of the pack are 4 wide, and a wall is 4 high.
const WALL_DEPTH := 1.0 ## Thickness of a plain wall piece, unscaled.
const SIDES: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const STONEWORK := "wall" ## Pieces that begin like this get the theme's wall picture.

## By `look` of the layout file (DungeonData.LOOKS). What a look leaves out comes from DEFAULTS. A piece is a name in art/models/dungeon/, or a path under art/models/. `props` are [piece, scale] and fill the room corners in turn; `boss_prop` stands in the boss's room. `sheet` and `ground` name pictures in art/textures/
## (PlaceMaterials); `light`, `torch` and `ceiling` are colors of the Palette.
const THEMES: Dictionary = {
	&"crypt": { # Old Crypt: cut stone, banners and candles
		"banners": ["banner_patternA_red", "banner_patternA_blue", "banner_shield_brown"],
		"props": [["candle_triple", 1.0], ["rubble_half", 0.35], ["candle_triple", 1.0], ["barrel_small_stack", 0.6]],
		"boss_prop": ["chest_gold", 0.75],
		"sheet": "crypt",
		"ground": "old_crypt",
		"wall": &"stone",
		"trim": &"stone_dark",
		"ribs": true,
		"light": &"torch_light_crypt", # cold, against the warm torches
		"power": 0.8,
		"ceiling": &"stone_dark",
	},
	&"mine": { # Ember Mine: bare earth, timber, stores and a red glow
		"banners": [],
		"props": [["barrel_large", 0.6], ["crates_stacked", 0.55], ["keg", 0.6], ["box_stacked", 0.4],
				["rubble_half", 0.35]],
		"boss_prop": ["coin_stack_small", 1.4],
		"shell": PlaceShell.MINE,
		"wall": &"brick",
		"sheet": "mine",
		"ground": "ember_mine",
		"light": &"ember",
		"light_drop": 0.9,
		"ceiling": &"", # part of the shell
		"beams": true,
	},
	&"cave": { # bare wet rock, pale mushrooms and puddles
		"shell": PlaceShell.ROCK,
		"props": [["nature/stone_tallC.glb", 1.8], ["nature/stone_largeA.glb", 1.3], ["rubble_half", 0.35],
				["nature/stone_tallA.glb", 1.5]],
		"ground": "cave",
		"light": &"water_glint",
		"power": 2.0,
		"light_drop": 1.0,
		"ceiling": &"", # part of the shell
	},
	&"tower": { # pale stone, plank floors, rugs and high windows
		"banners": ["banner_patternA_blue", "banner_shield_brown"],
		"props": [["box_stacked", 0.45], ["candle_triple", 1.3], ["keg", 0.6], ["candle_triple", 1.3]],
		"sheet": "tower",
		"ground": "tower",
		"wall": &"stone_pale",
		"trim": &"stone",
		"wall_picture": PlaceMesh.BRICKS,
		"niche": &"books",
		"ceiling": &"wood",
		"beams": true,
		"windows": true,
		"light": &"flower",
		"power": 0.8,
		"light_drop": 1.0,
		"rug": &"leaf_red",
	},
	&"town_street": { # cobbles between house fronts
		"shell": PlaceShell.HOUSES,
		"props": [["props/barrel.gltf", 5.0], ["props/crate_A_big.gltf", 5.0], ["nature/log_stack.glb", 2.2],
				["props/sack.gltf", 8.0], ["props/wheelbarrow.gltf", 4.5]],
		"ground": "town_street",
		"beyond": [["buildings/building_church_red.gltf", 9.0], ["buildings/building_tower_A_red.gltf", 10.0]],
		"sky": {"top": &"sky_horizon", "horizon": &"stone_pale", "fog": &"fog", "sun": &"torch_light", "energy": 1.9},
	},
	&"camp": { # trampled earth inside a palisade, tents and cook fires
		"shell": PlaceShell.PALISADE,
		"props": [["nature/tent_smallOpen.glb", 4.2], ["props/weaponrack.gltf", 6.0], ["nature/tent_detailedClosed.glb", 3.4],
				["nature/log_stack.glb", 2.4], ["nature/tent_smallClosed.glb", 4.2], ["props/target.gltf", 6.0]],
		"pillar": "nature/tent_detailedClosed.glb",
		"ground": "camp",
		"beyond": [["nature/tree_pineTallA.glb", 8.0], ["nature/tree_pineRoundA.glb", 7.0], ["nature/tree_pineTallA.glb", 9.5]],
		"campfires": true,
		"sky": {"top": &"sky_horizon", "horizon": &"steel", "fog": &"fog", "sun": &"sun", "energy": 2.6},
	},
	&"ruin": { # overgrown broken walls under the open sky
		"shell": PlaceShell.RUIN,
		"props": [["rubble_half", 0.4], ["nature/tree_oak.glb", 2.6], ["nature/stone_tallC.glb", 1.8], ["rubble_half", 0.3],
				["nature/stump_round.glb", 2.8]],
		"sheet": "tower",
		"ground": "ruin",
		"tufts": &"grass_tuft",
		"beyond": [["nature/tree_oak.glb", 7.0], ["nature/tree_default.glb", 8.0], ["nature/tree_oak.glb", 6.0]],
		"sky": {"top": &"steel_dark", "horizon": &"water_glint", "fog": &"fog", "sun": &"flower", "energy": 2.2},
	},
	&"burnt_town": { # what is left of a street, under smoke and a red sky
		"shell": PlaceShell.BURNT,
		"props": [["rubble_half", 0.4], ["nature/log_stack.glb", 2.2], ["props/crate_A_big.gltf", 5.0], ["rubble_half", 0.3]],
		"pillar": "buildings/building_destroyed.gltf",
		"ground": "burnt_town",
		"beyond": [["buildings/building_destroyed.gltf", 5.0], ["buildings/building_church_red.gltf", 8.0]],
		"tint": &"leaf_dead",
		"campfires": true,
		"sky": {"top": &"smoke", "horizon": &"ember", "fog": &"stone_red", "sun": &"fire", "energy": 1.6},
	},
}
const DEFAULTS: Dictionary = {
	"shell": PlaceShell.HEWN, ## Style of the walls.
	"wall": &"stone", ## HEWN and the cave rock: the color of the walls,
	"trim": &"stone_dark", ## of their foot, edges and ribs,
	"wall_picture": PlaceMesh.BLOCKS, ## and the picture on them.
	"pillar": "", ## A model instead of walls on a wall cell with floor all around, made to fill it.
	"banners": [],
	"boss_prop": ["chest_gold", 0.75],
	"sheet": "mine",
	"light": &"torch_light",
	"power": 1.0, ## Of the light in the middle of a room.
	"light_drop": 0.4, ## How far it hangs under the ceiling: lower where beams or rock would hide it.
	"torch": &"torch_light",
	"ceiling": &"stone_dark", ## Empty: none.
	"beams": false,
	"niche": &"bones", ## What lies in the niches of HEWN walls: bones or books.
	"ribs": false, ## Stone ribs under the ceiling, around every cell.
	"windows": false, ## High slits of daylight on some walls.
	"rug": &"", ## Color of a rug in each room.
	"tufts": &"", ## Color of grass between the stones.
	"campfires": false, ## A fire near the middle of every second room.
	"beyond": [], ## [model, height in metres], seen over the walls of an outdoor place.
	"tint": &"", ## Darkens buildings and props of the hexagon pack.
	"sky": {}, ## Outdoors: colors and strength for WorldLight.open_sky. Such a place has no ceiling.
}


static var _materials: Dictionary[String, StandardMaterial3D] = {}


static func theme(look: StringName) -> Dictionary:
	return (THEMES.get(look, THEMES[&"crypt"]) as Dictionary).merged(DEFAULTS)


static func is_outdoors(look: Dictionary) -> bool:
	return not (look["sky"] as Dictionary).is_empty()


## A wall cell with floor on all four sides.
static func is_pillar(layout: DungeonData, cell: Vector2i) -> bool:
	return layout.is_wall(cell) and SIDES.all(
			func(side: Vector2i) -> bool: return not layout.is_wall(cell + side))


## The side of an exit cell the door stands on: a wall, preferably one faced on the way in.
static func door_side(layout: DungeonData, cell: Vector2i) -> Vector2i:
	for side in SIDES:
		if layout.is_wall(cell + side) and not layout.is_wall(cell - side):
			return side
	for side in SIDES:
		if layout.is_wall(cell + side):
			return side
	return Vector2i.DOWN


## Turns a piece that faces +z so that it faces away from `side`, back into the room.
static func yaw_from_wall(side: Vector2i) -> float:
	return atan2(-side.x, -side.y)


## A piece of the pack in the colors of a dungeon.
static func piece(look: Dictionary, piece_name: String, scale: float) -> Node3D:
	if piece_name.contains("/"):
		return _model(look, piece_name, scale)
	var node := (load(PATH % piece_name) as PackedScene).instantiate() as Node3D
	node.scale = Vector3.ONE * scale
	var material := _material(look, piece_name)
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		part.material_override = material
	return node


## A model of another pack: nature in the palette's colors, buildings and their props in their own.
static func _model(look: Dictionary, path: String, scale: float) -> Node3D:
	var node := (load("res://art/models/" + path) as PackedScene).instantiate() as Node3D
	node.scale = Vector3.ONE * scale
	if path.begins_with("nature/"):
		PrimitiveModels.paint_nature(node)
	elif look["tint"] != &"":
		for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			for surface in part.mesh.get_surface_count():
				var material := part.mesh.surface_get_material(surface).duplicate() as BaseMaterial3D
				material.albedo_color = Palette.color(look["tint"])
				part.set_surface_override_material(surface, material)
	return node


## One material for all pieces of a kind.
static func _material(look: Dictionary, piece_name: String) -> StandardMaterial3D:
	var is_wall := piece_name.begins_with(STONEWORK)
	var key := "%s/%s" % [look["sheet"], is_wall]
	if not _materials.has(key):
		_materials[key] = PlaceMaterials.dungeon_piece(look["sheet"], PlaceMaterials.BLOCKS if is_wall else "")
	return _materials[key]


## Where a wall piece stands on `side` of floor cell `cell`: sunk into the wall cell, its face on the edge.
static func wall_position(layout: DungeonData, cell: Vector2i, side: Vector2i) -> Vector3:
	var depth := WALL_DEPTH * layout.cell_size / MODEL_CELL
	return layout.cell_to_world(cell) + Vector3(side.x, 0.0, side.y) * (layout.cell_size + depth) * 0.5


## The ground, the walls and what belongs to them.
static func build_stonework(layout: DungeonData) -> Node3D:
	var root := Node3D.new()
	root.name = "Stonework"
	var look := theme(layout.look)
	if look["pillar"] != "":
		for cell: Vector2i in layout.walls:
			if is_pillar(layout, cell):
				root.add_child(_filled_cell(layout, look, cell))
	root.add_child(_level_ground(layout, look))
	root.add_child(PlaceShell.build(layout, look))
	if look["beams"]:
		_add_beams(root, layout)
	root.add_child(_build_details(layout, look))
	if not (look["beyond"] as Array).is_empty():
		root.add_child(_build_beyond(layout, look))
	return root


static func _level_ground(layout: DungeonData, look: Dictionary) -> MeshInstance3D:
	var size := Vector2(layout.width, layout.height) * layout.cell_size
	var plane := PlaneMesh.new()
	plane.size = size + Vector2.ONE * (120.0 if is_outdoors(look) else 0.0)
	plane.material = PlaceMaterials.near_ground(look["ground"])
	var node := MeshInstance3D.new()
	node.name = "Ground"
	node.mesh = plane
	node.position = Vector3(size.x / 2.0, 0.0, size.y / 2.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## A model as wide as the cell it stands on, which the player cannot enter.
static func _filled_cell(layout: DungeonData, look: Dictionary, cell: Vector2i) -> Node3D:
	var node := piece(look, look["pillar"], 1.0)
	var bounds := _bounds(node)
	node.scale = Vector3.ONE * layout.cell_size / maxf(bounds.size.x, bounds.size.z)
	node.position = layout.cell_to_world(cell)
	node.rotation.y = PI / 2.0 * _pick(cell, 4)
	return node


static func _bounds(node: Node3D) -> AABB:
	var bounds := AABB()
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		bounds = bounds.merge(part.mesh.get_aabb())
	return bounds


## Rugs, windows and grass.
static func _build_details(layout: DungeonData, look: Dictionary) -> Node3D:
	var mesh := PlaceMesh.new()
	if look["rug"] != &"":
		for room in layout.rooms:
			var rect: Rect2i = room["rect"]
			var middle := (Vector2(rect.position) + Vector2(rect.size) / 2.0) * layout.cell_size
			var where := Transform3D(Basis(), Vector3(middle.x, 0.0, middle.y))
			var size := Vector2(rect.size) * layout.cell_size * 0.5
			mesh.box(where, Vector3(0.0, 0.03, 0.0), Vector3(size.x, 0.06, size.y), &"gold", PlaceMesh.CLOTH)
			mesh.box(where, Vector3(0.0, 0.05, 0.0), Vector3(size.x - 0.5, 0.06, size.y - 0.5), look["rug"], PlaceMesh.CLOTH)
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			if layout.is_wall(cell):
				continue
			if look["tufts"] != &"" and not layout.is_filled(cell):
				for i in 3:
					var roll := absi(hash(Vector3i(x, y, i)))
					var spot := Transform3D(Basis(), layout.cell_to_world(cell)
						+ Vector3((roll % 100 - 50) / 100.0, 0.0, (roll / 100 % 100 - 50) / 100.0) * layout.cell_size * 0.9)
					for blade in 3:
						mesh.pole(spot, Vector3(0.09 * (blade - 1), 0.0, 0.06 * (blade % 2)), 0.06, 0.0,
							0.22 + 0.08 * ((roll / 10000 + blade) % 4), look["tufts"], "", 4)
			for side in SIDES:
				# Beside the torches and levers, never on a wall two rooms share.
				if not look["windows"] or not layout.is_wall(cell + side) or not layout.is_wall(cell + side * 2) \
						or layout.is_exit(cell) or layout.has_switch_on(cell, side) or _pick(cell + side, 3) != 0 or is_pillar(layout, cell + side):
					continue
				var where := PlaceShell.face(layout, cell, side)
				var at := Vector3(0.0, layout.wall_height * 0.66, 0.0)
				mesh.box(where, at, Vector3(0.9, 1.5, 0.3), &"stone_pale")
				mesh.box(where, at + Vector3(0.0, 0.0, 0.02), Vector3(0.5, 1.2, 0.3), &"water_glint", PlaceMesh.GLOWS)
				mesh.box(where, at + Vector3(0.0, 0.0, 0.04), Vector3(0.07, 1.2, 0.3), &"stone_dark")
	return mesh.instance("Details")


## Trees, towers and roofs behind the walls: on wall cells no floor touches, and all around the place.
static func _build_beyond(layout: DungeonData, look: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Beyond"
	var models: Array = look["beyond"]
	for y in range(-3, layout.height + 3):
		for x in range(-3, layout.width + 3):
			var cell := Vector2i(x, y)
			var near_floor := false
			for dy: int in [-1, 0, 1]:
				for dx: int in [-1, 0, 1]:
					near_floor = near_floor or not layout.is_wall(cell + Vector2i(dx, dy))
			var roll := absi(hash(Vector3i(x, y, 77)))
			if near_floor or roll % 5 != 0:
				continue
			var choice: Array = models[roll / 5 % models.size()]
			var node := piece(look, choice[0], 1.0)
			node.scale = Vector3.ONE * float(choice[1]) / _bounds(node).size.y
			node.position = layout.cell_to_world(cell)
			node.rotation.y = roll % 7
			root.add_child(node)
	return root


## The wall with a closed door in it, for an exit cell.
static func door(layout: DungeonData, cell: Vector2i) -> Node3D:
	var look := theme(layout.look)
	if is_outdoors(look):
		return PlaceShell.gate(layout, cell)
	var side := door_side(layout, cell)
	var node := piece(look, "wall_doorway", layout.cell_size / MODEL_CELL)
	node.name = "Door"
	node.scale.y = layout.wall_height / MODEL_CELL
	node.position = wall_position(layout, cell, side)
	node.rotation.y = yaw_from_wall(side)
	return node


## Corner props in every room, and banners beside the torches.
static func build_props(layout: DungeonData) -> Node3D:
	var root := Node3D.new()
	root.name = "Props"
	var look := theme(layout.look)
	var props: Array = look["props"]
	var banners: Array = look["banners"]
	var next := 0
	for room in layout.rooms:
		var rect: Rect2i = room["rect"]
		var boss_room := layout.chest.is_empty() and layout.encounters.any(func(encounter: Dictionary) -> bool:
			return encounter.has("boss") and rect.has_point(encounter["cell"]))
		var last := rect.end - Vector2i.ONE
		var corners := {
			rect.position: Vector2(-1, -1), Vector2i(last.x, rect.position.y): Vector2(1, -1),
			Vector2i(rect.position.x, last.y): Vector2(-1, 1), last: Vector2(1, 1),
		}
		var boss_placed := false
		for cell: Vector2i in corners:
			var out: Vector2 = corners[cell]
			if not _free_corner(layout, cell, Vector2i(out)):
				continue
			var choice: Array = props[next % props.size()]
			if boss_room and not boss_placed:
				choice = look["boss_prop"]
				boss_placed = true
			else:
				next += 1
			root.add_child(_corner_prop(layout, cell, out, choice))
		if banners.is_empty():
			continue
		var middle := rect.position + rect.size / 2
		for spot: Array in [[Vector2i(middle.x - 1, rect.position.y), Vector2i.UP],
				[Vector2i(middle.x + 1, rect.position.y), Vector2i.UP],
				[Vector2i(middle.x - 1, last.y), Vector2i.DOWN], [Vector2i(middle.x + 1, last.y), Vector2i.DOWN]]:
			var cell: Vector2i = spot[0]
			var side: Vector2i = spot[1]
			if layout.is_wall(cell) or not layout.is_wall(cell + side) or layout.is_exit(cell) \
					or layout.has_switch_on(cell, side):
				continue
			var banner := piece(look, banners[layout.rooms.find(room) % banners.size()], layout.cell_size / MODEL_CELL)
			# A banner hangs off the front of a wall piece; a little further out, so no wall style swallows it.
			banner.position = wall_position(layout, cell, side) - Vector3(side.x, 0.0, side.y) * 0.15
			banner.scale.y = layout.wall_height / MODEL_CELL
			banner.rotation.y = yaw_from_wall(side)
			root.add_child(banner)
	return root


static func _free_corner(layout: DungeonData, cell: Vector2i, out: Vector2i) -> bool:
	if layout.is_wall(cell) or layout.is_exit(cell) or cell == layout.start_cell or layout.is_filled(cell) \
			or layout.has_switch_on(cell, Vector2i(out.x, 0)) or layout.has_switch_on(cell, Vector2i(0, out.y)):
		return false
	if layout.encounters.any(func(encounter: Dictionary) -> bool: return encounter["cell"] == cell):
		return false
	return layout.is_wall(cell + Vector2i(out.x, 0)) and layout.is_wall(cell + Vector2i(0, out.y))


## A prop pushed into a corner, solid so the player does not walk through it.
static func _corner_prop(layout: DungeonData, cell: Vector2i, out: Vector2, choice: Array) -> StaticBody3D:
	var look := theme(layout.look)
	var body := StaticBody3D.new()
	body.position = layout.cell_to_world(cell) + Vector3(out.x, 0.0, out.y) * (layout.cell_size * 0.5 - 0.65)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.45
	cylinder.height = 1.2
	shape.shape = cylinder
	shape.position.y = 0.6
	body.add_child(shape)
	var node := piece(look, choice[0], choice[1])
	node.rotation.y = atan2(-out.x, -out.y)
	if choice[0] == "rubble_half": # its origin is at one end
		node.position = -(node.basis * Vector3(2.0, 0.0, 0.0))
	body.add_child(node)
	return body


## Timber props across the ceiling, every other cell.
static func _add_beams(root: Node3D, layout: DungeonData) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(layout.cell_size, 0.25, 0.3)
	mesh.material = PlaceMaterials.near(PlaceMesh.WOOD, Palette.shared().wood)
	for y in layout.height:
		for x in layout.width:
			if layout.is_wall(Vector2i(x, y)) or y % 2 != 0:
				continue
			var beam := MeshInstance3D.new()
			beam.mesh = mesh
			beam.position = layout.cell_to_world(Vector2i(x, y)) + Vector3(0.0, layout.wall_height - 0.12, 0.0)
			root.add_child(beam)


static func _pick(cell: Vector2i, count: int) -> int:
	return posmod(cell.x * 7 + cell.y * 13 + cell.x * cell.y, count)
