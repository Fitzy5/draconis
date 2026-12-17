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
