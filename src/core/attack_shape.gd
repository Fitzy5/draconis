class_name AttackShape
extends RefCounted
## Mass and concentrated attacks: the shape a creature stack learns at its last level (StackState.get_shape). Stateless,
## no dice. Slash units learn mass, blunt units concentrated, and the player picks one of the two for piercing units.
##   mass:         the target takes the whole hit, every other enemy in a cone behind and beside it cone_share of it.
##                 The cone opens from the attacker towards the target and is as long as its range, at most
##                 cone_max_length tiles. Friends in it are not hit.
##   concentrated: more damage to the one target, and part of its DEF does not count (Damage).
## A retaliation never has a shape.

const EDGE_TOLERANCE := 0.01 ## Radians: a tile exactly on the edge of the cone is in it.


## The shapes units of this type can learn. Two = the player picks. None for heroes and the commander.
static func choices(type: UnitTypeData) -> Array[StringName]:
	if type == null or type.kind != Ids.UNIT_KIND_CREATURE:
		return []
	match type.damage_type:
		Ids.DAMAGE_PIERCING:
			return [Ids.SHAPE_MASS, Ids.SHAPE_CONCENTRATED]
		Ids.DAMAGE_SLASH:
			return [Ids.SHAPE_MASS]
		Ids.DAMAGE_BLUNT:
			return [Ids.SHAPE_CONCENTRATED]
	return []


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


## What an enemy in the cone takes when the main target was hit for `amount`: its share, with its own DEF, weaknesses and
## resistances in place of the target's.
static func cone_amount(attacker: StackState, target: StackState, other: StackState, amount: float,
		rules: RulesConfig) -> float:
	return amount * rules.cone_share * _taken(attacker, other, rules) / _taken(attacker, target, rules)


static func _taken(attacker: StackState, stack: StackState, rules: RulesConfig) -> float:
	return Damage.stack_attack_mod(attacker.get_stat(Ids.STAT_ATK), stack.get_stat(Ids.STAT_DEF), rules) \
		* Damage.type_multiplier(attacker, stack, rules)
