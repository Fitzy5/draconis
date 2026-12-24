extends GutTest
# M10-T8: the card pool of ROADMAP 4b.5. Every card is checked against the table: tier, energy cost and what it
# does in battle. The four cards of BASIC make up the starting pool and are never found (4f).

const ALLY := Ids.TARGET_ALLY
const ENEMY := Ids.TARGET_ENEMY
const ALL_ALLIES := Ids.TARGET_ALL_ALLIES
const ALL_ENEMIES := Ids.TARGET_ALL_ENEMIES

# id -> [tier, cost, effect, target, X, turns, stat or damage type, per SP]
const POOL := {
	&"battle_cry": [1, 1, Ids.EFFECT_MODIFY_STAT, ALLY, 40, 3, Ids.STAT_ATK, 0],
	&"iron_hide": [1, 1, Ids.EFFECT_MODIFY_STAT, ALLY, 40, 3, Ids.STAT_DEF, 0],
	&"weaken": [1, 1, Ids.EFFECT_MODIFY_STAT, ENEMY, -40, 3, Ids.STAT_ATK, 0],
	&"sunder": [1, 1, Ids.EFFECT_MODIFY_STAT, ENEMY, -40, 3, Ids.STAT_DEF, 0],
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
	&"greater_mend": [2, 3, Ids.EFFECT_HEAL, ALLY, 40, 0, &"", 15],
	&"war_fury": [2, 3, Ids.EFFECT_MODIFY_STAT, ALLY, 100, 3, Ids.STAT_ATK, 0],
	&"stone_skin": [2, 3, Ids.EFFECT_MODIFY_STAT, ALLY, 100, 3, Ids.STAT_DEF, 0],
	&"cripple": [2, 3, Ids.EFFECT_MODIFY_STAT, ENEMY, -75, 3, Ids.STAT_ATK, 0],
	&"shatter": [2, 2, Ids.EFFECT_MODIFY_STAT, ENEMY, -75, 3, Ids.STAT_DEF, 0],
	&"healing_rain": [3, 5, Ids.EFFECT_HEAL, ALL_ALLIES, 20, 0, &"", 8],
	&"war_song": [3, 4, Ids.EFFECT_MODIFY_STAT, ALL_ALLIES, 80, 2, Ids.STAT_ATK, 0],
	&"shield_chant": [3, 5, Ids.EFFECT_MODIFY_STAT, ALL_ALLIES, 80, 2, Ids.STAT_DEF, 0],
	&"terror": [3, 4, Ids.EFFECT_MODIFY_STAT, ALL_ENEMIES, -50, 2, Ids.STAT_ATK, 0],
	&"ruin": [3, 3, Ids.EFFECT_MODIFY_STAT, ALL_ENEMIES, -60, 2, Ids.STAT_DEF, 0],
}
const BASIC := {
	&"embolden": [1, 1, Ids.EFFECT_MODIFY_STAT, ALLY, 25, 3, Ids.STAT_ATK, 0],
	&"spark": [1, 1, Ids.EFFECT_DAMAGE, ENEMY, 6, 0, Ids.DAMAGE_FIRE, 3],
	&"soothe": [1, 1, Ids.EFFECT_HEAL, ALLY, 10, 0, &"", 4],
	&"jinx": [1, 1, Ids.EFFECT_MODIFY_STAT, ENEMY, -25, 3, Ids.STAT_ATK, 0],
}
const OVERWORLD_ONLY: Array[StringName] = [&"battle_cry", &"rally"]

var _content: Content


func before_all():
	_content = Content.load_default()


func _card(id: StringName) -> CardData:
	return _content.cards.get_by_id(id) as CardData


func test_the_cards_are_exactly_the_28_and_the_4_basic_ones():
	assert_eq(" | ".join(_content.cards.errors), "", "data/cards should load cleanly")
	assert_eq(POOL.size(), 28)
	var expected: Array = POOL.keys() + BASIC.keys()
	expected.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	assert_eq(Array(_content.cards.get_ids()), expected)


func test_every_card_has_the_tier_cost_and_effect_of_the_table():
	var table := POOL.merged(BASIC)
	for id: StringName in table:
		var card := _card(id)
		assert_not_null(card, "card %s" % id)
		if card == null:
			continue
		var kind: StringName = card.damage_type if card.effect == Ids.EFFECT_DAMAGE else card.stat
		assert_eq([card.tier, card.cost, card.effect, card.target, card.amount, card.duration_turns,
			kind, card.per_sp], table[id], String(id))
		if card.effect == Ids.EFFECT_MODIFY_STAT:
			assert_eq(card.is_percent, id != &"rally", "%s multiplies the stat" % id)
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


func test_a_new_game_has_5_of_each_basic_spell_and_finds_only_the_others():
	var game := GameState.new_game(_content, GameState.default_starter_cards(_content), 1)
	assert_eq(game.collection.size(), 20)
	assert_eq(game.collection.get_equipped_ids().size(), 20, "all in the pool, none with a hero")
	for id: StringName in BASIC:
		assert_eq(game.collection.count_of(id), 5, String(id))
	var found := _content.obtainable_cards().map(func(card: CardData) -> StringName: return card.id)
	for id: StringName in POOL.merged(BASIC):
		assert_eq(found.has(id), POOL.has(id), String(id))
	# Victory loot, over many battles.
	for i in 100:
		var loot := GameState.Loot.new()
		EncounterRewards.give(1, game, _content, loot)
		for id: StringName in loot.card_ids:
			assert_true(POOL.has(id), "loot: %s" % id)
	# Pedestals and dungeon bosses.
	for entry: Dictionary in OverworldMapData.load_file(GameState.DEFAULT_MAP_PATH).objects:
		if entry["type"] == Ids.OBJECT_CARD_PICKUP:
			assert_true(POOL.has(StringName(entry["card_id"])), "pedestal: %s" % entry["card_id"])
	for id: String in ["dungeon_01", "dungeon_02"]:
		var boss := DungeonData.load_file("res://data/dungeons/%s.json" % id).get_boss()
		assert_true(POOL.has(StringName(boss["boss"]["card"])), "boss of %s" % id)
