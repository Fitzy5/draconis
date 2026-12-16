class_name Stats
extends Resource
## Base stats of a unit as written in a data file (ROADMAP section 2).
## Pure data: runtime changes (damage taken, buffs) live in UnitState, never here.
## Property names equal the ids in Ids.STATS, so a stat can be read by id with get_stat().

@export var max_hp: int = 0 ## HP. 0 HP at runtime = down.
@export var atk: int = 0 ## Physical attack.
@export var def: int = 0 ## Physical defense.
@export var mag: int = 0 ## Magic attack.
@export var res: int = 0 ## Magic defense.
@export var spd: int = 0 ## Initiative bonus and tie-breaker.
@export var mov: int = 0 ## Grid tiles moved per turn.
@export var attack_range: int = 0 ## RNG: attack range in tiles. 1 = melee.


## Returns the base value of a stat by its id (one of Ids.STATS).
func get_stat(stat: StringName) -> int:
	if not Ids.STATS.has(stat):
		push_error("Stats.get_stat: unknown stat '%s'" % stat)
		return 0
	return int(get(stat))


## Returns a list of problems with these numbers. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if max_hp < 1:
		problems.append("max_hp must be at least 1 (got %d)" % max_hp)
	if attack_range < 1:
		problems.append("attack_range must be at least 1 (got %d)" % attack_range)
	for stat in [Ids.STAT_ATK, Ids.STAT_DEF, Ids.STAT_MAG, Ids.STAT_RES, Ids.STAT_SPD, Ids.STAT_MOV]:
		if get_stat(stat) < 0:
			problems.append("%s must not be negative (got %d)" % [stat, get_stat(stat)])
	return problems
