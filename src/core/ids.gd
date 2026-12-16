class_name Ids
extends RefCounted
## Every string id that may appear in a data file or travel between core classes.
## Data files store them as StringName (&"fire"). A value becomes legal in data only by
## being listed here, and the validate() methods of the data classes check against these lists.
## See docs/architecture.md and data/README.md.

# Sides in a battle.
const SIDE_HERO := &"hero"
const SIDE_ENEMY := &"enemy"
const SIDES: Array[StringName] = [SIDE_HERO, SIDE_ENEMY]

# Stats (ROADMAP section 2). The id is also the property name on Stats.
const STAT_MAX_HP := &"max_hp" # HP
const STAT_ATK := &"atk" # ATK
const STAT_DEF := &"def" # DEF
const STAT_MAG := &"mag" # MAG
const STAT_RES := &"res" # RES
const STAT_SPD := &"spd" # SPD
const STAT_MOV := &"mov" # MOV
const STAT_ATTACK_RANGE := &"attack_range" # RNG (1 = melee)
const STATS: Array[StringName] = [
	STAT_MAX_HP, STAT_ATK, STAT_DEF, STAT_MAG, STAT_RES, STAT_SPD, STAT_MOV, STAT_ATTACK_RANGE,
]

# Damage types. Physical uses ATK vs DEF, the rest use MAG vs RES.
const DAMAGE_PHYSICAL := &"physical"
const DAMAGE_FIRE := &"fire"
const DAMAGE_ICE := &"ice"
const DAMAGE_LIGHTNING := &"lightning"
const DAMAGE_TYPES: Array[StringName] = [DAMAGE_PHYSICAL, DAMAGE_FIRE, DAMAGE_ICE, DAMAGE_LIGHTNING]

# Arenas: where a battle happens. Cards and abilities list the arenas they may be used in.
const ARENA_OVERWORLD := &"overworld"
const ARENA_DUNGEON := &"dungeon"
const ARENAS: Array[StringName] = [ARENA_OVERWORLD, ARENA_DUNGEON]

# Enemy AI profiles (used by EnemyAI).
const AI_MELEE := &"melee"
const AI_RANGED := &"ranged"
const AI_PROFILES: Array[StringName] = [AI_MELEE, AI_RANGED]

# Card effects. One effect per card [PLACEHOLDER]. See data/README.md for the fields each one uses.
const EFFECT_MODIFY_STAT := &"modify_stat" # +X / -X to a stat for N rounds
const EFFECT_HEAL := &"heal" # restore X HP
const EFFECT_DAMAGE := &"damage" # deal X damage of a damage type
const EFFECT_DRAW := &"draw" # draw X cards
const CARD_EFFECTS: Array[StringName] = [EFFECT_MODIFY_STAT, EFFECT_HEAL, EFFECT_DAMAGE, EFFECT_DRAW]

# Card targets.
const TARGET_ALLY := &"ally"
const TARGET_ENEMY := &"enemy"
const TARGET_ALL_ALLIES := &"all_allies"
const TARGET_ALL_ENEMIES := &"all_enemies"
const TARGET_NONE := &"none"
const CARD_TARGETS: Array[StringName] = [
	TARGET_ALLY, TARGET_ENEMY, TARGET_ALL_ALLIES, TARGET_ALL_ENEMIES, TARGET_NONE,
]

# Overworld resources.
const RESOURCE_GOLD := &"gold"
const RESOURCE_FOOD := &"food"
const RESOURCE_WOOD := &"wood"
const RESOURCES: Array[StringName] = [RESOURCE_GOLD, RESOURCE_FOOD, RESOURCE_WOOD]

# Overworld terrain.
const TERRAIN_GRASS := &"grass"
const TERRAIN_FOREST := &"forest"
const TERRAIN_SWAMP := &"swamp"
const TERRAIN_WATER := &"water"
const TERRAIN_MOUNTAIN := &"mountain"
const TERRAINS: Array[StringName] = [
	TERRAIN_GRASS, TERRAIN_FOREST, TERRAIN_SWAMP, TERRAIN_WATER, TERRAIN_MOUNTAIN,
]

# Overworld map object types.
const OBJECT_RESOURCE_PILE := &"resource_pile"
const OBJECT_ENEMY_GROUP := &"enemy_group"
const OBJECT_DUNGEON_ENTRANCE := &"dungeon_entrance"
const OBJECT_CARD_PICKUP := &"card_pickup"
const OBJECT_TOWN := &"town"
const MAP_OBJECT_TYPES: Array[StringName] = [
	OBJECT_RESOURCE_PILE, OBJECT_ENEMY_GROUP, OBJECT_DUNGEON_ENTRANCE, OBJECT_CARD_PICKUP, OBJECT_TOWN,
]
