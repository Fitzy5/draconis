class_name BaseStats
extends RefCounted
## The one place that turns a unit type into the raised base stats of the player's units (ROADMAP 4d.7, 4g). Stateless:
##   stack:             type + its tier (UnitTiers, make_unit only: the rest builds on it) + its equipment (make_unit only) + its traits + the banner + the army passives + the skill Tough Hides (HP)
##   ally (4d.3):       type + the banner + the army passives
##   champion:          type + the rank in its class (HeroRanks) + its equipment (GearState) + the banner + the army passives + the hero passives
##   commander:         type + the skills of its class (SkillState.raise_commander) + its equipment + the hero passives
## Battle setup, auto combat, power rating, threat labels and the screens all read it. In battle the raised block is
## StackState.type, so spells multiply it: final = (raised base + flat effects) * multipliers. Enemies never go through
## here. So does the daily stamina (CommanderState.get_speed).

## The passive that raises a stat, for the whole army and for heroes only (Ids.PASSIVE_EFFECTS).
const ARMY_PASSIVES: Dictionary[StringName, StringName] = {
	Ids.STAT_RESIST: Ids.PASSIVE_ARMY_RESIST}
const HERO_PASSIVES: Dictionary[StringName, StringName] = {
	Ids.STAT_MOV: Ids.PASSIVE_HERO_MOV, Ids.STAT_INI: Ids.PASSIVE_HERO_INI}


## The stat block with everything the commander's gear and passives add. The same block when nothing changes it,
## otherwise a copy, because the original is read-only. The commander's maximum HP is not in it: it also grows with
## the level (CommanderState.get_max_hp).
static func raise(type: UnitTypeData, commander: CommanderState) -> UnitTypeData:
	var own := commander.skills.raise_commander(type) if type.kind == Ids.UNIT_KIND_COMMANDER else commander.hero_ranks.raise(type)
	var raised := GearState.raise(own, own, type, commander.gear.get_worn(type.id))
	for stat in Ids.STACK_STATS:
		if stat == Ids.STAT_ATK:
			var percent := _atk_percent(own, commander)
			if percent != 0:
				raised = _writable(raised, type)
				raised.atk = snappedf(raised.atk + own.atk * percent / 100.0, 0.1)
			continue
		var bonus := _bonus(stat, own, commander)
		if bonus != 0:
			raised = _writable(raised, type)
			if stat == Ids.STAT_RESIST:
				raised.add_physical_resistance(bonus)
				continue
			# The other stat ids are also the names of the UnitTypeData fields.
			raised.set(stat, int(raised.get(stat)) + bonus)
	var hp_pct := 0 if type.kind == Ids.UNIT_KIND_COMMANDER else commander.skills.get_perk(SkillData.PERK_HP_PCT)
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
	var own := UnitTiers.raise(source.type, source.barracks_tier, rules)
	unit.type = raise(own, commander)
	unit.unraised_type = own
	var worn := unit.get_active_gear(rules) if unit.type.kind == Ids.UNIT_KIND_CREATURE else commander.gear.get_worn(source.type.id)
	if unit.type.kind == Ids.UNIT_KIND_CREATURE:
		unit.type = GearState.raise(unit.type, own, own, worn)
	UnitTraits.apply(unit, rules)
	GearState.add_perks(unit, worn)
	unit.shots_left = unit.type.shots
	unit.refill_abilities() # with the powers of its class
	if unit.type.kind == Ids.UNIT_KIND_CREATURE and not unit.is_dead():
		unit.top_hp += unit.type.hp - source.type.hp
	return unit


static func _writable(raised: UnitTypeData, original: UnitTypeData) -> UnitTypeData:
	return raised if raised != original else original.duplicate() as UnitTypeData


## Percent more attack from the banner and the army passives; nothing for the commander.
static func _atk_percent(type: UnitTypeData, commander: CommanderState) -> int:
	if type.kind == Ids.UNIT_KIND_COMMANDER:
		return 0
	return commander.gear.get_army_atk_percent() + commander.get_passive_bonus(Ids.PASSIVE_ARMY_ATK)


static func _bonus(stat: StringName, type: UnitTypeData, commander: CommanderState) -> int:
	var bonus := 0
	if type.kind != Ids.UNIT_KIND_COMMANDER:
		bonus += commander.gear.get_army_bonus(stat, 0 if stat == Ids.STAT_RESIST else int(type.get(stat)))
		if ARMY_PASSIVES.has(stat):
			bonus += commander.get_passive_bonus(ARMY_PASSIVES[stat])
	if type.kind != Ids.UNIT_KIND_CREATURE and HERO_PASSIVES.has(stat):
		bonus += commander.get_passive_bonus(HERO_PASSIVES[stat])
	return bonus
