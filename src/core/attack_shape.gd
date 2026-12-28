class_name AttackShape
extends RefCounted
## Mass and concentrated attacks: a trait of the highest rarity gives a creature stack its shape (StackState.get_shape).
## Stateless, no dice. Slash units can learn mass, blunt units concentrated, piercing units one of the two.
##   mass:         the target takes the whole hit, every other enemy in a cone behind and beside it cone_share of it.
##                 The cone opens from the attacker towards the target and is as long as its range, at most
##                 cone_max_length tiles. Friends in it are not hit.
##   concentrated: more damage to the one target, and part of its resistance does not count (Damage).
## A retaliation never has a shape.

const EDGE_TOLERANCE := 0.01 ## Radians: a tile exactly on the edge of the cone is in it.


## The other enemies a mass attack on `target` from this place also hits, ascending by id. Empty for any other attack.
static func cone_targets(battle: BattleState, attacker: StackState, from: Vector2i, target: StackState) -> Array[StackState]:
	if attacker.get_shape(battle.rules) != Ids.SHAPE_MASS:
		return []
	var size := attacker.type.size
	var length := mini(attacker.get_reach(), battle.rules.cone_max_length)
	var origin := Grid.footprint_center(from, size)
	var aim := Grid.footprint_center(target.anchor, target.type.size) - origin
	var half_angle := deg_to_rad(battle.rules.cone_half_angle) + EDGE_TOLERANCE
	return battle.get_stacks_on_side(target.side).filter(func(other: StackState) -> bool:
		return other != target \
			and battle.grid.footprint_distance(from, size, other.anchor, other.type.size) <= length \
			and battle.grid.footprint_tiles(other.anchor, other.type.size).any(func(tile: Vector2i) -> bool:
				return absf(aim.angle_to(Hex.center(tile) - origin)) <= half_angle))


## What an enemy in the cone takes of a hit (Damage.Result.unresisted), by damage type: its share, less its own resistances.
static func cone_amounts(attacker: StackState, other: StackState, unresisted: float, rules: RulesConfig) -> Array[float]:
	var share := maxf(rules.cone_share, attacker.get_perk(SkillData.PERK_CONE_SHARE) / 100.0)
	return Damage.split_by_type(attacker, other, unresisted * share, rules)
