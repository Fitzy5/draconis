class_name CombatAction
extends RefCounted
## One command for CombatState.apply_action(). Sent by the combat scene (player input),
## by EnemyAI, and by test drivers. It is only a request: CombatState validates it.
## A turn is: at most one MOVE, then exactly one of ATTACK, DEFEND or WAIT (which ends the turn).

const MOVE := &"move"
const ATTACK := &"attack"
const DEFEND := &"defend"
const WAIT := &"wait"
const TYPES: Array[StringName] = [MOVE, ATTACK, DEFEND, WAIT]

var type: StringName = &""
var unit_id: int = -1 ## Who acts.
var tile := Vector2i.ZERO ## MOVE: destination tile.
var target_id: int = -1 ## ATTACK: unit attacked.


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


## True for the actions that end the unit's turn.
func ends_turn() -> bool:
	return type != MOVE


## Plain dictionary form, for logs and test messages.
func to_dict() -> Dictionary:
	return {"type": type, "unit_id": unit_id, "tile": tile, "target_id": target_id}
