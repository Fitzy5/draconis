class_name PassiveState
extends RefCounted
## The permanent passives the player has found (ROADMAP 4d.6). Owned by CommanderState (`commander.passives`), so whoever
## is handed the commander also has them, like the gear. Saved as commander.passives. A passive is never lost.

var found: Dictionary[PassiveData, int] = {} ## Passive -> times found (1 to its max_times), in the order first found.


## How often the passive with this id was found.
func count_of(passive_id: StringName) -> int:
	for passive: PassiveData in found:
		if passive.id == passive_id:
			return found[passive]
	return 0


## Adds a found passive. False (nothing changes) for null or one already found max_times times.
func add(passive: PassiveData) -> bool:
	if passive == null or count_of(passive.id) >= passive.max_times:
		return false
	found[passive] = count_of(passive.id) + 1
	return true


## Sum of one effect (Ids.PASSIVE_EFFECTS) over everything found.
func get_bonus(effect: StringName) -> int:
	var total := 0
	for passive: PassiveData in found:
		total += int(passive.effects.get(effect, 0)) * found[passive]
	return total
