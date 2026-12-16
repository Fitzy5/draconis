class_name CardCollection
extends RefCounted
## The cards the party owns, kept between battles (part of GameState, saved).
## Each owned card is an instance with its own id, pointing at a CardData id, so the party can
## own two copies of the same card. `equipped` lists the instance ids that form the combat deck.
## Placeholder rule: every card added is equipped automatically and there is no equip limit.
## The separate `equipped` list is where a limit will be added later.
## Implemented in M3-T1.

var _cards: Dictionary[int, StringName] = {} ## Instance id -> CardData id.
var equipped: Array[int] = [] ## Instance ids in the combat deck.
var _next_instance_id: int = 1


## Adds a looted card (and equips it, for now). Returns its new instance id.
func add_card(card_id: StringName) -> int:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: CardCollection.add_card (done in M3-T1) got %s" % card_id)
	return -1


## Removes an owned card (and un-equips it). Returns false if it is not owned.
func remove_card(instance_id: int) -> bool:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: CardCollection.remove_card (done in M3-T1) got %d" % instance_id)
	return false


func equip(instance_id: int) -> bool:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: CardCollection.equip (done in M3-T1) got %d" % instance_id)
	return false


func unequip(instance_id: int) -> bool:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: CardCollection.unequip (done in M3-T1) got %d" % instance_id)
	return false


func is_equipped(instance_id: int) -> bool:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: CardCollection.is_equipped (done in M3-T1) got %d" % instance_id)
	return false


## CardData id of an owned card, or &"" if not owned.
func get_card_id(instance_id: int) -> StringName:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: CardCollection.get_card_id (done in M3-T1) got %d" % instance_id)
	return &""


## Every owned instance id, ascending.
func get_instance_ids() -> Array[int]:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: CardCollection.get_instance_ids (done in M3-T1)")
	return []


func size() -> int:
	return _cards.size()
