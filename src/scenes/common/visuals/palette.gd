class_name Palette
extends Resource
## The colors of the dark look (ROADMAP 4i), all in one file: `data/visuals/palette.tres`. Scenes and scripts name a color
## (`Palette.shared().fire`, or `Palette.color(&"ground_marsh")` for a name kept in data) and never write one of their own.
## The colors are those of the scene before WorldFilter, which makes dark ones much darker. So ground is dark but never
## near black, and what the player must find is pale or glows. Rules and a table: `docs/art_guide.md`.
## After changing a color, run `tools/export_palette.gd` so that Aseprite gets it too.

const PATH := "res://data/visuals/palette.tres"
const MISSING := Color.MAGENTA ## Shown for a name that is not here, so that a typing mistake is seen.

@export_group("Ground")
@export var ground_fields: Color ## One per region of the map and its battlefield, then the indoor ones.
@export var ground_forest: Color
@export var ground_marsh: Color
@export var ground_ash: Color
@export var ground_red: Color
@export var ground_crypt: Color
@export var ground_mine: Color
@export var ground_castle: Color
@export var dirt: Color
@export var road: Color ## The brightest ground: the way must be found at once.
@export var shore: Color

@export_group("Stone")
@export var stone_dark: Color ## Walls, dungeon blocks, shadows between rocks.
@export var stone: Color
@export var stone_pale: Color ## The mountains, ruins, edges that catch light.
@export var stone_red: Color ## The Red Lands and Veyra.
@export var brick: Color ## Mine walls and chimneys.

@export_group("Plants and wood")
@export var leaf_fields: Color
@export var leaf_forest: Color
@export var leaf_marsh: Color
@export var leaf_dead: Color ## Ash Mountains.
@export var leaf_red: Color
@export var grass_tuft: Color
@export var flower: Color
@export var bark: Color
@export var wood: Color ## Planks, carts, fences.
@export var straw: Color

@export_group("Water, sky and fog")
@export var water_deep: Color
@export var water: Color
@export var water_glint: Color
@export var sky_top: Color
@export var sky_horizon: Color
@export var sun: Color
@export var sun_low: Color ## Sunrise and sunset on the map (DayCycle).
@export var moon: Color
@export var ambient: Color
@export var ambient_night: Color
@export var fog: Color
@export var fog_night: Color
@export var fog_dungeon: Color

@export_group("Fire")
@export var fire_core: Color ## The glowing middle.
@export var fire: Color
@export var ember: Color
@export var torch_light: Color
@export var torch_light_crypt: Color
@export var smoke: Color

@export_group("Units")
@export var steel: Color
@export var steel_dark: Color
@export var bone: Color
@export var skin: Color
@export var goblin_skin: Color
@export var leather: Color
@export var cloth_dark: Color
@export var cloth_pale: Color
@export var fur: Color
@export var hide: Color ## Hydra, scales.
@export var gold: Color ## Champions, treasure.
@export var glow_eyes: Color ## The one glowing part of a creature.

@export_group("Magic")
@export var magic_fire: Color
@export var magic_frost: Color
@export var magic_lightning: Color
@export var magic_heal: Color
@export var magic_buff: Color
@export var magic_debuff: Color
@export var magic_physical: Color ## Arrows, blows, dust.

@export_group("Sides")
@export var player: Color
@export var player_light: Color ## Champions, and the edge of the player's things.
@export var enemy: Color
@export var enemy_light: Color
@export var active: Color ## The unit whose turn it is.

@export_group("Marks over the filter")
@export var outline_player: Color ## Around the units, brighter than the side's own color.
@export var outline_enemy: Color
@export var outline_active: Color
@export var blocked: Color ## A tile nobody can enter.
@export var reach: Color ## Tiles the unit can walk to, steps of a path.
@export var target: Color ## What an attack can hit.
@export var spell_target: Color ## What a card can hit.
@export var allowed: Color
@export var refused: Color

@export_group("Menus")
@export var menu_back: Color ## Behind everything: screens and the change of scene.
@export var menu_panel: Color
@export var menu_raised: Color ## Buttons, rows and cards.
@export var menu_hover: Color
@export var menu_line: Color ## Edges that are not the accent.
@export var menu_accent: Color ## The one accent: titles, costs, the chosen thing.
@export var menu_text: Color
@export var menu_text_muted: Color
@export var menu_text_disabled: Color
@export var menu_good: Color ## Healing, raised numbers.
@export var menu_bad: Color ## Damage, lowered numbers.
@export var card_damage: Color ## The kinds of ability cards (CardKind).
@export var card_buff: Color
@export var card_hex: Color
@export var card_heal: Color
@export var card_other: Color
@export var rarity_common: Color ## The star of a trait (TraitStar), by its rarity.
@export var rarity_uncommon: Color
@export var rarity_rare: Color
@export var rarity_legendary: Color

static var _shared: Palette


## The game's colors, loaded on first use.
static func shared() -> Palette:
	if _shared == null:
		_shared = load(PATH) as Palette
	return _shared


## A color by its name. An unknown name gives MISSING and an error.
static func color(color_name: StringName) -> Color:
	var found: Variant = shared().get(color_name)
	if found is Color:
		return found
	push_error("Palette: there is no color '%s'" % color_name)
	return MISSING


static func has_color(color_name: StringName) -> bool:
	return shared().get(color_name) is Color


## Every color name with its group, in the order of this file: [[group, name], ...].
func names() -> Array[Array]:
	var found: Array[Array] = []
	var group := ""
	for property in get_property_list():
		if property["usage"] & PROPERTY_USAGE_GROUP:
			group = property["name"]
		elif property["type"] == TYPE_COLOR and property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			found.append([group, StringName(property["name"])])
	return found
