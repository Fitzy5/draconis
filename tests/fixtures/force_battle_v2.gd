extends RefCounted
## Test helpers for the v2 battle (M11-T4): get through the deployment screen, and end a started BattleState
## with a chosen outcome. Victory: defend until a player unit's turn, knock out every enemy and let it defend,
## so BattleState's own check ends the battle. Defeat: the same with the sides swapped.


## Deploys every unit of the army that finds room and presses Fight. Returns the started battle.
static func fight(view: DeploymentView) -> BattleState:
	deploy(view)
	return view.confirm()


static func deploy(view: DeploymentView) -> void:
	var deployment := view.deployment
	for unit in deployment.get_units():
		if deployment.get_deployed_count() >= deployment.get_slots():
			return
		if not deployment.unavailable_reason(unit).is_empty():
			continue
		var placed := false
		for x in view.content.rules.deploy_columns:
			for y in view.preview.grid.height:
				if not placed and deployment.check_place(unit, Vector2i(x, y)).is_empty():
					placed = view.place(unit, Vector2i(x, y))


static func win(battle: BattleState) -> void:
	_finish(battle, Ids.SIDE_HERO)


static func lose(battle: BattleState) -> void:
	_finish(battle, Ids.SIDE_ENEMY)


static func _finish(battle: BattleState, winner: StringName) -> void:
	for i in 500:
		if battle.is_battle_over:
			return
		var active := battle.get_active_stack()
		if active.side == winner:
			var loser := Ids.SIDE_ENEMY if winner == Ids.SIDE_HERO else Ids.SIDE_HERO
			for stack in battle.get_stacks_on_side(loser):
				stack.take_damage(stack.get_total_hp())
		var result := battle.apply_action(CombatAction.defend(active.unit_id))
		assert(result.ok, "DEFEND was refused: %s" % result.error)
