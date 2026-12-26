class_name BaseStats
extends RefCounted
## The one place that turns a unit type into the raised base stats of the player's units (ROADMAP 4d.7, 4g). Stateless:
##   stack:             type + its upgrades + its equipment (make_unit only) + its traits + the banner + the army passives + the skill Tough Hides (HP)
##   ally (4d.3):       type + the banner + the army passives; upgrades belong to the army's own stacks
##   champion:          type + the rank in its class (HeroRanks) + its equipment (HeroGearState) + the banner + the army passives + the hero passives
##   commander:         type + armor and relic + the hero passives
## Battle setup, auto combat, power rating, threat labels and the screens all read it. In battle the raised block is
## StackState.type, so spells multiply it: final = (raised base + flat effects) * multipliers. Enemies never go through
## here. So does the daily stamina (CommanderState.get_speed).

## The passive that raises a stat, for the whole army and for heroes only (Ids.PASSIVE_EFFECTS).
const ARMY_PASSIVES: Dictionary[StringName, StringName] = {
	Ids.STAT_ATK: Ids.PASSIVE_ARMY_ATK, Ids.STAT_RESIST: Ids.PASSIVE_ARMY_RESIST}
const HERO_PASSIVES: Dictionary[StringName, StringName] = {
	Ids.STAT_MOV: Ids.PASSIVE_HERO_MOV, Ids.STAT_INI: Ids.PASSIVE_HERO_INI}


## The stat block with everything the commander's gear, upgrades and passives add. The same block when nothing changes it,
## otherwise a copy, because the original is read-only. The commander's maximum HP is not in it: it also grows with
## the level (CommanderState.get_max_hp).
static func raise(type: UnitTypeData, commander: CommanderState, is_ally := false) -> UnitTypeData:
	var raised := commander.hero_gear.raise(commander.hero_ranks.raise(type), type)
	for stat in Ids.STACK_STATS:
		var bonus := _bonus(stat, type, commander, is_ally)
		if bonus != 0:
			raised = _writable(raised, type)
			if stat == Ids.STAT_RESIST:
				raised.add_physical_resistance(bonus)
				continue
			# The other stat ids are also the names of the UnitTypeData fields.
			raised.set(stat, int(raised.get(stat)) + bonus)
	var hp_pct := 0 if is_ally else commander.upgrades.get_bonus(type.id, Ids.STAT_HP_PCT)
	if type.kind != Ids.UNIT_KIND_COMMANDER:
		hp_pct += commander.skills.get_perk(SkillData.PERK_HP_PCT)
	if hp_pct != 0:
		raised = _writable(raised, type)
		raised.hp = roundi(raised.hp * (1.0 + hp_pct / 100.0))
	return raised


## The most HP one creature of this type, or this champion, has.
static func max_hp(type: UnitTypeData, commander: CommanderState) -> int:
	return raise(type, commander).hp


## A battle copy of a stack or champion of the army with its raised stats and traits. A creature's extra HP is there at once;
## a champion keeps its current HP.
static func make_unit(source: StackState, commander: CommanderState, rules: RulesConfig) -> StackState:
	var unit := source.copy_for_battle()
	unit.type = raise(source.type, commander, source.faction != &"")
	unit.unraised_type = source.type
	_wear_gear(unit, rules)
	UnitTraits.apply(unit, rules)
	commander.hero_gear.apply_perks(unit)
	unit.shots_left = unit.type.shots
	unit.refill_abilities() # with the powers of its class
	if unit.type.kind == Ids.UNIT_KIND_CREATURE and not unit.is_dead():
		unit.top_hp += unit.type.hp - source.type.hp
	return unit


## Raises the stats of a creature stack's battle copy by the equipment that counts.
static func _wear_gear(unit: StackState, rules: RulesConfig) -> void:
	var worn := unit.get_active_gear(rules)
	if worn.is_empty():
		return
	unit.type = unit.type.duplicate() as UnitTypeData
	var hp_pct := 0
	for item in worn:
		for stat in item.bonuses:
			if stat == Ids.STAT_RESIST:
				unit.type.add_physical_resistance(item.bonuses[stat])
			elif stat == Ids.STAT_HP_PCT:
				hp_pct += item.bonuses[stat]
			else: # the other stat ids are also the names of the UnitTypeData fields
				unit.type.set(stat, int(unit.type.get(stat)) + item.bonuses[stat])
	unit.type.hp = roundi(unit.type.hp * (1.0 + hp_pct / 100.0))


static func _writable(raised: UnitTypeData, original: UnitTypeData) -> UnitTypeData:
	return raised if raised != original else original.duplicate() as UnitTypeData


static func _bonus(stat: StringName, type: UnitTypeData, commander: CommanderState, is_ally: bool) -> int:
	var bonus := 0
	if type.kind == Ids.UNIT_KIND_COMMANDER:
		bonus += commander.gear.get_commander_bonus(stat)
	else:
		bonus += commander.gear.get_army_bonus(stat) + (0 if is_ally else commander.upgrades.get_bonus(type.id, stat))
		if ARMY_PASSIVES.has(stat):
			bonus += commander.get_passive_bonus(ARMY_PASSIVES[stat])
	if type.kind != Ids.UNIT_KIND_CREATURE and HERO_PASSIVES.has(stat):
		bonus += commander.get_passive_bonus(HERO_PASSIVES[stat])
	return bonus
