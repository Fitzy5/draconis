class_name BaseStats
extends RefCounted
## The one place that turns a unit type into the raised base stats of the player's units (ROADMAP 4d.7). Stateless:
##   stack or champion: type + its army item + the banner + the army passives (+ the hero passives for a champion)
##   ally (4d.3):       type + the banner + the army passives; an army item belongs to the army's own stack
##   commander:         type + weapon, armor and relic + the hero passives
## Battle setup, auto combat, power rating, threat labels and the screens all read it. In battle the raised block is
## StackState.type, so spells multiply it: final = (raised base + flat effects) * multipliers. Enemies never go through
## here. Daily stamina goes by the unit types as they are.

## The passive that raises a stat, for the whole army and for heroes only (Ids.PASSIVE_EFFECTS).
const ARMY_PASSIVES: Dictionary[StringName, StringName] = {
	Ids.STAT_ATK: Ids.PASSIVE_ARMY_ATK, Ids.STAT_DEF: Ids.PASSIVE_ARMY_DEF}
const HERO_PASSIVES: Dictionary[StringName, StringName] = {
	Ids.STAT_MOV: Ids.PASSIVE_HERO_MOV, Ids.STAT_INI: Ids.PASSIVE_HERO_INI}


## The stat block with everything the commander's gear and passives add. The same block when nothing changes it,
## otherwise a copy, because the original is read-only. The commander's maximum HP is not in it: it also grows with
## the level (CommanderState.get_max_hp).
static func raise(type: UnitTypeData, commander: CommanderState, is_ally := false) -> UnitTypeData:
	var raised := type
	var item: GearData = null if is_ally else commander.gear.get_army_item(type.id)
	for stat in Ids.STACK_STATS + [Ids.STAT_SHOTS]:
		var bonus := _bonus(stat, type.kind, item, commander)
		if bonus != 0:
			# These stat ids are also the names of the UnitTypeData fields.
			raised = _writable(raised, type)
			raised.set(stat, int(type.get(stat)) + bonus)
	var hp_pct := item.get_bonus(Ids.STAT_HP_PCT) if item != null else 0
	if hp_pct != 0:
		raised = _writable(raised, type)
		raised.hp = roundi(type.hp * (1.0 + hp_pct / 100.0))
	return raised


## The most HP one creature of this type, or this champion, has.
static func max_hp(type: UnitTypeData, commander: CommanderState) -> int:
	return raise(type, commander).hp


## A battle copy of a stack or champion of the army with its raised stats. A creature's extra HP is there at once,
## a champion keeps its current HP: an item raises only its maximum.
static func make_unit(source: StackState, commander: CommanderState) -> StackState:
	var unit := source.copy_for_battle()
	unit.type = raise(source.type, commander, source.faction != &"")
	unit.unraised_type = source.type
	unit.shots_left = unit.type.shots
	if unit.type.kind == Ids.UNIT_KIND_CREATURE and not unit.is_dead():
		unit.top_hp += unit.type.hp - source.type.hp
	return unit


static func _writable(raised: UnitTypeData, original: UnitTypeData) -> UnitTypeData:
	return raised if raised != original else original.duplicate() as UnitTypeData


static func _bonus(stat: StringName, kind: StringName, item: GearData, commander: CommanderState) -> int:
	var bonus := 0
	if kind == Ids.UNIT_KIND_COMMANDER:
		bonus += commander.gear.get_commander_bonus(stat)
	else:
		bonus += commander.gear.get_army_bonus(stat) + (item.get_bonus(stat) if item != null else 0)
		if ARMY_PASSIVES.has(stat):
			bonus += commander.get_passive_bonus(ARMY_PASSIVES[stat])
	if kind != Ids.UNIT_KIND_CREATURE and HERO_PASSIVES.has(stat):
		bonus += commander.get_passive_bonus(HERO_PASSIVES[stat])
	return bonus
