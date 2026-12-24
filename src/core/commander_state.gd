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
var knowledge: int = 0 ## KN earned by levels: raises the energy in battle. Read get_knowledge().
var current_hp: int = 0 ## Between battles. At least 1 after a victory; 0 after a defeat.
## Level-up offers not picked yet, oldest first, each an Array[StringName] of card and ability ids (4e). One per level,
## so two levels in one battle leave two. Saved, so quitting cannot reroll them.
var pending_offers: Array[Array] = []
var gear := GearState.new() ## Items found and worn (4c.5.4). They count in every getter below, never in the fields.
var passives := PassiveState.new() ## Permanent passives found (4d.6).
var skills := SkillState.new() ## Abilities learned from the hidden skill tree (4e).


## A level-1 commander at full HP, with SP and KN from the rules.
## Returns null (and reports an error) without rules or for a type that is not a commander.
static func create(definition: UnitTypeData, rules: RulesConfig) -> CommanderState:
	if definition == null or definition.kind != Ids.UNIT_KIND_COMMANDER or rules == null:
		push_error("CommanderState.create: needs a unit type of kind commander and rules (got %s, %s)"
			% [definition.id if definition != null else &"null", rules])
		return null
	var commander := CommanderState.new()
	commander.type = definition
	commander.spell_power = rules.commander_start_spell_power
	commander.knowledge = rules.commander_start_knowledge
	commander.current_hp = commander.get_max_hp(rules)
	return commander


## The card and ability ids to pick from now (the oldest pending offer), or empty when none is pending.
func get_offer() -> Array[StringName]:
	var offer: Array[StringName] = []
	if not pending_offers.is_empty():
		offer.assign(pending_offers[0])
	return offer


## type.hp plus the per-level gain for every level above 1 (rate in RulesConfig), plus HP gear.
func get_max_hp(rules: RulesConfig) -> int:
	return type.hp + rules.commander_hp_per_level * (level - 1) + gear.get_commander_bonus(Ids.STAT_HP)


## Cards in the hand of each of the commander's turns (4b.4.4): commander_start_hand_size, and one more on every
## `hand_size_level_step`-th level (levels 2, 4, 6, ... [PLACEHOLDER]).
func get_hand_size(rules: RulesConfig) -> int:
	return rules.commander_start_hand_size + floori(float(level) / rules.hand_size_level_step)


## The most energy the commander can save up in a battle (4b.4.4): energy_base + floor(KN / energy_per_knowledge).
func get_max_energy(rules: RulesConfig) -> int:
	return rules.energy_base + get_start_energy(rules)


## Energy a battle starts with, before the first commander turn adds energy_per_turn: floor(KN / energy_per_knowledge).
func get_start_energy(rules: RulesConfig) -> int:
	return floori(float(get_knowledge()) / rules.energy_per_knowledge)


## SP with gear: what cards, previews and the HUD use. `spell_power` stays the value earned by levels.
func get_spell_power() -> int:
	return spell_power + gear.get_commander_bonus(Ids.STAT_SPELL_POWER)


## KN with gear: what energy, previews and the HUD use. `knowledge` stays the value earned by levels.
func get_knowledge() -> int:
	return knowledge + gear.get_commander_bonus(Ids.STAT_KNOWLEDGE)


## Wears an owned item (GearState.equip). HP gear raises only the maximum, and swapping it out caps current_hp at
## the new one: taking gear off never brings the commander below 1 HP. False when the item cannot be worn.
func equip_gear(item_id: StringName, rules: RulesConfig) -> bool:
	if not gear.equip(item_id):
		return false
	current_hp = mini(current_hp, get_max_hp(rules))
	return true


## Takes off the item in a slot, with the same HP rule. False when the slot is empty.
func unequip_gear(slot: StringName, rules: RulesConfig) -> bool:
	if not gear.unequip(slot):
		return false
	current_hp = mini(current_hp, get_max_hp(rules))
	return true


## The commander as a battle unit: count 1, top_hp = current_hp, side hero. StackState works from its type, so with
## gear or above level 1 the stack gets its own copy of the stat block: hp = the commander's maximum, and the ATK, DEF
## and INI of the worn items added. Returns null (and reports an error) for a commander at 0 HP.
func make_battle_stack(unit_id: int, rules: RulesConfig) -> StackState:
	if current_hp < 1:
		push_error("CommanderState.make_battle_stack: the commander is down")
		return null
	var definition := gear.raise_commander_type(type)
	var max_hp := get_max_hp(rules)
	if max_hp != definition.hp:
		if definition == type:
			definition = type.duplicate() as UnitTypeData
		definition.hp = max_hp
	var stack := StackState.from_type(unit_id, definition, Ids.SIDE_HERO, 1)
	stack.top_hp = mini(current_hp, max_hp)
	return stack
