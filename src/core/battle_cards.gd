class_name BattleCards
extends RefCounted
## Cards and abilities in a v2 battle (ROADMAP 4b.4.4, 4b.4.6, 4b.4.7, 4b.4.13). Stateless, like
## CardEffects, which keeps doing the same job for the v1 CombatState until M14-T1. Reuses its rules
## where they did not change (arena check, status kinds) and adds the new effect types:
##   damage / heal: (base + per_sp * SP) * resistance; SP is the commander's, or a champion's MAG
##   damage_pct, modify_initiative, act_now, delay, area (every stack touching the square)
## Returns events and never writes event_log; BattleState logs them. A rejected play changes nothing.


## Why a commander card cannot be played now (&"" = it can): not the commander's turn, commander down,
## not in hand, not enough energy, wrong arena, bad target.
static func check_card(battle: BattleState, instance_id: int, target_id: int, target_tile: Vector2i) -> StringName:
	# STUB M9-T1 -> M10-T4
	push_error("STUB M9-T1: BattleCards.check_card (done in M10-T4) %s %d %d %s" % [battle, instance_id, target_id, target_tile])
	return ActionResult.ERR_INVALID_ACTION


## Applies a card's effect (energy is Deck's). Returns the events.
static func apply_card(battle: BattleState, definition: CardData, power: int, target_id: int,
		target_tile: Vector2i) -> Array[Dictionary]:
	# STUB M9-T1 -> M10-T4
	push_error("STUB M9-T1: BattleCards.apply_card (done in M10-T4) %s %s %d %d %s" % [battle, definition, power, target_id, target_tile])
	return []


## Unit ids touched by an area card centred on `centre` (every stack whose footprint touches the square).
static func area_targets(battle: BattleState, centre: Vector2i, area_size: int) -> Array[int]:
	# STUB M9-T1 -> M10-T4
	push_error("STUB M9-T1: BattleCards.area_targets (done in M10-T4) %s %s %d" % [battle, centre, area_size])
	return []


## The turn order the card would produce (for the timeline bar hover). Changes nothing.
static func preview_timeline(battle: BattleState, instance_id: int, target_id: int, count: int) -> Array[int]:
	# STUB M9-T1 -> M10-T4
	push_error("STUB M9-T1: BattleCards.preview_timeline (done in M10-T4) %s %d %d %d" % [battle, instance_id, target_id, count])
	return []


## Ability amount: per_creature * count, capped at the matching card's value with SP = ability_sp_cap.
static func ability_amount(ability: AbilityData, stack: StackState, rules: RulesConfig) -> int:
	# STUB M9-T1 -> M10-T5
	push_error("STUB M9-T1: BattleCards.ability_amount (done in M10-T5) %s %s %s" % [ability, stack, rules])
	return 0


## Why the active stack cannot use the ability now (&"" = it can); includes "no uses left".
static func check_ability(battle: BattleState, unit_id: int, ability_id: StringName, target_id: int) -> StringName:
	# STUB M9-T1 -> M10-T5
	push_error("STUB M9-T1: BattleCards.check_ability (done in M10-T5) %s %d %s %d" % [battle, unit_id, ability_id, target_id])
	return ActionResult.ERR_INVALID_ACTION


## Why a champion cannot play its slotted card now (&"" = it can): not its turn, down, not slotted on
## it, already used this cycle, bad target.
static func check_champion_card(battle: BattleState, unit_id: int, instance_id: int, target_id: int) -> StringName:
	# STUB M9-T1 -> M10-T9
	push_error("STUB M9-T1: BattleCards.check_champion_card (done in M10-T9) %s %d %d %d" % [battle, unit_id, instance_id, target_id])
	return ActionResult.ERR_INVALID_ACTION
