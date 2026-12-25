extends GutTest
# M10-T6: whole v2 battles with BattleAI on both sides. Acceptance:
#   - two AI armies, the player's with a commander who plays cards, 25 seeds per arena;
#   - every battle ends within 300 turns;
#   - counts are never negative.
#
# Each battle uses the real data and rules. The seed alone picks: 1 to 5 player units (creature stacks and
# champions, 1 to 3 in a dungeon) and where they stand, a deck of 12 cards out of the whole pool, 1 to 5 enemy
# stacks (ENEMY_SHARE sets how strong, so that both sides win some), and a few walls in the middle. BattleState must accept every action and card the AI sends.
#
# A BattleWatcher checks the live battle after every event. Every 10th seed is played twice: the logs must match.
# The last tests break a battle by hand to show that the watcher notices, so a pass means something.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY
const SEEDS := 25
const MAX_TURNS := 300
const DECK_SIZE := 12
## Enemy power as a share of the player's stacks and champions. Above 1 on average, because the commander and the
## cards come on top.
const ENEMY_SHARE := Vector2(0.8, 2.4)
const STACK_POWER := Vector2i(600, 2600) ## Power of one player creature stack (30 Swordsmen are about 2,100).

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = AllChampions.with_places(_content.rules)
	assert_true(_content.is_valid(), "game data loads: %s" % [_content.errors])


## Checks the battle after every event. Each problem names the event it was seen at.
class BattleWatcher:
	extends RefCounted

	const ACTOR_EVENTS: Array[StringName] = [BattleState.EVENT_TURN_STARTED, BattleState.EVENT_MOVED,
		BattleState.EVENT_ATTACKED, BattleState.EVENT_ABILITY_USED, BattleState.EVENT_CARD_PLAYED,
		BattleState.EVENT_DEFENDED, BattleState.EVENT_WAITED]

	var battle: BattleState
	var problems := PackedStringArray()
	var turns := 0
	var fallen: Dictionary[int, bool] = {}
	var seen: Dictionary[StringName, int] = {} ## Event type -> how often.
	var ended := false

	func _init(watched: BattleState) -> void:
		battle = watched
		battle.event_added.connect(check_event)

	func check_event(event: Dictionary) -> void:
		var type: StringName = event["type"]
		var where := "event %d %s" % [battle.event_log.size() - 1, event]
		seen[type] = seen.get(type, 0) + 1
		if ended:
			problems.append(where + ": came after the end")
		if ACTOR_EVENTS.has(type) and fallen.has(int(event["unit_id"])):
			problems.append(where + ": a fallen unit acts")
		match type:
			BattleState.EVENT_TURN_STARTED:
				turns += 1
			BattleState.EVENT_WENT_DOWN:
				fallen[int(event["unit_id"])] = true
			BattleState.EVENT_BATTLE_ENDED:
				ended = true
				var loser := ENEMY if event["outcome"] == HERO else HERO
				if not battle.get_stacks_on_side(loser).is_empty() or battle.get_stacks_on_side(event["outcome"]).is_empty():
					problems.append(where + ": the outcome does not match who is left")
		_check_stacks(where)

	func _check_stacks(where: String) -> void:
		var covered: Dictionary[Vector2i, int] = {}
		for id: int in battle.stacks:
			var stack := battle.stacks[id]
			if stack.count < 0 or stack.count > stack.start_count:
				problems.append("%s: unit %d has count %d of %d" % [where, id, stack.count, stack.start_count])
			if stack.top_hp < (0 if stack.count == 0 else 1) or stack.top_hp > stack.type.hp:
				problems.append("%s: unit %d has top HP %d" % [where, id, stack.top_hp])
			if stack.shots_left < 0 or stack.ability_uses.values().any(func(uses: int) -> bool: return uses < 0):
				problems.append("%s: unit %d used more shots or abilities than it has" % [where, id])
			if stack.is_dead():
				continue
			for tile: Vector2i in battle.grid.footprint_tiles(stack.anchor, stack.type.size):
				if battle.grid.is_blocked(tile):
					problems.append("%s: unit %d stands on a wall or off the grid at %s" % [where, id, tile])
				if covered.has(tile):
					problems.append("%s: units %d and %d share %s" % [where, covered[tile], id, tile])
				covered[tile] = id
		if battle.deck != null and (battle.deck.energy < 0 or battle.deck.total_cards() != battle.deck.size()):
			problems.append("%s: energy %d, %d of %d cards" % [where, battle.deck.energy, battle.deck.total_cards(),
				battle.deck.size()])


# --- Helpers --------------------------------------------------------------------------------

func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


func _types(kind: StringName, max_size: int) -> Array:
	var ids: Array = _content.units.get_ids() # already in alphabetical order (sort() on StringNames would not be)
	return ids.map(func(id: StringName) -> UnitTypeData: return _content.units.get_by_id(id)).filter(
		func(type: UnitTypeData) -> bool: return type.kind == kind and type.size <= max_size)


func _stack_worth(type: UnitTypeData, power: float, side: StringName) -> StackState:
	return StackState.from_type(-1, type, side, maxi(1, roundi(power / PowerRating.creature_power(type, _rules))))


func _setup_for_seed(seed_value: int, arena: StringName) -> BattleState.Setup:
	var chooser := _rng(90000 + seed_value)
	var grid_size := _rules.get_battle_grid_size(arena)
	var max_size := _rules.max_dungeon_unit_size if arena == Ids.ARENA_DUNGEON else 3
	var config := BattleState.Setup.new()
	config.arena = arena
	config.rng = _rng(seed_value)
	config.rules = _rules
	config.commander = CommanderState.create(_content.units.get_by_id(_rules.starter_commander), _rules)
	config.commander_anchor = Vector2i(0, 0)

	var creatures := _types(Ids.UNIT_KIND_CREATURE, max_size)
	var pool: Array = creatures + _types(Ids.UNIT_KIND_CHAMPION, max_size)
	chooser.shuffle(pool)
	var player_power := 0.0
	var next_row := 2 # below the commander
	for i in chooser.roll(1, _rules.get_deploy_slots(arena)):
		var type: UnitTypeData = pool[i]
		if next_row + type.size > grid_size.y:
			continue
		var placement := BattleState.Placement.new()
		placement.source = _stack_worth(type, chooser.roll(STACK_POWER.x, STACK_POWER.y), HERO) \
			if type.kind == Ids.UNIT_KIND_CREATURE else StackState.from_type(-1, type, HERO, 1)
		placement.anchor = Vector2i(_rules.deploy_columns - mini(type.size, 2), next_row + int(type.size == 3))
		next_row += type.size
		player_power += PowerRating.stack_power(placement.source, _rules)
		config.placements.append(placement)

	var enemy_stacks := chooser.roll(1, 5)
	var enemy_power := player_power * chooser.range_float(ENEMY_SHARE.x, ENEMY_SHARE.y)
	for i in enemy_stacks:
		config.enemies.append(_stack_worth(creatures[chooser.roll(0, creatures.size() - 1)], enemy_power / enemy_stacks, ENEMY))

	for i in chooser.roll(0, 4):
		var wall := Vector2i(chooser.roll(_rules.deploy_columns + 1, _rules.deploy_columns + 2), chooser.roll(0, grid_size.y - 1))
		if not config.blocked_tiles.has(wall):
			config.blocked_tiles.append(wall)

	config.cards = _content.cards
	config.collection = CardCollection.new()
	var card_ids := _content.cards.get_ids()
	for i in DECK_SIZE:
		config.collection.add_card(card_ids[chooser.roll(0, card_ids.size() - 1)])
	return config


func _play(seed_value: int, arena: StringName) -> BattleWatcher:
	return _play_setup(_setup_for_seed(seed_value, arena), MAX_TURNS)


## Plays one battle to the end, or until turn `max_turns` + 1 starts or something is refused.
func _play_setup(config: BattleState.Setup, max_turns: int) -> BattleWatcher:
	var battle := BattleState.new()
	var watcher := BattleWatcher.new(battle)
	if not battle.setup(config) or not battle.start().ok:
		watcher.problems.append("the battle did not start")
		return watcher
	while not battle.is_battle_over and watcher.turns <= max_turns:
		var turn := watcher.turns
		var card := BattleAI.choose_card(battle)
		while not card.is_empty():
			var played := battle.play_card(card["instance_id"], card["target_id"], card["target_tile"])
			if not played.ok:
				watcher.problems.append("turn %d: card %s refused (%s)" % [turn, card, played.error])
				return watcher
			card = BattleAI.choose_card(battle)
		if watcher.turns != turn or battle.is_battle_over: # a card ended the turn
			continue
		for asked in 5: # what it does next depends on how the last order went
			if watcher.turns != turn or battle.is_battle_over:
				break
			for action: CombatAction in BattleAI.choose_actions(battle, battle.active_unit_id):
				var result := battle.apply_action(action)
				if not result.ok:
					watcher.problems.append("turn %d: %s refused (%s)" % [turn, action.to_dict(), result.error])
					return watcher
		if watcher.turns == turn and not battle.is_battle_over:
			watcher.problems.append("turn %d did not end" % turn)
			return watcher
	return watcher


func _run_seeds(arena: StringName, seeds: Array) -> void:
	var wins := 0
	var longest := 0
	var total_turns := 0
	var totals: Dictionary[StringName, int] = {}
	for seed_value: int in seeds:
		var label := "%s seed %d" % [arena, seed_value]
		var run := _play(seed_value, arena)
		assert_true(run.battle.is_battle_over and run.turns <= MAX_TURNS, "%s ends within %d turns" % [label, MAX_TURNS])
		assert_eq(run.problems.size(), 0, "%s: %s" % [label, run.problems.slice(0, 3)])
		if seed_value % 10 == 0:
			assert_eq(var_to_str(_play(seed_value, arena).battle.event_log), var_to_str(run.battle.event_log),
				"%s: the same battle again" % label)
		wins += int(run.battle.outcome == HERO)
		longest = maxi(longest, run.turns)
		total_turns += run.turns
		for type: StringName in run.seen:
			totals[type] = totals.get(type, 0) + run.seen[type]
	# Proof that these were real fights and that both sides had a chance.
	for type: StringName in [BattleState.EVENT_MOVED, BattleState.EVENT_ATTACKED, BattleState.EVENT_ABILITY_USED,
			BattleState.EVENT_CARD_PLAYED, BattleState.EVENT_HEALED, BattleState.EVENT_RETALIATED]:
		assert_gt(totals.get(type, 0), 10, "%s happens" % type)
	assert_between(wins, 1, seeds.size() - 1)
	gut.p("%s, %d battles: %d won, turns avg %.1f max %d, %s" % [arena, seeds.size(), wins,
		float(total_turns) / seeds.size(), longest, totals])


# --- Acceptance -----------------------------------------------------------------------------

func test_overworld_battles_with_cards_end_within_300_turns():
	_run_seeds(Ids.ARENA_OVERWORLD, range(1, SEEDS + 1))


func test_dungeon_battles_with_cards_end_within_300_turns():
	_run_seeds(Ids.ARENA_DUNGEON, range(1, SEEDS + 1))


func test_slow_and_stall_do_not_freeze_an_enemy():
	# Before a unit could only be stalled once per turn of its own, this battle took 303 turns: Slow takes the Hydras to
	# INI 2, each Stall then added a whole interval at INI 2, and they got 1 turn in the whole fight.
	var config := BattleState.Setup.new()
	config.rng = _rng(20)
	config.rules = _rules
	config.commander = CommanderState.create(_content.units.get_by_id(_rules.starter_commander), _rules)
	config.commander_anchor = Vector2i(0, 0)
	for unit: Array in [[&"skeleton", 26, Vector2i(2, 2)], [&"wolf", 36, Vector2i(2, 3)]]:
		var placement := BattleState.Placement.new()
		placement.source = StackState.from_type(-1, _content.units.get_by_id(unit[0]), HERO, unit[1])
		placement.anchor = unit[2]
		config.placements.append(placement)
	config.enemies.append(StackState.from_type(-1, _content.units.get_by_id(&"hydra"), ENEMY, 10))
	config.blocked_tiles = [Vector2i(4, 1), Vector2i(4, 12), Vector2i(4, 5)]
	config.cards = _content.cards
	config.collection = CardCollection.new()
	for card_id: StringName in [&"battle_cry", &"rain_of_arrows", &"battle_cry", &"weaken", &"stall", &"firestorm",
			&"sunder", &"slow", &"battle_cry", &"sunder", &"sunder", &"weaken"]:
		config.collection.add_card(card_id)
	var run := _play_setup(config, MAX_TURNS)
	assert_true(run.battle.is_battle_over, "ends (turn %d)" % run.turns)
	assert_eq(run.problems.size(), 0, "\n".join(run.problems))
	var stalls_since_turn := 0
	var hydra_turns := 0
	for event: Dictionary in run.battle.event_log:
		if event["type"] == BattleState.EVENT_CARD_PLAYED and event["card_id"] == &"stall":
			stalls_since_turn += 1
			assert_eq(stalls_since_turn, 1, "one Stall between two turns of the Hydras")
		elif event["type"] == BattleState.EVENT_TURN_STARTED and event["unit_id"] == 4:
			stalls_since_turn = 0
			hydra_turns += 1
	assert_gt(hydra_turns, 1)
	gut.p("Hydras: %d turns of %d, %s won" % [hydra_turns, run.turns, run.battle.outcome])


# --- The watcher notices broken battles -----------------------------------------------------

func _watched_battle() -> BattleWatcher:
	var battle := BattleState.new()
	assert_true(battle.setup(_setup_for_seed(1, Ids.ARENA_OVERWORLD)))
	var watcher := BattleWatcher.new(battle)
	assert_true(battle.start().ok)
	assert_eq(watcher.problems.size(), 0, "a fresh battle is fine: %s" % [watcher.problems])
	return watcher


func test_the_watcher_notices_a_broken_stack():
	for broken: Array in [["count", -1, "has count -1"], ["count", 9999, "has count 9999"], ["top_hp", 0, "has top HP 0"],
			["shots_left", -1, "more shots"], ["anchor", Vector2i(0, 0), "share"], ["anchor", Vector2i(-1, 5), "off the grid"]]:
		var watcher := _watched_battle()
		watcher.battle.stacks[2].set(broken[0], broken[1])
		watcher.check_event({"type": BattleState.EVENT_TURN_ENDED, "unit_id": 2})
		assert_string_contains("\n".join(watcher.problems), broken[2])


func test_the_watcher_notices_a_fallen_unit_acting_and_a_wrong_ending():
	var watcher := _watched_battle()
	watcher.check_event({"type": BattleState.EVENT_WENT_DOWN, "unit_id": 2})
	watcher.check_event({"type": BattleState.EVENT_MOVED, "unit_id": 2})
	watcher.check_event({"type": BattleState.EVENT_BATTLE_ENDED, "outcome": HERO})
	watcher.check_event({"type": BattleState.EVENT_TURN_STARTED, "unit_id": 1})
	assert_eq(watcher.problems.size(), 3, "\n".join(watcher.problems))
