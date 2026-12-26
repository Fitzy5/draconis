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
var gear := GearState.new() ## Items found and worn (4c.5.4). They count in every getter below, never in the fields.
var passives := PassiveState.new() ## Permanent passives found (4d.6).
var upgrades := UpgradeState.new() ## Upgrades of the army's units, paid for at the base (4g).
var hero_gear := HeroGearState.new() ## Equipment for the heroes, found and worn.
var hero_ranks := HeroRanks.new() ## XP and rank of each champion in its class.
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


## type.hp plus the per-level gain for every level above 1 (rate in RulesConfig), plus HP gear.
func get_max_hp(rules: RulesConfig) -> int:
	return type.hp + rules.commander_hp_per_level * (level - 1) + gear.get_commander_bonus(Ids.STAT_HP)


## Cards in the hand of each of the commander's turns (4f): commander_start_hand_size at every level, plus passives
## (Quick Mind).
func get_hand_size(rules: RulesConfig) -> int:
	return rules.commander_start_hand_size + get_passive_bonus(Ids.PASSIVE_HAND_SIZE)


## The most mana the commander can save up in a battle (4b.4.4): mana_base + floor(KN / mana_per_knowledge).
func get_max_mana(rules: RulesConfig) -> int:
	return rules.mana_base + _knowledge_mana(rules)


## Mana a battle starts with, before the first commander turn adds mana_per_turn: mana_start + floor(KN / mana_per_knowledge), plus
## passives (Deep Focus), at most get_max_mana().
func get_start_mana(rules: RulesConfig) -> int:
	return mini(rules.mana_start + _knowledge_mana(rules) + get_passive_bonus(Ids.PASSIVE_START_MANA), get_max_mana(rules))


## SP with gear: what cards, previews and the HUD use. `spell_power` stays the value earned by levels.
func get_spell_power() -> int:
	return spell_power + gear.get_commander_bonus(Ids.STAT_SPELL_POWER)


## KN with gear: what mana, previews and the HUD use. `knowledge` stays the value earned by levels.
func get_knowledge() -> int:
	return knowledge + gear.get_commander_bonus(Ids.STAT_KNOWLEDGE)


## Speed with gear and passives (Swift Heroes): tiles per move in battle, and what the daily stamina and the pace against
## chasing groups on the map go by.
func get_speed() -> int:
	return BaseStats.raise(type, self).mov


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


## A hero of the army puts on an item from the bag (HeroGearState.equip). HP gear raises only the maximum, and the hero's HP
## never stays above it. False when it cannot wear the item.
func equip_hero_gear(item_id: StringName, hero: StackState) -> bool:
	if not hero_gear.equip(item_id, hero.type):
		return false
	hero.top_hp = mini(hero.top_hp, BaseStats.max_hp(hero.type, self))
	return true


## Takes off the item in a slot of a hero, with the same HP rule. False when the slot is empty.
func unequip_hero_gear(slot: StringName, hero: StackState) -> bool:
	if not hero_gear.unequip(hero.type.id, slot):
		return false
	hero.top_hp = mini(hero.top_hp, BaseStats.max_hp(hero.type, self))
	return true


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
	var stack := StackState.from_type(unit_id, definition, Ids.SIDE_HERO, 1)
	stack.top_hp = mini(current_hp, max_hp)
	return stack


func _knowledge_mana(rules: RulesConfig) -> int:
	return floori(float(get_knowledge()) / rules.mana_per_knowledge)
