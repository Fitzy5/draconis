class_name DungeonLook
extends RefCounted
## The KayKit stone pieces a dungeon is dressed with (M18-T4): which floor, wall, pillar and props each dungeon
## uses, and where they go. Display only: DungeonView builds the collision bodies, this adds what is seen.
## Everything is picked from the cell numbers, so a dungeon looks the same on every visit.

const PATH := "res://art/models/dungeon/%s.gltf"
const MODEL_CELL := 4.0 ## A floor tile and a wall piece of the pack are 4 wide, and a wall is 4 high.
const WALL_DEPTH := 1.0 ## Thickness of a plain wall piece, unscaled.
const SIDES: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const STONEWORK: Array[String] = ["wall", "pillar"] ## Pieces that begin like this get the theme's wall picture.

## By `look` of the layout file (DungeonData.LOOKS); one that is not here yet looks like the crypt. Repeating a piece in a list makes it more common. `props` are [piece, scale] and fill the
## room corners in turn; `boss_prop` stands in the boss's room. `sheet`, `ground` and `rough` name pictures in art/textures/
## (PlaceMaterials); `light`, `torch` and `ceiling` are colors of the Palette.
const THEMES: Dictionary = {
	&"crypt": { # Old Crypt: cut stone, banners and candles
		"floors": ["floor_tile_large"],
		"walls": ["wall", "wall", "wall", "wall_cracked", "wall", "wall_arched"],
		"pillar": "pillar",
		"banners": ["banner_patternA_red", "banner_patternA_blue", "banner_shield_brown"],
		"props": [["candle_triple", 1.0], ["rubble_half", 0.35], ["candle_triple", 1.0], ["barrel_small_stack", 0.6]],
		"boss_prop": ["chest_gold", 0.75],
		"sheet": "crypt",
		"ground": "old_crypt",
		"rough": PlaceMaterials.BLOCKS,
		"light": &"torch_light_crypt",
		"torch": &"torch_light_crypt",
		"ceiling": &"stone_dark",
		"beams": false,
	},
	&"mine": { # Ember Mine: bare earth, timber, stores and a red glow
		"floors": ["floor_dirt_large", "floor_dirt_large", "floor_dirt_large_rocky"],
		"walls": ["wall_scaffold", "wall_cracked", "wall_scaffold", "wall"],
		"pillar": "pillar",
		"banners": [],
		"props": [["barrel_large", 0.6], ["crates_stacked", 0.55], ["keg", 0.6], ["box_stacked", 0.4],
				["rubble_half", 0.35]],
		"boss_prop": ["coin_stack_small", 1.4],
		"sheet": "mine",
		"ground": "ember_mine",
		"rough": PlaceMaterials.ROCK,
		"light": &"torch_light",
		"torch": &"torch_light",
		"ceiling": &"bark",
		"beams": true,
	},
}


static var _materials: Dictionary[String, StandardMaterial3D] = {}


static func theme(look: StringName) -> Dictionary:
	return THEMES.get(look, THEMES[&"crypt"])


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
	var node := (load(PATH % piece_name) as PackedScene).instantiate() as Node3D
	node.scale = Vector3.ONE * scale
	var material := _material(look, piece_name)
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		part.material_override = material
	return node


## One material for all pieces of a kind.
static func _material(look: Dictionary, piece_name: String) -> StandardMaterial3D:
	var kind := "ground" if piece_name.begins_with("floor") else "prop"
	for start in STONEWORK:
		if piece_name.begins_with(start):
			kind = "rough"
	var key := "%s/%s" % [look["sheet"], kind]
	if not _materials.has(key):
		_materials[key] = PlaceMaterials.ground_on_model(look["ground"]) if kind == "ground" \
				else PlaceMaterials.dungeon_piece(look["sheet"], look["rough"] if kind == "rough" else "")
	return _materials[key]


## Where a wall piece stands on `side` of floor cell `cell`: sunk into the wall cell, its face on the edge.
static func wall_position(layout: DungeonData, cell: Vector2i, side: Vector2i) -> Vector3:
	var depth := WALL_DEPTH * layout.cell_size / MODEL_CELL
	return layout.cell_to_world(cell) + Vector3(side.x, 0.0, side.y) * (layout.cell_size + depth) * 0.5


## Floor tiles, wall faces and pillars.
static func build_stonework(layout: DungeonData) -> Node3D:
	var root := Node3D.new()
	root.name = "Stonework"
	var look := theme(layout.look)
	var floors: Array = look["floors"]
	var walls: Array = look["walls"]
	var unit := layout.cell_size / MODEL_CELL
	var doors := {}
	for exit: Vector2i in layout.exits:
		doors[[exit, door_side(layout, exit)]] = true
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			if layout.is_wall(cell):
				if is_pillar(layout, cell):
					var pillar := piece(look, look["pillar"], 1.0)
					# Widened to about its 3 m collision box.
					pillar.scale = Vector3(1.7, layout.wall_height / MODEL_CELL, 1.7) * Vector3(unit / 0.75, 1.0, unit / 0.75)
					pillar.position = layout.cell_to_world(cell)
					root.add_child(pillar)
				else:
					continue
			var tile := piece(look, floors[_pick(cell, floors.size())], unit)
			tile.position = layout.cell_to_world(cell) + Vector3(0.0, -0.05 * unit, 0.0)
			root.add_child(tile)
			for side in SIDES:
				if not layout.is_wall(cell + side) or is_pillar(layout, cell + side) or doors.has([cell, side]):
					continue
				var wall := piece(look, walls[_pick(cell + side * 3, walls.size())], unit)
				wall.scale.y = layout.wall_height / MODEL_CELL
				wall.position = wall_position(layout, cell, side)
				wall.rotation.y = yaw_from_wall(side)
				root.add_child(wall)
	if look["beams"]:
		_add_beams(root, layout)
	return root


## The wall with a closed door in it, for an exit cell.
static func door(layout: DungeonData, cell: Vector2i) -> Node3D:
	var look := theme(layout.look)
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


## Timber props across the mine's ceiling, every other cell.
static func _add_beams(root: Node3D, layout: DungeonData) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(layout.cell_size, 0.25, 0.3)
	mesh.material = PrimitiveModels.matte(Palette.shared().wood)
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
