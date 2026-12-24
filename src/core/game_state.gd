class_name GameState
extends RefCounted
## Everything a save file needs, and nothing else: party, cards, overworld, dungeon, location
## and the Rng. Read-only game data (Content) is passed in, never stored, and never saved.
## GameManager (autoload) holds exactly one GameState. Scenes read it and call its methods;
## SceneRouter swaps scenes. The battle handoff goes through begin_encounter/apply_combat_result
## so HP, loot and removed enemies are written back in one place.
## Implemented in M5-T4 (dungeons: enter_dungeon / leave_dungeon in M6-T1, begin_dungeon_encounter in M6-T2).
## Saved by SaveSystem (M7-T1): party (hero id + HP), the card collection and equipped list, the overworld
## (map id, party tile, stamina, day, resources, the map objects still there), location, the dungeon
## (id, entrance tile, exact position and yaw, defeated encounters) and the Rng seed and state.
## pending_encounter is never saved: SaveSystem refuses to save while a battle is pending.
##
## Battle handoff (M5-T4):
##   1. begin_encounter() checks the enemy group (or dungeon encounter), records pending_encounter and
##      returns a CombatState.Setup: arena from `location`, copies of the party heroes with their current HP,
##      the enemies, the party's card collection and this game's Rng (so the dice sequence carries on).
##   2. Whoever drives the battle builds a CombatState from it and plays it to the end.
##   3. apply_combat_result() writes it back: every hero's HP (a hero at 0 HP stays down [PLACEHOLDER]),
##      and on a victory the gold, 1 to 2 random loot cards and the removal of the enemy group.
##      A defeat changes HP only. Either way pending_encounter is cleared.
##   cancel_encounter() drops a pending battle that could not be started.
##
## v2 battle handoff (M10-T3, used by the scenes from M11-T2): begin_battle() -> BattleState.Setup from the army,
## the champions and the commander; apply_battle_result() writes a BattleState.Result back. Same pending_encounter,
## loot cards and removal of the enemy group as v1. `army` and `commander` are saved; `party` stays for v1.
## A victory also gives the commander XP; each level reached leaves a card offer in commander.pending_offers (saved)
## until choose_offer() picks from it (M12-T1).
## `recruiting` (M12-T3) is the stock of creatures at the base, saved too.

enum Location { OVERWORLD, DUNGEON }

var party: Array[UnitState] = [] ## Heroes, by ascending unit id (1..max_party_size).
var army := Army.new() ## v2: creature stacks and champions (M10-T3).
var commander: CommanderState ## v2: the player's hero (M10-T3). Set by new_game().
var recruiting := Recruiting.new() ## v2: creatures for sale at the base (M12-T3). Stocked by new_game().
var collection := CardCollection.new()
var overworld := OverworldState.new()
var dungeon: DungeonState ## null while on the overworld.
var location: Location = Location.OVERWORLD
var rng := Rng.new()
## What the current battle is about, so its result can be applied:
## {"source": "overworld" or "dungeon", "id": object id (int) or encounter id (StringName)}. Empty when none.
var pending_encounter: Dictionary = {}

const SOURCE_OVERWORLD := &"overworld"
const SOURCE_DUNGEON := &"dungeon"
## The map a new game starts on.
const DEFAULT_MAP_PATH := "res://data/maps/overworld_01.json"


## What a battle added to the game, for the overworld to report. Empty after a defeat.
class Loot:
	extends RefCounted
	var gold: int = 0
	var xp: int = 0 ## v2 battles only (M12-T1).
	var levels_gained: int = 0 ## Levels that XP gave the commander; each one left an offer to pick from.
	var card_ids: Array[StringName] = [] ## Looted cards, in the order they were added to the collection.
	var instance_ids: Array[int] = [] ## Their collection instance ids, same order.


## A fresh game: the party from `hero_ids` (in order, unit ids 1, 2, ...), the v2 starter army, champions and
## commander from the rules (starter_army, starter_champions, starter_commander), the base's first week of
## creatures for sale, the starter cards (all equipped),
## the map (`map_data`, or the default map when null) with its start resources, a full day of stamina, and
## the Rng seeded with `seed_value`. Returns null (with push_error) on unknown ids, an empty or too big party,
## or a map that does not load.
static func new_game(content: Content, hero_ids: Array[StringName], starter_card_ids: Array[StringName],
		seed_value: int, map_data: OverworldMapData = null) -> GameState:
	if content == null or not content.is_valid():
		push_error("GameState.new_game: content did not load: %s" % ("no content" if content == null else "; ".join(content.errors)))
		return null
	if hero_ids.is_empty() or hero_ids.size() > content.rules.max_party_size:
		push_error("GameState.new_game: party must have 1 to %d heroes (got %d)" % [
			content.rules.max_party_size, hero_ids.size()])
		return null
	for hero_id in hero_ids:
		if not content.heroes.has_id(hero_id):
			push_error("GameState.new_game: unknown hero '%s'" % hero_id)
			return null
	for card_id in starter_card_ids:
		if not content.cards.has_id(card_id):
			push_error("GameState.new_game: unknown card '%s'" % card_id)
			return null
	if map_data == null:
		map_data = OverworldMapData.load_file(DEFAULT_MAP_PATH)
	if not map_data.is_valid():
		push_error("GameState.new_game: the map has errors: %s" % "; ".join(map_data.errors))
		return null
	var game := GameState.new()
	if not map_data.apply_to(game.overworld, content.rules):
		return null
	for resource: StringName in map_data.start_resources:
		game.overworld.add_resource(resource, map_data.start_resources[resource])
	game.overworld.stamina = content.rules.stamina_per_day
	for i in hero_ids.size():
		game.party.append(UnitState.from_data(i + 1, content.heroes.get_by_id(hero_ids[i]), Ids.SIDE_HERO))
	if not game._add_starter_army(content):
		return null
	game.recruiting.setup(content.units)
	for card_id in starter_card_ids:
		game.collection.add_card(card_id)
	game.rng.set_seed(seed_value)
	return game


## The new-game party from the rules data (`starter_party` in data/rules/default_rules.tres [PLACEHOLDER]).
static func default_hero_ids(content: Content) -> Array[StringName]:
	return content.rules.starter_party.duplicate()


## The new-game cards from the rules data (`starter_cards`, starter_card_count entries [PLACEHOLDER]).
static func default_starter_cards(content: Content) -> Array[StringName]:
	return content.rules.starter_cards.duplicate()


## Builds the battle for an enemy group (overworld object id, int) or a dungeon encounter (StringName id),
## and records it in pending_encounter. The arena follows `location`. Heroes are passed with their current
## HP (CombatState copies them); the battle uses the party's cards and this game's Rng.
## Returns null and records nothing when a battle is already pending, the party is wiped, an enemy id is
## unknown or there are none, or (on the overworld) source_id is not an enemy group.
func begin_encounter(source_id: Variant, enemy_ids: Array[StringName], content: Content) -> CombatState.Setup:
	if content == null or not content.is_valid():
		push_error("GameState.begin_encounter: content did not load")
		return null
	if not pending_encounter.is_empty():
		push_error("GameState.begin_encounter: a battle is already pending: %s" % pending_encounter)
		return null
	if is_party_wiped():
		push_error("GameState.begin_encounter: the party is wiped")
		return null
	if enemy_ids.is_empty():
		push_error("GameState.begin_encounter: no enemies")
		return null
	var source := SOURCE_OVERWORLD if location == Location.OVERWORLD else SOURCE_DUNGEON
	var problem := _check_battle_source(source_id)
	if not problem.is_empty():
		push_error("GameState.begin_encounter: " + problem)
		return null
	var config := CombatState.Setup.new()
	config.arena = Ids.ARENA_OVERWORLD if source == SOURCE_OVERWORLD else Ids.ARENA_DUNGEON
	for enemy_id in enemy_ids:
		var enemy := content.enemies.get_by_id(enemy_id) as EnemyData
		if enemy == null:
			push_error("GameState.begin_encounter: unknown enemy '%s'" % enemy_id)
			return null
		config.enemies.append(enemy)
	for hero in party:
		config.heroes.append(hero)
	config.rng = rng
	config.rules = content.rules
	config.collection = collection
	config.cards = content.cards
	pending_encounter = {"source": source, "id": source_id}
	return config


## Builds the battle for an encounter of the dungeon the party is in (M6-T2): `layout` must be that
## dungeon's layout and list the encounter; its enemies come from the layout. Arena = dungeon. A defeated
## encounter is refused. Returns null and records nothing otherwise (see begin_encounter).
func begin_dungeon_encounter(encounter_id: StringName, layout: DungeonData, content: Content) -> CombatState.Setup:
	if location != Location.DUNGEON or dungeon == null:
		push_error("GameState.begin_dungeon_encounter: not in a dungeon")
		return null
	if layout == null or layout.id != dungeon.dungeon_id:
		push_error("GameState.begin_dungeon_encounter: needs the layout of '%s'" % dungeon.dungeon_id)
		return null
	var encounter := layout.get_encounter(encounter_id)
	if encounter.is_empty():
		push_error("GameState.begin_dungeon_encounter: '%s' has no encounter '%s'" % [layout.id, encounter_id])
		return null
	return begin_encounter(encounter_id, encounter["enemies"], content)


## Enemy ids of an overworld enemy group, or empty when object_id is not one.
func get_enemy_group(object_id: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	var entry: Dictionary = overworld.objects.get(object_id, {})
	if entry.get("type") != Ids.OBJECT_ENEMY_GROUP:
		return ids
	for enemy_id in entry["enemies"]:
		ids.append(StringName(enemy_id))
	return ids


## Dungeon id of an overworld dungeon entrance, or empty when object_id is not one.
func get_dungeon_entrance(object_id: int) -> StringName:
	var entry: Dictionary = overworld.objects.get(object_id, {})
	if entry.get("type") != Ids.OBJECT_DUNGEON_ENTRANCE:
		return &""
	return StringName(entry["dungeon_id"])


## Goes into the dungeon behind an overworld entrance (M6-T1): the party must be on the entrance tile, on
## the overworld, with no battle pending and not wiped, and `layout` must be that entrance's valid dungeon.
## Sets `dungeon` (player at the layout's start, facing its start_facing; entrance_tile = the party tile)
## and location = DUNGEON. The overworld is left as it is. Returns false and changes nothing otherwise.
func enter_dungeon(object_id: int, layout: DungeonData) -> bool:
	if location != Location.OVERWORLD or not pending_encounter.is_empty():
		push_error("GameState.enter_dungeon: only from the overworld with no battle pending")
		return false
	if is_party_wiped():
		push_error("GameState.enter_dungeon: the party is wiped")
		return false
	var dungeon_id := get_dungeon_entrance(object_id)
	if dungeon_id == &"":
		push_error("GameState.enter_dungeon: %d is not a dungeon entrance" % object_id)
		return false
	if overworld.objects[object_id]["tile"] != overworld.party_tile:
		push_error("GameState.enter_dungeon: the party is not on entrance %d" % object_id)
		return false
	if layout == null or not layout.is_valid() or layout.id != dungeon_id:
		push_error("GameState.enter_dungeon: entrance %d needs a valid layout of '%s'" % [object_id, dungeon_id])
		return false
	dungeon = DungeonState.new()
	dungeon.enter(dungeon_id, overworld.party_tile, layout.start_position(), layout.start_yaw)
	location = Location.DUNGEON
	return true


## Leaves the dungeon (M6-T1): the party goes back to the entrance tile on the overworld (no stamina is
## spent), `dungeon` becomes null and location = OVERWORLD. Returns false and changes nothing when not in
## a dungeon or a battle is pending.
func leave_dungeon() -> bool:
	if location != Location.DUNGEON or dungeon == null or not pending_encounter.is_empty():
		push_error("GameState.leave_dungeon: not in a dungeon, or a battle is pending")
		return false
	if not overworld.place_party(dungeon.entrance_tile):
		return false
	dungeon = null
	location = Location.OVERWORLD
	return true


## Object id of the base (the `town` object, 4b.4.12) the party is standing on, or -1. Only on the overworld.
func get_base_at_party() -> int:
	if location != Location.OVERWORLD:
		return -1
	var object_id := overworld.get_object_at(overworld.party_tile)
	if object_id == -1 or overworld.objects[object_id]["type"] != Ids.OBJECT_TOWN:
		return -1
	return object_id


## Visiting the base (M12-T4): the champions and the commander are healed to full (4b.4.13). The v1 party
## heroes, who are the champions in the v1 battle the game still runs, are healed and stood back up too.
## Creature stacks are not changed. Returns false and changes nothing when the party is not on the base, a
## battle is pending or the content did not load.
func visit_base(content: Content) -> bool:
	if content == null or not content.is_valid():
		push_error("GameState.visit_base: content did not load")
		return false
	if not pending_encounter.is_empty() or get_base_at_party() == -1:
		return false
	for champion in army.champions:
		champion.top_hp = champion.type.hp
	commander.current_hp = commander.get_max_hp(content.rules)
	for hero in party:
		hero.current_hp = hero.get_max_hp()
		hero.is_down = false
	return true


## Drops a pending battle without changing anything else (the battle could not be set up).
func cancel_encounter() -> void:
	pending_encounter.clear()


## Writes a finished battle back: hero HP, gold, loot cards (RulesConfig.loot_cards_min..max),
## removes the defeated enemy group or marks the dungeon encounter. Clears pending_encounter.
## Every party hero listed in the result gets that HP (clamped to 0..max HP); 0 HP = down.
## Victory: gold = sum of the defeated enemies' gold_reward; a card count rolled from loot_cards_min to
## loot_cards_max, each card picked from the cards the v1 battle can play (EffectData.works_in_v1, id order;
## until M14-T1) with this game's Rng and added (equipped) to the collection; the enemy group is removed from the map. Defeat: HP only.
## Returns what was added, or null (changing nothing) when no battle is pending or the result is missing.
func apply_combat_result(result: CombatState.Result, content: Content) -> Loot:
	if pending_encounter.is_empty():
		push_error("GameState.apply_combat_result: no battle is pending")
		return null
	if result == null or content == null:
		push_error("GameState.apply_combat_result: needs a result and the content")
		return null
	for hero in party:
		if not result.hero_hp.has(hero.unit_id):
			push_error("GameState.apply_combat_result: the result has no HP for hero %d" % hero.unit_id)
			continue
		hero.current_hp = clampi(result.hero_hp[hero.unit_id], 0, hero.get_max_hp())
		hero.is_down = hero.current_hp == 0
	var loot := Loot.new()
	if result.outcome == Ids.SIDE_HERO:
		for enemy: EnemyData in result.defeated_enemies:
			loot.gold += enemy.gold_reward
		var v1_pool: Array[StringName] = []
		for card: CardData in content.cards.get_all():
			if card.works_in_v1():
				v1_pool.append(card.id)
		_collect_victory(loot, content, v1_pool)
	pending_encounter.clear()
	return loot


## Builds the v2 battle (M10-T3) for an enemy group (overworld object id, int) or a dungeon encounter
## (StringName id), and records it in pending_encounter. The arena follows `location`. `placements` are the
## deployed stacks and champions, each a unit of this game's army; the commander always fights, at
## `commander_anchor` (BattleState picks the place by default). Each enemy id is one creature: the same id
## listed several times is one stack of that many. The battle uses the equipped cards and this game's Rng.
## Returns null (with push_error) and records nothing when a battle is already pending, the source is not a
## battle, an enemy id is unknown, a placement is not from the army, or BattleState.check_setup() refuses the
## deployment.
func begin_battle(source_id: Variant, enemy_ids: Array[StringName], placements: Array[BattleState.Placement],
		content: Content, commander_anchor := BattleState.AUTO_ANCHOR) -> BattleState.Setup:
	if content == null or not content.is_valid():
		push_error("GameState.begin_battle: content did not load")
		return null
	if not pending_encounter.is_empty():
		push_error("GameState.begin_battle: a battle is already pending: %s" % pending_encounter)
		return null
	var problem := _check_battle_source(source_id)
	if not problem.is_empty():
		push_error("GameState.begin_battle: " + problem)
		return null
	for placement in placements:
		if placement == null or not (army.stacks.has(placement.source) or army.champions.has(placement.source)):
			push_error("GameState.begin_battle: a deployed unit is not in the army")
			return null
	var config := BattleState.Setup.new()
	var source := SOURCE_OVERWORLD if location == Location.OVERWORLD else SOURCE_DUNGEON
	config.arena = Ids.ARENA_OVERWORLD if source == SOURCE_OVERWORLD else Ids.ARENA_DUNGEON
	config.enemies = make_enemy_stacks(enemy_ids, content)
	if config.enemies.is_empty() and not enemy_ids.is_empty():
		return null
	config.commander = commander
	config.commander_anchor = commander_anchor
	config.placements = placements
	config.rng = rng
	config.rules = content.rules
	config.collection = collection
	config.cards = content.cards
	problem = BattleState.check_setup(config)
	if not problem.is_empty():
		push_error("GameState.begin_battle: " + problem)
		return null
	pending_encounter = {"source": source, "id": source_id}
	return config


## Enemy stacks for a v2 battle: each id is one creature, and an id listed several times is one stack of
## that many, in the order ids first appear. Empty (with push_error) when an id is not a unit type.
static func make_enemy_stacks(enemy_ids: Array[StringName], content: Content) -> Array[StackState]:
	var stacks: Array[StackState] = []
	var counts: Dictionary[StringName, int] = {} # keeps the order ids first appear in
	for enemy_id in enemy_ids:
		if not content.units.has_id(enemy_id):
			push_error("GameState.begin_battle: unknown enemy unit '%s'" % enemy_id)
			return []
		counts[enemy_id] = counts.get(enemy_id, 0) + 1
	for enemy_id: StringName in counts:
		stacks.append(StackState.from_type(-1, content.units.get_by_id(enemy_id) as UnitTypeData,
			Ids.SIDE_ENEMY, counts[enemy_id]))
	return stacks


## Writes a finished v2 battle back and clears pending_encounter. Every deployed stack gets the count it has
## left (top creature healed; 0 = the stack is gone from the army) and every deployed champion its HP, at least
## 1: a fallen champion always comes back (4b.4.13). The commander gets their HP, at least 1 after a victory.
## Victory also gives gold (battle_gold_fraction * the gold cost of every beaten creature, rounded
## [PLACEHOLDER]), 1 to 2 random loot cards, and removes the enemy group, as in v1; then the commander's XP for the
## creatures killed, with the levels and card offers it brings (HeroProgression, M12-T1).
## Returns what was added, or null (changing nothing) when no battle is pending or the result is missing.
func apply_battle_result(result: BattleState.Result, content: Content) -> Loot:
	if pending_encounter.is_empty():
		push_error("GameState.apply_battle_result: no battle is pending")
		return null
	if result == null or content == null:
		push_error("GameState.apply_battle_result: needs a result and the content")
		return null
	var victory := result.outcome == Ids.SIDE_HERO
	for type_id: StringName in result.counts_left:
		if not army.set_creature_count(type_id, result.counts_left[type_id]):
			push_error("GameState.apply_battle_result: no stack of '%s' in the army" % type_id)
	for type_id: StringName in result.champion_hp:
		var champion := army.get_champion(type_id)
		if champion == null:
			push_error("GameState.apply_battle_result: no champion '%s' in the army" % type_id)
			continue
		champion.top_hp = clampi(result.champion_hp[type_id], 1, champion.type.hp)
	commander.current_hp = clampi(result.commander_hp, 1 if victory else 0, commander.get_max_hp(content.rules))
	var loot := Loot.new()
	if victory:
		loot.gold = victory_gold(result, content.rules)
		_collect_victory(loot, content, content.cards.get_ids())
		loot.xp = HeroProgression.xp_for_victory(result.killed_enemy_power, content.rules)
		loot.levels_gained = HeroProgression.add_xp(commander, loot.xp, content.cards, rng, content.rules)
	pending_encounter.clear()
	return loot


## Gold a v2 victory pays: battle_gold_fraction of the gold cost of every beaten creature, rounded.
static func victory_gold(result: BattleState.Result, rules: RulesConfig) -> int:
	var beaten_cost := 0
	for enemy: StackState in result.defeated_enemies:
		beaten_cost += enemy.type.gold_cost * enemy.start_count
	return roundi(rules.battle_gold_fraction * beaten_cost)


## Size of an enemy group in the v2 battle (EnemyArmy): one id per creature. Empty when object_id is not an
## enemy group.
func get_enemy_army(object_id: int) -> Array[StringName]:
	var entry: Dictionary = overworld.objects.get(object_id, {})
	if entry.get("type") != Ids.OBJECT_ENEMY_GROUP:
		return [] as Array[StringName]
	return EnemyArmy.ids_from(entry)


## Picks one card of the commander's oldest level-up offer (commander.get_offer()): it joins the collection,
## equipped, and that offer is gone. False (nothing changes) when the card is not in the offer.
func choose_offer(card_id: StringName) -> bool:
	return HeroProgression.choose_offer(commander, card_id, collection)


## True while a battle has been begun and not yet applied or cancelled (saving is refused then).
func is_battle_pending() -> bool:
	return not pending_encounter.is_empty()


## True after a defeat (game over: reload from a save): the commander is down (v2 battle), or every hero is
## (v1 battle). An empty party counts as wiped.
func is_party_wiped() -> bool:
	if commander != null and commander.current_hp <= 0:
		return true
	for hero in party:
		if not hero.is_down:
			return false
	return true


## Adds loot.gold, rolls the loot cards (count, then each card from `card_ids`, in id order) into `loot`
## and the collection, and removes the beaten enemy group or marks the dungeon encounter.
func _collect_victory(loot: Loot, content: Content, card_ids: Array[StringName]) -> void:
	overworld.add_resource(Ids.RESOURCE_GOLD, loot.gold)
	if not card_ids.is_empty():
		var count := rng.roll(content.rules.loot_cards_min, content.rules.loot_cards_max)
		for i in count:
			var card_id := card_ids[rng.roll(0, card_ids.size() - 1)]
			loot.card_ids.append(card_id)
			loot.instance_ids.append(collection.add_card(card_id))
	if pending_encounter["source"] == SOURCE_OVERWORLD:
		overworld.remove_object(pending_encounter["id"])
	elif dungeon != null:
		dungeon.mark_encounter_defeated(StringName(pending_encounter["id"]))


## Why `source_id` is not a battle the party can start where it is now. Empty = it is.
func _check_battle_source(source_id: Variant) -> String:
	if location == Location.OVERWORLD:
		if typeof(source_id) != TYPE_INT or not overworld.objects.has(source_id) \
				or overworld.objects[source_id]["type"] != Ids.OBJECT_ENEMY_GROUP:
			return "%s is not an enemy group on the overworld" % [source_id]
	elif dungeon == null:
		return "location is DUNGEON but there is no dungeon"
	elif typeof(source_id) != TYPE_STRING_NAME and typeof(source_id) != TYPE_STRING:
		return "a dungeon encounter needs a StringName id (got %s)" % [source_id]
	elif dungeon.is_encounter_defeated(StringName(source_id)):
		return "dungeon encounter '%s' is already defeated" % source_id
	return ""


## Fills `army` and `commander` from the rules' starter_* fields. False (with push_error) when one is not in
## the units catalog.
func _add_starter_army(content: Content) -> bool:
	var problems := content.check_starter_units()
	if not problems.is_empty():
		push_error("GameState.new_game: " + "; ".join(problems))
		return false
	for type_id: StringName in content.rules.starter_army:
		army.add_creatures(content.units.get_by_id(type_id) as UnitTypeData, content.rules.starter_army[type_id],
			content.rules)
	for type_id in content.rules.starter_champions:
		army.add_champion(content.units.get_by_id(type_id) as UnitTypeData)
	commander = CommanderState.create(content.units.get_by_id(content.rules.starter_commander) as UnitTypeData,
		content.rules)
	return true
