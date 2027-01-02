class_name PlaceMaterials
extends RefCounted
## The materials of battlefields and dungeons (M27-T8): coarse pixel pictures from `art/textures/`, in palette colors.
## `ground_<place>.png` covers one battle tile and brings its own colors; `wall_*.png` are pale gray and multiplied with
## the color of a wall or rock; `dungeon_<sheet>.png` holds the colors of the KayKit dungeon pieces. Each is replaced by
## saving over the file. `tools/make_ground_textures.py` made the first ones.

const PATH := "res://art/textures/%s.png"
const PICTURE_SIZE := 2.0 ## World units one ground or wall picture covers: a battle tile.
const BLOCKS := "wall_blocks"
const ROCK := "wall_rock"
const LEAVES := "wall_leaves"
const BARK := "wall_bark"
const NEAR_PATH := "res://art/textures/near/%s.png"
const NEAR_SIZE := 2.6 ## Metres one picture of art/textures/near/ covers.
const NEAR_LIGHT := 1.3 ## Makes up for what those pictures darken.
const ROUGH_LIGHT := 1.35 ## Makes up for what the pictures of bark and rock darken.


## The KayKit dungeon pieces in the colors of one dungeon ("crypt" or "mine"), with stonework over them when `rough`.
static func dungeon_piece(sheet: String, rough: String = "") -> StandardMaterial3D:
	var material := _pixels("dungeon_" + sheet)
	if rough != "":
		add_rough(material, rough)
	return material


## Lays a gray wall picture over a material, by its place in the world.
static func add_rough(material: BaseMaterial3D, picture: String) -> void:
	material.detail_enabled = true
	material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	material.detail_albedo = load(PATH % picture)
	material.uv2_triplanar = true
	material.uv2_world_triplanar = true
	material.uv2_scale = Vector3.ONE / PICTURE_SIZE
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS


## A copy of the material of a tree or rock in other colors. The models name their materials after what they are.
static func nature(source: BaseMaterial3D, leaves: Color, bark: Color, stone: Color) -> BaseMaterial3D:
	var material := source.duplicate() as BaseMaterial3D
	var part_name := source.resource_name.to_lower()
	if part_name.contains("leaf"):
		material.albedo_color = leaves
		add_rough(material, LEAVES)
	elif part_name.contains("bark") or part_name.contains("wood"):
		material.albedo_color = bark * ROUGH_LIGHT
		add_rough(material, BARK)
	elif part_name.contains("stone") or part_name.contains("rock"):
		material.albedo_color = stone * ROUGH_LIGHT
		add_rough(material, ROCK)
	return material


## What a wall, beam or roof seen in first person is made of (M32-T4): a picture of art/textures/near/ with its relief and
## its worn, shining places, in a color, laid on by place in the world. `tools/make_near_textures.py` makes the pictures.
static func near(picture: String, color: Color) -> StandardMaterial3D:
	var material := PrimitiveModels.matte(color * NEAR_LIGHT)
	material.albedo_texture = load(NEAR_PATH % picture)
	material.roughness_texture = material.albedo_texture
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	material.normal_enabled = true
	material.normal_texture = load(NEAR_PATH % (picture + "_normal"))
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_triplanar_sharpness = 4.0
	material.uv1_scale = Vector3.ONE / NEAR_SIZE
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # anisotropic costs about 15% more per frame
	return material


## The ground of a place seen in first person, in its own colors.
static func near_ground(place: String) -> StandardMaterial3D:
	return near("ground_" + place, Color.WHITE)


## The flame of a wall torch: a glowing ball, without its light.
static func flame(color: Color) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = 0.12
	ball.height = 0.36
	ball.radial_segments = 6
	ball.rings = 3
	ball.material = PrimitiveModels.glowing(color)
	var node := MeshInstance3D.new()
	node.name = "Flame"
	node.mesh = ball
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _pixels(picture: String) -> StandardMaterial3D:
	var material := PrimitiveModels.matte(Color.WHITE)
	material.albedo_texture = load(PATH % picture)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return material
