class_name BattleRewards
extends RefCounted
## What a finished battle gives the party, worked out from CombatState.Result for the result screen.
## Victory: the gold_reward and xp_reward of every defeated enemy (numbers from data/enemies/*.tres).
## Defeat: nothing (a party wipe reloads the last save, ROADMAP section 1).
## [PLACEHOLDER] XP is only shown; nothing spends it until levelling exists. Looted cards are rolled by
## M5-T4 when the battle hands back to the overworld, so they are not part of this summary.

var won: bool = false
var gold: int = 0
var xp: int = 0
var enemies_defeated: int = 0
var rounds: int = 0
var heroes_standing: int = 0 ## Heroes with HP above 0 at the end.
var heroes_total: int = 0


## Builds the summary from a finished battle's result. A null result (battle not over) gives null.
static func from_result(result: CombatState.Result) -> BattleRewards:
	if result == null:
		push_error("BattleRewards.from_result: no result (is the battle over?)")
		return null
	var rewards := BattleRewards.new()
	rewards.won = result.outcome == Ids.SIDE_HERO
	rewards.rounds = result.rounds
	rewards.enemies_defeated = result.defeated_enemies.size()
	rewards.heroes_total = result.hero_hp.size()
	for hero_id: int in result.hero_hp:
		if result.hero_hp[hero_id] > 0:
			rewards.heroes_standing += 1
	if rewards.won:
		for enemy: EnemyData in result.defeated_enemies:
			rewards.gold += enemy.gold_reward
			rewards.xp += enemy.xp_reward
	return rewards
