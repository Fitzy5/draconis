class_name UnitTraitData
extends Resource
## A trait a creature stack picks at a level-up, for good (UnitTraits). One file per trait in
## `data/unit_traits/<id>.tres`. Picking it again raises its tier. Read-only at runtime. The one special trait a unit is
## born with is a TraitData.

const EFFECT_ATK := &"atk_pct" ## % more attack.
const EFFECT_HP := &"hp_pct" ## % more HP for each creature.
const EFFECT_RESIST := &"resist" ## Points of resistance to each of `damage_types`.
const EFFECT_INI := &"ini"
const EFFECT_MOV := &"mov"
const EFFECT_STRIKE_BACK := &"strike_back_pct" ## Strikes back at melee attackers with this % of its damage.
const EFFECT_ELEMENT := &"element_pct" ## Extra damage of the element in `damage_types`, in % of the hit.
const EFFECT_REGROWTH := &"regrowth_pct" ## Heals this % of its full HP at the start of its turn.
const EFFECT_SHAPE := &"shape" ## Its attacks get `shape`. No number.
const EFFECTS: Array[StringName] = [EFFECT_ATK, EFFECT_HP, EFFECT_RESIST, EFFECT_INI, EFFECT_MOV, EFFECT_STRIKE_BACK,
	EFFECT_ELEMENT, EFFECT_REGROWTH, EFFECT_SHAPE]

@export var id: StringName ## Unique across data/unit_traits, the file name.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export_multiline var description: String = "" ## For the player. {amount} is the number of the tier (get_text).
@export var rarity: StringName = Ids.RARITY_COMMON ## One of Ids.TRAIT_RARITIES.
@export var weight: int = 1 ## How often it comes up next to the other traits of its rarity.
@export var effect: StringName = &"" ## One of EFFECTS.
## The number of each tier, first tier first: what the trait gives in total. Empty for a trait without a number.
@export var amounts: Array[int] = []
@export var damage_types: Array[StringName] = [] ## resist: any of Ids.DAMAGE_TYPES. element_pct: one of Ids.ELEMENTS.
@export var shape: StringName = &"" ## shape only: one of Ids.SHAPES.
@export var only_for: Array[StringName] = [] ## Physical types of the units that can have it. Empty = all.


func get_max_tier() -> int:
	return maxi(1, amounts.size())


## The number at a tier (1 or more), 0 for a trait without one.
func get_amount(tier: int) -> int:
	return 0 if amounts.is_empty() else amounts[clampi(tier, 1, amounts.size()) - 1]


## "Hard Strikes II". Tier 1 and traits with one tier have no number.
func get_tier_name(tier: int) -> String:
	return display_name if tier < 2 else "%s %s" % [display_name, "I".repeat(tier)]


func get_text(tier: int) -> String:
	return Glyph.with_symbols(description.format({"amount": get_amount(tier)}))


## Problems with this definition (empty = valid).
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	for field: String in ["display_name", "description"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	if not Ids.TRAIT_RARITIES.has(rarity):
		problems.append("rarity '%s' is not one of %s" % [rarity, Ids.TRAIT_RARITIES])
	if weight < 1:
		problems.append("weight must be at least 1 (got %d)" % weight)
	if not EFFECTS.has(effect):
		problems.append("effect '%s' is not one of %s" % [effect, EFFECTS])
	if (effect == EFFECT_SHAPE) != Ids.SHAPES.has(shape):
		problems.append("shape '%s' does not fit the effect '%s'" % [shape, effect])
	if amounts.is_empty() != (effect == EFFECT_SHAPE):
		problems.append("every effect but shape needs a number for each tier")
	for i in amounts.size():
		if amounts[i] <= (amounts[i - 1] if i > 0 else 0):
			problems.append("amounts must be above 0 and rise from tier to tier (got %s)" % [amounts])
			break
	var allowed: Array[StringName] = []
	if effect == EFFECT_RESIST:
		allowed = Ids.DAMAGE_TYPES
	elif effect == EFFECT_ELEMENT:
		allowed = Ids.ELEMENTS
	if damage_types.is_empty() != allowed.is_empty() or (effect == EFFECT_ELEMENT and damage_types.size() != 1) \
			or damage_types.any(func(type: StringName) -> bool: return not allowed.has(type)):
		problems.append("damage_types %s do not fit the effect '%s'" % [damage_types, effect])
	for type in only_for:
		if not Ids.PHYSICAL_TYPES.has(type):
			problems.append("only_for: '%s' is not a physical type" % type)
	return problems
