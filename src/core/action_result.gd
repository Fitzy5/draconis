class_name ActionResult
extends RefCounted
## What every state-changing call in core returns (combat actions, card plays, overworld moves).
## A failed action never changes state: `ok` is false and `error` says why (one of the ERR_ ids).
## A successful action lists the events it produced, in order, for the view to animate.

const ERR_NONE := &""
const ERR_BATTLE_OVER := &"battle_over"
const ERR_NOT_ACTIVE_UNIT := &"not_active_unit"
const ERR_UNIT_DOWN := &"unit_down"
const ERR_COMMANDER_DOWN := &"commander_down" # commander cards are locked for the rest of the battle
const ERR_UNKNOWN_UNIT := &"unknown_unit"
const ERR_ALREADY_MOVED := &"already_moved"
const ERR_ALREADY_ACTED := &"already_acted" # this was already done this turn
const ERR_NO_ACTIONS := &"no_actions" # no action left this turn
const ERR_TILE_UNREACHABLE := &"tile_unreachable"
const ERR_OUT_OF_RANGE := &"out_of_range"
const ERR_INVALID_TARGET := &"invalid_target"
const ERR_CARD_LIMIT := &"card_limit" # v2: the commander played every card it may play this turn
const ERR_NOT_IN_HAND := &"not_in_hand"
const ERR_NOT_ENOUGH_MANA := &"not_enough_mana"
const ERR_ARENA_BLOCKED := &"arena_blocked"
const ERR_NO_USES_LEFT := &"no_uses_left" # the ability was used as often as it can be this battle
const ERR_NOT_ENOUGH_STAMINA := &"not_enough_stamina"
const ERR_NOT_ENOUGH_GOLD := &"not_enough_gold"
const ERR_NOT_AVAILABLE := &"not_available" # fewer creatures for sale than asked for
const ERR_ARMY_FULL := &"army_full" # a new stack past army_max_stacks
const ERR_TOWN_LEVEL := &"town_level" # the Town Hall needs a higher level first
const ERR_BARRACKS_LEVEL := &"barracks_level" # the barracks needs a higher level first
const ERR_NOT_BUILT := &"not_built" # the settlement does not have the building for it
const ERR_INVALID_ACTION := &"invalid_action"

var ok: bool = false
var error: StringName = ERR_NONE
var events: Array[Dictionary] = []


static func success(produced_events: Array[Dictionary] = []) -> ActionResult:
	var result := ActionResult.new()
	result.ok = true
	result.events = produced_events
	return result


static func failure(reason: StringName) -> ActionResult:
	var result := ActionResult.new()
	result.ok = false
	result.error = reason
	return result
