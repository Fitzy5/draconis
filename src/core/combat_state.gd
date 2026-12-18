class_name CombatState
extends RefCounted
## The whole battle: units, grid, turn order, phase, and the event log. The single owner of
## battle state. Scenes and AI never change units directly: they send CombatAction objects to
## apply_action() and read state through the query methods. Every change is appended to `event_log`
## and emitted through `event_added`, so the view can animate it and a seed reproduces the log.
##
## Phases: SETUP -> ROUND_START -> UNIT_TURN (once per living unit, in Initiative order)
##         -> ROUND_END -> ROUND_START ... until VICTORY or DEFEAT.
## Entering a phase always produces its event, and `phase` is set before that event is emitted,
## so a listener reads the new phase: ROUND_START = round_started, UNIT_TURN = turn_started,
## ROUND_END = round_ended, VICTORY/DEFEAT = battle_ended. ROUND_START and ROUND_END pass at once
## (nothing waits for input there); UNIT_TURN waits for apply_action().
##
## A turn [PLACEHOLDER]: at most one MOVE (up to MOV tiles), then exactly one of ATTACK, ABILITY, DEFEND
## or WAIT, which ends the turn. A unit cannot move after its action, because the action ends the turn.
## Each living unit gets one turn per round; a unit that goes down before its turn loses it.
## The battle ends when one side has no living units (checked when a turn ends).
##
## Enemy turns: CombatState never calls the AI. Whoever drives the battle (combat scene, test)
## asks EnemyAI.choose_actions() when the active unit is an enemy and applies the result.
## Abilities (M3-T2): ABILITY uses one of the unit's abilities through CardEffects, which also checks
## the arena (an ability blocked here is rejected with ERR_ARENA_BLOCKED and changes nothing).
## Card and ability buffs last whole rounds: when a round ends, effects whose last round it was are removed
## (StatusEffects round rule).
##
## Cards (M3-T3): when the Setup has a card collection, setup() builds `deck` from its equipped cards
## (Deck.build, shuffled with the battle Rng). At every round start, right after round_started, the hand
## is discarded, a new hand of RulesConfig.hand_size is drawn and energy is set to energy_per_round
## (hand_drawn event). play_card() plays a card from hand during any hero's turn, as often as energy allows;
## it does not use the hero's move or action and does not end the turn. Without a collection the battle
## has no deck (deck == null) and play_card() is rejected.

signal event_added(event: Dictionary)

enum Phase { SETUP, ROUND_START, UNIT_TURN, ROUND_END, VICTORY, DEFEAT }

## Tile of a unit that is not on the grid (a hero who starts the battle down).
const OFF_GRID := Vector2i(-1, -1)

# Event types. Every event is {"type": <one of these>, ...fields listed next to it}.
const EVENT_BATTLE_STARTED := &"battle_started" # arena, unit_ids (Array[int], ascending)
const EVENT_ROUND_STARTED := &"round_started" # round, order (Array[int])
const EVENT_TURN_STARTED := &"turn_started" # unit_id
const EVENT_MOVED := &"moved" # unit_id, path (Array[Vector2i], start tile first)
const EVENT_ATTACKED := &"attacked" # unit_id, target_id, hit, crit, amount (rolled damage; 0 on a miss)
const EVENT_DAMAGED := &"damaged" # unit_id, amount (HP actually lost), hp
const EVENT_HEALED := &"healed" # unit_id, amount, hp
const EVENT_WENT_DOWN := &"went_down" # unit_id
const EVENT_DEFENDED := &"defended" # unit_id
const EVENT_WAITED := &"waited" # unit_id
const EVENT_ABILITY_USED := &"ability_used" # unit_id, ability_id, target_id (-1 when it needs no choice)
const EVENT_CARDS_DRAWN := &"cards_drawn" # count, instance_ids (Array[int], in the order drawn)
## Round start with a deck: round, discarded (Array[int], the old hand), instance_ids (Array[int], the new
## hand in draw order), energy (after the refill).
const EVENT_HAND_DRAWN := &"hand_drawn"
## unit_id (the hero whose turn it is), instance_id, card_id, cost, energy (left after paying),
## target_id (-1 when the card needs no choice). Comes before the card's effect events.
const EVENT_CARD_PLAYED := &"card_played"
## unit_id, kind, then turns (Defend: owner turns left) or, for card/ability effects, stat, add, until_round.
const EVENT_STATUS_ADDED := &"status_added"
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
	## The party's cards; the equipped ones form the battle deck. null = a battle without cards.
	var collection: CardCollection = null
	var cards: DataCatalog = null ## Card definitions (Content.cards). Required when collection is set.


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
var deck: Deck = null ## The heroes' combat deck, built by setup() from Setup.collection; null without one.

var _is_set_up: bool = false
var _pending: Array[Dictionary] = [] ## Events of the call in progress, returned in its ActionResult.


## Builds the grid and units from a Setup and places them. Heroes keep their party unit ids and are
## copied (the party is never changed); enemies get ids above every hero id, in Setup order.
## Placement [PLACEHOLDER]: heroes fill the left columns and enemies the right columns, each column
## from the middle row outward, skipping blocked tiles. A hero who is already down stays in the
## battle (for the result) but is not placed (grid_pos = OFF_GRID) and never acts.
## Returns false and changes nothing on bad input (a programmer error, reported with push_error):
## missing Rng or rules, unknown arena, no living hero, no enemy, a blocked tile outside the grid,
## duplicate hero ids, a collection without a card catalog, not enough free tiles, or a second call.
## With a collection, the deck is built last (its shuffle is the only Rng use in setup()).
func setup(config: Setup) -> bool:
	var problem := _check_setup(config)
	if not problem.is_empty():
		push_error("CombatState.setup: " + problem)
		return false
	var size := config.rules.get_combat_grid_size(config.arena)
	var new_grid := Grid.new(size.x, size.y)
	for tile: Vector2i in config.blocked_tiles:
		new_grid.set_blocked(tile, true)

	var new_units: Dictionary[int, UnitState] = {}
	var living_heroes: Array[UnitState] = []
	var highest_hero_id := 0
	for hero: UnitState in config.heroes:
		var copy := hero.copy_for_battle()
		copy.grid_pos = OFF_GRID
		new_units[copy.unit_id] = copy
		highest_hero_id = maxi(highest_hero_id, copy.unit_id)
		if not copy.is_down:
			living_heroes.append(copy)
	var enemy_units: Array[UnitState] = []
	for i in config.enemies.size():
		var enemy := UnitState.from_data(highest_hero_id + 1 + i, config.enemies[i], Ids.SIDE_ENEMY)
		new_units[enemy.unit_id] = enemy
		enemy_units.append(enemy)

	var used: Dictionary[Vector2i, bool] = {}
	var hero_tiles := _start_tiles(new_grid, living_heroes.size(), true, used)
	var enemy_tiles := _start_tiles(new_grid, enemy_units.size(), false, used)
	if hero_tiles.size() < living_heroes.size() or enemy_tiles.size() < enemy_units.size():
		push_error("CombatState.setup: a %d x %d grid with %d blocked tiles has no room for %d heroes and %d enemies"
			% [size.x, size.y, config.blocked_tiles.size(), living_heroes.size(), enemy_units.size()])
		return false
	for i in living_heroes.size():
		living_heroes[i].grid_pos = hero_tiles[i]
	for i in enemy_units.size():
		enemy_units[i].grid_pos = enemy_tiles[i]

	arena = config.arena
	grid = new_grid
	units = new_units
	rng = config.rng
	rules = config.rules
	phase = Phase.SETUP
	round_number = 0
	active_unit_id = -1
	active_has_moved = false
	deck = null
	if config.collection != null:
		deck = Deck.new()
		deck.build(config.collection, config.cards, rng)
	_is_set_up = true
	return true


## Leaves SETUP: emits battle_started, starts round 1 and the first unit's turn. Returns the events.
## Fails, changing nothing, if the battle was not set up (also a push_error) or already started.
func start() -> ActionResult:
	if not _is_set_up:
		push_error("CombatState.start: call setup() first")
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	if phase != Phase.SETUP:
		return ActionResult.failure(ActionResult.ERR_BATTLE_OVER if is_over() else ActionResult.ERR_INVALID_ACTION)
	_pending = []
	var ids: Array[int] = []
	ids.assign(units.keys())
	ids.sort()
	_emit({"type": EVENT_BATTLE_STARTED, "arena": arena, "unit_ids": ids})
	_start_round()
	return _finish_call()


## Validates and applies one action for the active unit. An illegal action returns a failed
## ActionResult and changes nothing (no event, no roll). Ending a turn advances to the next unit,
## round or outcome; all of it is in the returned events.
func apply_action(action: CombatAction) -> ActionResult:
	var error := _check_action(action)
	if error != ActionResult.ERR_NONE:
		return ActionResult.failure(error)
	_pending = []
	var unit := units[action.unit_id]
	match action.type:
		CombatAction.MOVE:
			_do_move(unit, action.tile)
		CombatAction.ATTACK:
			_do_attack(unit, units[action.target_id])
		CombatAction.DEFEND:
			unit.statuses.apply_defend(unit, rules)
			_emit({"type": EVENT_DEFENDED, "unit_id": unit.unit_id})
			_emit({"type": EVENT_STATUS_ADDED, "unit_id": unit.unit_id, "kind": StatusEffects.DEFEND,
				"turns": unit.statuses.get_turns_left(StatusEffects.DEFEND)})
		CombatAction.WAIT:
			_emit({"type": EVENT_WAITED, "unit_id": unit.unit_id})
		CombatAction.ABILITY:
			var ability := unit.data.get_ability(action.ability_id)
			var target_id := action.target_id if ability.needs_target_choice() else CardEffects.NO_TARGET
			_emit({"type": EVENT_ABILITY_USED, "unit_id": unit.unit_id, "ability_id": ability.id,
				"target_id": target_id})
			for event: Dictionary in CardEffects.use_ability(ability, self, unit.unit_id, target_id).events:
				_emit(event)
	if action.ends_turn():
		_end_turn()
	return _finish_call()


## Plays a card from the heroes' hand during the active hero's turn: pays its cost, moves it to the discard
## pile, then applies its effect (CardEffects). The hero's move and action are not used and the turn goes on.
## A card that downs the last enemy ends the battle at once (the hero's turn ends, then battle_ended).
## Rejected, changing nothing (no event, no roll), with the first that applies:
## ERR_BATTLE_OVER; ERR_INVALID_ACTION when the battle has no deck or it is not a hero's turn;
## ERR_NOT_IN_HAND; ERR_ARENA_BLOCKED; ERR_INVALID_TARGET; ERR_NOT_ENOUGH_ENERGY.
## target_id is ignored for cards that need no choice (pass CardEffects.NO_TARGET).
func play_card(instance_id: int, target_id: int = CardEffects.NO_TARGET) -> ActionResult:
	var error := _check_card(instance_id, target_id)
	if error != ActionResult.ERR_NONE:
		return ActionResult.failure(error)
	_pending = []
	var card := deck.get_card(instance_id)
	var spent := deck.spend(instance_id)
	var spend_event: Dictionary = spent.events[0]
	var chosen := target_id if card.needs_target_choice() else CardEffects.NO_TARGET
	_emit({"type": EVENT_CARD_PLAYED, "unit_id": active_unit_id, "instance_id": instance_id,
		"card_id": card.id, "cost": spend_event["cost"], "energy": spend_event["energy"], "target_id": chosen})
	var applied := CardEffects.apply(card, self, chosen)
	for event: Dictionary in applied.events:
		_emit(event)
	if get_units_on_side(Ids.SIDE_HERO).is_empty() or get_units_on_side(Ids.SIDE_ENEMY).is_empty():
		_end_turn()
	return _finish_call()


## Error an apply_action() call would get now (ERR_NONE when it would be accepted). Reads state only.
## The UI uses it to grey out abilities blocked in this arena or without a target.
func check_action(action: CombatAction) -> StringName:
	return _check_action(action)


## Error a play_card() call would get now (ERR_NONE when it would be played). Reads state only.
## The arena and target checks are CardEffects.can_play(); energy is checked last.
func check_card(instance_id: int, target_id: int = CardEffects.NO_TARGET) -> StringName:
	return _check_card(instance_id, target_id)


## Cards in hand that play_card() would accept now with some target, in hand order. The UI greys out the rest.
func get_playable_cards() -> Array[int]:
	var result: Array[int] = []
	if deck == null:
		return result
	for instance_id: int in deck.hand:
		var card := deck.get_card(instance_id)
		var targets: Array[int] = [CardEffects.NO_TARGET]
		if card != null and card.needs_target_choice():
			targets = CardEffects.valid_targets(card, self)
		for target_id: int in targets:
			if _check_card(instance_id, target_id) == ActionResult.ERR_NONE:
				result.append(instance_id)
				break
	return result


## The unit whose turn it is, or null outside UNIT_TURN.
func get_active_unit() -> UnitState:
	if phase != Phase.UNIT_TURN:
		return null
	return units.get(active_unit_id)


## Units of one side, by ascending unit id. Includes downed units only if include_down.
func get_units_on_side(side: StringName, include_down: bool = false) -> Array[UnitState]:
	var result: Array[UnitState] = []
	for unit: UnitState in _units_by_id():
		if unit.side == side and (include_down or not unit.is_down):
			result.append(unit)
	return result


## The living unit on a tile, or null.
func get_unit_at(tile: Vector2i) -> UnitState:
	for unit: UnitState in units.values():
		if not unit.is_down and unit.grid_pos == tile:
			return unit
	return null


## Tiles the unit could move to with its MOV, mapped to their cost. Allies can be passed but not
## ended on; enemies and walls block. Empty for an unknown or down unit, once the battle is over,
## and for the active unit once it has moved this turn. For a unit that is not active this is the
## range it would have on its turn (for previews); only the active unit can actually move.
func get_reachable_tiles(unit_id: int) -> Dictionary[Vector2i, int]:
	var unit: UnitState = units.get(unit_id)
	if unit == null or unit.is_down or is_over() or grid == null:
		return {}
	if unit_id == active_unit_id and active_has_moved:
		return {}
	var blockers := _occupied_tiles(unit)
	return Pathfinding.reachable_tiles(grid, unit.grid_pos, unit.get_stat(Ids.STAT_MOV),
		blockers["impassable"], blockers["no_stop"])


## Path a MOVE of this unit to `tile` would walk (start tile first, the same path the moved event will
## carry), or empty when get_reachable_tiles() does not list the tile. Reads state only (for previews).
func get_move_path(unit_id: int, tile: Vector2i) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if not get_reachable_tiles(unit_id).has(tile):
		return none
	var unit := units[unit_id]
	var blockers := _occupied_tiles(unit)
	return Pathfinding.find_path(grid, unit.grid_pos, tile, blockers["impassable"], blockers["no_stop"])


## Ids of living enemy units (of the other side) the unit could attack from its current tile,
## ascending. Range is the unit's RNG stat with modifiers, ignoring walls. Empty for an unknown or
## down unit and once the battle is over.
func get_attack_targets(unit_id: int) -> Array[int]:
	var result: Array[int] = []
	var unit: UnitState = units.get(unit_id)
	if unit == null or unit.is_down or is_over() or grid == null:
		return result
	var reach := unit.get_stat(Ids.STAT_ATTACK_RANGE)
	for other: UnitState in _units_by_id():
		if other.side != unit.side and not other.is_down \
				and grid.is_in_range(unit.grid_pos, other.grid_pos, reach):
			result.append(other.unit_id)
	return result


func is_over() -> bool:
	return phase == Phase.VICTORY or phase == Phase.DEFEAT


## Summary for GameState. Only valid once is_over(); before that it reports an error and returns null.
func get_result() -> Result:
	if not is_over():
		push_error("CombatState.get_result: the battle is not over")
		return null
	var result := Result.new()
	result.outcome = Ids.SIDE_HERO if phase == Phase.VICTORY else Ids.SIDE_ENEMY
	result.rounds = round_number
	for unit: UnitState in _units_by_id():
		if unit.side == Ids.SIDE_HERO:
			result.hero_hp[unit.unit_id] = unit.current_hp
		elif unit.is_down:
			result.defeated_enemies.append(unit.data as EnemyData)
	return result


# --- Flow -----------------------------------------------------------------------------------

func _start_round() -> void:
	round_number += 1
	phase = Phase.ROUND_START
	initiative.start_round(_units_by_id(), rng, rules)
	_emit({"type": EVENT_ROUND_STARTED, "round": round_number, "order": initiative.order.duplicate()})
	if deck != null:
		var discarded := deck.hand.duplicate()
		deck.start_round(rules, rng)
		_emit({"type": EVENT_HAND_DRAWN, "round": round_number, "discarded": discarded,
			"instance_ids": deck.hand.duplicate(), "energy": deck.energy})
	_next_turn()


## Hands the turn to the next unit in initiative order, or ends the round when nobody is left.
func _next_turn() -> void:
	var next_id := initiative.next_unit(units)
	if next_id < 0:
		phase = Phase.ROUND_END
		_emit({"type": EVENT_ROUND_ENDED, "round": round_number})
		# Card and ability effects whose last round this was end now (StatusEffects round rule).
		for unit: UnitState in _units_by_id():
			for kind: StringName in unit.statuses.on_round_end(unit, round_number):
				_emit({"type": EVENT_STATUS_REMOVED, "unit_id": unit.unit_id, "kind": kind})
		_start_round()
		return
	var unit := units[next_id]
	phase = Phase.UNIT_TURN
	active_unit_id = next_id
	active_has_moved = false
	_emit({"type": EVENT_TURN_STARTED, "unit_id": next_id})
	for kind: StringName in unit.statuses.on_owner_turn_start(unit):
		_emit({"type": EVENT_STATUS_REMOVED, "unit_id": next_id, "kind": kind})


func _end_turn() -> void:
	_emit({"type": EVENT_TURN_ENDED, "unit_id": active_unit_id})
	active_unit_id = -1
	active_has_moved = false
	var heroes_left := not get_units_on_side(Ids.SIDE_HERO).is_empty()
	var enemies_left := not get_units_on_side(Ids.SIDE_ENEMY).is_empty()
	if heroes_left and enemies_left:
		_next_turn()
		return
	phase = Phase.VICTORY if heroes_left else Phase.DEFEAT
	# Buffs and Defend never outlive the battle.
	for unit: UnitState in _units_by_id():
		for kind: StringName in unit.statuses.clear(unit):
			_emit({"type": EVENT_STATUS_REMOVED, "unit_id": unit.unit_id, "kind": kind})
	_emit({"type": EVENT_BATTLE_ENDED, "outcome": Ids.SIDE_HERO if heroes_left else Ids.SIDE_ENEMY})


# --- Actions --------------------------------------------------------------------------------

## ERR_NONE when the action is legal now, else the reason. Reads state only.
func _check_action(action: CombatAction) -> StringName:
	if action == null or not CombatAction.TYPES.has(action.type):
		return ActionResult.ERR_INVALID_ACTION
	if is_over():
		return ActionResult.ERR_BATTLE_OVER
	if phase != Phase.UNIT_TURN:
		return ActionResult.ERR_INVALID_ACTION
	var unit: UnitState = units.get(action.unit_id)
	if unit == null:
		return ActionResult.ERR_UNKNOWN_UNIT
	if unit.is_down:
		return ActionResult.ERR_UNIT_DOWN
	if action.unit_id != active_unit_id:
		return ActionResult.ERR_NOT_ACTIVE_UNIT
	match action.type:
		CombatAction.MOVE:
			if active_has_moved:
				return ActionResult.ERR_ALREADY_MOVED
			if not get_reachable_tiles(unit.unit_id).has(action.tile):
				return ActionResult.ERR_TILE_UNREACHABLE
		CombatAction.ATTACK:
			var target: UnitState = units.get(action.target_id)
			if target == null or target.is_down or target.side == unit.side:
				return ActionResult.ERR_INVALID_TARGET
			if not get_attack_targets(unit.unit_id).has(target.unit_id):
				return ActionResult.ERR_OUT_OF_RANGE
		CombatAction.ABILITY:
			var ability := unit.data.get_ability(action.ability_id)
			if ability == null:
				return ActionResult.ERR_INVALID_ACTION
			return CardEffects.can_use_ability(ability, self, unit.unit_id, action.target_id).error
	return ActionResult.ERR_NONE


## ERR_NONE when the card can be played now on this target, else the reason (see play_card). Reads state only.
func _check_card(instance_id: int, target_id: int) -> StringName:
	if is_over():
		return ActionResult.ERR_BATTLE_OVER
	if deck == null:
		return ActionResult.ERR_INVALID_ACTION
	var active := get_active_unit()
	if active == null or active.side != Ids.SIDE_HERO:
		return ActionResult.ERR_INVALID_ACTION
	if not deck.hand.has(instance_id):
		return ActionResult.ERR_NOT_IN_HAND
	var card := deck.get_card(instance_id)
	var check := CardEffects.can_play(card, self, target_id)
	if not check.ok:
		return check.error
	if not deck.can_afford(instance_id):
		return ActionResult.ERR_NOT_ENOUGH_ENERGY
	return ActionResult.ERR_NONE


func _do_move(unit: UnitState, destination: Vector2i) -> void:
	var blockers := _occupied_tiles(unit)
	var path := Pathfinding.find_path(grid, unit.grid_pos, destination, blockers["impassable"], blockers["no_stop"])
	unit.grid_pos = destination
	active_has_moved = true
	_emit({"type": EVENT_MOVED, "unit_id": unit.unit_id, "path": path})


func _do_attack(attacker: UnitState, target: UnitState) -> void:
	var distance := grid.distance(attacker.grid_pos, target.grid_pos)
	var roll := Damage.roll_attack(attacker, target, attacker.data.attack_power,
		attacker.data.attack_damage_type, distance, rng, rules)
	_emit({"type": EVENT_ATTACKED, "unit_id": attacker.unit_id, "target_id": target.unit_id,
		"hit": roll.hit, "crit": roll.crit, "amount": roll.amount})
	if not roll.hit:
		return
	var lost := target.take_damage(roll.amount)
	_emit({"type": EVENT_DAMAGED, "unit_id": target.unit_id, "amount": lost, "hp": target.current_hp})
	if target.is_down:
		_emit({"type": EVENT_WENT_DOWN, "unit_id": target.unit_id})


# --- Helpers --------------------------------------------------------------------------------

func _emit(event: Dictionary) -> void:
	event_log.append(event)
	_pending.append(event)
	event_added.emit(event)


func _finish_call() -> ActionResult:
	var events := _pending
	_pending = []
	return ActionResult.success(events)


## Every unit, by ascending unit id (a fixed order, so seeds reproduce).
func _units_by_id() -> Array[UnitState]:
	var ids: Array[int] = []
	ids.assign(units.keys())
	ids.sort()
	var result: Array[UnitState] = []
	for id in ids:
		result.append(units[id])
	return result


## Tiles of other living units as seen by `mover`: {"impassable": enemy tiles, "no_stop": ally tiles}.
func _occupied_tiles(mover: UnitState) -> Dictionary:
	var impassable: Dictionary[Vector2i, bool] = {}
	var no_stop: Dictionary[Vector2i, bool] = {}
	for other: UnitState in units.values():
		if other == mover or other.is_down:
			continue
		if other.side == mover.side:
			no_stop[other.grid_pos] = true
		else:
			impassable[other.grid_pos] = true
	return {"impassable": impassable, "no_stop": no_stop}


## Up to `count` free start tiles: columns from the left (heroes) or right (enemies), each column
## from the middle row outward, skipping blocked and already used tiles. Marks them used.
static func _start_tiles(on_grid: Grid, count: int, from_left: bool, used: Dictionary[Vector2i, bool]) -> Array[Vector2i]:
	var rows: Array[int] = []
	for y in on_grid.height:
		rows.append(y)
	var middle_twice := on_grid.height - 1
	rows.sort_custom(func(a: int, b: int) -> bool:
		var da := absi(2 * a - middle_twice)
		var db := absi(2 * b - middle_twice)
		return da < db if da != db else a < b)
	var tiles: Array[Vector2i] = []
	for i in on_grid.width:
		var x := i if from_left else on_grid.width - 1 - i
		for y: int in rows:
			if tiles.size() == count:
				return tiles
			var tile := Vector2i(x, y)
			if on_grid.is_blocked(tile) or used.has(tile):
				continue
			used[tile] = true
			tiles.append(tile)
	return tiles


## Empty when the Setup is usable, else the problem.
func _check_setup(config: Setup) -> String:
	if _is_set_up:
		return "already set up; use a new CombatState for each battle"
	if config == null:
		return "config is null"
	if config.rng == null:
		return "rng is missing"
	if config.rules == null:
		return "rules are missing"
	if not Ids.ARENAS.has(config.arena):
		return "unknown arena '%s'" % config.arena
	var size := config.rules.get_combat_grid_size(config.arena)
	if size.x < 1 or size.y < 1:
		return "the %s grid size %s is empty" % [config.arena, size]
	var seen: Dictionary[int, bool] = {}
	var any_living := false
	for hero: UnitState in config.heroes:
		if hero == null or hero.data == null:
			return "a hero is missing"
		if hero.side != Ids.SIDE_HERO:
			return "hero %d is on side '%s'" % [hero.unit_id, hero.side]
		if hero.unit_id < 1:
			return "hero unit ids must be at least 1 (got %d)" % hero.unit_id
		if seen.has(hero.unit_id):
			return "hero unit id %d appears twice" % hero.unit_id
		seen[hero.unit_id] = true
		any_living = any_living or not hero.is_down
	if not any_living:
		return "no living hero"
	if config.enemies.is_empty():
		return "no enemies"
	for enemy: EnemyData in config.enemies:
		if enemy == null or enemy.stats == null:
			return "an enemy definition is missing"
	if config.collection != null and config.cards == null:
		return "a card collection was given without the card catalog"
	for tile: Vector2i in config.blocked_tiles:
		if tile.x < 0 or tile.y < 0 or tile.x >= size.x or tile.y >= size.y:
			return "blocked tile %s is outside the %d x %d grid" % [tile, size.x, size.y]
	return ""
