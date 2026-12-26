class_name BattleState
extends RefCounted
## One battle (ROADMAP 4b): stacks, champions and the commander on a bigger grid, turns from the
## Timeline, the commander's cards on the commander's own turns. Every request is validated first and a
## failed request changes nothing; results are ActionResults with events; `event_log` keeps them all and
## `event_added` emits them as they happen.
##
## Setup: the commander always fights. The player deploys up to CommanderState.get_stack_places(arena)
## stacks and get_hero_places(arena) champions, and any allies (FactionAllies) on top of those, each on tiles inside the left `deploy_columns` columns. Units over max_dungeon_unit_size
## cannot fight in a dungeon, on either side. Unit ids: commander 1, then the placements in order, then the
## enemies in order. The deployment screen can ask check_setup() for the reason a layout is refused.
##
## Turn (4b.4.3): Timeline.next_unit -> StatusEffects.on_owner_turn_start -> the unit spends its actions, in any order:
## `actions_per_turn` of its kind (creatures 1, champions and commanders 2) [PLACEHOLDER].
## - MOVE, ABILITY, a card and a shot cost one action each. A melee attack is free (camilo, 2026-12-24).
## - Each of MOVE, ATTACK, ABILITY and (champion) a slotted card at most once a turn; the commander plays
##   `commander_cards_per_turn` cards (1).
## - DEFEND needs an action left and ends the turn. END_TURN ends it without a bonus.
## - WAIT needs an action left and puts the rest of the turn half an interval later on the timeline: what the unit
##   already did still counts then.
## - The turn ends by itself once no action is left and no melee attack can be made.
## The grid is made of hexes (Hex). An attack reaches as many tiles as the unit's range (StackState.get_reach); melee
## units have range 1, the tiles right around them.
## ABILITY (4b.4.7, M10-T5) spends one of the stack's uses for this battle and applies the ability through
## BattleCards with this stack's numbers, for either side. An area hits every stack it touches, the user too.
## Hand (4b.4.4): each commander turn starts with a new hand (CommanderState.get_hand_size() cards, more after a
## draw card) and ends with the hand discarded. Between its turns the hand is empty.
## Mana (4b.4.4) builds up: a battle starts with CommanderState.get_start_mana(), each commander turn adds
## RulesConfig.mana_per_turn up to get_max_mana(), and what is not spent stays.
## WAIT only puts the turn off: the commander keeps its hand, and its next turn goes on with it and no new mana, so
## a card played before waiting still counts.
## Cards: play_card() on the commander's turn, commander_cards_per_turn times, for one action each.
## What a card does is BattleCards' job.
## Cycle (M10-T4), only for champion cards: it ends when every living player creature stack and champion on the grid
## has had a turn since the last one ended. Checked whenever a turn ends, so a stack that falls stops holding the
## cycle up. A turn spent waiting counts. The commander's own turns do not count, except when it is the only player
## unit left. Safety cap: a turn that starts `cycle_cap_time` or more after the cycle began starts a new one.
## Champion cards (4b.4.13, M10-T9): setup() gives each deployed champion the cards slotted on it in the collection;
## they are never in the commander's deck. play_champion_card() costs an action and no mana, its MAG in place of
## SP, and a card that costs N comes back when the Nth cycle from now ends. They keep working after the commander
## has fallen.
## Commander down: no more commander cards this battle (cycles go on for the champions); the army fights on.
## Defeat = every player unit, the commander included, is down. Checked when a turn ends; a card that fells the
## last enemy or the commander ends the turn at once.
##
## Attack: Damage.resolve_stack_attack (shots, retaliation). A multi_strike unit's melee attack hits every
## adjacent enemy, the chosen one first, then by unit id; each may strike back, and the attack stops if the
## attacker falls. A stack that falls leaves the grid and the timeline at once.
##
## Trait split [PLACEHOLDER]: the first time such a stack loses HP to an attack, a retaliation, a card or an ability
## and survives, it becomes two stacks, each with `split_share` of the creatures it has left (_try_split; the trigger
## is only there). The new half gets the next free unit id, a free tile beside the old one and the same place on the
## timeline. Neither half splits again. A stack below `split_min_count`, or with no free tile around it, stays whole
## and may still split on a later hit. Splitting only lasts for the battle: get_whole_stack() puts the halves back
## together, never above the creatures the stack started with, and that is what the result counts.

##
## Special traits (4h, TraitData): every unit type has one, for both sides; an enemy commander has passives too (4k). TraitRules has the numbers.
## - Auras are modifiers on the units in reach. They are worked out again whenever a unit moves, falls, splits or
##   joins, without events: read StackState.auras.
## - At the start of its turn, after its effects ran out, a unit multiplies, regenerates or tends a friend.
##   Newborn creatures (StackState.born) only last for the battle: they count for no result, XP or gold.
## - After an attack and its retaliation, before any split: the attacker's hit_status, splash or drain, then the
##   target's thorns. A retaliation sets none of these off, but damage bonuses and armor count for it too.

signal event_added(event: Dictionary)

## Event types. Every event is {"type": <one of these>, ...the fields listed next to it}.
## An attack and its retaliation are resolved together, so a listener should show the numbers in the events:
## the stacks already hold the final values. A card gives card_played, then its effects (status_added, healed,
## damaged, next_hand_raised, timeline_changed). A champion's card gives the same card_played event with its own unit_id,
## cost 0 and the commander's mana as it was. An ability gives ability_used, then the same effect events.
const EVENT_BATTLE_STARTED := &"battle_started" # arena, unit_ids (Array[int], ascending)
const EVENT_TURN_STARTED := &"turn_started" # unit_id, time (the timeline's now)
const EVENT_MOVED := &"moved" # unit_id, path (Array[Vector2i] of anchors, start tile first)
const EVENT_ATTACKED := &"attacked" # unit_id, target_id, hit (always true), crit, amount (rolled damage), shot
const EVENT_DAMAGED := &"damaged" # unit_id, amount (HP really lost), hp (the stack's total HP left), absorbed (temporary HP lost, when any was)
const EVENT_TEMP_HP := &"temp_hp_gained" # unit_id, amount (gained), temp_hp (held now)
const EVENT_HEALED := &"healed" # unit_id, amount, hp, revived, count; newborn (true) when they are new creatures
const EVENT_WENT_DOWN := &"went_down" # unit_id
const EVENT_DEFENDED := &"defended" # unit_id
const EVENT_WAITED := &"waited" # unit_id
## unit_id, ability_id, target_id and target_tile (-1 / (-1, -1) when not chosen), amount (X for this stack), uses_left
const EVENT_ABILITY_USED := &"ability_used"
## instance_ids (the new hand in draw order), mana (with this turn's added). Just before the turn_started of a commander's
## turn that did not come from waiting.
const EVENT_HAND_DRAWN := &"hand_drawn"
## unit_id, instance_id, card_id, cost, mana (left after paying), target_id and target_tile (-1 / (-1, -1) when not
## chosen). Comes before the card's effect events.
const EVENT_CARD_PLAYED := &"card_played"
const EVENT_STATUS_ADDED := &"status_added" # unit_id, kind, turns; for card and ability effects also stat, add, mult
const EVENT_STATUS_REMOVED := &"status_removed" # unit_id, kind
const EVENT_TURN_ENDED := &"turn_ended" # unit_id
const EVENT_BATTLE_ENDED := &"battle_ended" # outcome (Ids.SIDE_HERO wins = victory)
const EVENT_CYCLE_ENDED := &"cycle_ended" # cycle (number of the cycle that ended)
const EVENT_HAND_DISCARDED := &"hand_discarded" # instance_ids (left in hand when the commander's turn ended)
const EVENT_NEXT_HAND_RAISED := &"next_hand_raised" # count (extra cards), next_hand (cards the next hand will have)
const EVENT_CREATURES_KILLED := &"creatures_killed" # unit_id, killed, count (left)
const EVENT_RETALIATED := &"retaliated" # unit_id (who struck back), target_id, crit, amount
const EVENT_TIMELINE_CHANGED := &"timeline_changed" # unit_ids (whose INI or next_at changed)
## unit_id (the stack that split), new_unit_id, anchor (tile of the new half), count and new_count (creatures in each).
## Comes after the damage events of the hit, and after the retaliation if there was one. The new half has the same
## statuses, without status_added events.
const EVENT_STACK_SPLIT := &"stack_split"
## unit_id, trait_id (TraitData.id). Just before the events of what a special trait does: healed (for newborn creatures
## too), status_added, damaged, ... Bonuses to a hit, armor and auras send none.
const EVENT_TRAIT_USED := &"trait_used"

## Setup.commander_anchor value that lets setup() pick the commander's place.
const AUTO_ANCHOR := Vector2i(-1, -1)
## The commander's unit id in every battle.
const COMMANDER_UNIT_ID := 1
## In the reason check_setup() gives for too many of one kind.
const TOO_MANY_STACKS := "stacks deployed"
const TOO_MANY_HEROES := "heroes deployed"
## What a champion's card counts as in a turn, next to CombatAction.MOVE, ATTACK and ABILITY.
const CARD_USE := &"card"
const SIDE_BY_SIDE_SOURCE := &"skill_side_by_side" ## Modifier of a unit next to a friend, with that skill.
const ELEMENT_ECHO_SOURCE := &"skill_kindled_steel" ## Modifier of a unit that carries the element of the card just played.
const HEAVY_HANDS_KIND := &"skill_heavy_hands" ## Status a blunt attack leaves, with that skill.


## Where one deployed army unit starts.
class Placement:
	extends RefCounted
	var source: StackState ## A stack or champion from Army, or an ally (BattleState copies it).
	var anchor := Vector2i.ZERO ## Of its footprint (Grid.footprint_tiles), inside the deployment zone.


## Everything needed to start a battle. Built by GameState.begin_battle() (M10-T3) or a test.
class Setup:
	extends RefCounted
	var arena: StringName = Ids.ARENA_OVERWORLD ## Grid size, deployment slots, which cards are allowed.
	var commander: CommanderState ## Always fights (make_battle_stack), on top of the deployment slots.
	## The commander's anchor inside the deployment zone. AUTO_ANCHOR = the free place closest to the
	## left edge, then to the middle row, that the placements leave.
	var commander_anchor := AUTO_ANCHOR
	var placements: Array[Placement] = [] ## Deployed stacks and champions, each kind within its own places.
	var enemies: Array[StackState] = [] ## Enemy stacks (copied); placed on the right by BattleState.
	var killed_before: Array[StackState] = [] ## Enemies that strikes killed before the battle; the result counts them.
	var blocked_tiles: Array[Vector2i] = []
	var rng: Rng ## The game's Rng (shared).
	var rules: RulesConfig
	var collection: CardCollection = null ## Source of the commander's deck and the champions' cards; null = none.
	var cards: DataCatalog = null ## Card definitions; required when collection is set.


## What GameState needs afterwards.
class Result:
	extends RefCounted
	var outcome: StringName = &"" ## Ids.SIDE_HERO = victory.
	var counts_left: Dictionary[StringName, int] = {} ## Army stack type id -> creatures left. Allies are not in it.
	var champion_hp: Dictionary[StringName, int] = {} ## Deployed champion type id -> HP at the end (0 = fell).
	var champions_down: Array[StringName] = [] ## Champion type ids that fell (back with 1 HP afterwards).
	var commander_hp: int = 0 ## HP at the end (GameState sets at least 1 after a victory).
	var killed_enemy_power: float = 0.0 ## Power of every enemy creature killed, for XP (HeroProgression.xp_for_victory).
	var defeated_enemies: Array[StackState] = [] ## Enemy stacks that fell (start_count = their size), for gold and loot.


var arena: StringName = Ids.ARENA_OVERWORLD
var grid: Grid
var stacks: Dictionary[int, StackState] = {} ## Every unit in the battle by unit id (copies).
var killed_before: Array[StackState] = [] ## Setup.killed_before: they never enter the battle.
var timeline := Timeline.new()
var commander: CommanderState ## The player's hero, read only here (SP, KN, level). Its battle HP is in `stacks`.
var commander_unit_id: int = -1
var active_unit_id: int = -1
## What the active unit did this turn: MOVE, ATTACK, ABILITY (CombatAction) or CARD_USE -> the actions it cost.
var active_uses: Dictionary[StringName, int] = {}
var active_has_moved: bool: ## Read only.
	get:
		return active_uses.has(CombatAction.MOVE)
var is_battle_over: bool = false
var outcome: StringName = &"" ## Ids.SIDE_HERO (victory) or Ids.SIDE_ENEMY (defeat) once the battle is over.
var cycle: int = 1 ## Current champion card cycle, from 1.
var cycle_started_at: float = 0.0 ## Timeline time the current cycle began.
var event_log: Array[Dictionary] = []
var deck: Deck = null ## Commander's deck; null in a battle without cards.
var rng: Rng
var rules: RulesConfig


var _is_set_up: bool = false
var _is_started: bool = false
var _walked: int = 0 ## Tiles the active unit moved this turn.
var _cards_played: int = 0 ## Commander cards played in its current (or put off) turn.
var _put_off: Dictionary[int, Dictionary] = {} ## Unit id -> its active_uses when it waited.
var _commander_waited: bool = false ## The commander put its turn off: the next one keeps hand, mana and cards played.
var _had_turn: Dictionary[int, bool] = {} ## Units whose turn ended in this cycle.
var _champion_cards: Dictionary[int, Dictionary] = {} ## Champion unit id -> {instance id: CardData}, its slots.
var _champion_cards_played: Dictionary[int, int] = {} ## Instance id -> cycles that must end before it is back.
var _pending: Array[Dictionary] = [] ## Events of the call in progress, returned in its ActionResult.


## Where everything goes, worked out from a Setup before anything is built.
class Plan:
	extends RefCounted
	var problem: String = "" ## Why the Setup is refused. Empty = usable.
	var grid: Grid
	var commander_anchor := AUTO_ANCHOR
	var enemy_anchors: Array[Vector2i] = [] ## Same order as Setup.enemies.


## Why setup() would refuse this Setup, in words (empty = it is fine). Changes nothing and reports no error,
## so the deployment screen can call it after every drop.
static func check_setup(config: Setup) -> String:
	return _make_plan(config).problem


## Checks the setup and builds the battle. Refuses (false, push_error, nothing changed) too many placements,
## anchors outside the deployment zone (left `deploy_columns` columns), blocked tiles, overlaps, a unit too
## big for a dungeon, the same unit twice, dead units, a commander at 0 HP, no enemies, no room, or a second call.
## Army stacks, champions and enemies are copied; the deployed ones get their raised stats (BaseStats). Enemies fill the grid from the right edge, each as close to
## the right and then to the middle row as it fits, biggest first, never inside the player's zone [PLACEHOLDER].
## With a collection, the deck is built last (its shuffle is the only Rng use in setup()).
func setup(config: Setup) -> bool:
	if _is_set_up:
		push_error("BattleState.setup: already set up; use a new BattleState for each battle")
		return false
	var plan := _make_plan(config)
	if not plan.problem.is_empty():
		push_error("BattleState.setup: " + plan.problem)
		return false

	arena = config.arena
	grid = plan.grid
	rng = config.rng
	rules = config.rules
	commander = config.commander
	killed_before = config.killed_before
	commander_unit_id = COMMANDER_UNIT_ID
	_add_stack(commander.make_battle_stack(commander_unit_id, rules), commander_unit_id, plan.commander_anchor)
	for placement: Placement in config.placements:
		var unit := BaseStats.make_unit(placement.source, commander, rules)
		commander.skills.apply_to_troop(unit)
		_add_stack(unit, stacks.size() + 1, placement.anchor)
	for i in config.enemies.size():
		_add_stack(config.enemies[i].copy_for_battle(), stacks.size() + 1, plan.enemy_anchors[i])
	_refresh_auras()
	if config.collection != null:
		deck = Deck.new()
		deck.build(config.collection, config.cards, rng, commander.skills, rules)
		deck.mana = commander.get_start_mana(rules)
		_take_champion_cards(config.collection, config.cards)
	_is_set_up = true
	return true


## battle_started, puts every unit on the timeline (one Rng roll each, in unit id order), starts the first turn. Fails, changing nothing, if the battle was not set up (also a push_error), already started or over.
func start() -> ActionResult:
	if not _is_set_up:
		push_error("BattleState.start: call setup() first")
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	if is_battle_over:
		return ActionResult.failure(ActionResult.ERR_BATTLE_OVER)
	if _is_started:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	_is_started = true
	_pending = []
	_refresh_auras()
	var ids := _unit_ids()
	_emit({"type": EVENT_BATTLE_STARTED, "arena": arena, "unit_ids": ids})
	for id in ids:
		timeline.add_unit(id, stacks[id].side, stacks[id].get_stat(Ids.STAT_INI), rng, rules)
		timeline.hurry(id, stacks[id].get_perk(SkillData.PERK_EARLY_START) / 100.0)
	_next_turn()
	return _finish_call()


## MOVE (anchor tile), ATTACK, ABILITY (target unit, or the centre tile of an area), DEFEND, WAIT or END_TURN for the
## active unit. An illegal action returns a failed ActionResult and changes nothing (no event, no roll). When the turn
## ends with it (see the top of this file), the next unit's turn start is in the returned events.
func apply_action(action: CombatAction) -> ActionResult:
	var error := check_action(action)
	if error != ActionResult.ERR_NONE:
		return ActionResult.failure(error)
	_pending = []
	var stack := stacks[action.unit_id]
	var cost := get_action_cost(stack, action.type)
	match action.type:
		CombatAction.ABILITY:
			_do_ability(stack, stack.type.get_ability(action.ability_id), action.target_id, action.tile)
		CombatAction.MOVE:
			var path := get_move_path(stack.unit_id, action.tile)
			stack.anchor = action.tile
			_walked = path.size() - 1
			_refresh_auras()
			_emit({"type": EVENT_MOVED, "unit_id": stack.unit_id, "path": path})
		CombatAction.ATTACK:
			_do_attack(stack, stacks[action.target_id])
		CombatAction.DEFEND:
			stack.statuses.apply_defend(stack, rules)
			_emit({"type": EVENT_DEFENDED, "unit_id": stack.unit_id})
			_emit({"type": EVENT_STATUS_ADDED, "unit_id": stack.unit_id, "kind": StatusEffects.DEFEND,
				"turns": stack.statuses.get_turns_left(StatusEffects.DEFEND)})
			_cleanse(stack, stack.get_perk(SkillData.PERK_DEFEND_CLEANSES))
		CombatAction.WAIT:
			_emit({"type": EVENT_WAITED, "unit_id": stack.unit_id})
	if action.ends_turn():
		_end_turn(action.type == CombatAction.WAIT)
	else:
		_finish_use(action.type, cost)
	return _finish_call()


## Error an apply_action() call would get now (ERR_NONE when it would be accepted). Reads state only.
## An ability gets BattleCards.check_ability()'s errors.
func check_action(action: CombatAction) -> StringName:
	if action == null or not CombatAction.TYPES.has(action.type):
		return ActionResult.ERR_INVALID_ACTION
	var locked := check_unit_turn(action.unit_id)
	if locked != ActionResult.ERR_NONE:
		return locked
	var stack := stacks[action.unit_id]
	var spent := check_use_left(action.type)
	if spent != ActionResult.ERR_NONE:
		return spent
	match action.type:
		CombatAction.MOVE:
			if not get_reachable_anchors(stack.unit_id).has(action.tile):
				return ActionResult.ERR_TILE_UNREACHABLE
		CombatAction.ATTACK:
			var target: StackState = stacks.get(action.target_id)
			if target == null or target.is_dead() or target.side == stack.side:
				return ActionResult.ERR_INVALID_TARGET
			if not Damage.can_attack_at(stack, get_distance(stack, target)):
				return ActionResult.ERR_OUT_OF_RANGE
		CombatAction.ABILITY:
			return BattleCards.check_ability(self, stack.unit_id, action.ability_id, action.target_id, action.tile)
	return ActionResult.ERR_NONE


## Actions a unit gets on each of its turns.
func get_actions_per_turn(stack: StackState) -> int:
	return rules.actions_per_turn.get(stack.type.kind, 1)


## Actions the active unit has left; 0 when nobody is active.
func get_actions_left() -> int:
	var stack := get_active_stack()
	if stack == null:
		return 0
	var left := get_actions_per_turn(stack)
	for kind: StringName in active_uses:
		left -= active_uses[kind]
	return maxi(left, 0)


## Actions this costs the unit now: nothing for END_TURN and for an attack that is not a shot, else 1.
func get_action_cost(stack: StackState, kind: StringName) -> int:
	if kind == CombatAction.END_TURN or (kind == CombatAction.ATTACK and not stack.can_shoot()):
		return 0
	return 1


## Why the active unit cannot do this kind of thing any more this turn (a CombatAction type or CARD_USE; ERR_NONE = it
## can), the first that applies: ERR_NOT_ACTIVE_UNIT (nobody is active); ERR_ALREADY_MOVED or ERR_ALREADY_ACTED (once a turn each); ERR_NO_ACTIONS.
func check_use_left(kind: StringName) -> StringName:
	if get_active_stack() == null:
		return ActionResult.ERR_NOT_ACTIVE_UNIT
	if active_uses.has(kind):
		return ActionResult.ERR_ALREADY_MOVED if kind == CombatAction.MOVE else ActionResult.ERR_ALREADY_ACTED
	if get_action_cost(get_active_stack(), kind) > get_actions_left():
		return ActionResult.ERR_NO_ACTIONS
	return ActionResult.ERR_NONE


## True when the active unit can still make its free melee attack on somebody in reach.
func has_free_attack() -> bool:
	var stack := get_active_stack()
	return stack != null and not stack.can_shoot() and not get_attack_targets(stack.unit_id).is_empty()


## Why this unit cannot do anything now (ERR_NONE = it is its turn), the first that applies: ERR_BATTLE_OVER;
## ERR_INVALID_ACTION (not started); ERR_UNKNOWN_UNIT; ERR_UNIT_DOWN; ERR_NOT_ACTIVE_UNIT.
func check_unit_turn(unit_id: int) -> StringName:
	if is_battle_over:
		return ActionResult.ERR_BATTLE_OVER
	if not _is_started:
		return ActionResult.ERR_INVALID_ACTION
	var stack: StackState = stacks.get(unit_id)
	if stack == null:
		return ActionResult.ERR_UNKNOWN_UNIT
	if stack.is_dead():
		return ActionResult.ERR_UNIT_DOWN
	return ActionResult.ERR_NONE if unit_id == active_unit_id else ActionResult.ERR_NOT_ACTIVE_UNIT


## Why no commander card at all can be played now (ERR_NONE = the commander may play cards), the first that
## applies: ERR_BATTLE_OVER; ERR_COMMANDER_DOWN (cards stay locked for the rest of the battle);
## ERR_INVALID_ACTION (no deck, or not started); ERR_NOT_ACTIVE_UNIT (not the commander's own turn);
## ERR_CARD_LIMIT (it played commander_cards_per_turn cards this turn); ERR_NO_ACTIONS.
func check_card_turn() -> StringName:
	if is_battle_over:
		return ActionResult.ERR_BATTLE_OVER
	if is_commander_down():
		return ActionResult.ERR_COMMANDER_DOWN
	if deck == null or not _is_started:
		return ActionResult.ERR_INVALID_ACTION
	if active_unit_id != commander_unit_id:
		return ActionResult.ERR_NOT_ACTIVE_UNIT
	if get_cards_left() < 1:
		return ActionResult.ERR_CARD_LIMIT
	return ActionResult.ERR_NONE if get_actions_left() > 0 else ActionResult.ERR_NO_ACTIONS


## Cards the commander may still play in its turn, or in the turn it put off by waiting. Between turns this is
## about the last one; the next hand brings all of them back.
func get_cards_left() -> int:
	return maxi(rules.commander_cards_per_turn - _cards_played, 0)


## True while the commander's turn is put off by WAIT: it still holds its hand.
func is_commander_waiting() -> bool:
	return _commander_waited


## Cards the commander's next hand will have: its hand size plus what draw cards added, at most the whole deck.
## 0 without a deck.
func get_next_hand_size() -> int:
	return 0 if deck == null else mini(commander.get_hand_size(rules) + deck.next_hand_bonus, deck.size())


## Plays a card from the commander's hand on the commander's turn, as one of its actions: pays its cost, moves it to the discard pile,
## then applies its effect with the commander's SP. `target_id` is for cards aimed at one unit, `target_tile`
## (the centre of the area) for area cards; both are ignored by cards that do not need them.
## Rejected with check_card()'s error, changing nothing.
func play_card(instance_id: int, target_id: int = BattleCards.NO_TARGET,
		target_tile: Vector2i = BattleCards.NO_TILE) -> ActionResult:
	var error := check_card(instance_id, target_id, target_tile)
	if error != ActionResult.ERR_NONE:
		return ActionResult.failure(error)
	_pending = []
	var card := deck.get_card(instance_id)
	var spent: Dictionary = deck.spend(instance_id).events[0]
	_cards_played += 1
	_do_card(card, instance_id, spent["cost"], commander.get_spell_power(), target_id, target_tile)
	_echo_element(card)
	_finish_use(CARD_USE, active_uses.get(CARD_USE, 0) + 1)
	return _finish_call()


## Error a play_card() call would get now (ERR_NONE when it would be played), the first that applies:
## check_card_turn()'s; ERR_NOT_IN_HAND; ERR_INVALID_ACTION (no such card);
## ERR_ARENA_BLOCKED; ERR_INVALID_TARGET; ERR_NOT_ENOUGH_MANA. Reads state only.
func check_card(instance_id: int, target_id: int = BattleCards.NO_TARGET,
		target_tile: Vector2i = BattleCards.NO_TILE) -> StringName:
	return BattleCards.check_card(self, instance_id, target_id, target_tile)


## Tiles the active unit has moved this turn.
func get_tiles_walked() -> int:
	return _walked


## The active champion plays a card from its slots as one of its actions, one a turn: no mana, its MAG as the
## power. The card is back after as many cycles as it costs, at least 1 (get_champion_card_wait). Targets as in
## play_card(). Rejected with
## check_champion_card()'s error, changing nothing.
func play_champion_card(unit_id: int, instance_id: int, target_id: int = BattleCards.NO_TARGET,
		target_tile: Vector2i = BattleCards.NO_TILE) -> ActionResult:
	var error := check_champion_card(unit_id, instance_id, target_id, target_tile)
	if error != ActionResult.ERR_NONE:
		return ActionResult.failure(error)
	_pending = []
	var card := get_champion_card(instance_id)
	_champion_cards_played[instance_id] = maxi(card.cost, 1)
	_do_card(card, instance_id, 0, stacks[unit_id].type.mag, target_id, target_tile)
	_finish_use(CARD_USE, 1)
	return _finish_call()


## Error a play_champion_card() call would get now (BattleCards.check_champion_card's). Reads state only.
func check_champion_card(unit_id: int, instance_id: int, target_id: int = BattleCards.NO_TARGET,
		target_tile: Vector2i = BattleCards.NO_TILE) -> StringName:
	return BattleCards.check_champion_card(self, unit_id, instance_id, target_id, target_tile)


## Instance ids of the cards in this unit's slots, ascending, played ones included. Empty for any other unit.
func get_champion_cards(unit_id: int) -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_champion_cards.get(unit_id, {}).keys())
	return ids


## Definition of a card in a deployed champion's slots, or null.
func get_champion_card(instance_id: int) -> CardData:
	for unit_id: int in _champion_cards:
		if _champion_cards[unit_id].has(instance_id):
			return _champion_cards[unit_id][instance_id]
	return null


## True when a champion played this card and it is not back yet.
func is_champion_card_played(instance_id: int) -> bool:
	return _champion_cards_played.has(instance_id)


## Cycles that must end, the current one included, before a champion can play this card again. 0 = now.
func get_champion_card_wait(instance_id: int) -> int:
	return _champion_cards_played.get(instance_id, 0)


## Living player units that still need a turn before the champion card cycle ends, ascending: creature stacks and
## champions, or the commander when it is the only one left.
func get_cycle_waiting() -> Array[int]:
	var counted: Array[int] = []
	for stack: StackState in get_stacks_on_side(Ids.SIDE_HERO):
		if stack.unit_id != commander_unit_id:
			counted.append(stack.unit_id)
	if counted.is_empty() and not is_commander_down():
		counted.append(commander_unit_id)
	return counted.filter(func(id: int) -> bool: return not _had_turn.has(id))


## The unit whose turn it is, or null before the start and once the battle is over.
func get_active_stack() -> StackState:
	return stacks.get(active_unit_id)


## Units of one side, by ascending unit id. Includes dead ones only if include_dead.
func get_stacks_on_side(side: StringName, include_dead: bool = false) -> Array[StackState]:
	var result: Array[StackState] = []
	for id in _unit_ids():
		var stack := stacks[id]
		if stack.side == side and (include_dead or not stack.is_dead()):
			result.append(stack)
	return result


## The living unit whose footprint covers `tile`, or null.
func get_stack_at(tile: Vector2i) -> StackState:
	for stack: StackState in stacks.values():
		if not stack.is_dead() and grid.footprint_tiles(stack.anchor, stack.type.size).has(tile):
			return stack
	return null


## Steps between two units' footprints: 1 = adjacent.
func get_distance(a: StackState, b: StackState) -> int:
	return grid.footprint_distance(a.anchor, a.type.size, b.anchor, b.type.size)


## True when a living enemy of this unit is adjacent to it (a shooter then deals half damage).
func has_adjacent_enemy(stack: StackState) -> bool:
	for other: StackState in stacks.values():
		if other.side != stack.side and not other.is_dead() and get_distance(stack, other) == 1:
			return true
	return false


## Anchors the unit can move to with its Speed -> cost. Allies can be passed but not ended on; enemies and walls
## block, except for flyers. Empty for an unknown or dead unit, once the battle is over, and for the active unit
## once it moved or has no action left. For a unit that is not active this is the range it would have on its turn (for previews).
func get_reachable_anchors(unit_id: int) -> Dictionary[Vector2i, int]:
	var stack: StackState = stacks.get(unit_id)
	if stack == null or stack.is_dead() or is_battle_over \
			or (unit_id == active_unit_id and check_use_left(CombatAction.MOVE) != ActionResult.ERR_NONE):
		return {}
	return Pathfinding.reachable_anchors(grid, stack.anchor, stack.type.size, stack.get_stat(Ids.STAT_MOV),
		stack.type.has_trait(Ids.TRAIT_FLYING), _tiles_of_others(stack, false), _tiles_of_others(stack, true))


## Path of anchors a MOVE of this unit to `anchor` would take (start first, the same path the moved event will
## carry), or empty when get_reachable_anchors() does not list it. Reads state only (for previews).
func get_move_path(unit_id: int, anchor: Vector2i) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if not get_reachable_anchors(unit_id).has(anchor):
		return none
	var stack := stacks[unit_id]
	return Pathfinding.find_path_sized(grid, stack.anchor, anchor, stack.type.size,
		stack.type.has_trait(Ids.TRAIT_FLYING), _tiles_of_others(stack, false), _tiles_of_others(stack, true))


## Living enemies this unit can attack from where it stands, ascending: those within its range.
## Empty for an unknown or dead unit, once the battle is over, and for the
## active unit once it attacked or has no action left for a shot.
func get_attack_targets(unit_id: int) -> Array[int]:
	var result: Array[int] = []
	var stack: StackState = stacks.get(unit_id)
	if stack == null or stack.is_dead() or is_battle_over \
			or (unit_id == active_unit_id and check_use_left(CombatAction.ATTACK) != ActionResult.ERR_NONE):
		return result
	for id in _unit_ids():
		var other := stacks[id]
		if other.side != stack.side and not other.is_dead() \
				and Damage.can_attack_at(stack, get_distance(stack, other)):
			result.append(id)
	return result


## The next `count` turns as unit ids, for the timeline bar (the turn in progress first). Changes nothing.
## Empty before the start and once the battle is over.
func preview_turns(count: int) -> Array[int]:
	var none: Array[int] = []
	return none if is_battle_over or not _is_started else timeline.preview_turns(count, rules)


## A stack as the army sees it: one that split has the creatures of both halves, at most the start_count from before
## the split (a copy: changing it changes nothing in the battle). One that multiplied is a copy without the newborn, who
## are the first to be missing. Any other stack, and a half that split off, is
## returned as it is; skip units with a `split_from` when listing armies. Null for an unknown unit.
func get_whole_stack(unit_id: int) -> StackState:
	var stack: StackState = stacks.get(unit_id)
	if stack == null or stack.split_from != -1 or (not stack.has_split and stack.born == 0):
		return stack
	var whole := stack.copy_for_battle()
	if not stack.has_split:
		whole.start_count = stack.start_count - stack.born
		whole.count = mini(stack.count, whole.start_count)
		return whole
	whole.start_count = stack.whole_start_count
	for half: StackState in stacks.values():
		if half.split_from == unit_id:
			whole.count = mini(stack.count + half.count, whole.start_count)
			if stack.is_dead():
				whole.top_hp = half.top_hp
	return whole


## True once the commander has fallen (and in a battle that was not set up: there is no commander).
func is_commander_down() -> bool:
	var stack: StackState = stacks.get(commander_unit_id)
	return stack == null or stack.is_dead()


## Summary for GameState.apply_battle_result(). Only once the battle is over; before that it reports an error
## and returns null.
func get_result() -> Result:
	if not is_battle_over:
		push_error("BattleState.get_result: the battle is not over")
		return null
	var result := Result.new()
	result.outcome = outcome
	FirstStrike.count_kills(result, killed_before, rules)
	for id in _unit_ids():
		if stacks[id].split_from != -1:
			continue # counted with the stack it split from
		var stack := get_whole_stack(id)
		if stack.side == Ids.SIDE_ENEMY:
			result.killed_enemy_power += PowerRating.creature_power(stack.type, rules) * (stack.start_count - stack.count)
			if stack.is_dead():
				result.defeated_enemies.append(stack)
		elif id == commander_unit_id:
			result.commander_hp = stack.get_total_hp()
		elif stack.type.kind == Ids.UNIT_KIND_CHAMPION:
			result.champion_hp[stack.type.id] = stack.get_total_hp()
			if stack.is_dead():
				result.champions_down.append(stack.type.id)
		elif stack.faction == &"": # allies go home, whatever is left of them
			result.counts_left[stack.type.id] = stack.count
	return result


# --- Flow -----------------------------------------------------------------------------------

func _next_turn() -> void:
	active_unit_id = timeline.next_unit()
	active_uses.clear()
	var goes_on := _put_off.has(active_unit_id) # after waiting
	active_uses.merge(_put_off.get(active_unit_id, {}))
	_walked = 0
	_put_off.erase(active_unit_id)
	if timeline.now - cycle_started_at >= rules.cycle_cap_time - Timeline.TIE_EPSILON:
		_end_cycle()
	if active_unit_id == commander_unit_id:
		if not _commander_waited:
			_deal_hand()
			_end_element_echo()
		_commander_waited = false
	var stack := stacks[active_unit_id]
	stack.clear_retaliation()
	_emit({"type": EVENT_TURN_STARTED, "unit_id": active_unit_id, "time": timeline.now})
	for kind: StringName in stack.statuses.on_owner_turn_start(stack):
		_emit({"type": EVENT_STATUS_REMOVED, "unit_id": active_unit_id, "kind": kind})
	if sync_initiative(stack):
		_emit({"type": EVENT_TIMELINE_CHANGED, "unit_ids": [stack.unit_id] as Array[int]})
	if not goes_on:
		stack.turns_taken += 1
		_start_turn_trait(stack)


## Notes what the active unit just did. Its turn ends when it fell, a side has nobody left, or it can do nothing more.
func _finish_use(kind: StringName, cost: int) -> void:
	active_uses[kind] = cost
	if get_active_stack().is_dead() or get_stacks_on_side(Ids.SIDE_HERO).is_empty() \
			or get_stacks_on_side(Ids.SIDE_ENEMY).is_empty() or (get_actions_left() == 0 and not has_free_attack()):
		_end_turn(false)


## Ends the active unit's turn, then starts the next one or ends the battle when a side has nobody left.
func _end_turn(waited: bool) -> void:
	var unit_id := active_unit_id
	active_unit_id = -1
	if waited:
		_put_off[unit_id] = active_uses.duplicate()
	active_uses.clear()
	_emit({"type": EVENT_TURN_ENDED, "unit_id": unit_id})
	var player_left := not get_stacks_on_side(Ids.SIDE_HERO).is_empty()
	var enemies_left := not get_stacks_on_side(Ids.SIDE_ENEMY).is_empty()
	if player_left and enemies_left:
		if timeline.has_unit(unit_id): # a unit that fell on its own turn already left the timeline
			if waited:
				timeline.wait(unit_id, rules)
			else:
				timeline.end_turn(unit_id, rules)
		if unit_id == commander_unit_id and not is_commander_down():
			_commander_waited = waited
			if not waited:
				_discard_hand()
		_had_turn[unit_id] = true
		if get_cycle_waiting().is_empty():
			_end_cycle()
		_next_turn()
		return
	is_battle_over = true
	outcome = Ids.SIDE_HERO if player_left else Ids.SIDE_ENEMY
	# Buffs and Defend never outlive the battle.
	for id in _unit_ids():
		for kind: StringName in stacks[id].statuses.clear(stacks[id]):
			_emit({"type": EVENT_STATUS_REMOVED, "unit_id": id, "kind": kind})
	_emit({"type": EVENT_BATTLE_ENDED, "outcome": outcome})


## Ends the cycle and starts the next one: every champion card still away is one cycle closer to being back.
func _end_cycle() -> void:
	_emit({"type": EVENT_CYCLE_ENDED, "cycle": cycle})
	cycle += 1
	cycle_started_at = timeline.now
	_had_turn.clear()
	for instance_id: int in _champion_cards_played.keys():
		_champion_cards_played[instance_id] -= 1
		if _champion_cards_played[instance_id] < 1:
			_champion_cards_played.erase(instance_id)


## The hand, mana and card plays of a new commander turn. Nothing without a deck.
func _deal_hand() -> void:
	_cards_played = 0
	if deck == null:
		return
	deck.deal_hand(commander.get_hand_size(rules), rng)
	deck.gain_mana(rules.mana_per_turn, commander.get_max_mana(rules))
	_emit({"type": BattleState.EVENT_HAND_DRAWN, "instance_ids": deck.hand.duplicate(), "mana": deck.mana})


## The commander's turn is over: what it did not play goes to the discard pile.
func _discard_hand() -> void:
	if deck == null or deck.hand.is_empty():
		return
	var discarded := deck.hand.duplicate()
	deck.discard_hand()
	_emit({"type": EVENT_HAND_DISCARDED, "instance_ids": discarded})


# --- For BattleCards ------------------------------------------------------------------------
# These change the battle but log nothing: BattleCards returns the events and BattleState logs them.

## Tells the timeline when a unit's INI is not the one it is running on (an effect started or ended).
## Returns true when the timeline changed.
func sync_initiative(stack: StackState) -> bool:
	var ini := maxi(stack.get_stat(Ids.STAT_INI), 1)
	if timeline.get_ini(stack.unit_id) == ini:
		return false
	timeline.set_initiative(stack.unit_id, ini)
	return true


## The number of a perk of this side's commander (SkillState.get_perk). Only the player has skills.
func get_perk(side: StringName, perk: StringName) -> int:
	return commander.skills.get_perk(perk) if side == Ids.SIDE_HERO and commander != null else 0


## Heals a stack; the skill Open Wounds halves it for a hexed enemy. Returns the HP restored.
func heal_stack(stack: StackState, amount: int) -> int:
	if stack.side == Ids.SIDE_ENEMY and stack.statuses.is_hexed():
		amount = roundi(amount * (1.0 - get_perk(Ids.SIDE_HERO, SkillData.PERK_HEXED_HEAL_CUT) / 100.0))
	return stack.heal(amount)


## Gives a stack an effect that adds to a stat. Returns the events.
func add_status(stack: StackState, kind: StringName, stat: StringName, amount: int, turns: int) -> Array[Dictionary]:
	stack.statuses.apply(stack, kind, stat, amount, 1.0, turns)
	var events: Array[Dictionary] = [{"type": EVENT_STATUS_ADDED, "unit_id": stack.unit_id, "kind": kind, "stat": stat,
		"add": amount, "mult": 1.0, "turns": stack.statuses.get_turns_left(kind)}]
	if sync_initiative(stack):
		events.append({"type": EVENT_TIMELINE_CHANGED, "unit_ids": [stack.unit_id] as Array[int]})
	return events


## Takes `amount` off a stack's temporary HP, then its total HP. Returns the events (damaged, creatures_killed, went_down, stack_split); a
## stack that falls leaves the timeline.
func deal_damage(stack: StackState, amount: int) -> Array[Dictionary]:
	var before := stack.get_total_hp()
	var temp_before := stack.temp_hp
	var killed := stack.take_damage(amount)
	var events := _damage_events(stack, before - stack.get_total_hp(), killed, temp_before - stack.temp_hp)
	events.append_array(_try_split(stack))
	return events


# --- Attacks --------------------------------------------------------------------------------

func _do_attack(attacker: StackState, target: StackState) -> void:
	var targets: Array[int] = [target.unit_id]
	if attacker.type.has_trait(Ids.TRAIT_MULTI_STRIKE) and not attacker.can_shoot():
		for id in get_attack_targets(attacker.unit_id):
			if id != target.unit_id:
				targets.append(id)
	var cone: Array[StackState] = []
	for other in AttackShape.cone_targets(self, attacker, attacker.anchor, target):
		if not targets.has(other.unit_id): # it is struck itself
			cone.append(other)
	for id in targets:
		if attacker.is_dead():
			break
		if not stacks[id].is_dead():
			_strike(attacker, stacks[id], cone)
			cone = [] # one cone for the whole attack
	attacker.attacks_made += 1


## One attack on one target, with its retaliation. `cone`: the others a mass attack also hits; they do not strike back.
func _strike(attacker: StackState, target: StackState, cone: Array[StackState]) -> void:
	var attacker_hp := attacker.get_total_hp()
	var target_hp := target.get_total_hp()
	var attacker_temp := attacker.temp_hp
	var target_temp := target.temp_hp
	var hit := Damage.resolve_stack_attack(attacker, target, get_distance(attacker, target), has_adjacent_enemy(attacker),
		attacker.get_damage_multiplier() * TraitRules.hit_multiplier(self, attacker, target, attacker.can_shoot(), _walked),
		target.get_damage_multiplier() * TraitRules.hit_multiplier(self, target, attacker, false, 0, true), rng, rules)
	target.hits_taken += 1
	attacker.hits_taken += int(hit.retaliated)
	var lost := target_hp - target.get_total_hp()
	_emit({"type": EVENT_ATTACKED, "unit_id": attacker.unit_id, "target_id": target.unit_id,
		"hit": hit.attack.hit, "crit": hit.attack.crit, "amount": hit.attack.amount, "shot": hit.was_shot})
	_report_damage(target, lost, hit.killed, target_temp - target.temp_hp)
	for other in cone:
		var amount := AttackShape.cone_amount(attacker, other, hit.attack.unresisted, rules)
		for event: Dictionary in deal_damage(other, maxi(rules.min_damage, roundi(amount)) if amount > 0.0 else 0):
			_emit(event)
	if hit.retaliated:
		_emit({"type": EVENT_RETALIATED, "unit_id": target.unit_id, "target_id": attacker.unit_id,
			"crit": hit.retaliation.crit, "amount": hit.retaliation.amount})
		_report_damage(attacker, attacker_hp - attacker.get_total_hp(), hit.retaliation_killed,
			attacker_temp - attacker.temp_hp)
	_do_hit_traits(attacker, target, hit, lost)
	# Only now: the attack and the retaliation were fought by the whole stacks.
	for event: Dictionary in _try_split(target):
		_emit(event)
	if hit.retaliated:
		for event: Dictionary in _try_split(attacker):
			_emit(event)


func _report_damage(stack: StackState, lost: int, killed: int, absorbed: int) -> void:
	for event: Dictionary in _damage_events(stack, lost, killed, absorbed):
		_emit(event)


## Events for damage already taken; a stack that fell leaves the timeline.
func _damage_events(stack: StackState, lost: int, killed: int, absorbed: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = [
		{"type": EVENT_DAMAGED, "unit_id": stack.unit_id, "amount": lost, "hp": stack.get_total_hp()}]
	if absorbed > 0:
		events[0]["absorbed"] = absorbed
	if killed > 0:
		events.append({"type": EVENT_CREATURES_KILLED, "unit_id": stack.unit_id, "killed": killed,
			"count": stack.count})
	if stack.is_dead():
		timeline.remove_unit(stack.unit_id)
		if stack.unit_id == commander_unit_id:
			_end_element_echo()
		events.append({"type": EVENT_WENT_DOWN, "unit_id": stack.unit_id})
		_refresh_auras()
	return events


# --- Special traits -------------------------------------------------------------------------

## Gives every living unit the auras that reach it now.
func _refresh_auras() -> void:
	for stack: StackState in stacks.values():
		if not stack.is_dead():
			stack.set_auras(TraitRules.auras_on(self, stack))
			var side_by_side := TraitRules.side_by_side(self, stack)
			if side_by_side > 0:
				stack.set_modifier(SIDE_BY_SIDE_SOURCE, Ids.STAT_RESIST, side_by_side)
			else:
				stack.remove_modifier(SIDE_BY_SIDE_SOURCE)


## What the trait of the unit whose turn starts does.
func _start_turn_trait(stack: StackState) -> void:
	var before := stack.count
	var regrown := heal_stack(stack, roundi(stack.get_perk(SkillData.PERK_REGROWTH) / 100.0 * stack.start_count * stack.type.hp))
	if regrown > 0:
		_emit(_healed_event(stack, regrown, stack.count - before))
	for special in stack.type.get_specials():
		match special.effect:
			Ids.SPECIAL_MULTIPLY:
				var newborn := TraitRules.newborn_count(stack)
				if newborn > 0:
					stack.add_newborn(newborn)
					_emit_trait(stack, special)
					var event := _healed_event(stack, newborn * stack.type.hp, newborn)
					event["newborn"] = true
					_emit(event)
			Ids.SPECIAL_REGENERATE:
				_heal_by_trait(stack, special, stack, roundi(special.amount / 100.0 * stack.start_count * stack.type.hp))
			Ids.SPECIAL_TEND:
				_heal_by_trait(stack, special, TraitRules.tend_target(self, stack), TraitRules.tend_amount(stack))


## What the traits of both units add to an attack that took `lost` HP.
func _do_hit_traits(attacker: StackState, target: StackState, hit: Damage.StackAttackOutcome, lost: int) -> void:
	for special in attacker.type.get_specials():
		if attacker.is_dead():
			break
		match special.effect:
			Ids.SPECIAL_HIT_STATUS:
				if not target.is_dead():
					_emit_trait(attacker, special)
					_add_trait_status(target, special)
			Ids.SPECIAL_SPLASH:
				var others := TraitRules.splash_targets(self, target)
				if not others.is_empty():
					_emit_trait(attacker, special)
				for other in others:
					for event: Dictionary in deal_damage(other, _share_of(hit.attack.amount, special.amount)):
						_emit(event)
			Ids.SPECIAL_DRAIN:
				_heal_by_trait(attacker, special, attacker, _share_of(lost, special.amount))
	if attacker.get_perk(SkillData.PERK_BLUNT_WEAKENS) > 0 and attacker.type.damage_type == Ids.DAMAGE_BLUNT \
			and hit.attack.amount > 0 and not target.is_dead():
		for event: Dictionary in add_status(target, HEAVY_HANDS_KIND, Ids.STAT_RESIST,
				-attacker.get_perk(SkillData.PERK_BLUNT_WEAKENS), attacker.get_perk(SkillData.PERK_BLUNT_TURNS)):
			_emit(event)
	var thorns := TraitRules.find(target, Ids.SPECIAL_THORNS)
	if thorns != null and not hit.was_shot and not target.is_dead() and not attacker.is_dead():
		_emit_trait(target, thorns)
		for event: Dictionary in deal_damage(attacker, _share_of(hit.attack.amount, thorns.amount)):
			_emit(event)


## `percent` of a number of HP, never below the smallest hit; nothing of nothing (an immune target).
func _share_of(amount: int, percent: int) -> int:
	return maxi(rules.min_damage, roundi(amount * percent / 100.0)) if amount > 0 else 0


## Heals `target` (null = nobody) through a trait of `source`. Says nothing when there was nothing to heal.
func _heal_by_trait(source: StackState, special: TraitData, target: StackState, amount: int) -> void:
	if target == null:
		return
	var before := target.count
	var restored := heal_stack(target, amount)
	if restored > 0:
		_emit_trait(source, special)
		_emit(_healed_event(target, restored, target.count - before))


## The status has its own kind, so it neither replaces nor is replaced by a card's.
func _add_trait_status(target: StackState, special: TraitData) -> void:
	var kind := StringName("trait_%s" % special.id)
	for event: Dictionary in add_status(target, kind, special.stat, special.amount, special.turns):
		_emit(event)


func _emit_trait(stack: StackState, special: TraitData) -> void:
	_emit({"type": EVENT_TRAIT_USED, "unit_id": stack.unit_id, "trait_id": special.id})


func _healed_event(stack: StackState, amount: int, more: int) -> Dictionary:
	return {"type": EVENT_HEALED, "unit_id": stack.unit_id, "amount": amount, "hp": stack.get_total_hp(),
		"revived": more, "count": stack.count}


# --- Splitting ------------------------------------------------------------------------------

## Splits a stack that was just hit if it has the trait and can (see the top of this file). Returns the event, or
## nothing when it stays whole.
func _try_split(stack: StackState) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not stack.type.has_trait(Ids.TRAIT_SPLIT) or stack.has_split or stack.count < rules.split_min_count:
		return events # a dead stack has count 0
	var anchor := _find_split_anchor(stack)
	if anchor == AUTO_ANCHOR:
		return events
	var half := stack.split_off(rules.split_share)
	_add_stack(half, _unit_ids().back() + 1, anchor)
	timeline.add_twin(half.unit_id, stack.unit_id, rules)
	_refresh_auras()
	# The card cycle must not wait for the new half when the old one has had its turn, or is having it.
	if _had_turn.has(stack.unit_id) or stack.unit_id == active_unit_id:
		_had_turn[half.unit_id] = true
	events.append({"type": EVENT_STACK_SPLIT, "unit_id": stack.unit_id, "new_unit_id": half.unit_id, "anchor": anchor,
		"count": stack.count, "new_count": half.count})
	return events


## Free place for the new half, right next to the old one: the one closest to its own army's edge, then the lowest row.
## AUTO_ANCHOR when there is none.
func _find_split_anchor(stack: StackState) -> Vector2i:
	var size := stack.type.size
	var taken := _tiles_of_others(stack, true)
	taken.merge(_tiles_of_others(stack, false))
	var own_edge := 1 if stack.side == Ids.SIDE_HERO else -1
	var best := AUTO_ANCHOR
	var best_key: Array = []
	for y in range(-size, size + 1):
		for x in range(-size - 1, size + 2):
			var anchor := stack.anchor + Vector2i(x, y)
			if grid.footprint_distance(anchor, size, stack.anchor, size) != 1 \
					or not grid.footprint_fits(anchor, size) or _overlaps(grid, anchor, size, taken):
				continue
			var key: Array = [(Hex.center(anchor).x - Hex.center(stack.anchor).x) * own_edge, anchor.y]
			if best_key.is_empty() or key < best_key:
				best = anchor
				best_key = key
	return best


# --- Cards ----------------------------------------------------------------------------------

## Reports a card the active unit plays (already checked and paid), then applies it with this power.
func _do_card(card: CardData, instance_id: int, cost: int, power: int, target_id: int, target_tile: Vector2i) -> void:
	_emit({"type": EVENT_CARD_PLAYED, "unit_id": active_unit_id, "instance_id": instance_id,
		"card_id": card.id, "cost": cost, "mana": deck.mana,
		"target_id": target_id if card.needs_target_choice() else BattleCards.NO_TARGET,
		"target_tile": target_tile if card.needs_tile_choice() else BattleCards.NO_TILE})
	for event: Dictionary in BattleCards.apply_card(self, card, power, target_id, target_tile):
		_emit(event)


## Copies the slotted cards of every deployed champion. A card id that is not in the catalog is left out with an
## error, as in Deck.build().
func _take_champion_cards(collection: CardCollection, cards: DataCatalog) -> void:
	for stack: StackState in get_stacks_on_side(Ids.SIDE_HERO):
		if stack.type.kind != Ids.UNIT_KIND_CHAMPION:
			continue
		var slotted: Dictionary[int, CardData] = {}
		for instance_id in collection.get_slotted(stack.type.id):
			var card := cards.get_by_id(collection.get_card_id(instance_id)) as CardData
			if card == null:
				push_error("BattleState.setup: card '%s' (instance %d) of %s is not in the card catalog" % [
					collection.get_card_id(instance_id), instance_id, stack.type.id])
				continue
			slotted[instance_id] = commander.skills.improve_card(card, rules)
		_champion_cards[stack.unit_id] = slotted


## After a damage card: every troop whose attack carries its element does more damage until the commander's next turn
## (combo Kindled Steel). A card of another element takes the place of the last one.
func _echo_element(card: CardData) -> void:
	if card.effect != Ids.EFFECT_DAMAGE or not Ids.ELEMENTS.has(card.damage_type):
		return
	_end_element_echo()
	for stack: StackState in get_stacks_on_side(Ids.SIDE_HERO):
		var pct := stack.get_perk(SkillData.PERK_ELEMENT_ECHO)
		if pct > 0 and stack.get_element(rules) == card.damage_type:
			stack.set_modifier(ELEMENT_ECHO_SOURCE, Ids.STAT_DAMAGE_PCT, 0, 1.0 + pct / 100.0)


func _end_element_echo() -> void:
	for stack: StackState in stacks.values():
		stack.remove_modifier(ELEMENT_ECHO_SOURCE)


## Takes the oldest hexes off a unit, `count` of them.
func _cleanse(stack: StackState, count: int) -> void:
	for i in count:
		var kind := stack.statuses.get_first_hex()
		if kind == &"":
			return
		stack.statuses.remove(stack, kind)
		_emit({"type": EVENT_STATUS_REMOVED, "unit_id": stack.unit_id, "kind": kind})
		if sync_initiative(stack):
			_emit({"type": EVENT_TIMELINE_CHANGED, "unit_ids": [stack.unit_id] as Array[int]})


# --- Abilities ------------------------------------------------------------------------------

## Spends a use, then applies the ability. The numbers are those of the stack before it: an area that also hits
## the user does not weaken itself.
func _do_ability(stack: StackState, ability: AbilityData, target_id: int, target_tile: Vector2i) -> void:
	var filled := BattleCards.ability_for(ability, stack, rules)
	stack.ability_uses[ability.id] -= 1
	_emit({"type": EVENT_ABILITY_USED, "unit_id": stack.unit_id, "ability_id": ability.id,
		"target_id": target_id if ability.needs_target_choice() else BattleCards.NO_TARGET,
		"target_tile": target_tile if ability.needs_tile_choice() else BattleCards.NO_TILE,
		"amount": filled.amount, "uses_left": stack.ability_uses[ability.id]})
	for event: Dictionary in BattleCards.apply_card(self, filled, 0, target_id, target_tile, stack.side):
		_emit(event)


# --- Helpers --------------------------------------------------------------------------------

func _emit(event: Dictionary) -> void:
	event_log.append(event)
	_pending.append(event)
	event_added.emit(event)


func _finish_call() -> ActionResult:
	var events := _pending
	_pending = []
	return ActionResult.success(events)


func _add_stack(stack: StackState, unit_id: int, anchor: Vector2i) -> void:
	stack.unit_id = unit_id
	stack.anchor = anchor
	stacks[unit_id] = stack


## Every unit id, ascending (a fixed order, so seeds reproduce).
func _unit_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(stacks.keys())
	ids.sort()
	return ids


## Tiles covered by the other living units on the mover's side (allies) or on the other side.
func _tiles_of_others(mover: StackState, allies: bool) -> Dictionary[Vector2i, bool]:
	var tiles: Dictionary[Vector2i, bool] = {}
	for other: StackState in stacks.values():
		if other != mover and not other.is_dead() and (other.side == mover.side) == allies:
			_cover(tiles, grid, other.anchor, other.type.size)
	return tiles


# --- Setup checks and placement ---------------------------------------------------------------

static func _make_plan(config: Setup) -> Plan:
	var plan := Plan.new()
	plan.problem = _check_inputs(config)
	if not plan.problem.is_empty():
		return plan
	var size := config.rules.get_battle_grid_size(config.arena)
	plan.grid = Grid.new(size.x, size.y)
	for tile: Vector2i in config.blocked_tiles:
		plan.grid.set_blocked(tile, true)

	var used: Dictionary[Vector2i, bool] = {}
	for placement: Placement in config.placements:
		var unit := placement.source.type
		plan.problem = _check_anchor(plan.grid, unit, placement.anchor, used, config.rules)
		if not plan.problem.is_empty():
			return plan
		_cover(used, plan.grid, placement.anchor, unit.size)

	var rider := config.commander.type
	plan.commander_anchor = config.commander_anchor
	if plan.commander_anchor == AUTO_ANCHOR:
		plan.commander_anchor = _find_anchor(plan.grid, rider.size, 0, config.rules.deploy_columns - 1, 1, used)
		if plan.commander_anchor == AUTO_ANCHOR:
			plan.problem = "the deployed units leave no room for the commander in the deployment zone"
			return plan
	plan.problem = _check_anchor(plan.grid, rider, plan.commander_anchor, used, config.rules)
	if not plan.problem.is_empty():
		return plan
	_cover(used, plan.grid, plan.commander_anchor, rider.size)

	# Biggest first, so small units cannot take the only places a big one fits; ties keep the Setup order.
	var order := range(config.enemies.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var size_a := config.enemies[a].type.size
		var size_b := config.enemies[b].type.size
		return size_a > size_b if size_a != size_b else a < b)
	plan.enemy_anchors.resize(config.enemies.size())
	for i: int in order:
		var unit := config.enemies[i].type
		var anchor := _find_anchor(plan.grid, unit.size, size.x - 1, config.rules.deploy_columns, -1, used)
		if anchor == AUTO_ANCHOR:
			plan.problem = "no room for the enemy %s on the %d x %d grid" % [unit.id, size.x, size.y]
			return plan
		plan.enemy_anchors[i] = anchor
		_cover(used, plan.grid, anchor, unit.size)
	return plan


## Problems that do not depend on where units stand. Empty = fine.
static func _check_inputs(config: Setup) -> String:
	if config == null:
		return "config is null"
	if config.rng == null:
		return "rng is missing"
	if config.rules == null:
		return "rules are missing"
	if not Ids.ARENAS.has(config.arena):
		return "unknown arena '%s'" % config.arena
	if config.commander == null or config.commander.type == null:
		return "the commander is missing"
	if config.commander.current_hp < 1:
		return "the commander is down"
	if config.collection != null and config.cards == null:
		return "a card collection was given without the card catalog"
	var grid_rect := Rect2i(Vector2i.ZERO, config.rules.get_battle_grid_size(config.arena))
	for tile: Vector2i in config.blocked_tiles:
		if not grid_rect.has_point(tile):
			return "blocked tile %s is outside the %d x %d grid" % [tile, grid_rect.size.x, grid_rect.size.y]

	var stack_count := 0
	var hero_count := 0
	var seen: Dictionary[StringName, bool] = {}
	for placement: Placement in config.placements:
		var problem := "a placement has no unit" if placement == null \
			else _check_unit(placement.source, Ids.SIDE_HERO, config)
		if not problem.is_empty():
			return problem
		var unit := placement.source.type
		if unit.kind == Ids.UNIT_KIND_COMMANDER:
			return "the commander is not deployed in a slot: it always fights"
		var deploy_id := placement.source.get_deploy_id()
		if seen.has(deploy_id):
			return "%s is deployed twice" % deploy_id
		seen[deploy_id] = true
		if placement.source.faction != &"":
			continue # an ally takes no place
		if unit.kind == Ids.UNIT_KIND_CHAMPION:
			hero_count += 1
		else:
			stack_count += 1
	var stack_places := config.commander.get_stack_places(config.arena, config.rules)
	if stack_count > stack_places:
		return "%d %s, but only %d fit in a battle here" % [stack_count, TOO_MANY_STACKS, stack_places]
	var hero_places := config.commander.get_hero_places(config.arena, config.rules)
	if hero_count > hero_places:
		return "%d %s, but only %d fit in a battle here" % [hero_count, TOO_MANY_HEROES, hero_places]
	if config.enemies.is_empty():
		return "no enemies"
	for enemy: StackState in config.enemies:
		var problem := _check_unit(enemy, Ids.SIDE_ENEMY, config)
		if not problem.is_empty():
			return problem
	return ""


static func _check_unit(stack: StackState, side: StringName, config: Setup) -> String:
	if stack == null or stack.type == null:
		return "a unit of side '%s' is missing" % side
	if stack.side != side:
		return "%s is on side '%s', expected '%s'" % [stack.type.id, stack.side, side]
	if stack.is_dead():
		return "%s has no living creature" % stack.type.id
	if config.arena == Ids.ARENA_DUNGEON and stack.type.size > config.rules.max_dungeon_unit_size:
		return "%s is too big for a dungeon (size %d, at most %d)" % [
			stack.type.id, stack.type.size, config.rules.max_dungeon_unit_size]
	return ""


## Why a player unit cannot start at `anchor` (empty = it can).
static func _check_anchor(on_grid: Grid, unit: UnitTypeData, anchor: Vector2i, used: Dictionary[Vector2i, bool],
		with_rules: RulesConfig) -> String:
	if not on_grid.footprint_in_bounds(anchor, unit.size) \
			or not _is_in_columns(on_grid, anchor, unit.size, 0, with_rules.deploy_columns - 1):
		return "%s at %s is outside the deployment zone (the left %d columns)" % [
			unit.id, anchor, with_rules.deploy_columns]
	if not on_grid.footprint_fits(anchor, unit.size):
		return "%s at %s stands on a blocked tile" % [unit.id, anchor]
	if _overlaps(on_grid, anchor, unit.size, used):
		return "%s at %s overlaps another unit" % [unit.id, anchor]
	return ""


## Where setup() puts the commander for this Setup when its anchor is AUTO_ANCHOR. AUTO_ANCHOR = nowhere.
static func find_commander_anchor(config: Setup) -> Vector2i:
	return _make_plan(config).commander_anchor


## First free anchor for a footprint that lies in the columns from `from_x` to `to_x` (both included), going by `step`
## (1 or -1), each from the middle row outward. AUTO_ANCHOR when there is none.
static func _find_anchor(on_grid: Grid, size: int, from_x: int, to_x: int, step: int,
		used: Dictionary[Vector2i, bool]) -> Vector2i:
	var middle := Hex.grid_size(on_grid.width, on_grid.height).y * 0.5
	var rows := range(on_grid.height)
	rows.sort_custom(func(a: int, b: int) -> bool:
		var from_middle_a := absf(Grid.footprint_center(Vector2i(0, a), size).y - middle)
		var from_middle_b := absf(Grid.footprint_center(Vector2i(0, b), size).y - middle)
		return a < b if is_equal_approx(from_middle_a, from_middle_b) else from_middle_a < from_middle_b)
	var x := from_x
	while (to_x - x) * step >= 0:
		for y: int in rows:
			var anchor := Vector2i(x, y)
			if on_grid.footprint_fits(anchor, size) and not _overlaps(on_grid, anchor, size, used) \
					and _is_in_columns(on_grid, anchor, size, mini(from_x, to_x), maxi(from_x, to_x)):
				return anchor
		x += step
	return AUTO_ANCHOR


## True when no tile of the footprint lies outside these columns.
static func _is_in_columns(on_grid: Grid, anchor: Vector2i, size: int, first: int, last: int) -> bool:
	return on_grid.footprint_tiles(anchor, size).all(func(tile: Vector2i) -> bool: return tile.x >= first and tile.x <= last)


static func _overlaps(on_grid: Grid, anchor: Vector2i, size: int, used: Dictionary[Vector2i, bool]) -> bool:
	for tile: Vector2i in on_grid.footprint_tiles(anchor, size):
		if used.has(tile):
			return true
	return false


static func _cover(tiles: Dictionary[Vector2i, bool], on_grid: Grid, anchor: Vector2i, size: int) -> void:
	for tile: Vector2i in on_grid.footprint_tiles(anchor, size):
		tiles[tile] = true
