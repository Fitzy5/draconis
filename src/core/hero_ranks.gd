class_name HeroRanks
extends RefCounted
## How far the player's heroes have climbed in their class (HeroClassData). Owned by CommanderState
## (`commander.hero_ranks`), so whoever is handed the commander also has it, like the gear. Saved as commander.hero_xp.
## Every victory gives the heroes who fought its whole XP, and the others in the army a share of it
## (RulesConfig.hero_reserve_xp_share).

var xp: Dictionary[StringName, int] = {} ## Champion type id -> XP. Missing = 0.


## 1 to HeroClassData.RANKS. 1 for a unit without a class.
func get_rank(type: UnitTypeData) -> int:
	return 1 if type.hero_classes.is_empty() else type.hero_classes[0].rank_for(xp.get(type.id, 0))


## A champion's stat block at its rank; any other unit as it is.
func raise(type: UnitTypeData) -> UnitTypeData:
	if type.kind != Ids.UNIT_KIND_CHAMPION or type.hero_classes.is_empty():
		return type
	return HeroClassData.raise(type, [get_rank(type)] as Array[int])


## True when the hero reached a new rank with it.
func add_xp(type: UnitTypeData, amount: int) -> bool:
	var before := get_rank(type)
	xp[type.id] = int(xp.get(type.id, 0)) + amount
	return get_rank(type) > before
