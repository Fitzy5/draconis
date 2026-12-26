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
## Points of resistance to the three physical types together: what gear, upgrades, cards and Defend change. The unit's own
## numbers, one for each damage type, are in UnitTypeData.resistances (StackState.get_resistance adds both).
const STAT_RESIST := &"resist"
const STAT_INI := &"ini" # INI: how often a stack acts on the timeline
const STAT_MOV := &"mov" # Speed: tiles per move; the commander's also sets the daily stamina on the map
const STAT_ATTACK_RANGE := &"attack_range" # range: how many tiles away it can attack (1 = melee)
const STACK_STATS: Array[StringName] = [STAT_ATK, STAT_RESIST, STAT_INI, STAT_MOV, STAT_ATTACK_RANGE]
## Not a stat with a base value: only modifiers use it. Their multipliers are the stack's "+/- % damage" (4b.4.2).
const STAT_DAMAGE_PCT := &"damage_pct"
## What a modifier or a status effect may change on a stack.
const STACK_MODIFIERS: Array[StringName] = [
	STAT_ATK, STAT_RESIST, STAT_INI, STAT_MOV, STAT_ATTACK_RANGE, STAT_DAMAGE_PCT,
]

# Damage types. An attack has a physical type and may have an element on top; a card or ability has any one of them.
const DAMAGE_PIERCING := &"piercing"
const DAMAGE_SLASH := &"slash"
const DAMAGE_BLUNT := &"blunt"
const PHYSICAL_TYPES: Array[StringName] = [DAMAGE_PIERCING, DAMAGE_SLASH, DAMAGE_BLUNT]
const DAMAGE_COLD := &"cold"
const DAMAGE_EARTH := &"earth"
const DAMAGE_FIRE := &"fire"
const DAMAGE_ENERGY := &"energy" # casters only: no building sells it
const ELEMENTS: Array[StringName] = [DAMAGE_COLD, DAMAGE_EARTH, DAMAGE_FIRE, DAMAGE_ENERGY]
const DAMAGE_TYPES: Array[StringName] = [
	DAMAGE_PIERCING, DAMAGE_SLASH, DAMAGE_BLUNT, DAMAGE_COLD, DAMAGE_EARTH, DAMAGE_FIRE, DAMAGE_ENERGY,
]

# Shapes of an attack (AttackShape): a trait of a creature stack (UnitTraitData).
const SHAPE_MASS := &"mass"
const SHAPE_CONCENTRATED := &"concentrated"
const SHAPES: Array[StringName] = [SHAPE_MASS, SHAPE_CONCENTRATED]

# Arenas: where a battle happens. Cards and abilities list the arenas they may be used in.
const ARENA_OVERWORLD := &"overworld"
const ARENA_DUNGEON := &"dungeon"
const ARENAS: Array[StringName] = [ARENA_OVERWORLD, ARENA_DUNGEON]

# Enemy AI profiles (a label on unit types; BattleAI goes by the shots left).
const AI_MELEE := &"melee"
const AI_RANGED := &"ranged"
const AI_PROFILES: Array[StringName] = [AI_MELEE, AI_RANGED]

# Card effects (4b.4.6). One effect per card [PLACEHOLDER]. See data/README.md for the fields each one uses.
const EFFECT_MODIFY_STAT := &"modify_stat" # +X / -X to a stat for N turns or the whole battle
const EFFECT_HEAL := &"heal" # restore X HP
const EFFECT_DAMAGE := &"damage" # deal X damage of a damage type
const EFFECT_DRAW := &"draw" # draw X cards
const EFFECT_DAMAGE_PCT := &"damage_pct" # +X% / -X% damage dealt for N turns or the whole battle
const EFFECT_MODIFY_INITIATIVE := &"modify_initiative" # +X / -X INI for N turns or the whole battle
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
const TARGET_AREA := &"area" # every stack touching the tiles around a chosen tile, friends too
const CARD_TARGETS: Array[StringName] = [
	TARGET_ALLY, TARGET_ENEMY, TARGET_ALL_ALLIES, TARGET_ALL_ENEMIES, TARGET_NONE, TARGET_AREA,
]

# Overworld resources.
const RESOURCE_GOLD := &"gold"
const RESOURCES: Array[StringName] = [RESOURCE_GOLD]

# Overworld terrain.
const TERRAIN_GRASS := &"grass"
const TERRAIN_FOREST := &"forest"
const TERRAIN_SWAMP := &"swamp"
const TERRAIN_WATER := &"water"
const TERRAIN_MOUNTAIN := &"mountain"
const TERRAIN_ROAD := &"road" # M13-T1: cheap to walk on (4b.4.10)
const TERRAINS: Array[StringName] = [
	TERRAIN_GRASS, TERRAIN_FOREST, TERRAIN_SWAMP, TERRAIN_WATER, TERRAIN_MOUNTAIN, TERRAIN_ROAD,
]

# Overworld map object types.
const OBJECT_ENEMY_GROUP := &"enemy_group"
const OBJECT_DUNGEON_ENTRANCE := &"dungeon_entrance"
const OBJECT_TOWN := &"town"
const OBJECT_RED_CASTLE := &"red_castle" # the red castle: the final battle (4c.5.1)
const OBJECT_ENCOUNTER := &"encounter" # a small scene with a fight and a reward (4d.4)
const OBJECT_LANDMARK := &"landmark" # something to look at, with a name and a line of text (4d.3)
const MAP_OBJECT_TYPES: Array[StringName] = [
	OBJECT_ENEMY_GROUP, OBJECT_DUNGEON_ENTRANCE, OBJECT_TOWN, OBJECT_RED_CASTLE, OBJECT_ENCOUNTER, OBJECT_LANDMARK,
]

# Buildings of the player's settlement (BuildingData). What each one is for is in GameState.
const BUILDING_BARRACKS := &"barracks" # recruit
const BUILDING_FORGE := &"forge" # buy_upgrade
const BUILDING_EQUIPMENT_SHOP := &"equipment_shop" # buy_army_gear
const BUILDINGS: Array[StringName] = [BUILDING_BARRACKS, BUILDING_FORGE, BUILDING_EQUIPMENT_SHOP]

# Regions of the road map (4c.4). Every tile of a map with regions belongs to one.
const REGION_GREEN_FIELDS := &"green_fields"
const REGION_OLD_FOREST := &"old_forest"
const REGION_RIVER_MARSH := &"river_marsh"
const REGION_ASH_MOUNTAINS := &"ash_mountains"
const REGION_RED_LANDS := &"red_lands"
const REGIONS: Array[StringName] = [
	REGION_GREEN_FIELDS, REGION_OLD_FOREST, REGION_RIVER_MARSH, REGION_ASH_MOUNTAINS, REGION_RED_LANDS,
]
## Where a battle is fought when it is neither in a region nor in a dungeon (GameState.get_battle_place).
const PLACE_RED_CASTLE := &"red_castle"

# Gear (4c.5.4).
const GEAR_WEAPON := &"weapon" # heroes only: the commander does not fight
const GEAR_ARMOR := &"armor"
const GEAR_BANNER := &"banner" # for the army; the other slots are for the commander
const GEAR_RELIC := &"relic"
const GEAR_CHARM := &"charm"
## What each hero of the army wears (HeroGearData).
const HERO_GEAR_SLOTS: Array[StringName] = [GEAR_WEAPON, GEAR_ARMOR, GEAR_CHARM]
## What the commander wears.
const GEAR_SLOTS: Array[StringName] = [GEAR_ARMOR, GEAR_BANNER, GEAR_RELIC]
## The kinds of equipment for creature stacks (ArmyGearData).
const ARMY_GEAR_KINDS: Array[StringName] = [GEAR_WEAPON, GEAR_ARMOR, GEAR_CHARM]
# Commander stats that are not stack stats.
const STAT_HP := &"hp" # maximum HP
const STAT_SPELL_POWER := &"spell_power" # SP
const STAT_KNOWLEDGE := &"knowledge" # KN
const STAT_MAG := &"mag" # what a hero's abilities go by
const HERO_GEAR_STATS: Array[StringName] = [STAT_HP, STAT_ATK, STAT_RESIST, STAT_INI, STAT_MOV, STAT_MAG]
const GEAR_COMMANDER_STATS: Array[StringName] = [
	STAT_HP, STAT_RESIST, STAT_INI, STAT_MOV, STAT_SPELL_POWER, STAT_KNOWLEDGE,
]
const GEAR_ARMY_STATS: Array[StringName] = [STAT_ATK, STAT_RESIST, STAT_INI, STAT_MOV]
# HP as a percentage of one creature's HP: army upgrades raise it (4g).
const STAT_HP_PCT := &"hp_pct"
const UPGRADE_STATS: Array[StringName] = [STAT_HP_PCT, STAT_ATK, STAT_RESIST, STAT_INI, STAT_MOV]

# What a won fight can give besides gold and XP (4d.5).
const REWARD_CARD := &"card"
const REWARD_GEAR := &"gear"
const REWARD_PASSIVE := &"passive"
const REWARDS: Array[StringName] = [REWARD_CARD, REWARD_GEAR, REWARD_PASSIVE]

# What a permanent passive changes (4d.6). "Heroes" are the commander and the champions, "army" every stack and
# champion. _pct = percent, the others are flat.
const PASSIVE_HERO_MOV := &"hero_mov"
const PASSIVE_HERO_INI := &"hero_ini"
const PASSIVE_ARMY_ATK := &"army_atk"
const PASSIVE_ARMY_RESIST := &"army_resist"
const PASSIVE_STAMINA := &"stamina" # per day
const PASSIVE_XP_PCT := &"xp_pct"
const PASSIVE_GOLD_PCT := &"gold_pct" # gold from victories
const PASSIVE_RECOVER_PCT := &"recover_pct" # creatures lost in a won battle that come back
const PASSIVE_HEALING_PCT := &"healing_pct" # healing spells and abilities
const PASSIVE_HERO_PLACES := &"hero_places" # champions that can be deployed
const PASSIVE_STACK_PLACES := &"stack_places" # creature stacks that can be deployed
const PASSIVE_HAND_SIZE := &"hand_size"
const PASSIVE_START_MANA := &"start_mana" # at the start of a battle
const PASSIVE_EFFECTS: Array[StringName] = [
	PASSIVE_HERO_MOV, PASSIVE_HERO_INI, PASSIVE_ARMY_ATK, PASSIVE_ARMY_RESIST, PASSIVE_STAMINA, PASSIVE_XP_PCT,
	PASSIVE_GOLD_PCT, PASSIVE_RECOVER_PCT, PASSIVE_HEALING_PCT, PASSIVE_HERO_PLACES, PASSIVE_STACK_PLACES,
	PASSIVE_HAND_SIZE, PASSIVE_START_MANA,
]

# Friendly factions (4d.3). The ids say where they live, so their names can change without touching a save.
const FACTION_FOREST_PEOPLE := &"forest_people"
const FACTION_MARSH_PEOPLE := &"marsh_people"
const FACTION_MINERS := &"miners"
const FACTIONS: Array[StringName] = [FACTION_FOREST_PEOPLE, FACTION_MARSH_PEOPLE, FACTION_MINERS]

# What makes a story moment due (4d.3).
const BEAT_NEW_GAME := &"new_game"
const BEAT_DUNGEON_CLEARED := &"dungeon_cleared"
const BEAT_GUARD_BEATEN := &"guard_beaten"
const BEAT_REGION_ENTERED := &"region_entered" # for the first time
const BEAT_CASTLE_TAKEN := &"castle_taken" # the final battle is won
const BEAT_TRIGGERS: Array[StringName] = [
	BEAT_NEW_GAME, BEAT_DUNGEON_CLEARED, BEAT_GUARD_BEATEN, BEAT_REGION_ENTERED, BEAT_CASTLE_TAKEN,
]

# Card rarities (4b.4.11, M12-T1): the weight of each in level-up offers is in RulesConfig.offer_rarity_weights.
const RARITY_COMMON := &"common"
const RARITY_UNCOMMON := &"uncommon"
const RARITY_RARE := &"rare"
const RARITIES: Array[StringName] = [RARITY_COMMON, RARITY_UNCOMMON, RARITY_RARE]
const RARITY_LEGENDARY := &"legendary" # traits only
const TRAIT_RARITIES: Array[StringName] = [RARITY_COMMON, RARITY_UNCOMMON, RARITY_RARE, RARITY_LEGENDARY]

# What a UnitTypeData describes.
const UNIT_KIND_CREATURE := &"creature" # recruitable, lives in stacks
const UNIT_KIND_CHAMPION := &"champion" # one of the 6 heroes: always count 1, never merged (4b.4.13)
const UNIT_KIND_COMMANDER := &"commander" # the player's mounted hero (4b.4.5)
const UNIT_KIND_ENEMY_COMMANDER := &"enemy_commander" # leads an enemy army: always count 1, never recruited (4k)
const UNIT_KINDS: Array[StringName] = [
	UNIT_KIND_CREATURE, UNIT_KIND_CHAMPION, UNIT_KIND_COMMANDER, UNIT_KIND_ENEMY_COMMANDER,
]

# Unit traits (4b.4.1). A trait is legal in data only if it is listed here.
const TRAIT_FLYING := &"flying" # ignores walls and units on the way, must land on free tiles
const TRAIT_MULTI_STRIKE := &"multi_strike" # a melee attack hits every adjacent enemy
const TRAIT_NO_RETALIATION := &"no_retaliation" # is never struck back
const TRAIT_SPLIT := &"split" # splits into two stacks the first time it is hit and survives
const TRAITS: Array[StringName] = [TRAIT_FLYING, TRAIT_MULTI_STRIKE, TRAIT_NO_RETALIATION, TRAIT_SPLIT]

# What the special trait of a unit does (TraitData.effect, ROADMAP 4h). `amount` is a percentage unless it says otherwise.
const SPECIAL_AURA := &"aura" # units within `radius` get `amount` points of `stat`
const SPECIAL_MULTIPLY := &"multiply" # new creatures, a share of the stack, every few turns
const SPECIAL_REGENERATE := &"regenerate" # heals a share of its full HP at the start of its turn
const SPECIAL_TEND := &"tend" # heals the most hurt friend in reach by `amount` HP at the start of its turn
const SPECIAL_HIT_STATUS := &"hit_status" # its attacks change `stat` of the target by `amount` points
const SPECIAL_CHARGE := &"charge" # more damage for every tile walked this turn
const SPECIAL_GANG_UP := &"gang_up" # more damage for every friend next to the target
const SPECIAL_RAGE := &"rage" # more damage the more HP it lost: all of `amount` with nothing left
const SPECIAL_SPLASH := &"splash" # its attacks also hit the enemies next to the target for a share of the damage
const SPECIAL_DRAIN := &"drain" # its attacks heal it by a share of the HP they take
const SPECIAL_THORNS := &"thorns" # melee attackers take a share of the damage they do to it
const SPECIAL_ARMOR := &"armor" # less damage from melee hits, or from shots
const SPECIAL_LONG_SHOT := &"long_shot" # no limit to its range
const SPECIAL_FAR_SHOT := &"far_shot" # shoots up to `limit` percent of its range, beyond the range itself with `amount` percent less damage
const SPECIAL_ALWAYS_RETALIATES := &"always_retaliates" # strikes back every time
const SPECIAL_EFFECTS: Array[StringName] = [
	SPECIAL_AURA, SPECIAL_MULTIPLY, SPECIAL_REGENERATE, SPECIAL_TEND, SPECIAL_HIT_STATUS, SPECIAL_CHARGE, SPECIAL_GANG_UP,
	SPECIAL_RAGE, SPECIAL_SPLASH, SPECIAL_DRAIN, SPECIAL_THORNS, SPECIAL_ARMOR, SPECIAL_LONG_SHOT, SPECIAL_FAR_SHOT, SPECIAL_ALWAYS_RETALIATES,
]
