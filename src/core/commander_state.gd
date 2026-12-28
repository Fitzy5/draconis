class_name CommanderState
extends RefCounted
## The player's hero (ROADMAP 4b.4.5): a mounted unit on the battle grid that casts the commander's
## cards on its own timeline turns. Owned by GameState (M10-T3) and saved; replaces the party as
## "who the player is". Its stat block is a UnitTypeData of kind commander (data/units/commander.tres).
## In battle it is a StackState of count 1 made by make_battle_stack(); HP comes back through
## BattleState.Result. Level, XP and the pending card offers change only through HeroProgression (M12-T1).

var type: UnitTypeData ## Base stat block (kind commander). hp is the level-1 maximum.
var level: int = 1
var xp: int = 0 ## Total XP earned; HeroProgression compares it with the level thresholds.
var spell_power: int = 0 ## SP earned by levels: scales commander card damage and healing. Read get_spell_power().
var knowledge: int = 0 ## KN earned by levels: raises the mana in battle. Read get_knowledge().
var current_hp: int = 0 ## Between battles. At least 1 after a victory; 0 after a defeat.
## Level-up offers not picked yet, oldest first, each an Array[StringName] of card and ability ids (4e). One per level,
## so two levels in one battle leave two. Saved, so quitting cannot reroll them.
var pending_offers: Array[Array] = []
var gear := GearState.new() ## What the commander and the heroes wear. It counts in every getter below, never in the fields.
var passives := PassiveState.new() ## Permanent passives found (4d.6).
var hero_ranks := HeroRanks.new() ## XP and rank of each champion in its class.
var skills := SkillState.new() ## Abilities learned from the hidden skill tree (4e).


## A level-1 commander at full HP, with SP and KN from the rules; its class may bring more SP (`mag` of its type).
## Returns null (and reports an error) without rules or for a type that is not a commander.
static func create(definition: UnitTypeData, rules: RulesConfig) -> CommanderState:
	if definition == null or definition.kind != Ids.UNIT_KIND_COMMANDER or rules == null:
		push_error("CommanderState.create: needs a unit type of kind commander and rules (got %s, %s)"
			% [definition.id if definition != null else &"null", rules])
		return null
	var commander := CommanderState.new()
	commander.type = definition
	commander.spell_power = rules.commander_start_spell_power + definition.mag
	commander.knowledge = rules.commander_start_knowledge
	commander.current_hp = commander.get_max_hp(rules)
	return commander


## The class the player chose for the commander, or null for a type without one.
func get_hero_class() -> HeroClassData:
	return type.hero_classes[0] if not type.hero_classes.is_empty() else null


## What the permanent passives add to one effect (Ids.PASSIVE_EFFECTS). Every rule reads passives through this.
func get_passive_bonus(effect: StringName) -> int:
	return passives.get_bonus(effect)


## `amount` raised by a percentage passive (Ids.PASSIVE_XP_PCT and the like), not rounded.
func raise_by_passive(amount: float, effect: StringName) -> float:
	return amount * (1.0 + get_passive_bonus(effect) / 100.0)


## Creature stacks that can be deployed in an arena: the rules' slots, plus passives (Wide Front).
func get_stack_places(arena: StringName, rules: RulesConfig) -> int:
	return rules.get_deploy_slots(arena) + get_passive_bonus(Ids.PASSIVE_STACK_PLACES)


## Champions that can be deployed in an arena ("hero size", 4d.6): hero_places_start, plus one for each of
## hero_place_levels reached, plus passives (War Band), at most hero_places_max, and at most hero_places_dungeon_max in a dungeon. The commander takes no place.
func get_hero_places(arena: StringName, rules: RulesConfig) -> int:
	var from_levels := rules.hero_place_levels.filter(func(needed: int) -> bool: return needed <= level).size()
	var places := mini(rules.hero_places_start + from_levels + get_passive_bonus(Ids.PASSIVE_HERO_PLACES), rules.hero_places_max)
	return mini(places, rules.hero_places_dungeon_max) if arena == Ids.ARENA_DUNGEON else places


## The card and ability ids to pick from now (the oldest pending offer), or empty when none is pending.
func get_offer() -> Array[StringName]:
	var offer: Array[StringName] = []
	if not pending_offers.is_empty():
		offer.assign(pending_offers[0])
	return offer


## type.hp plus the per-level gain for every level above 1 (rate in RulesConfig), raised by the class skills.
func get_own_max_hp(rules: RulesConfig) -> int:
	return roundi((type.hp + rules.commander_hp_per_level * (level - 1))
		* (1.0 + skills.get_own_bonus(HeroClassData.BONUS_HP_PCT) / 100.0))


## get_own_max_hp() plus what equipment adds to that.
func get_max_hp(rules: RulesConfig) -> int:
	var own := get_own_max_hp(rules)
	return own + GearState.total(gear.get_worn(type.id), Ids.STAT_HP, own)


## Cards in the hand of each of the commander's turns: commander_start_hand_size at level 1, one more for every
## commander_levels_per_card levels after it (camilo, 2026-12-28), plus passives (Quick Mind) and class skills.
func get_hand_size(rules: RulesConfig) -> int:
	@warning_ignore("integer_division")
	var from_levels := (level - 1) / rules.commander_levels_per_card
	return rules.commander_start_hand_size + from_levels + get_passive_bonus(Ids.PASSIVE_HAND_SIZE) + skills.get_own_bonus(SkillData.OWN_HAND)


## The mana for a whole battle, which the commander's cards and the heroes' abilities share: mana_per_battle +
## floor(KN / mana_per_knowledge), plus passives (Deep Focus) and class skills. No turn brings more.
func get_max_mana(rules: RulesConfig) -> int:
	@warning_ignore("integer_division")
	var from_knowledge := get_knowledge() / rules.mana_per_knowledge
	return rules.mana_per_battle + from_knowledge + get_passive_bonus(Ids.PASSIVE_START_MANA) \
		+ skills.get_own_bonus(SkillData.OWN_MANA)


## SP earned by levels plus that of the class skills.
func get_own_spell_power() -> int:
	return spell_power + skills.get_own_bonus(Ids.STAT_MAG)


## SP with gear: what cards, abilities, previews and the HUD use. `spell_power` stays the value earned by levels.
func get_spell_power() -> int:
	return get_own_spell_power() + GearState.total(gear.get_worn(type.id), Ids.STAT_MAG, get_own_spell_power())


## KN: what mana, previews and the HUD use.
func get_knowledge() -> int:
	return knowledge


## Speed with gear and passives (Swift Heroes): tiles per move in battle, and what the daily stamina and the pace against
## chasing groups on the map go by.
func get_speed() -> int:
	return BaseStats.raise(type, self).mov


## The commander as a battle unit: count 1, top_hp = current_hp, side hero. StackState works from its type, so with
## gear, passives or above level 1 the stack gets its own copy of the stat block: BaseStats.raise, with hp = the
## commander's maximum. Returns null (and reports an error) for a commander at 0 HP.
func make_battle_stack(unit_id: int, rules: RulesConfig) -> StackState:
	if current_hp < 1:
		push_error("CommanderState.make_battle_stack: the commander is down")
		return null
	var definition := BaseStats.raise(type, self)
	var max_hp := get_max_hp(rules)
	if max_hp != definition.hp:
		if definition == type:
			definition = type.duplicate() as UnitTypeData
		definition.hp = max_hp
	if not definition.abilities.is_empty(): # then it is a copy already; they grow with SP like the cards
		definition.mag = get_spell_power()
	var stack := StackState.from_type(unit_id, definition, Ids.SIDE_HERO, 1)
	stack.top_hp = mini(current_hp, max_hp)
	GearState.add_perks(stack, gear.get_worn(type.id))
	skills.apply_to_commander(stack)
	return stack
