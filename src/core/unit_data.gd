class_name UnitData
extends Resource
## Definition of a unit type, loaded from data/heroes/*.tres (heroes use this class directly)
## or data/enemies/*.tres (enemies use the EnemyData subclass). Read-only at runtime:
## a battle or the party creates UnitState objects that point at one of these.
## Format documented in data/README.md.

const NEUTRAL_RESISTANCE := 1.0 ## Multiplier for a damage type the unit does not list.

@export var id: StringName ## Unique id across all units, e.g. &"knight". Saves refer to units by it.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var stats: Stats ## Base stats.
## PNG shown in the UI. Empty or missing = the generic one (Portraits).
@export_file("*.png") var portrait: String = ""
@export var attack_damage_type: StringName = Ids.DAMAGE_PHYSICAL ## Damage type of the basic attack.
@export var attack_power: int = 0 ## "power" in the damage formula for the basic attack (100 = 1x stat).
## Damage multiplier per damage type: 0.5 resist, 1.0 normal, 1.5 weak. Missing types are 1.0.
@export var resistances: Dictionary[StringName, float] = {}
## Abilities this unit can use as its action (data/abilities/*.tres). Empty = attack, defend and wait only.
@export var abilities: Array[AbilityData] = []


## Damage multiplier this unit takes from a damage type.
func get_resistance(damage_type: StringName) -> float:
	return resistances.get(damage_type, NEUTRAL_RESISTANCE)


## The ability with this id, or null when the unit does not know it.
func get_ability(ability_id: StringName) -> AbilityData:
	for ability: AbilityData in abilities:
		if ability != null and ability.id == ability_id:
			return ability
	return null


## True when the basic attack reaches further than adjacent tiles.
func is_ranged() -> bool:
	return stats != null and stats.attack_range > 1


## Returns a list of problems with this definition. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name is empty")
	if stats == null:
		problems.append("stats is missing")
	else:
		for problem in stats.validate():
			problems.append("stats: " + problem)
	if not Ids.DAMAGE_TYPES.has(attack_damage_type):
		problems.append("attack_damage_type '%s' is not one of %s" % [attack_damage_type, Ids.DAMAGE_TYPES])
	if attack_power < 1:
		problems.append("attack_power must be at least 1 (got %d)" % attack_power)
	for damage_type: StringName in resistances:
		if not Ids.DAMAGE_TYPES.has(damage_type):
			problems.append("resistances: unknown damage type '%s'" % damage_type)
		elif resistances[damage_type] <= 0.0:
			problems.append("resistances: %s must be above 0 (got %s)" % [damage_type, resistances[damage_type]])
	var seen: Dictionary[StringName, bool] = {}
	for ability: AbilityData in abilities:
		if ability == null:
			problems.append("abilities: an entry is empty")
			continue
		for problem in ability.validate():
			problems.append("abilities: %s: %s" % [ability.id, problem])
		if seen.has(ability.id):
			problems.append("abilities: '%s' is listed more than once" % ability.id)
		seen[ability.id] = true
	return problems
