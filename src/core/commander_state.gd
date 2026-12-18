class_name CommanderState
extends RefCounted
## The player's hero (ROADMAP 4b.4.5): a mounted unit on the battle grid that casts the commander's
## cards on its own timeline turns. Owned by GameState from M10-T3 and saved; replaces the party as
## "who the player is". Its stat block is a UnitTypeData of kind commander (data/units/commander.tres).
## In battle it is a StackState of count 1 made by make_battle_stack(); HP comes back through
## BattleState.Result. Level, XP and the pending card offer change only through HeroProgression (M12-T1).

var type: UnitTypeData ## Base stat block (kind commander). hp is the level-1 maximum.
var level: int = 1
var xp: int = 0 ## Total XP earned; HeroProgression compares it with the level thresholds.
var spell_power: int = 0 ## SP: scales commander card damage and healing.
var knowledge: int = 0 ## KN: max energy = energy_base + floor(KN / energy_per_knowledge).
var current_hp: int = 0 ## Between battles. At least 1 after a victory.
var pending_offer: Array[StringName] = [] ## Card ids offered at a level up, not yet picked (M12-T1). Saved.


## A level-1 commander at full HP, with SP and KN from the rules.
static func create(definition: UnitTypeData, rules: RulesConfig) -> CommanderState:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: CommanderState.create (done in M10-T3) %s %s" % [definition, rules])
	return null


## type.hp plus the per-level gain for every level above 1 (rate in RulesConfig).
func get_max_hp(rules: RulesConfig) -> int:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: CommanderState.get_max_hp (done in M10-T3) %s" % rules)
	return 0


## Energy at every reroll (4b.4.4): energy_base + floor(knowledge / energy_per_knowledge).
func get_max_energy(rules: RulesConfig) -> int:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: CommanderState.get_max_energy (done in M10-T3) %s" % rules)
	return 0


## The commander as a battle unit: count 1, top_hp = current_hp, side hero.
func make_battle_stack(unit_id: int, rules: RulesConfig) -> StackState:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: CommanderState.make_battle_stack (done in M10-T3) id %d %s" % [unit_id, rules])
	return null
