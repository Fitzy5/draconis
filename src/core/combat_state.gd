class_name CombatState
extends RefCounted
## The whole battle: units, grid, turn order, phase, and the event log. The single owner of
## battle state. Scenes and AI never change units directly: they send CombatAction objects to
## apply_action() and read state through the query methods. Every change is appended to `event_log`
## and emitted through `event_added`, so the view can animate it and a seed reproduces the log.
##
## Phases: SETUP -> ROUND_START -> UNIT_TURN (once per living unit, in Initiative order)
##         -> ROUND_END -> ROUND_START ... until VICTORY or DEFEAT.
## Enemy turns: CombatState never calls the AI. Whoever drives the battle (combat scene, test)
## asks EnemyAI.choose_actions() when the active unit is an enemy and applies the result.
## Cards (M3-T3) will add `deck` and play_card() here; nothing card-related exists yet.
## Implemented in M2-T2.

signal event_added(event: Dictionary)

enum Phase { SETUP, ROUND_START, UNIT_TURN, ROUND_END, VICTORY, DEFEAT }

# Event types. Every event is {"type": <one of these>, ...fields listed next to it}.
const EVENT_BATTLE_STARTED := &"battle_started" # arena, unit_ids
const EVENT_ROUND_STARTED := &"round_started" # round, order (Array[int])
const EVENT_TURN_STARTED := &"turn_started" # unit_id
const EVENT_MOVED := &"moved" # unit_id, path (Array[Vector2i])
const EVENT_ATTACKED := &"attacked" # unit_id, target_id, hit, crit, amount
const EVENT_DAMAGED := &"damaged" # unit_id, amount, hp
const EVENT_HEALED := &"healed" # unit_id, amount, hp
const EVENT_WENT_DOWN := &"went_down" # unit_id
const EVENT_DEFENDED := &"defended" # unit_id
const EVENT_WAITED := &"waited" # unit_id
const EVENT_STATUS_ADDED := &"status_added" # unit_id, kind, turns
const EVENT_STATUS_REMOVED := &"status_removed" # unit_id, kind
const EVENT_TURN_ENDED := &"turn_ended" # unit_id
const EVENT_ROUND_ENDED := &"round_ended" # round
const EVENT_BATTLE_ENDED := &"battle_ended" # outcome (Ids.SIDE_HERO wins = victory)


## Everything needed to start a battle. Built by GameState.begin_encounter() or a test.
class Setup:
	extends RefCounted
	var arena: StringName = Ids.ARENA_OVERWORLD ## Decides grid size and which cards/abilities are allowed.
	var heroes: Array[UnitState] = [] ## Party heroes; CombatState copies them (copy_for_battle).
	var enemies: Array[EnemyData] = [] ## Enemy definitions; CombatState creates their UnitStates.
	var blocked_tiles: Array[Vector2i] = [] ## Obstacles on the battle grid.
	var rng: Rng ## The game's Rng (shared, so the game sequence continues).
	var rules: RulesConfig


## What GameState needs after the battle.
class Result:
	extends RefCounted
	var outcome: StringName = &"" ## Ids.SIDE_HERO if the heroes won, Ids.SIDE_ENEMY if they lost.
	var hero_hp: Dictionary[int, int] = {} ## Hero unit id -> HP at the end.
	var defeated_enemies: Array[EnemyData] = [] ## For gold and loot.
	var rounds: int = 0


var arena: StringName = Ids.ARENA_OVERWORLD
var grid: Grid
var units: Dictionary[int, UnitState] = {} ## Every unit in the battle by unit id.
var initiative := Initiative.new()
var phase: Phase = Phase.SETUP
var round_number: int = 0
var active_unit_id: int = -1
var active_has_moved: bool = false
var event_log: Array[Dictionary] = [] ## Every event so far, in order.
var rng: Rng
var rules: RulesConfig


## Builds the grid and units from a Setup and places them (heroes on the left, enemies on the
## right [PLACEHOLDER]). Heroes keep their party unit ids; enemies get ids above every hero id.
func setup(config: Setup) -> void:
	# STUB M1-T1 -> M2-T2
	push_error("STUB M1-T1: CombatState.setup (done in M2-T2) got %s" % config)


## Leaves SETUP: starts round 1 and the first unit's turn.
func start() -> void:
	# STUB M1-T1 -> M2-T2
	push_error("STUB M1-T1: CombatState.start (done in M2-T2)")


## Validates and applies one action for the active unit. An illegal action returns a failed
## ActionResult and changes nothing. Ending a turn advances to the next unit, round or outcome.
func apply_action(action: CombatAction) -> ActionResult:
	# STUB M1-T1 -> M2-T2
	push_error("STUB M1-T1: CombatState.apply_action (done in M2-T2) got %s" % action)
	return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)


func get_active_unit() -> UnitState:
	# STUB M1-T1 -> M2-T2
	push_error("STUB M1-T1: CombatState.get_active_unit (done in M2-T2)")
	return null


## Units of one side, by ascending unit id. Includes downed units only if include_down.
func get_units_on_side(side: StringName, include_down: bool = false) -> Array[UnitState]:
	# STUB M1-T1 -> M2-T2
	push_error("STUB M1-T1: CombatState.get_units_on_side (done in M2-T2) got %s %s" % [side, include_down])
	return []


## The living unit on a tile, or null.
func get_unit_at(tile: Vector2i) -> UnitState:
	# STUB M1-T1 -> M2-T2
	push_error("STUB M1-T1: CombatState.get_unit_at (done in M2-T2) got %s" % tile)
	return null


## Tiles the unit could move to now, with their cost. Empty if it already moved this turn.
func get_reachable_tiles(unit_id: int) -> Dictionary[Vector2i, int]:
	# STUB M1-T1 -> M2-T2
	push_error("STUB M1-T1: CombatState.get_reachable_tiles (done in M2-T2) got %d" % unit_id)
	return {}


## Ids of enemy units the unit could attack from its current tile.
func get_attack_targets(unit_id: int) -> Array[int]:
	# STUB M1-T1 -> M2-T2
	push_error("STUB M1-T1: CombatState.get_attack_targets (done in M2-T2) got %d" % unit_id)
	return []


func is_over() -> bool:
	return phase == Phase.VICTORY or phase == Phase.DEFEAT


## Summary for GameState. Only valid once is_over().
func get_result() -> Result:
	# STUB M1-T1 -> M2-T2
	push_error("STUB M1-T1: CombatState.get_result (done in M2-T2)")
	return null
