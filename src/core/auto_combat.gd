class_name AutoCombat
extends RefCounted
## Settles a battle from army power instead of playing it (ROADMAP 4b.4.9). Stateless.
##   r      = player_power / enemy_power
##   p_win  = r^2 / (r^2 + 1)
##   winner = Rng.chance(p_win)
##   winner loses clamp(loss_scale * (loser / winner)^loss_exponent, loss_min, loss_max) of its total
##   HP, spread over its stacks in proportion to their power, whole creatures removed; the commander
##   loses the same share of HP (at least 1 HP left after a win). The loser loses everything.
## Works on a BattleState, fresh (right after setup) or in progress, and ends it: the result then goes
## through BattleState.get_result() and GameState.apply_battle_result() like a played battle, so there
## is one write-back path. New: there is no v1 equivalent.


## What happened, for the result screen (losses per stack are also in the BattleState afterwards).
class Result:
	extends RefCounted
	var p_win: float = 0.0 ## The odds shown before the player confirmed.
	var player_won: bool = false
	var losses: Dictionary[int, int] = {} ## Battle unit id -> creatures lost (both sides).
	var commander_hp_lost: int = 0


## r^2 / (r^2 + 1). 0 when the player has no power, 1 when the enemy has none.
static func win_chance(player_power: float, enemy_power: float) -> float:
	# STUB M9-T1 -> M10-T7
	push_error("STUB M9-T1: AutoCombat.win_chance (done in M10-T7) %f %f" % [player_power, enemy_power])
	return 0.0


## Share of total HP the winner loses.
static func winner_loss_fraction(winner_power: float, loser_power: float, rules: RulesConfig) -> float:
	# STUB M9-T1 -> M10-T7
	push_error("STUB M9-T1: AutoCombat.winner_loss_fraction (done in M10-T7) %f %f %s" % [winner_power, loser_power, rules])
	return 0.0


## The odds for the battle as it stands, without rolling.
static func preview(battle: BattleState) -> float:
	# STUB M9-T1 -> M10-T7
	push_error("STUB M9-T1: AutoCombat.preview (done in M10-T7) %s" % battle)
	return 0.0


## Rolls the winner with the battle's Rng, applies the losses to the battle's stacks and ends it.
static func resolve(battle: BattleState) -> Result:
	# STUB M9-T1 -> M10-T7
	push_error("STUB M9-T1: AutoCombat.resolve (done in M10-T7) %s" % battle)
	return null
