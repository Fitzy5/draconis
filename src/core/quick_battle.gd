class_name QuickBattle
extends RefCounted
## Builds a ready-to-start CombatState from a few ids, for trying combat on its own: the F6 demo of
## combat.tscn and the combat sandbox scene. Real battles come from GameState (M5-T4), not from here.
## Heroes get party unit ids 1, 2, 3... in list order. With card_copies above 0 the party's collection
## holds that many copies of every card in the catalog, so the battle has a deck.

var arena: StringName = Ids.ARENA_OVERWORLD
var hero_ids: Array[StringName] = []
var enemy_ids: Array[StringName] = []
var blocked_tiles: Array[Vector2i] = []
var rng_seed: int = 1
var card_copies: int = 0
## Every hero starts with this percentage of its max HP (at least 1 HP). Lower it to try a defeat.
var hero_hp_percent: int = 100

var errors := PackedStringArray() ## Why the last build() returned null.


## The CombatState, set up but not started; null (with the reasons in `errors`) on bad input.
func build(content: Content) -> CombatState:
	errors.clear()
	if content == null or not content.is_valid():
		errors.append("content did not load: %s" % ("no content" if content == null else "; ".join(content.errors)))
		return null
	if not Ids.ARENAS.has(arena):
		errors.append("unknown arena '%s'" % arena)
		return null
	var config := CombatState.Setup.new()
	config.arena = arena
	for i in hero_ids.size():
		var data: UnitData = content.heroes.get_by_id(hero_ids[i])
		if data == null:
			errors.append("unknown hero '%s'" % hero_ids[i])
			continue
		var hero := UnitState.from_data(i + 1, data, Ids.SIDE_HERO)
		var wanted := maxi(1, data.stats.max_hp * clampi(hero_hp_percent, 1, 100) / 100)
		hero.take_damage(hero.current_hp - wanted)
		config.heroes.append(hero)
	for enemy_id in enemy_ids:
		var enemy := content.enemies.get_by_id(enemy_id) as EnemyData
		if enemy == null:
			errors.append("unknown enemy '%s'" % enemy_id)
			continue
		config.enemies.append(enemy)
	if config.heroes.is_empty():
		errors.append("no hero")
	if config.enemies.is_empty():
		errors.append("no enemy")
	if not errors.is_empty():
		return null
	var size := content.rules.get_combat_grid_size(arena)
	for tile in blocked_tiles:
		if tile.x >= 0 and tile.y >= 0 and tile.x < size.x and tile.y < size.y:
			config.blocked_tiles.append(tile)
		else:
			push_warning("QuickBattle: blocked tile %s is outside the %s arena (%s), left out" % [tile, arena, size])
	config.rng = Rng.new()
	config.rng.set_seed(rng_seed)
	config.rules = content.rules
	if card_copies > 0:
		config.cards = content.cards
		config.collection = CardCollection.new()
		for card: CardData in content.cards.get_all():
			if not card.works_in_v1():
				continue
			for i in card_copies:
				config.collection.add_card(card.id)
	var state := CombatState.new()
	if not state.setup(config):
		errors.append("CombatState.setup refused this battle (see the error log)")
		return null
	return state

