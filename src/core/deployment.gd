class_name Deployment
extends RefCounted
## The layout the player builds before a battle (M11-T2): which stacks and champions fight and where
## they and the commander start. It holds no rules of its own: every change is checked with
## BattleState.check_setup(), so a layout it accepts is one GameState.begin_battle() accepts. A refused
## change leaves the layout as it was. Units are the Army's own StackStates and
## the stacks of friendly factions (allies), told apart by StackState.get_deploy_id().

var arena: StringName
var army: Army
var commander: CommanderState
var rules: RulesConfig
var enemies: Array[StackState] = []
var allies: Array[StackState] = [] ## Sent by friendly factions (GameState.get_allies). They take no place.
var is_plan := false ## No battle: a formation is being planned (create_plan).
var commander_anchor := BattleState.AUTO_ANCHOR
var _anchors: Dictionary[StringName, Vector2i] = {} ## Deploy id of a deployed unit -> anchor of its footprint.


## An empty layout with the commander on the free place closest to the left edge and the middle row.
## Null (with push_error) when something is missing or the commander cannot fight these enemies.
static func create(new_arena: StringName, new_army: Army, new_commander: CommanderState,
		new_enemies: Array[StackState], new_rules: RulesConfig, new_allies: Array[StackState] = []) -> Deployment:
	if new_army == null or new_commander == null or new_commander.type == null or new_rules == null:
		push_error("Deployment.create: needs an army, a commander and rules")
		return null
	return _start(Deployment.new(), new_arena, new_army, new_commander, new_enemies, new_rules, new_allies)


## A layout without a battle, for planning a formation. It cannot be fought or previewed.
static func create_plan(new_arena: StringName, new_army: Army, new_commander: CommanderState, new_rules: RulesConfig) -> Deployment:
	var plan := Deployment.new()
	plan.is_plan = true
	return _start(plan, new_arena, new_army, new_commander, [], new_rules, [])


static func _start(deployment: Deployment, new_arena: StringName, new_army: Army, new_commander: CommanderState,
		new_enemies: Array[StackState], new_rules: RulesConfig, new_allies: Array[StackState]) -> Deployment:
	deployment.arena = new_arena
	deployment.army = new_army
	deployment.commander = new_commander
	deployment.rules = new_rules
	deployment.enemies = new_enemies
	deployment.allies = new_allies
	deployment.commander_anchor = BattleState.find_commander_anchor(deployment.make_setup())
	var problem := BattleState.check_setup(deployment.make_setup())
	if problem.is_empty():
		return deployment
	push_error("Deployment.create: " + problem)
	return null


## Creature stacks that can fight here.
func get_stack_places() -> int:
	return commander.get_stack_places(arena, rules)


## Champions that can fight here, on top of the stacks.
func get_hero_places() -> int:
	return commander.get_hero_places(arena, rules)


## Every deployed unit: stacks, champions and allies.
func get_deployed_count() -> int:
	return _anchors.size()


func get_deployed_heroes() -> int:
	return army.champions.filter(is_deployed).size()


func get_deployed_stacks() -> int:
	return get_deployed_count() - get_deployed_heroes() - get_deployed_allies()


func get_deployed_allies() -> int:
	return allies.filter(is_deployed).size()


## The army's stacks, then its champions, then the allies.
func get_units() -> Array[StackState]:
	var units: Array[StackState] = []
	units.append_array(army.stacks)
	units.append_array(army.champions)
	units.append_array(allies)
	return units


func is_deployed(unit: StackState) -> bool:
	return unit != null and _anchors.has(unit.get_deploy_id())


## Anchor of a deployed unit, or BattleState.AUTO_ANCHOR.
func get_anchor(unit: StackState) -> Vector2i:
	return _anchors[unit.get_deploy_id()] if is_deployed(unit) else BattleState.AUTO_ANCHOR


## Why this unit can never fight here (empty = it can, if there is a slot and room).
func unavailable_reason(unit: StackState) -> String:
	if unit.is_dead():
		return "No living creature"
	if arena == Ids.ARENA_DUNGEON and unit.type.size > rules.max_dungeon_unit_size:
		return "Too big for a dungeon"
	return ""


## Why `unit` cannot stand at `anchor` (deploying it, or moving it there). Empty = it can.
func check_place(unit: StackState, anchor: Vector2i) -> String:
	if not get_units().has(unit):
		return "that unit is not in the army"
	var had := _anchors.duplicate()
	_anchors[unit.get_deploy_id()] = anchor
	var problem := BattleState.check_setup(make_setup())
	_anchors = had
	return problem


## Deploys or moves `unit`. Returns check_place(): empty = done.
func place(unit: StackState, anchor: Vector2i) -> String:
	var problem := check_place(unit, anchor)
	if problem.is_empty():
		_anchors[unit.get_deploy_id()] = anchor
	return problem


## Takes a unit out of the battle. False when it was not deployed.
func remove(unit: StackState) -> bool:
	return unit != null and _anchors.erase(unit.get_deploy_id())


func clear() -> void:
	_anchors.clear()


func check_commander(anchor: Vector2i) -> String:
	var had := commander_anchor
	commander_anchor = anchor
	# AUTO_ANCHOR would let BattleState pick a place; here it is just a bad tile.
	var problem := "outside the deployment zone" if anchor == BattleState.AUTO_ANCHOR \
		else BattleState.check_setup(make_setup())
	commander_anchor = had
	return problem


## Moves the commander. Returns check_commander(): empty = done.
func move_commander(anchor: Vector2i) -> String:
	var problem := check_commander(anchor)
	if problem.is_empty():
		commander_anchor = anchor
	return problem


## At least one unit must be picked, unless none of the army could fight here.
func can_fight() -> bool:
	if not _anchors.is_empty():
		return true
	return get_units().all(func(unit: StackState) -> bool: return not unavailable_reason(unit).is_empty())


## The deployed units in the order of get_units(), for GameState.begin_battle().
func get_placements() -> Array[BattleState.Placement]:
	var placements: Array[BattleState.Placement] = []
	for unit in get_units():
		if is_deployed(unit):
			var placement := BattleState.Placement.new()
			placement.source = unit
			placement.anchor = _anchors[unit.get_deploy_id()]
			placements.append(placement)
	return placements


## The layout as a battle Setup without cards (a fresh Rng: the game's dice are not touched).
func make_setup() -> BattleState.Setup:
	var config := BattleState.Setup.new()
	config.arena = arena
	config.rules = rules
	config.rng = Rng.new()
	config.commander = commander
	config.commander_anchor = commander_anchor
	config.placements = get_placements()
	config.enemies = enemies
	config.is_plan = is_plan
	return config


## The battlefield as it would look now, set up but not started: what the screen draws. Unit ids are
## BattleState's: commander first, then get_placements() in order, then the enemies.
func make_preview() -> BattleState:
	var preview := BattleState.new()
	return preview if preview.setup(make_setup()) else null
