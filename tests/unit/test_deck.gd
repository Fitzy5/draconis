extends GutTest
# M3-T1: card collection, equipped loadout, combat deck and energy (ROADMAP section 2 "Cards").
# Acceptance:
#   - adding a looted card puts it in the collection and (for now) in `equipped`;
#   - the combat deck is built only from `equipped` (un-equip a card and it never appears in battle);
#   - draw 5 per round, 3 energy per round (RulesConfig.hand_size, energy_per_round);
#   - reshuffle when the draw pile is empty;
#   - card count is conserved (draw + hand + discard = deck size) after every step of a 30-round test;
#   - a card cannot be played without enough energy.
# Starter cards (data/cards, ROADMAP section 2 "Starter cards"): battle_cry 1, sunder 1, mend 1,
# fire_bolt 2, rally 2, quick_draw 1 (energy cost).

# Ten cards, like a new game: two copies of four cards, one of the other two.
const STARTER_TEN: Array[StringName] = [
	&"battle_cry", &"sunder", &"mend", &"fire_bolt", &"rally",
	&"quick_draw", &"battle_cry", &"sunder", &"mend", &"fire_bolt",
]

var _content: Content
var _rules: RulesConfig


func before_all():
	_content = Content.load_default()
	_rules = _content.rules


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.set_seed(seed_value)
	return rng


func _collection(card_ids: Array[StringName] = STARTER_TEN) -> CardCollection:
	var collection := CardCollection.new()
	for card_id in card_ids:
		collection.add_card(card_id)
	return collection


func _deck(collection: CardCollection, seed_value: int = 1) -> Deck:
	var deck := Deck.new()
	deck.build(collection, _content.cards, _rng(seed_value))
	return deck


## Every instance id in the deck's three piles, sorted.
func _all_piles(deck: Deck) -> Array[int]:
	var ids: Array[int] = []
	ids.append_array(deck.draw_pile)
	ids.append_array(deck.hand)
	ids.append_array(deck.discard_pile)
	ids.sort()
	return ids


## Checks conservation: piles add up to the deck size, and they hold exactly the expected cards once each.
func _assert_conserved(deck: Deck, expected_ids: Array[int], when: String) -> void:
	assert_eq(deck.total_cards(), expected_ids.size(), "%s: draw + hand + discard = deck size" % when)
	assert_eq(deck.size(), expected_ids.size(), "%s: deck size unchanged" % when)
	assert_eq(_all_piles(deck), expected_ids, "%s: every card exactly once across the piles" % when)


func _first_affordable(deck: Deck) -> int:
	for instance_id in deck.hand:
		if deck.can_afford(instance_id):
			return instance_id
	return -1


# --- Data ------------------------------------------------------------------------------------------------

func test_card_rules_come_from_data():
	assert_eq(_rules.hand_size, 5, "draw 5 per round")
	assert_eq(_rules.energy_per_round, 3, "3 energy per round")


func test_starter_cards_load_cleanly_and_cover_every_starter_effect():
	assert_eq(" | ".join(_content.cards.errors), "", "data/cards should load cleanly")
	assert_eq(_content.cards.get_ids(), [
		&"battle_cry", &"fire_bolt", &"mend", &"quick_draw", &"rally", &"sunder",
	] as Array[StringName])
	var battle_cry: CardData = _content.cards.get_by_id(&"battle_cry")
	assert_eq([battle_cry.effect, battle_cry.target, battle_cry.stat, battle_cry.amount, battle_cry.duration_rounds],
		[Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALLY, Ids.STAT_ATK, 3, 2], "+X ATK to an ally for N rounds")
	var sunder: CardData = _content.cards.get_by_id(&"sunder")
	assert_eq([sunder.effect, sunder.target, sunder.stat, sunder.amount, sunder.duration_rounds],
		[Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ENEMY, Ids.STAT_DEF, -3, 2], "-X DEF to an enemy for N rounds")
	var mend: CardData = _content.cards.get_by_id(&"mend")
	assert_eq([mend.effect, mend.target, mend.amount], [Ids.EFFECT_HEAL, Ids.TARGET_ALLY, 10], "heal ally X")
	var fire_bolt: CardData = _content.cards.get_by_id(&"fire_bolt")
	assert_eq([fire_bolt.effect, fire_bolt.target, fire_bolt.damage_type, fire_bolt.amount],
		[Ids.EFFECT_DAMAGE, Ids.TARGET_ENEMY, Ids.DAMAGE_FIRE, 8], "deal X fire damage to enemy")
	var rally: CardData = _content.cards.get_by_id(&"rally")
	assert_eq([rally.effect, rally.target, rally.stat, rally.amount, rally.duration_rounds],
		[Ids.EFFECT_MODIFY_STAT, Ids.TARGET_ALL_ALLIES, Ids.STAT_MOV, 1, 1], "+1 MOV to all allies this round")
	var quick_draw: CardData = _content.cards.get_by_id(&"quick_draw")
	assert_eq([quick_draw.effect, quick_draw.target, quick_draw.amount], [Ids.EFFECT_DRAW, Ids.TARGET_NONE, 2],
		"draw 2 cards")
	var costs := {}
	for card: CardData in _content.cards.get_all():
		costs[card.id] = card.cost
	assert_eq(costs, {&"battle_cry": 1, &"sunder": 1, &"mend": 1, &"fire_bolt": 2, &"rally": 2, &"quick_draw": 1},
		"costs match ROADMAP section 2")


func test_no_starter_draw_card_is_free():
	# A free draw card could be played forever in one round (play, draw it back after a reshuffle, repeat).
	for card: CardData in _content.cards.get_all():
		if card.effect == Ids.EFFECT_DRAW:
			assert_gt(card.cost, 0, "%s draws cards, so it must cost energy" % card.id)


# --- Collection: looting and equipping ------------------------------------------------------------------

func test_added_card_is_owned_and_equipped():
	var collection := CardCollection.new()
	var instance_id := collection.add_card(&"fire_bolt")
	assert_eq(instance_id, 1, "first instance id")
	assert_true(collection.owns(instance_id))
	assert_eq(collection.get_card_id(instance_id), &"fire_bolt")
	assert_true(collection.is_equipped(instance_id), "every looted card is equipped for now")
	assert_eq(collection.equipped, [instance_id] as Array[int])
	assert_eq(collection.size(), 1)


func test_two_copies_of_a_card_are_separate_instances():
	var collection := CardCollection.new()
	var first := collection.add_card(&"mend")
	var second := collection.add_card(&"mend")
	assert_ne(first, second)
	assert_eq(collection.count_of(&"mend"), 2)
	assert_eq(collection.get_equipped_ids(), [first, second] as Array[int])
	collection.unequip(first)
	assert_false(collection.is_equipped(first))
	assert_true(collection.is_equipped(second), "un-equipping one copy leaves the other")


func test_ten_starter_cards_are_all_equipped():
	var collection := _collection()
	assert_eq(collection.size(), 10)
	assert_eq(collection.get_instance_ids(), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10] as Array[int])
	assert_eq(collection.get_equipped_ids(), collection.get_instance_ids())


func test_unequip_keeps_the_card_in_the_collection():
	var collection := _collection()
	assert_true(collection.unequip(3))
	assert_true(collection.owns(3), "still owned")
	assert_false(collection.is_equipped(3))
	assert_eq(collection.get_card_id(3), &"mend")
	assert_false(collection.unequip(3), "already un-equipped: nothing changes")
	assert_eq(collection.size(), 10)
	assert_eq(collection.get_equipped_ids().size(), 9)


func test_equip_puts_a_card_back_once():
	var collection := _collection()
	collection.unequip(4)
	assert_true(collection.equip(4))
	assert_true(collection.is_equipped(4))
	assert_false(collection.equip(4), "already equipped: not added twice")
	assert_eq(collection.equipped.count(4), 1)


func test_equip_and_unequip_refuse_cards_not_owned():
	var collection := _collection()
	assert_false(collection.equip(99))
	assert_false(collection.unequip(99))
	assert_false(collection.is_equipped(99))
	assert_eq(collection.get_card_id(99), &"")
	assert_eq(collection.get_equipped_ids().size(), 10, "nothing changed")


func test_remove_card_unequips_it_and_never_reuses_the_id():
	var collection := _collection([&"mend", &"sunder"])
	assert_true(collection.remove_card(1))
	assert_false(collection.owns(1))
	assert_false(collection.is_equipped(1))
	assert_eq(collection.equipped, [2] as Array[int])
	assert_false(collection.remove_card(1), "not owned any more")
	assert_eq(collection.add_card(&"mend"), 3, "instance ids only grow")
	assert_eq(collection.get_instance_ids(), [2, 3] as Array[int])


func test_empty_card_id_is_refused():
	var collection := CardCollection.new()
	assert_eq(collection.add_card(&""), -1)
	assert_push_error("card_id is empty")
	assert_eq(collection.size(), 0)
	assert_eq(collection.equipped, [] as Array[int])


func test_equipped_ids_ignore_unowned_and_repeated_entries():
	# `equipped` is a public list; the deck only trusts what get_equipped_ids() returns.
	var collection := _collection([&"mend", &"sunder", &"rally"])
	collection.equipped = [3, 42, 1, 3] as Array[int]
	assert_eq(collection.get_equipped_ids(), [1, 3] as Array[int])


# --- Building the combat deck ----------------------------------------------------------------------------

func test_deck_is_built_from_every_equipped_card():
	var collection := _collection()
	var deck := _deck(collection)
	assert_eq(deck.size(), 10)
	assert_eq(deck.draw_pile.size(), 10, "everything starts in the draw pile")
	assert_eq(deck.hand, [] as Array[int])
	assert_eq(deck.discard_pile, [] as Array[int])
	assert_eq(deck.energy, 0, "no energy before the first round")
	_assert_conserved(deck, collection.get_equipped_ids(), "after build")
	for instance_id in collection.get_instance_ids():
		assert_eq(deck.get_card(instance_id).id, collection.get_card_id(instance_id), "instance %d" % instance_id)


func test_unequipped_card_never_appears_in_battle():
	var collection := _collection()
	collection.unequip(5) # rally
	collection.unequip(9) # second mend
	var deck := _deck(collection, 77)
	var in_battle: Array[int] = [1, 2, 3, 4, 6, 7, 8, 10]
	_assert_conserved(deck, in_battle, "after build")
	assert_false(deck.has_card(5))
	assert_false(deck.has_card(9))
	assert_null(deck.get_card(5))
	var rng := _rng(77)
	for round_number in range(1, 31):
		deck.start_round(_rules, rng)
		assert_false(deck.hand.has(5), "round %d: un-equipped rally is never drawn" % round_number)
		assert_false(deck.hand.has(9), "round %d: un-equipped mend is never drawn" % round_number)
		_assert_conserved(deck, in_battle, "round %d" % round_number)
		var to_play := _first_affordable(deck)
		if to_play != -1:
			assert_true(deck.spend(to_play).ok)
	assert_false(deck.spend(5).ok, "an un-equipped card cannot be played either")


func test_build_order_is_fixed_by_the_seed():
	var collection := _collection()
	var a := _deck(collection, 1234)
	var b := _deck(collection, 1234)
	assert_eq(a.draw_pile, b.draw_pile, "same seed, same shuffle")
	var orders := {}
	for seed_value in range(1, 11):
		orders[str(_deck(collection, seed_value).draw_pile)] = true
	assert_gt(orders.size(), 1, "the draw pile is shuffled, not left in instance id order")


func test_build_does_not_depend_on_equip_order():
	var forward := _collection()
	var backward := _collection()
	var reversed: Array[int] = backward.get_equipped_ids()
	reversed.reverse()
	backward.equipped = reversed
	assert_eq(_deck(forward, 5).draw_pile, _deck(backward, 5).draw_pile)


func test_build_skips_cards_missing_from_the_catalog():
	var collection := _collection([&"mend", &"no_such_card", &"sunder"])
	var deck := _deck(collection)
	assert_push_error("'no_such_card' (instance 2) is not in the card catalog")
	_assert_conserved(deck, [1, 3] as Array[int], "after build")


func test_build_again_starts_over():
	var collection := _collection()
	var rng := _rng(3)
	var deck := Deck.new()
	deck.build(collection, _content.cards, rng)
	deck.start_round(_rules, rng)
	deck.spend(_first_affordable(deck))
	collection.unequip(1)
	deck.build(collection, _content.cards, rng)
	assert_eq(deck.hand, [] as Array[int])
	assert_eq(deck.discard_pile, [] as Array[int])
	assert_eq(deck.energy, 0)
	_assert_conserved(deck, [2, 3, 4, 5, 6, 7, 8, 9, 10] as Array[int], "after the second build")


func test_build_without_inputs_reports_and_leaves_an_empty_deck():
	var deck := Deck.new()
	deck.build(null, _content.cards, _rng(1))
	assert_push_error("collection, cards and rng are all required")
	assert_eq(deck.size(), 0)
	assert_eq(deck.total_cards(), 0)


# --- Rounds: draw 5, energy 3, reshuffle ---------------------------------------------------------------

func test_round_start_draws_five_and_sets_three_energy():
	var deck := _deck(_collection())
	var top_five := deck.draw_pile.slice(0, 5)
	deck.start_round(_rules, _rng(1))
	assert_eq(deck.hand, top_five, "the hand is the top 5 of the draw pile, in order")
	assert_eq(deck.draw_pile.size(), 5)
	assert_eq(deck.discard_pile.size(), 0)
	assert_eq(deck.energy, 3)


func test_next_round_discards_the_unplayed_hand():
	var deck := _deck(_collection())
	var rng := _rng(1)
	deck.start_round(_rules, rng)
	var first_hand := deck.hand.duplicate()
	var second_five := deck.draw_pile.duplicate()
	deck.start_round(_rules, rng)
	assert_eq(deck.discard_pile, first_hand, "unplayed cards go to the discard pile")
	assert_eq(deck.hand, second_five)
	assert_eq(deck.draw_pile, [] as Array[int])


func test_energy_refills_and_does_not_carry_over():
	var deck := _deck(_collection())
	var rng := _rng(1)
	deck.start_round(_rules, rng)
	deck.start_round(_rules, rng)
	assert_eq(deck.energy, 3, "unspent energy is not added to the next round")
	deck.spend(_first_affordable(deck))
	assert_lt(deck.energy, 3)
	deck.start_round(_rules, rng)
	assert_eq(deck.energy, 3, "spent energy is refilled")


func test_empty_draw_pile_reshuffles_the_discard_pile():
	# 10 cards: round 1 draws 5, round 2 draws the other 5, round 3 finds the draw pile empty and the
	# 10 cards in the discard pile, shuffles them into the draw pile and draws 5.
	var deck := _deck(_collection())
	var rng := _rng(8)
	deck.start_round(_rules, rng)
	deck.start_round(_rules, rng)
	assert_eq(deck.draw_pile.size(), 0)
	assert_eq(deck.discard_pile.size(), 5)
	deck.start_round(_rules, rng)
	assert_eq(deck.hand.size(), 5, "a full hand after the reshuffle")
	assert_eq(deck.draw_pile.size(), 5, "the other 5 reshuffled cards wait in the draw pile")
	assert_eq(deck.discard_pile, [] as Array[int], "the discard pile went into the draw pile")
	_assert_conserved(deck, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10] as Array[int], "after the reshuffle")


func test_reshuffle_happens_in_the_middle_of_a_draw():
	# 7 cards: round 1 draws 5 and leaves 2. Round 2 discards the 5, draws the 2 left, then reshuffles
	# the 5 discarded cards and draws 3 of them.
	var deck := _deck(_collection(STARTER_TEN.slice(0, 7)))
	var rng := _rng(21)
	deck.start_round(_rules, rng)
	var first_hand := deck.hand.duplicate()
	var last_two := deck.draw_pile.duplicate()
	deck.start_round(_rules, rng)
	assert_eq(deck.hand.size(), 5)
	assert_eq(deck.hand.slice(0, 2), last_two, "the old draw pile is used up before the reshuffle")
	for instance_id in deck.hand.slice(2):
		assert_true(first_hand.has(instance_id), "the other 3 come from the reshuffled discard pile")
	assert_eq(deck.draw_pile.size(), 2)
	assert_eq(deck.discard_pile, [] as Array[int])
	_assert_conserved(deck, [1, 2, 3, 4, 5, 6, 7] as Array[int], "after a mid-draw reshuffle")


func test_reshuffle_order_is_fixed_by_the_seed():
	var hands: Array = []
	for _attempt in 2:
		var deck := _deck(_collection(), 4)
		var rng := _rng(4)
		for _round in 3:
			deck.start_round(_rules, rng)
		hands.append(deck.hand.duplicate())
	assert_eq(hands[0], hands[1])


func test_small_deck_draws_what_it_has():
	var deck := _deck(_collection([&"mend", &"sunder", &"rally"]))
	deck.start_round(_rules, _rng(1))
	assert_eq(deck.hand.size(), 3, "only 3 cards exist")
	assert_eq(deck.energy, 3)
	deck.start_round(_rules, _rng(1))
	assert_eq(deck.hand.size(), 3, "the same 3 come back after the reshuffle")
	_assert_conserved(deck, [1, 2, 3] as Array[int], "small deck")


func test_draw_returns_how_many_were_drawn():
	var deck := _deck(_collection([&"mend", &"sunder", &"rally"]))
	var rng := _rng(1)
	assert_eq(deck.draw(2, rng), 2)
	assert_eq(deck.draw(5, rng), 1, "only one card was left anywhere")
	assert_eq(deck.draw(1, rng), 0, "every card is in hand")
	assert_eq(deck.draw(0, rng), 0)
	assert_eq(deck.hand.size(), 3)


func test_negative_draw_is_refused():
	var deck := _deck(_collection())
	assert_eq(deck.draw(-1, _rng(1)), 0)
	assert_push_error("count must not be negative")
	assert_eq(deck.hand.size(), 0)


func test_empty_deck_still_gets_energy():
	var deck := _deck(CardCollection.new())
	deck.start_round(_rules, _rng(1))
	assert_eq(deck.hand, [] as Array[int])
	assert_eq(deck.energy, 3)


# --- Energy and playing a card ---------------------------------------------------------------------------

## A deck of fire_bolt (cost 2) x2 and mend (cost 1), all in hand after one round.
func _small_hand() -> Deck:
	var deck := _deck(_collection([&"fire_bolt", &"fire_bolt", &"mend"]))
	deck.start_round(_rules, _rng(1))
	return deck


func test_spend_pays_the_cost_and_discards_the_card():
	var deck := _small_hand()
	var result := deck.spend(1) # fire_bolt, cost 2: 3 - 2 = 1 energy left
	assert_true(result.ok)
	assert_eq(deck.energy, 1)
	assert_false(deck.hand.has(1))
	assert_eq(deck.discard_pile, [1] as Array[int])
	assert_eq(result.events, [{
		"type": Deck.EVENT_CARD_SPENT, "instance_id": 1, "card_id": &"fire_bolt", "cost": 2, "energy": 1,
	}] as Array[Dictionary])


func test_cannot_play_a_card_without_enough_energy():
	var deck := _small_hand()
	assert_true(deck.spend(1).ok) # fire_bolt: 3 -> 1 energy
	assert_false(deck.can_afford(2), "second fire_bolt costs 2, only 1 energy left")
	assert_true(deck.can_afford(3), "mend costs 1")
	var hand_before := deck.hand.duplicate()
	var discard_before := deck.discard_pile.duplicate()
	var result := deck.spend(2)
	assert_false(result.ok)
	assert_eq(result.error, ActionResult.ERR_NOT_ENOUGH_ENERGY)
	assert_eq(result.events, [] as Array[Dictionary])
	assert_eq(deck.energy, 1, "energy unchanged")
	assert_eq(deck.hand, hand_before, "hand unchanged")
	assert_eq(deck.discard_pile, discard_before, "discard pile unchanged")
	assert_true(deck.spend(3).ok, "mend is still affordable")
	assert_eq(deck.energy, 0)
	assert_false(deck.can_afford(2))
	assert_eq(deck.spend(2).error, ActionResult.ERR_NOT_ENOUGH_ENERGY, "no energy at all")


func test_cannot_play_a_card_before_the_first_round():
	var deck := _deck(_collection([&"mend"]))
	assert_false(deck.can_afford(1), "not in hand yet")
	assert_eq(deck.spend(1).error, ActionResult.ERR_NOT_IN_HAND)


func test_cannot_play_a_card_that_is_not_in_hand():
	var deck := _deck(_collection())
	var rng := _rng(1)
	deck.start_round(_rules, rng)
	var in_draw_pile := deck.draw_pile[0]
	assert_false(deck.can_afford(in_draw_pile))
	var result := deck.spend(in_draw_pile)
	assert_eq(result.error, ActionResult.ERR_NOT_IN_HAND)
	assert_eq(deck.energy, 3)
	var played := _first_affordable(deck)
	assert_true(deck.spend(played).ok)
	var energy_after := deck.energy
	assert_eq(deck.spend(played).error, ActionResult.ERR_NOT_IN_HAND, "a played card cannot be played twice")
	assert_eq(deck.energy, energy_after)
	assert_eq(deck.spend(999).error, ActionResult.ERR_NOT_IN_HAND, "unknown instance")


# --- Conservation over a long battle ---------------------------------------------------------------------

func test_card_count_is_conserved_over_thirty_rounds():
	# Each round: start (discard hand, draw 5, energy 3), then play the first affordable card until none is.
	# A played quick_draw draws its 2 cards, as CardEffects will, so draws also happen mid-round.
	# Conservation is checked after every step.
	for seed_value in [1, 2, 3]:
		var collection := _collection()
		var expected := collection.get_equipped_ids()
		var rng := _rng(seed_value)
		var deck := Deck.new()
		deck.build(collection, _content.cards, rng)
		_assert_conserved(deck, expected, "seed %d build" % seed_value)
		var plays := 0
		var reshuffles := 0
		for round_number in range(1, 31):
			var draw_before := deck.draw_pile.size()
			deck.start_round(_rules, rng)
			if draw_before < _rules.hand_size:
				reshuffles += 1
			var when := "seed %d round %d" % [seed_value, round_number]
			_assert_conserved(deck, expected, when + " start")
			assert_eq(deck.energy, _rules.energy_per_round, when + " energy")
			assert_eq(deck.hand.size(), mini(_rules.hand_size, deck.size()), when + " hand size")
			var to_play := _first_affordable(deck)
			while to_play != -1:
				var card := deck.get_card(to_play)
				var energy_before := deck.energy
				assert_true(deck.spend(to_play).ok, when + " play")
				assert_eq(deck.energy, energy_before - card.cost, when + " pays the cost")
				assert_true(deck.energy >= 0, when + " energy never negative")
				_assert_conserved(deck, expected, when + " after playing %s" % card.id)
				if card.effect == Ids.EFFECT_DRAW:
					deck.draw(card.amount, rng)
					_assert_conserved(deck, expected, when + " after drawing for %s" % card.id)
				plays += 1
				to_play = _first_affordable(deck)
		assert_gt(plays, 30, "seed %d: cards were played every round" % seed_value)
		assert_gt(reshuffles, 0, "seed %d: the draw pile ran out and was reshuffled" % seed_value)
