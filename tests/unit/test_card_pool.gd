extends GutTest
# M10-T8: the card pool of ROADMAP 4b.5. Every card is checked against the table: tier, energy cost and what it
# does in the v2 battle. The v1 numbers of the 6 older cards are checked by test_deck.gd.

const ALLY := Ids.TARGET_ALLY
const ENEMY := Ids.TARGET_ENEMY
const ALL_ALLIES := Ids.TARGET_ALL_ALLIES
const ALL_ENEMIES := Ids.TARGET_ALL_ENEMIES

# id -> [tier, cost, effect, target, X, turns, stat or damage type, per SP]
const POOL := {
	&"battle_cry": [1, 1, Ids.EFFECT_MODIFY_STAT, ALLY, 4, 3, Ids.STAT_ATK, 0],
	&"iron_hide": [1, 1, Ids.EFFECT_MODIFY_STAT, ALLY, 4, 3, Ids.STAT_DEF, 0],
	&"weaken": [1, 1, Ids.EFFECT_MODIFY_STAT, ENEMY, -4, 3, Ids.STAT_ATK, 0],
	&"sunder": [1, 1, Ids.EFFECT_MODIFY_STAT, ENEMY, -4, 3, Ids.STAT_DEF, 0],
	&"haste": [1, 1, Ids.EFFECT_MODIFY_INITIATIVE, ALLY, 4, 3, &"", 0],
	&"slow": [1, 1, Ids.EFFECT_MODIFY_INITIATIVE, ENEMY, -4, 3, &"", 0],
	&"fire_bolt": [1, 2, Ids.EFFECT_DAMAGE, ENEMY, 10, 0, Ids.DAMAGE_FIRE, 4],
	&"mend": [1, 1, Ids.EFFECT_HEAL, ALLY, 15, 0, &"", 5],
	&"quick_draw": [1, 1, Ids.EFFECT_DRAW, Ids.TARGET_NONE, 2, 0, &"", 0],
	&"rally": [1, 2, Ids.EFFECT_MODIFY_STAT, ALL_ALLIES, 1, 2, Ids.STAT_MOV, 0],
	&"battle_hymn": [2, 2, Ids.EFFECT_DAMAGE_PCT, ALL_ALLIES, 20, 2, &"", 0],
	&"dread": [2, 2, Ids.EFFECT_DAMAGE_PCT, ALL_ENEMIES, -20, 2, &"", 0],
	&"forced_march": [2, 2, Ids.EFFECT_MODIFY_INITIATIVE, ALL_ALLIES, 3, 2, &"", 0],
	&"ambush_orders": [2, 1, Ids.EFFECT_ACT_NOW, ALLY, 0, 0, &"", 0],
	&"rain_of_arrows": [2, 3, Ids.EFFECT_DAMAGE, ALL_ENEMIES, 5, 0, Ids.DAMAGE_PHYSICAL, 2],
	&"stall": [3, 2, Ids.EFFECT_DELAY, ENEMY, 0, 0, &"", 0],
	&"chain_lightning": [3, 3, Ids.EFFECT_DAMAGE, ENEMY, 12, 0, Ids.DAMAGE_LIGHTNING, 4],
	&"firestorm": [3, 3, Ids.EFFECT_DAMAGE, Ids.TARGET_AREA, 8, 0, Ids.DAMAGE_FIRE, 3],
}
const OVERWORLD_ONLY: Array[StringName] = [&"battle_cry", &"rally"]

const ForceBattle := preload("res://tests/fixtures/force_battle.gd")

var _content: Content


func before_all():
	_content = Content.load_default()


func _card(id: StringName) -> CardData:
	return _content.cards.get_by_id(id) as CardData


func test_the_pool_is_exactly_the_18_cards():
	assert_eq(" | ".join(_content.cards.errors), "", "data/cards should load cleanly")
	assert_eq(POOL.size(), 18)
	var expected: Array = POOL.keys()
	expected.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	assert_eq(Array(_content.cards.get_ids()), expected)


func test_every_card_has_the_tier_cost_and_effect_of_the_table():
	for id: StringName in POOL:
		var card := _card(id)
		assert_not_null(card, "card %s" % id)
		if card == null:
			continue
		var kind: StringName = card.damage_type if card.effect == Ids.EFFECT_DAMAGE else card.stat
		assert_eq([card.tier, card.cost, card.effect, card.target, card.get_battle_amount(), card.get_battle_turns(),
			kind, card.per_sp], POOL[id], String(id))
		assert_eq(" | ".join(card.validate()), "", String(id))
		assert_false(card.description.is_empty(), "%s has a description" % id)


func test_the_shapes_of_chain_lightning_and_firestorm():
	for id: StringName in POOL:
		var card := _card(id)
		var chain := [2, 50] if id == &"chain_lightning" else [0, 0]
		assert_eq([card.chain_count, card.chain_percent], chain, "%s chain" % id)
		assert_eq(card.area_size, 3 if id == &"firestorm" else 0, "%s area" % id)


func test_only_battle_cry_and_rally_are_overworld_only():
	for card: CardData in _content.cards.get_all():
		var arenas: Array[StringName] = [Ids.ARENA_OVERWORLD]
		if not OVERWORLD_ONLY.has(card.id):
			arenas.append(Ids.ARENA_DUNGEON)
		assert_eq(card.allowed_arenas, arenas, String(card.id))


# The old battle (New Game until M11-T4) must never drop a card it cannot play.
func test_v1_victories_never_loot_a_card_the_v1_battle_refuses():
	var seen := {}
	for seed_value in 60:
		var game := GameState.new_game(_content, GameState.default_hero_ids(_content),
			GameState.default_starter_cards(_content), seed_value)
		var group := -1
		for object_id: int in game.overworld.objects:
			if game.overworld.objects[object_id]["type"] == Ids.OBJECT_ENEMY_GROUP:
				group = object_id
				break
		var combat := CombatState.new()
		assert_true(combat.setup(game.begin_encounter(group, game.get_enemy_group(group), _content)))
		combat.start()
		ForceBattle.win(combat)
		for card_id in game.apply_combat_result(combat.get_result(), _content).card_ids:
			assert_true(_card(card_id).works_in_v1(), "seed %d dropped %s" % [seed_value, card_id])
			seen[card_id] = true
	assert_true(seen.size() > 1, "victories dropped cards")
