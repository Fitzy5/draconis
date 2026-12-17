extends RefCounted
## Test helper (M5-T4): ends a started CombatState with a chosen outcome through real actions.
## Victory: heroes WAIT until a hero's turn, then every enemy is knocked to 0 HP and that hero WAITs, so the
## battle ends when the turn ends (CombatState's own check). Defeat: the same with the sides swapped
## (heroes knocked out, then an enemy WAITs). Hero HP otherwise stays as it was when the battle started,
## apart from `hero_damage` (unit id -> damage) dealt at the chosen moment, so tests know the exact HP.


static func win(combat: CombatState, hero_damage: Dictionary = {}) -> void:
	_finish(combat, true, hero_damage)


static func lose(combat: CombatState) -> void:
	_finish(combat, false, {})


static func _finish(combat: CombatState, heroes_win: bool, hero_damage: Dictionary) -> void:
	var guard := 0
	while not combat.is_over() and guard < 200:
		guard += 1
		var active := combat.get_active_unit()
		if active.is_hero() == heroes_win:
			for hero_id: int in hero_damage:
				combat.units[hero_id].take_damage(hero_damage[hero_id])
			var losers := Ids.SIDE_ENEMY if heroes_win else Ids.SIDE_HERO
			for unit in combat.get_units_on_side(losers):
				unit.take_damage(unit.current_hp)
		var result := combat.apply_action(CombatAction.wait(active.unit_id))
		assert(result.ok, "WAIT was refused: %s" % result.error)
