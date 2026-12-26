class_name Deck
extends RefCounted
## The combat deck for one battle: draw pile, hand, discard pile and mana. Built from the
## equipped cards only. Cards are tracked by CardCollection instance id. Card count is conserved:
## draw pile + hand + discard = cards in the deck (size()), always.
## Each commander turn (ROADMAP 4b.4.4): deal_hand() discards the old hand and draws a new one, and
## gain_mana() adds to the mana that is left.
## Empty draw pile: shuffle the discard pile into it (with the game Rng), unless is_last_time.
## The top of the draw pile is index 0: draw() takes draw_pile[0].
## Deck only moves cards and spends mana. What a card does is BattleCards' job. Owned by BattleState.

const EVENT_CARD_SPENT := &"card_spent" # instance_id, card_id, cost, mana (left after paying)

var draw_pile: Array[int] = []
var hand: Array[int] = []
var discard_pile: Array[int] = []
var mana: int = 0
var next_hand_bonus: int = 0 ## Extra cards the next deal_hand() draws (draw cards).
var is_last_time := false ## The discard pile stays where it is: every card comes at most once more.
var _card_data: Dictionary[int, CardData] = {} ## Instance id -> definition.


## Builds and shuffles the draw pile from the collection's equipped cards. Anything from an
## earlier build is cleared first and mana goes to 0. Equipped cards whose card id is not in
## `cards` are left out with an error (a broken save or a deleted card file must not crash a battle).
## Cards are taken in ascending instance id order before the shuffle, so a seed fixes the order.
## `skills` are what the commander has learned: cards it cannot use yet (SkillState.can_use) stay out, and the others may be
## better (improve_card). null = every card, as it is. They need `rules`.
func build(collection: CardCollection, cards: DataCatalog, rng: Rng, skills: SkillState = null,
		rules: RulesConfig = null) -> void:
	draw_pile.clear()
	hand.clear()
	discard_pile.clear()
	_card_data.clear()
	mana = 0
	next_hand_bonus = 0
	is_last_time = false
	if collection == null or cards == null or rng == null:
		push_error("Deck.build: collection, cards and rng are all required (got %s %s %s)" % [collection, cards, rng])
		return
	for instance_id in collection.get_equipped_ids():
		var card_id := collection.get_card_id(instance_id)
		var card := cards.get_by_id(card_id) as CardData
		if card == null:
			push_error("Deck.build: card '%s' (instance %d) is not in the card catalog" % [card_id, instance_id])
			continue
		if skills != null and not skills.can_use(card, rules):
			continue
		_card_data[instance_id] = card if skills == null else skills.improve_card(card, rules)
		draw_pile.append(instance_id)
	rng.shuffle(draw_pile)


## The hand of a new commander turn: discard the old one, draw `hand_size` plus next_hand_bonus (which is then used
## up). Mana is not touched.
func deal_hand(hand_size: int, rng: Rng) -> void:
	if hand_size < 0 or rng == null:
		push_error("Deck.deal_hand: needs a hand size of 0 or more and an rng (got %d, %s)" % [hand_size, rng])
		return
	discard_hand()
	draw(hand_size + next_hand_bonus, rng)
	next_hand_bonus = 0


## Adds mana to what is left, up to `max_mana`.
func gain_mana(amount: int, max_mana: int) -> void:
	if amount < 0:
		push_error("Deck.gain_mana: amount must not be negative (got %d)" % amount)
		return
	mana = maxi(mini(mana + amount, max_mana), 0)


## Takes the price of a hero's ability from the mana. The caller has checked that it is there.
func pay(cost: int) -> void:
	if cost < 0 or cost > mana:
		push_error("Deck.pay: cannot pay %d of %d mana" % [cost, mana])
		return
	mana -= cost


## Moves every card in hand to the discard pile (unplayed cards at the end of a turn).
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
			if discard_pile.is_empty() or is_last_time:
				break
			if not _reshuffle(rng):
				break
		hand.append(draw_pile.pop_front())
		drawn += 1
	return drawn


## True if the card is in hand and mana covers its cost (arena checks are BattleCards').
func can_afford(instance_id: int) -> bool:
	if not hand.has(instance_id):
		return false
	var card := get_card(instance_id)
	return card != null and mana >= card.cost


## Spends the card's cost and moves it from hand to the discard pile. Fails without changes if
## the card is not in hand (ERR_NOT_IN_HAND) or mana is too low (ERR_NOT_ENOUGH_MANA).
func spend(instance_id: int) -> ActionResult:
	if not hand.has(instance_id):
		return ActionResult.failure(ActionResult.ERR_NOT_IN_HAND)
	var card := get_card(instance_id)
	if mana < card.cost:
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_MANA)
	mana -= card.cost
	hand.erase(instance_id)
	discard_pile.append(instance_id)
	var events: Array[Dictionary] = [{
		"type": EVENT_CARD_SPENT,
		"instance_id": instance_id,
		"card_id": card.id,
		"cost": card.cost,
		"mana": mana,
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
