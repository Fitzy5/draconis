class_name UnitTypeData
extends Resource
## Definition of one unit type for phase 2 (ROADMAP 4b.4.1): a stack creature, a champion (4b.4.13)
## or the commander's own stat block (4b.4.5). One file per type in `data/units/<id>.tres` (M9-T5).
## Read-only at runtime; everything that changes lives in StackState or CommanderState.
## Replaces UnitData and EnemyData for everything on the v2 battle grid. The v1 classes stay until
## M14-T1 removes them, so the current game keeps running while phase 2 is built.
## Numbers are per creature: a stack of 20 has 20 times the damage, never 20 times the ATK.

@export var id: StringName ## Unique across data/units, e.g. &"swordsman". Saves refer to it.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var kind: StringName = Ids.UNIT_KIND_CREATURE ## One of Ids.UNIT_KINDS.

@export_group("Stats")
@export var hp: int = 0 ## HP of one creature (at least 1).
@export var atk: int = 0 ## Attack skill, compared against the target's DEF (4b.4.2).
@export var def: int = 0 ## Defense skill.
@export var dmg_min: int = 0 ## Lowest damage of one creature's attack (at least 1).
@export var dmg_max: int = 0 ## Highest damage of one creature's attack (at least dmg_min).
@export var ini: int = 0 ## Initiative: interval on the timeline = timeline_scale / INI (at least 1).
@export var mov: int = 0 ## Tiles per turn.
@export var attack_range: int = 1 ## RNG: 1 = melee; above 1 = ranged, full damage up to this many tiles.
@export var shots: int = 0 ## Ranged attacks per battle (0 for melee units).
@export var size: int = 1 ## Footprint side in tiles: 1 (1x1), 2 (2x2) or 3 (3x3).
@export var damage_type: StringName = Ids.DAMAGE_PHYSICAL ## One of Ids.DAMAGE_TYPES.
@export var mag: int = 0 ## Champions only: replaces the commander's SP in their slotted card formulas.

@export_group("Traits and abilities")
@export var traits: Array[StringName] = [] ## Each one of Ids.TRAITS.
## Damage multiplier per type: 0.5 resist, 1.0 normal, 1.5 weak. Types not listed are 1.0.
@export var resistances: Dictionary[StringName, float] = {}
@export var abilities: Array[AbilityData] = [] ## Lesser spells (4b.4.7); format extended in M10-T5.
@export var ai_profile: StringName = &"" ## Enemy AI override, one of Ids.AI_PROFILES; empty = from RNG.

@export_group("Recruiting")
@export var tier: int = 1 ## 1..5. Level-up offers and recruiting use it.
@export var gold_cost: int = 0 ## Gold per creature at the base.
@export var weekly_growth: int = 0 ## Creatures added to the base's availability every 7 days.


## Multiplier for a damage type (UnitData.NEUTRAL_RESISTANCE when not listed).
func get_resistance(damage_type_id: StringName) -> float:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: UnitTypeData.get_resistance (done in M9-T2) for %s on %s" % [damage_type_id, id])
	return UnitData.NEUTRAL_RESISTANCE


## True when `trait_id` (one of Ids.TRAITS) is listed in traits.
func has_trait(trait_id: StringName) -> bool:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: UnitTypeData.has_trait (done in M9-T2) for %s on %s" % [trait_id, id])
	return false


## Base RNG above 1.
func is_ranged() -> bool:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: UnitTypeData.is_ranged (done in M9-T2) on %s" % id)
	return false


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
## Rules are listed in data/README.md, "Unit types".
func validate() -> PackedStringArray:
	# STUB M9-T1 -> M9-T2
	push_error("STUB M9-T1: UnitTypeData.validate (done in M9-T2) on %s" % id)
	return PackedStringArray(["UnitTypeData.validate is not written yet (M9-T2)"])
