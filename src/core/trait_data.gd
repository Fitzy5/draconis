class_name TraitData
extends Resource
## The special trait of a unit type (ROADMAP 4h): a passive it always has, for either side. One file per trait in
## `data/traits/<id>.tres`, set as UnitTypeData.special. Read-only at runtime. TraitRules works out what it does and
## BattleState applies it. The rules flags in UnitTypeData.traits (flying, split, ...) come on top.

## Effect -> the number fields it uses, all of them above 0 (amount may be negative for a stat change).
const FIELDS_BY_EFFECT: Dictionary[StringName, Array] = {
	Ids.SPECIAL_AURA: ["amount", "radius"],
	Ids.SPECIAL_MULTIPLY: ["amount", "every", "limit"],
	Ids.SPECIAL_REGENERATE: ["amount"],
	Ids.SPECIAL_TEND: ["amount", "radius"],
	Ids.SPECIAL_HIT_STATUS: ["amount", "turns"],
	Ids.SPECIAL_CHARGE: ["amount"],
	Ids.SPECIAL_GANG_UP: ["amount", "limit"],
	Ids.SPECIAL_RAGE: ["amount"],
	Ids.SPECIAL_SPLASH: ["amount"],
	Ids.SPECIAL_DRAIN: ["amount"],
	Ids.SPECIAL_THORNS: ["amount"],
	Ids.SPECIAL_ARMOR: ["amount"],
	Ids.SPECIAL_LONG_SHOT: [],
	Ids.SPECIAL_FAR_SHOT: ["amount", "limit"],
	Ids.SPECIAL_ALWAYS_RETALIATES: [],
}
const NUMBER_FIELDS: Array[String] = ["amount", "limit", "every", "radius", "turns"]
## Stats an aura may change. Not INI: it would have to move the unit on the timeline at every step.
const AURA_STATS: Array[StringName] = [Ids.STAT_DAMAGE_PCT, Ids.STAT_RESIST]

@export var id: StringName ## Unique across data/traits, the file name.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
## What it does, for the player. {amount}, {limit}, {every}, {radius} and {turns} are filled in without a sign (get_text).
@export_multiline var description: String = ""
@export var effect: StringName = &"" ## One of Ids.SPECIAL_EFFECTS, which say what `amount` means.
@export var amount: int = 0
@export var limit: int = 0 ## gang_up: the most it adds, in percent. multiply: the most it adds, in percent of the stack at the start.
## far_shot: how far it shoots, in percent of its range (200 = double).
@export var every: int = 0 ## multiply: every this many of the stack's own turns.
@export var radius: int = 0 ## aura and tend: how many tiles away it reaches (1 = right next to the unit).
@export var turns: int = 0 ## hit_status: how many of the target's own turns it lasts.
@export var stat: StringName = &"" ## aura and hit_status: the stat they change.
@export var on_enemies: bool = false ## aura: changes enemies instead of the unit's friends.
@export var per_creature: bool = false ## tend: `amount` for each creature of the stack.
@export var against_shots: bool = false ## armor: against shots instead of melee hits.


## The description with its numbers.
func get_text() -> String:
	var numbers := {}
	for field in NUMBER_FIELDS:
		numbers[field] = absi(int(get(field)))
	return description.format(numbers)


## Problems with this definition (empty = valid); UnitTypeData.validate() includes them.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	for field: String in ["display_name", "description"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	if not FIELDS_BY_EFFECT.has(effect):
		problems.append("effect '%s' is not one of %s" % [effect, Ids.SPECIAL_EFFECTS])
		return problems
	var used: Array = FIELDS_BY_EFFECT[effect]
	var may_be_negative := effect == Ids.SPECIAL_AURA or effect == Ids.SPECIAL_HIT_STATUS
	for field in NUMBER_FIELDS:
		var value := int(get(field))
		if not used.has(field):
			if value != 0:
				problems.append("%s does not use %s (got %d)" % [effect, field, value])
		elif value == 0 or (value < 0 and not (field == "amount" and may_be_negative)):
			problems.append("%s needs %s above 0 (got %d)" % [effect, field, value])
	if effect == Ids.SPECIAL_AURA and not AURA_STATS.has(stat):
		problems.append("an aura changes one of %s (got '%s')" % [AURA_STATS, stat])
	elif effect == Ids.SPECIAL_HIT_STATUS and not Ids.STACK_STATS.has(stat):
		problems.append("hit_status changes one of %s (got '%s')" % [Ids.STACK_STATS, stat])
	elif effect != Ids.SPECIAL_AURA and effect != Ids.SPECIAL_HIT_STATUS and stat != &"":
		problems.append("%s does not use stat (got '%s')" % [effect, stat])
	if effect == Ids.SPECIAL_ARMOR and amount >= 100:
		problems.append("armor must stay below 100 (got %d)" % amount)
	if effect == Ids.SPECIAL_FAR_SHOT and (amount >= 100 or limit <= 100):
		problems.append("far_shot needs amount below 100 and limit above 100 (got %d, %d)" % [amount, limit])
	return problems
