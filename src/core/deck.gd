class_name Deck
extends RefCounted
## The combat deck for one battle: draw pile, hand, discard pile and energy. Built from the
## equipped cards only. Cards are tracked by CardCollection instance id. Card count is conserved:
## draw pile + hand + discard = cards in the deck (size()), always.
## Each round [PLACEHOLDER]: discard the hand, draw RulesConfig.hand_size, energy = energy_per_round
## (energy does not carry over between rounds).
## Empty draw pile: shuffle the discard pile into it (with the game Rng).
## The top of the draw pile is index 0: draw() takes draw_pile[0].
## Deck only moves cards and spends energy. What a card does is CardEffects' job.
## Owned by CombatState from M3-T3, and by BattleState in the v2 battle, which deals a hand per commander turn
## instead (deal_hand) and leaves what a card does to BattleCards.

const EVENT_CARD_SPENT := &"card_spent" # instance_id, card_id, cost, energy (left after paying)

var draw_pile: Array[int] = []
var hand: Array[int] = []
var discard_pile: Array[int] = []
var energy: int = 0
var next_hand_bonus: int = 0 ## Extra cards the next deal_hand() draws (v2 draw cards).
var _card_data: Dictionary[int, CardData] = {} ## Instance id -> definition.


## Builds and shuffles the draw pile from the collection's equipped cards. Anything from an
## earlier build is cleared first and energy goes to 0. Equipped cards whose card id is not in
## `cards` are left out with an error (a broken save or a deleted card file must not crash a battle).
## Cards are taken in ascending instance id order before the shuffle, so a seed fixes the order.
func build(collection: CardCollection, cards: DataCatalog, rng: Rng) -> void:
	draw_pile.clear()
	hand.clear()
	discard_pile.clear()
	_card_data.clear()
	energy = 0
	next_hand_bonus = 0
	if collection == null or cards == null or rng == null:
		push_error("Deck.build: collection, cards and rng are all required (got %s %s %s)" % [collection, cards, rng])
		return
	for instance_id in collection.get_equipped_ids():
		var card_id := collection.get_card_id(instance_id)
		var card := cards.get_by_id(card_id) as CardData
		if card == null:
			push_error("Deck.build: card '%s' (instance %d) is not in the card catalog" % [card_id, instance_id])
			continue
		_card_data[instance_id] = card
		draw_pile.append(instance_id)
	rng.shuffle(draw_pile)


## Round start: discard the hand, draw RulesConfig.hand_size cards, set energy to energy_per_round.
func start_round(rules: RulesConfig, rng: Rng) -> void:
	if rules == null:
		push_error("Deck.start_round: rules is null")
		return
	discard_hand()
	draw(rules.hand_size, rng)
	energy = rules.energy_per_round


## Moves every card in hand to the discard pile (unplayed cards at round end).
func discard_hand() -> void:
	discard_pile.append_array(hand)
	hand.clear()


## Draws up to `count` cards, reshuffling the discard pile when the draw pile runs out.
## Returns how many were drawn (fewer if every other card is already in hand).
func draw(count: int, rng: Rng) -> int:
	if count < 0:
		push_error("Deck.draw: count must not be negative (got %d)" % count)
		return 0
	var drawn := 0
	while drawn < count:
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				break
			if not _reshuffle(rng):
				break
		hand.append(draw_pile.pop_front())
		drawn += 1
	return drawn


## True if the card is in hand and energy covers its cost (arena checks are CardEffects').
func can_afford(instance_id: int) -> bool:
	if not hand.has(instance_id):
		return false
	var card := get_card(instance_id)
	return card != null and energy >= card.cost


## Spends the card's cost and moves it from hand to the discard pile. Fails without changes if
## the card is not in hand (ERR_NOT_IN_HAND) or energy is too low (ERR_NOT_ENOUGH_ENERGY).
func spend(instance_id: int) -> ActionResult:
	if not hand.has(instance_id):
		return ActionResult.failure(ActionResult.ERR_NOT_IN_HAND)
	var card := get_card(instance_id)
	if energy < card.cost:
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_ENERGY)
	energy -= card.cost
	hand.erase(instance_id)
	discard_pile.append(instance_id)
	var events: Array[Dictionary] = [{
		"type": EVENT_CARD_SPENT,
		"instance_id": instance_id,
		"card_id": card.id,
		"cost": card.cost,
		"energy": energy,
	}]
	return ActionResult.success(events)


## Definition of a card in this deck, or null if the instance is not in it.
func get_card(instance_id: int) -> CardData:
	return _card_data.get(instance_id, null)


## True when the instance is in this deck (in any pile).
func has_card(instance_id: int) -> bool:
	return _card_data.has(instance_id)


## Cards in this deck, set by build(). total_cards() always equals this.
func size() -> int:
	return _card_data.size()


func total_cards() -> int:
	return draw_pile.size() + hand.size() + discard_pile.size()


func _reshuffle(rng: Rng) -> bool:
	if rng == null:
		push_error("Deck.draw: the draw pile is empty and there is no rng to reshuffle the discard pile")
		return false
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	rng.shuffle(draw_pile)
	return true


# --- Phase 2 hands (ROADMAP 4b.4.4). start_round() above stays for the v1 CombatState until M14-T1.


## The hand of a new commander turn: discard the old one, draw `hand_size` plus next_hand_bonus (which is then used
## up), energy = `max_energy` (unspent energy is lost).
func deal_hand(hand_size: int, max_energy: int, rng: Rng) -> void:
	if hand_size < 0 or rng == null:
		push_error("Deck.deal_hand: needs a hand size of 0 or more and an rng (got %d, %s)" % [hand_size, rng])
		return
	discard_hand()
	draw(hand_size + next_hand_bonus, rng)
	next_hand_bonus = 0
	energy = maxi(max_energy, 0)
