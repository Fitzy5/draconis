class_name FactionAllies
extends RefCounted
## The stacks the friendly factions send to the battle for the city (ROADMAP 4d.3), and only there. Stateless: who is a
## friend is RoadProgress.factions, what each sends is RulesConfig.faction_allies.
## The player places and leads them. They take no deployment place, get the banner and the army passives but no equipment
## (that belongs to the army's own stacks), and never become part of Army: StackState.faction tells them apart, also
## from an army stack of the same type.


## One full stack per faction, in the order given. An unknown faction or unit is left out with an error.
static func make_stacks(factions: Array[StringName], content: Content) -> Array[StackState]:
	var stacks: Array[StackState] = []
	for faction in factions:
		var stack := make_stack(faction, content)
		if stack != null:
			stacks.append(stack)
	return stacks


## The stack one faction sends, or null (with an error) when the rules have none for it.
static func make_stack(faction: StringName, content: Content) -> StackState:
	var entry: Dictionary = content.rules.faction_allies.get(faction, {})
	if entry.is_empty():
		push_error("FactionAllies.make_stack: no stack for faction '%s'" % faction)
		return null
	var stack := StackState.from_type(-1, content.units.get_by_id(entry["unit"]) as UnitTypeData, Ids.SIDE_HERO,
		entry["count"])
	if stack != null:
		stack.faction = faction
	return stack


## True when `stack` is, unchanged, what one of these factions sends.
static func is_sent_by(factions: Array[StringName], stack: StackState, content: Content) -> bool:
	if stack == null or not factions.has(stack.faction):
		return false
	var sent := make_stack(stack.faction, content)
	return sent != null and stack.type == sent.type and stack.side == sent.side \
		and stack.get_total_hp() == sent.get_total_hp()


## What players call the faction ("Oakwardens"), or "" for an unknown one.
static func get_faction_name(faction: StringName, rules: RulesConfig) -> String:
	return rules.faction_allies.get(faction, {}).get("name", "")


## The unit's name, with its faction's for an ally: "Bowman (Oakwardens)".
static func unit_label(stack: StackState, rules: RulesConfig) -> String:
	if stack.faction == &"":
		return stack.type.display_name
	return "%s (%s)" % [stack.type.display_name, get_faction_name(stack.faction, rules)]
