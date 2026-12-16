class_name Deck
extends RefCounted
## The combat deck for one battle: draw pile, hand, discard pile and energy. Built from the
## equipped cards only. Cards are tracked by CardCollection instance id. Card count is conserved:
## draw pile + hand + discard = cards in the deck, always.
## Each round [PLACEHOLDER]: discard the hand, draw RulesConfig.hand_size, energy = energy_per_round.
## Empty draw pile: shuffle the discard pile into it (with the game Rng).
## Deck only moves cards and spends energy. What a card does is CardEffects' job.
## Owned by CombatState from M3-T3. Implemented in M3-T1.

var draw_pile: Array[int] = []
var hand: Array[int] = []
var discard_pile: Array[int] = []
var energy: int = 0
var _card_data: Dictionary[int, CardData] = {} ## Instance id -> definition.


## Builds and shuffles the draw pile from the collection's equipped cards.
func build(collection: CardCollection, cards: DataCatalog, rng: Rng) -> void:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: Deck.build (done in M3-T1) got %s %s %s" % [collection, cards, rng])


## Round start: discard the hand, draw a new one, refill energy.
func start_round(rules: RulesConfig, rng: Rng) -> void:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: Deck.start_round (done in M3-T1) got %s %s" % [rules, rng])


## Draws up to `count` cards, reshuffling the discard pile when the draw pile runs out.
## Returns how many were drawn (fewer if the whole deck is in hand).
func draw(count: int, rng: Rng) -> int:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: Deck.draw (done in M3-T1) got %d %s" % [count, rng])
	return 0


## True if the card is in hand and energy covers its cost (arena checks are CardEffects').
func can_afford(instance_id: int) -> bool:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: Deck.can_afford (done in M3-T1) got %d" % instance_id)
	return false


## Spends the card's cost and moves it from hand to the discard pile. Fails without changes if
## the card is not in hand or energy is too low.
func spend(instance_id: int) -> ActionResult:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: Deck.spend (done in M3-T1) got %d" % instance_id)
	return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)


func get_card(instance_id: int) -> CardData:
	# STUB M1-T1 -> M3-T1
	push_error("STUB M1-T1: Deck.get_card (done in M3-T1) got %d" % instance_id)
	return null


func total_cards() -> int:
	return draw_pile.size() + hand.size() + discard_pile.size()
