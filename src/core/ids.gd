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

# Stack stats (ROADMAP 4b.4.1).
const STAT_ATK := &"atk" # ATK
const STAT_DEF := &"def" # DEF
const STAT_INI := &"ini" # INI: how often a stack acts on the timeline
const STAT_MOV := &"mov" # MOV
const STAT_ATTACK_RANGE := &"attack_range" # RNG (1 = melee)
const STACK_STATS: Array[StringName] = [STAT_ATK, STAT_DEF, STAT_INI, STAT_MOV, STAT_ATTACK_RANGE]
## Not a stat with a base value: only modifiers use it. Their multipliers are the stack's "+/- % damage" (4b.4.2).
const STAT_DAMAGE_PCT := &"damage_pct"
## What a modifier or a status effect may change on a stack.
const STACK_MODIFIERS: Array[StringName] = [
	STAT_ATK, STAT_DEF, STAT_INI, STAT_MOV, STAT_ATTACK_RANGE, STAT_DAMAGE_PCT,
]

# Damage types.
const DAMAGE_PHYSICAL := &"physical"
const DAMAGE_FIRE := &"fire"
const DAMAGE_ICE := &"ice"
const DAMAGE_LIGHTNING := &"lightning"
const DAMAGE_TYPES: Array[StringName] = [DAMAGE_PHYSICAL, DAMAGE_FIRE, DAMAGE_ICE, DAMAGE_LIGHTNING]

# Arenas: where a battle happens. Cards and abilities list the arenas they may be used in.
const ARENA_OVERWORLD := &"overworld"
const ARENA_DUNGEON := &"dungeon"
const ARENAS: Array[StringName] = [ARENA_OVERWORLD, ARENA_DUNGEON]

# Enemy AI profiles (a label on unit types; BattleAI goes by the shots left).
const AI_MELEE := &"melee"
const AI_RANGED := &"ranged"
const AI_PROFILES: Array[StringName] = [AI_MELEE, AI_RANGED]

# Card effects (4b.4.6). One effect per card [PLACEHOLDER]. See data/README.md for the fields each one uses.
const EFFECT_MODIFY_STAT := &"modify_stat" # +X / -X to a stat for N turns
const EFFECT_HEAL := &"heal" # restore X HP
const EFFECT_DAMAGE := &"damage" # deal X damage of a damage type
const EFFECT_DRAW := &"draw" # draw X cards
const EFFECT_DAMAGE_PCT := &"damage_pct" # +X% / -X% damage dealt for N turns
const EFFECT_MODIFY_INITIATIVE := &"modify_initiative" # +X / -X INI for N turns
const EFFECT_ACT_NOW := &"act_now" # the unit acts next
const EFFECT_DELAY := &"delay" # the unit is pushed back one full interval
const CARD_EFFECTS: Array[StringName] = [
	EFFECT_MODIFY_STAT, EFFECT_HEAL, EFFECT_DAMAGE, EFFECT_DRAW,
	EFFECT_DAMAGE_PCT, EFFECT_MODIFY_INITIATIVE, EFFECT_ACT_NOW, EFFECT_DELAY,
]

# Card targets.
const TARGET_ALLY := &"ally"
const TARGET_ENEMY := &"enemy"
const TARGET_ALL_ALLIES := &"all_allies"
const TARGET_ALL_ENEMIES := &"all_enemies"
const TARGET_NONE := &"none"
const TARGET_AREA := &"area" # every stack touching a square centred on a chosen tile, friends too
const CARD_TARGETS: Array[StringName] = [
	TARGET_ALLY, TARGET_ENEMY, TARGET_ALL_ALLIES, TARGET_ALL_ENEMIES, TARGET_NONE, TARGET_AREA,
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
const TERRAIN_ROAD := &"road" # M13-T1: cheap to walk with free movement (4b.4.10)
const TERRAINS: Array[StringName] = [
	TERRAIN_GRASS, TERRAIN_FOREST, TERRAIN_SWAMP, TERRAIN_WATER, TERRAIN_MOUNTAIN, TERRAIN_ROAD,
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

# Card rarities (4b.4.11, M12-T1): the weight of each in level-up offers is in RulesConfig.offer_rarity_weights.
const RARITY_COMMON := &"common"
const RARITY_UNCOMMON := &"uncommon"
const RARITY_RARE := &"rare"
const RARITIES: Array[StringName] = [RARITY_COMMON, RARITY_UNCOMMON, RARITY_RARE]

# What a UnitTypeData describes.
const UNIT_KIND_CREATURE := &"creature" # recruitable, lives in stacks
const UNIT_KIND_CHAMPION := &"champion" # one of the 6 heroes: always count 1, never merged (4b.4.13)
const UNIT_KIND_COMMANDER := &"commander" # the player's mounted hero (4b.4.5)
const UNIT_KINDS: Array[StringName] = [UNIT_KIND_CREATURE, UNIT_KIND_CHAMPION, UNIT_KIND_COMMANDER]

# Unit traits (4b.4.1). A trait is legal in data only if it is listed here.
const TRAIT_FLYING := &"flying" # ignores walls and units on the way, must land on free tiles
const TRAIT_MULTI_STRIKE := &"multi_strike" # a melee attack hits every adjacent enemy
const TRAIT_NO_RETALIATION := &"no_retaliation" # is never struck back
const TRAIT_SPLIT := &"split" # splits into two stacks the first time it is hit and survives
const TRAITS: Array[StringName] = [TRAIT_FLYING, TRAIT_MULTI_STRIKE, TRAIT_NO_RETALIATION, TRAIT_SPLIT]
