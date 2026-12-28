class_name ArmyTactics
extends RefCounted
## The formation the army takes at the start of every battle: a ready-made one (FormationData), one the player arranged,
## or none (the player deploys by hand). Owned by GameState and saved. It only fills in a Deployment, so every place it
## gives follows the rules of a battle, and the player can still change it before the fight.

const BY_HAND := &"" ## `chosen` when no formation is used.
const OWN_IDS: Array[StringName] = [&"own_1", &"own_2", &"own_3"] ## The formations the player can arrange.
const COMMANDER := &"commander" ## The commander's key in a layout, whatever its unit type.

var chosen: StringName = BY_HAND ## Id of a FormationData, one of OWN_IDS that is in `own`, or BY_HAND.
## The player's own formations: id (OWN_IDS) -> arena (Ids.ARENAS) -> {unit id (StackState.get_deploy_id) or COMMANDER: anchor (Vector2i)}.
var own: Dictionary[StringName, Dictionary] = {}


static func is_own(formation_id: StringName) -> bool:
	return OWN_IDS.has(formation_id)


## The formations there are to choose from: every ready-made one, then the player's own.
func get_choices(content: Content) -> Array[StringName]:
	var choices: Array[StringName] = []
	for formation in content.get_formations():
		choices.append(formation.id)
	for own_id in OWN_IDS:
		if own.has(own_id):
			choices.append(own_id)
	return choices


static func get_formation_name(formation_id: StringName, content: Content) -> String:
	if formation_id == BY_HAND:
		return "By hand"
	if is_own(formation_id):
		return "My formation %d" % (OWN_IDS.find(formation_id) + 1)
	return (content.formations.get_by_id(formation_id) as FormationData).display_name


## False (nothing changes) for a formation that does not exist.
func choose(formation_id: StringName, content: Content) -> bool:
	if formation_id != BY_HAND and not get_choices(content).has(formation_id):
		return false
	chosen = formation_id
	return true


## Starts one of the player's own formations as a copy of the chosen one (the first ready-made one when there is none), for
## every arena, and chooses it.
func start_own(own_id: StringName, army: Army, commander: CommanderState, content: Content) -> void:
	if not is_own(own_id) or own.has(own_id):
		return
	if chosen == BY_HAND:
		chosen = content.get_formations()[0].id
	var layouts := {}
	for arena in Ids.ARENAS:
		var plan := Deployment.create_plan(arena, army, commander, content.rules)
		if plan == null:
			return
		apply(plan, content)
		layouts[arena] = _read_layout(plan)
	own[own_id] = layouts
	chosen = own_id


## Forgets one of the player's own formations.
func forget_own(own_id: StringName) -> void:
	own.erase(own_id)
	if chosen == own_id:
		chosen = BY_HAND


## Keeps a layout as the player's own formation for its arena. A unit that cannot be placed now (all lost, or not in the army
## any more) keeps the place it had.
func store_own(own_id: StringName, deployment: Deployment) -> void:
	var before: Dictionary = own[own_id].get(deployment.arena, {})
	var layout := _read_layout(deployment)
	for key: StringName in before:
		var unit := deployment.army.find_unit(key)
		if key != COMMANDER and (unit == null or not deployment.unavailable_reason(unit).is_empty()):
			layout[key] = before[key]
	own[own_id][deployment.arena] = layout


static func _read_layout(deployment: Deployment) -> Dictionary:
	var layout := {COMMANDER: deployment.commander_anchor}
	for unit in deployment.get_units():
		if unit.faction == &"" and deployment.is_deployed(unit):
			layout[unit.get_deploy_id()] = deployment.get_anchor(unit)
	return layout


## Lines the army up in the chosen formation. The layout stays as it is when that is BY_HAND.
## A ready-made formation takes the units that are deployed already, then the strongest ones, as many as may fight. One of the
## player's own takes exactly the units in it. Allies always come along.
func apply(deployment: Deployment, content: Content) -> void:
	if chosen == BY_HAND:
		return
	if is_own(chosen):
		_restore(deployment, own[chosen].get(deployment.arena, {}))
	else:
		_line_up(deployment, content.formations.get_by_id(chosen) as FormationData)


func _restore(deployment: Deployment, layout: Dictionary) -> void:
	deployment.clear()
	if layout.has(COMMANDER):
		deployment.move_commander(layout[COMMANDER])
	for unit in deployment.get_units():
		if unit.faction == &"" and layout.has(unit.get_deploy_id()):
			deployment.place(unit, layout[unit.get_deploy_id()])
	for ally in deployment.allies:
		_place_near(deployment, ally, 0 if ally.type.is_ranged() else deployment.rules.deploy_columns - 1, 0.5)


func _line_up(deployment: Deployment, formation: FormationData) -> void:
	var units := _pick_units(deployment)
	deployment.clear()
	for anchor in _anchors_near(deployment, deployment.commander.type.size, formation.commander_column, formation.commander_height):
		if deployment.move_commander(anchor).is_empty():
			break
	var front: Array[StackState] = []
	var back: Array[StackState] = []
	for unit in units:
		var stands_back := unit.type.is_ranged() or unit.type.kind == Ids.UNIT_KIND_CHAMPION
		(back if stands_back else front).append(unit)
	for i in front.size():
		_place_near(deployment, front[i], formation.front_column, FormationData.get_height(formation.front_rows, i, front.size()))
	for i in back.size():
		_place_near(deployment, back[i], formation.back_column, FormationData.get_height(formation.back_rows, i, back.size()))


## Who fights, big units first, because they find a place less easily.
static func _pick_units(deployment: Deployment) -> Array[StackState]:
	var able := deployment.get_units().filter(func(unit: StackState) -> bool: return deployment.unavailable_reason(unit).is_empty())
	var rank := func(unit: StackState) -> float:
		return INF if deployment.is_deployed(unit) else PowerRating.stack_power(unit, deployment.rules)
	able.sort_custom(func(a: StackState, b: StackState) -> bool: return rank.call(a) > rank.call(b))
	var stacks := deployment.get_stack_places()
	var heroes := deployment.get_hero_places()
	var picked: Array[StackState] = []
	for unit: StackState in able:
		if unit.faction == &"":
			if unit.type.kind == Ids.UNIT_KIND_CHAMPION:
				heroes -= 1
				if heroes < 0:
					continue
			else:
				stacks -= 1
				if stacks < 0:
					continue
		picked.append(unit)
	picked.sort_custom(func(a: StackState, b: StackState) -> bool:
		return a.type.size > b.type.size if a.type.size != b.type.size else able.find(a) < able.find(b))
	return picked


static func _place_near(deployment: Deployment, unit: StackState, column: int, height: float) -> void:
	for anchor in _anchors_near(deployment, unit.type.size, column, height):
		if deployment.place(unit, anchor).is_empty():
			return


## The anchors of the deployment zone, the best for that column and height (0 to 1) first: another column is the last resort.
static func _anchors_near(deployment: Deployment, size: int, column: int, height: float) -> Array[Vector2i]:
	var rows := deployment.rules.get_battle_grid_size(deployment.arena).y
	var wanted := height * Hex.grid_size(1, rows).y
	var costs: Dictionary[Vector2i, float] = {}
	for x in deployment.rules.deploy_columns:
		for y in rows:
			var anchor := Vector2i(x, y)
			costs[anchor] = absi(x - column) * rows + absf(Grid.footprint_center(anchor, size).y - wanted)
	var anchors: Array[Vector2i] = costs.keys()
	anchors.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a < b if is_equal_approx(costs[a], costs[b]) else costs[a] < costs[b])
	return anchors
