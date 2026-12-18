class_name CardCollection
extends RefCounted
## The cards the party owns, kept between battles (part of GameState, saved).
## Each owned card is an instance with its own id, pointing at a CardData id, so the party can
## own two copies of the same card. `equipped` lists the instance ids that form the combat deck.
## Placeholder rule: every card added is equipped automatically and there is no equip limit.
## The separate `equipped` list is where a limit will be added later: equip() is the one place
## that would refuse a card, and Deck.build() reads only `equipped`.
## Instance ids start at 1, only grow, and are never reused, even after remove_card().

var _cards: Dictionary[int, StringName] = {} ## Instance id -> CardData id.
var equipped: Array[int] = [] ## Instance ids in the combat deck, in the order they were equipped.
var _next_instance_id: int = 1


## Adds a looted card (and equips it, for now). Returns its new instance id, or -1 when card_id is empty.
## The id is not checked against the card catalog here (the collection never holds Content);
## Deck.build() reports an id it cannot find.
func add_card(card_id: StringName) -> int:
	if String(card_id).is_empty():
		push_error("CardCollection.add_card: card_id is empty")
		return -1
	var instance_id := _next_instance_id
	_next_instance_id += 1
	_cards[instance_id] = card_id
	equip(instance_id)
	return instance_id


## Removes an owned card (and un-equips it). Returns false if it is not owned.
func remove_card(instance_id: int) -> bool:
	if not _cards.has(instance_id):
		return false
	equipped.erase(instance_id)
	_cards.erase(instance_id)
	return true


## Puts an owned card in the combat deck. Returns true when this call equipped it; false when the
## card is not owned or is already equipped (nothing changes). An equip limit would refuse here.
func equip(instance_id: int) -> bool:
	if not _cards.has(instance_id) or equipped.has(instance_id):
		return false
	equipped.append(instance_id)
	return true


## Takes a card out of the combat deck but keeps it in the collection. Returns true when this call
## un-equipped it; false when the card is not owned or not equipped.
func unequip(instance_id: int) -> bool:
	if not _cards.has(instance_id) or not equipped.has(instance_id):
		return false
	equipped.erase(instance_id)
	return true


func is_equipped(instance_id: int) -> bool:
	return _cards.has(instance_id) and equipped.has(instance_id)


func owns(instance_id: int) -> bool:
	return _cards.has(instance_id)


## CardData id of an owned card, or &"" if not owned.
func get_card_id(instance_id: int) -> StringName:
	return _cards.get(instance_id, &"")


## Every owned instance id, ascending.
func get_instance_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_cards.keys())
	ids.sort()
	return ids


## Equipped instance ids that are owned, ascending. This is what Deck.build() uses, so the deck
## never depends on equip order and never holds a card the party does not own.
func get_equipped_ids() -> Array[int]:
	var ids: Array[int] = []
	for instance_id in equipped:
		if _cards.has(instance_id) and not ids.has(instance_id):
			ids.append(instance_id)
	ids.sort()
	return ids


## How many owned copies of a card type there are.
func count_of(card_id: StringName) -> int:
	var count := 0
	for owned_id: StringName in _cards.values():
		if owned_id == card_id:
			count += 1
	return count


func size() -> int:
	return _cards.size()


## The instance id the next added card will get (saved, so ids are never reused after a load).
func get_next_instance_id() -> int:
	return _next_instance_id


## Replaces the whole collection with a saved one (M7-T1): `cards` maps instance id -> CardData id,
## `equipped_ids` are owned instance ids in equip order, and the next new card gets `next_instance_id`.
## Returns false and changes nothing when an instance id is below 1 or not below next_instance_id, a card id
## is empty, or an equipped id is not owned or listed twice.
func restore(cards: Dictionary[int, StringName], equipped_ids: Array[int], next_instance_id: int) -> bool:
	for instance_id: int in cards:
		if instance_id < 1 or instance_id >= next_instance_id or String(cards[instance_id]).is_empty():
			push_error("CardCollection.restore: bad card %d -> '%s' (next id %d)" % [
				instance_id, cards[instance_id], next_instance_id])
			return false
	for i in equipped_ids.size():
		if not cards.has(equipped_ids[i]) or equipped_ids.find(equipped_ids[i]) != i:
			push_error("CardCollection.restore: equipped card %d is not owned or listed twice" % equipped_ids[i])
			return false
	_cards = cards.duplicate()
	equipped = equipped_ids.duplicate()
	_next_instance_id = next_instance_id
	return true


# --- Phase 2 champion slots (ROADMAP 4b.4.13). CardCollection stays the one owner of where a card is:
# a card slotted on a champion is not in the commander's deck (get_equipped_ids leaves it out from M10-T9).


## Moves an owned card into a champion's slots (at most `max_slots`). False when it changes nothing.
func slot_card(instance_id: int, champion_id: StringName, max_slots: int) -> bool:
	# STUB M9-T1 -> M10-T9
	push_error("STUB M9-T1: CardCollection.slot_card (done in M10-T9) %d %s %d" % [instance_id, champion_id, max_slots])
	return false


## Takes a card out of its champion slot (back to the commander's collection).
func unslot_card(instance_id: int) -> bool:
	# STUB M9-T1 -> M10-T9
	push_error("STUB M9-T1: CardCollection.unslot_card (done in M10-T9) %d" % instance_id)
	return false


## Instance ids slotted on that champion, ascending.
func get_slotted(champion_id: StringName) -> Array[int]:
	# STUB M9-T1 -> M10-T9
	push_error("STUB M9-T1: CardCollection.get_slotted (done in M10-T9) %s" % champion_id)
	return []


## The champion a card is slotted on, or &"".
func get_slot_owner(instance_id: int) -> StringName:
	# STUB M9-T1 -> M10-T9
	push_error("STUB M9-T1: CardCollection.get_slot_owner (done in M10-T9) %d" % instance_id)
	return &""
