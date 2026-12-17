class_name EnemyData
extends UnitData
## Definition of an enemy type, loaded from data/enemies/*.tres.
## Same fields as UnitData plus how the AI plays it and what it drops.

@export var ai_profile: StringName = &"" ## One of Ids.AI_PROFILES.
@export var gold_reward: int = 0 ## Gold added to the party when this enemy is defeated.
## [PLACEHOLDER] XP for defeating this enemy. Shown on the victory screen; nothing spends it until levelling exists.
@export var xp_reward: int = 0


## Returns a list of problems with this definition. Empty means valid.
func validate() -> PackedStringArray:
	var problems := super.validate()
	if not Ids.AI_PROFILES.has(ai_profile):
		problems.append("ai_profile '%s' is not one of %s" % [ai_profile, Ids.AI_PROFILES])
	elif stats != null:
		if ai_profile == Ids.AI_MELEE and is_ranged():
			problems.append("ai_profile melee needs attack_range 1 (got %d)" % stats.attack_range)
		if ai_profile == Ids.AI_RANGED and not is_ranged():
			problems.append("ai_profile ranged needs attack_range above 1 (got %d)" % stats.attack_range)
	if gold_reward < 0:
		problems.append("gold_reward must not be negative (got %d)" % gold_reward)
	if xp_reward < 0:
		problems.append("xp_reward must not be negative (got %d)" % xp_reward)
	return problems
