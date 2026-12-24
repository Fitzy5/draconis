class_name CombatAction
extends RefCounted
## One command for BattleState.apply_action(). Sent by the battle scene (player input),
## by BattleAI, and by test drivers. It is only a request: BattleState validates it.
## What a turn may hold is described at the top of BattleState.

const MOVE := &"move"
const ATTACK := &"attack"
const DEFEND := &"defend"
const WAIT := &"wait"
const ABILITY := &"ability"
const END_TURN := &"end_turn" ## Leaves what is left of the turn unused.
const TYPES: Array[StringName] = [MOVE, ATTACK, DEFEND, WAIT, ABILITY, END_TURN]

var type: StringName = &""
var unit_id: int = -1 ## Who acts.
## MOVE: destination tile. ABILITY: the tile an area is centred on ((-1, -1) = none chosen).
var tile := Vector2i.ZERO
var target_id: int = -1 ## ATTACK: unit attacked. ABILITY: the chosen unit (ignored for all_* targets).
var ability_id: StringName = &"" ## ABILITY: id of one of the unit's abilities (UnitTypeData.abilities).


static func move(actor_id: int, destination: Vector2i) -> CombatAction:
	var action := CombatAction.new()
	action.type = MOVE
	action.unit_id = actor_id
	action.tile = destination
	return action


static func attack(actor_id: int, target_unit_id: int) -> CombatAction:
	var action := CombatAction.new()
	action.type = ATTACK
	action.unit_id = actor_id
	action.target_id = target_unit_id
	return action


static func ability(actor_id: int, used_ability_id: StringName, target_unit_id: int = -1,
		target_tile: Vector2i = Vector2i(-1, -1)) -> CombatAction:
	var action := CombatAction.new()
	action.type = ABILITY
	action.unit_id = actor_id
	action.ability_id = used_ability_id
	action.target_id = target_unit_id
	action.tile = target_tile
	return action


static func defend(actor_id: int) -> CombatAction:
	var action := CombatAction.new()
	action.type = DEFEND
	action.unit_id = actor_id
	return action


static func wait(actor_id: int) -> CombatAction:
	var action := CombatAction.new()
	action.type = WAIT
	action.unit_id = actor_id
	return action


static func end_turn(actor_id: int) -> CombatAction:
	var action := CombatAction.new()
	action.type = END_TURN
	action.unit_id = actor_id
	return action


## True for the actions that end the unit's turn whatever it has left. After any other one BattleState ends it when
## nothing is left to do.
func ends_turn() -> bool:
	return type in [DEFEND, WAIT, END_TURN]


## Plain dictionary form, for logs and test messages. ability_id is only listed for ABILITY.
func to_dict() -> Dictionary:
	var result := {"type": type, "unit_id": unit_id, "tile": tile, "target_id": target_id}
	if type == ABILITY:
		result["ability_id"] = ability_id
	return result
