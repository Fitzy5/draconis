class_name BattleState
extends RefCounted
## One v2 battle (ROADMAP 4b): stacks, champions and the commander on a bigger grid, turns from the
## Timeline, the commander's cards on the commander's own turns. Built in M10-T3 next to the v1
## CombatState, which keeps running the current game until the combat scene switches over (M11-T1)
## and is removed in M14-T1. Same contract as CombatState: every request is validated first and a
## failed request changes nothing; results are ActionResults with events; `event_log` keeps them all.
##
## Turn: Timeline.next_unit -> StatusEffects.on_owner_turn_start -> at most one MOVE -> (commander
## only: any number of cards it has energy for) -> one of ATTACK, ABILITY, DEFEND, WAIT, or (champion)
## a slotted card. WAIT puts the unit half an interval later on the timeline instead of ending the cycle.
## Cycle (4b.4.4): when every living player creature stack and champion on the grid has had a turn since
## the last reroll, or `cycle_cap_time` passed, the hand rerolls and energy refills (M10-T4).
## Commander down: no more commander cards this battle; the army fights on. Defeat = every player
## unit, the commander included, is down.

## Events reuse CombatState's EVENT_* ids where the meaning is the same. New ones (fields):
const EVENT_CYCLE_ENDED := &"cycle_ended" # cycle (number of the cycle that ended)
const EVENT_CREATURES_KILLED := &"creatures_killed" # unit_id, killed, count (left)
const EVENT_RETALIATED := &"retaliated" # unit_id (who struck back), target_id
const EVENT_TIMELINE_CHANGED := &"timeline_changed" # unit_ids (whose next_at changed)


## Where one deployed army unit starts.
class Placement:
	extends RefCounted
	var source: StackState ## A stack or champion from Army (BattleState copies it).
	var anchor := Vector2i.ZERO ## Top-left tile of its footprint, inside the deployment zone.


## Everything needed to start a battle. Built by GameState.begin_battle() (M10-T3) or a test.
class Setup:
	extends RefCounted
	var arena: StringName = Ids.ARENA_OVERWORLD ## Grid size, deployment slots, which cards are allowed.
	var commander: CommanderState ## Always fights (make_battle_stack).
	var placements: Array[Placement] = [] ## Deployed stacks and champions; at most the arena's slots.
	var enemies: Array[StackState] = [] ## Enemy stacks (copied); placed on the right by BattleState.
	var blocked_tiles: Array[Vector2i] = []
	var rng: Rng ## The game's Rng (shared).
	var rules: RulesConfig
	var collection: CardCollection = null ## Commander's deck source; null = a battle without cards.
	var cards: DataCatalog = null ## Card definitions; required when collection is set.


## What GameState needs afterwards.
class Result:
	extends RefCounted
	var outcome: StringName = &"" ## Ids.SIDE_HERO = victory.
	var counts_left: Dictionary[StringName, int] = {} ## Army stack type id -> creatures left.
	var champions_down: Array[StringName] = [] ## Champion type ids that fell (back with 1 HP afterwards).
	var commander_hp: int = 0 ## HP at the end (GameState sets at least 1 after a victory).
	var killed_enemy_power: float = 0.0 ## For XP (HeroProgression.xp_for_victory).
	var defeated_enemies: Array[StackState] = [] ## For gold and loot.


var arena: StringName = Ids.ARENA_OVERWORLD
var grid: Grid
var stacks: Dictionary[int, StackState] = {} ## Every unit in the battle by unit id (copies).
var timeline := Timeline.new()
var commander_unit_id: int = -1
var active_unit_id: int = -1
var active_has_moved: bool = false
var is_battle_over: bool = false
var cycle: int = 1 ## Current card cycle (M10-T4).
var event_log: Array[Dictionary] = []
var deck: Deck = null ## Commander's deck; null in a battle without cards.
var rng: Rng
var rules: RulesConfig


## Checks the setup and builds the battle. Refuses (false, push_error) too many placements, anchors
## outside the deployment zone (left `deploy_columns` columns), overlaps, a huge unit in a dungeon.
func setup(config: Setup) -> bool:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.setup (done in M10-T3) %s" % config)
	return false


## battle_started, puts every unit on the timeline, starts the first turn.
func start() -> ActionResult:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.start (done in M10-T3)")
	return null


## MOVE (anchor tile), ATTACK, ABILITY, DEFEND or WAIT for the active unit. Same error ids as CombatState.
func apply_action(action: CombatAction) -> ActionResult:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.apply_action (done in M10-T3) %s" % action)
	return null


## Plays a commander card on the commander's turn (M10-T4). `target_tile` is for area cards.
func play_card(instance_id: int, target_id: int = -1, target_tile := Vector2i(-1, -1)) -> ActionResult:
	# STUB M9-T1 -> M10-T4
	push_error("STUB M9-T1: BattleState.play_card (done in M10-T4) %d %d %s" % [instance_id, target_id, target_tile])
	return null


func get_active_stack() -> StackState:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.get_active_stack (done in M10-T3)")
	return null


func get_stacks_on_side(side: StringName, include_dead: bool = false) -> Array[StackState]:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.get_stacks_on_side (done in M10-T3) %s %s" % [side, include_dead])
	return []


## The unit whose footprint covers `tile`, or null.
func get_stack_at(tile: Vector2i) -> StackState:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.get_stack_at (done in M10-T3) %s" % tile)
	return null


## Anchors the active unit can move to -> cost. Empty once it moved.
func get_reachable_anchors(unit_id: int) -> Dictionary[Vector2i, int]:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.get_reachable_anchors (done in M10-T3) %d" % unit_id)
	return {}


## Unit ids this unit can attack from where it stands (ranged: any enemy while it has shots).
func get_attack_targets(unit_id: int) -> Array[int]:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.get_attack_targets (done in M10-T3) %d" % unit_id)
	return []


## The next `count` turns as unit ids, for the timeline bar. Changes nothing.
func preview_turns(count: int) -> Array[int]:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.preview_turns (done in M10-T3) %d" % count)
	return []


func is_commander_down() -> bool:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.is_commander_down (done in M10-T3)")
	return true


## Only once the battle is over.
func get_result() -> Result:
	# STUB M9-T1 -> M10-T3
	push_error("STUB M9-T1: BattleState.get_result (done in M10-T3)")
	return null
