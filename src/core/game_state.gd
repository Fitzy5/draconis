class_name GameState
extends RefCounted
## Everything a save file needs, and nothing else: army, its formations, commander, recruiting stock, cards, overworld, progress, dungeon,
## location and the Rng. Read-only game data (Content) is passed in, never stored, and never saved.
## GameManager (autoload) holds exactly one GameState. Scenes read it and call its methods;
## SceneRouter swaps scenes. Saved by SaveSystem (format in save_system.gd). Every field below is saved except
## pending_encounter: SaveSystem refuses to save while a battle is pending.
##
## Battle handoff, one place each way:
##   1. begin_battle() checks the enemy group, encounter or dungeon fight and the deployment, records pending_encounter
##      and returns a BattleState.Setup from the army, the champions, the commander, the cards and this game's Rng
##      (so the dice sequence carries on).
##   2. Whoever drives the battle builds a BattleState from it and plays it to the end (or AutoCombat settles it).
##   3. apply_battle_result() writes it back: creature counts, champion and commander HP, and on a victory the XP and
##      the removal of the enemy group or encounter. A dungeon boss clears the dungeon; the red castle wins the game
##      (4c.5.1). Either way pending_encounter is cleared.
##   4. The random find of a victory (EncounterRewards) waits in pending_loot until choose_loot() takes it, or gold instead.
##   cancel_encounter() drops a pending battle that could not be started.
## Each level reached leaves a card offer in commander.pending_offers until choose_offer() picks from it (M12-T1).

enum Location { OVERWORLD, DUNGEON }

var army := Army.new() ## Creature stacks and champions.
var tactics := ArmyTactics.new() ## The formation the army starts its battles in.
var commander: CommanderState ## The player's hero. Set by new_game().
var recruiting := Recruiting.new() ## Creatures for sale at the base (M12-T3). Stocked by new_game().
var settlement := Settlement.new() ## The buildings of the base. Set up by new_game().
var collection := CardCollection.new()
var overworld := OverworldState.new()
var progress := RoadProgress.new() ## Dungeons cleared, battles won, game won (4c.5.1).
var dungeon: DungeonState ## null while on the overworld.
var location: Location = Location.OVERWORLD
var rng := Rng.new()
## What the current battle is about, so its result can be applied:
## {"source": "overworld" or "dungeon", "id": object id (int) or encounter id (StringName)}. Empty when none.
var pending_encounter: Dictionary = {}
## The last victory while the player still has to choose between its find and gold (choose_loot). Null when there is nothing
## to choose. Not saved: SaveSystem refuses to save until the choice is made.
var pending_loot: Loot

const EVENT_CARD_BOUGHT := &"card_bought" ## See buy_card().
const EVENT_ITEM_BOUGHT := &"item_bought" ## See buy_item().
const SOURCE_OVERWORLD := &"overworld"
const SOURCE_DUNGEON := &"dungeon"
## The map a new game starts on.
const DEFAULT_MAP_PATH := "res://data/maps/overworld_03.json"


## What a battle added to the game, for the overworld to report, and what the player can choose from. Empty after a defeat.
class Loot:
	extends RefCounted
	var gold: int = 0 ## Gold taken. 0 until it is chosen.
	var xp: int = 0
	var levels_gained: int = 0 ## Levels that XP gave the commander; each one left an offer to pick from.
	var card_ids: Array[StringName] = [] ## Looted cards, in the order they were added to the collection.
	var instance_ids: Array[int] = [] ## Their collection instance ids, same order.
	var gear_ids: Array[StringName] = [] ## Equipment found, already in army.gear_bag.
	var offer_kind: StringName = &"" ## The random find, one of Ids.REWARDS. Empty when there is nothing to choose.
	var offer_item: Resource ## The CardData or GearData found. Null for XP.
	var offer_xp: int = 0 ## The extra XP, when that is the find.
	var offer_gold: int = 0 ## The gold the player can take instead.
	var encounter_id: StringName = &"" ## The encounter (EncounterData) that was won. Empty for any other fight.
	var event: StringName = &"" ## The kind of map event taken (take_event), with what it gave in gold, xp, gear_ids or recruits.
	var recruits: Dictionary[StringName, int] = {} ## Creature type id -> how many joined.
	var from_chest := false ## Found in the chest of a dungeon, not won in a battle.
	var promoted: Array[StringName] = [] ## Champions who reached a new rank in their class.
	var champion_id: StringName = &"" ## The champion who joined the army. Empty when nobody did.
	var faction: StringName = &"" ## The faction that became a friend (Ids.FACTIONS). Empty when none did.
	## Stack id (StackState.get_deploy_id) -> creatures that came back after the win (Field Medic), already in the army.
	var recovered: Dictionary[StringName, int] = {}

	## Stack id -> the level that stack reached with this battle.
	var stack_levels: Dictionary[StringName, int] = {}


	## Puts a found card into the collection.
	func add_card(card_id: StringName, collection: CardCollection) -> void:
		card_ids.append(card_id)
		instance_ids.append(collection.add_card(card_id))


## A fresh game: the starter army, champions and commander from the rules (starter_army, starter_champions,
## starter_commander), the base's first week of creatures for sale, the starter cards (all equipped),
## the map (`map_data`, or the default map when null) with its start resources, a full day of stamina, and
## the Rng seeded with `seed_value`. `commander_id` is the unit type of the commander the player chose (its class); empty =
## starter_commander. Returns null (with push_error) on content that did not load, an unknown
## card or a map that does not load.
static func new_game(content: Content, starter_card_ids: Array[StringName], seed_value: int,
		map_data: OverworldMapData = null, commander_id: StringName = &"") -> GameState:
	if content == null or not content.is_valid():
		push_error("GameState.new_game: content did not load: %s" % ("no content" if content == null else "; ".join(content.errors)))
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
	if not game._add_starter_army(content, content.rules.starter_commander if commander_id == &"" else commander_id):
		return null
	game.overworld.stamina = OverworldNav.daily_stamina(content.rules, game.commander)
	game.recruiting.setup(content.units)
	game.settlement.setup(content.buildings)
	for card_id in starter_card_ids:
		game.collection.add_card(card_id)
	game.rng.set_seed(seed_value)
	return game


## The new-game cards from the rules data (`starter_cards`, starter_card_count entries [PLACEHOLDER]).
static func default_starter_cards(content: Content) -> Array[StringName]:
	return content.rules.starter_cards.duplicate()


## Dungeon id of an overworld dungeon entrance, or empty when object_id is not one.
func get_dungeon_entrance(object_id: int) -> StringName:
	var entry: Dictionary = overworld.objects.get(object_id, {})
	if entry.get("type") != Ids.OBJECT_DUNGEON_ENTRANCE:
		return &""
	return StringName(entry["dungeon_id"])


## Goes into the dungeon behind an overworld entrance (M6-T1): the party must be on the entrance tile, on
## the overworld, with no battle pending and not defeated, and `layout` must be that entrance's valid dungeon.
## Sets `dungeon` (player at the layout's start, facing its start_facing; entrance_tile = the tile the party is on)
## and location = DUNGEON. A cleared dungeon (progress) is empty: every encounter counts as defeated. In one with a chest
## only those beaten by the time the party left with the treasure stay away.
## The overworld is left as it is. Returns false and changes nothing otherwise.
func enter_dungeon(object_id: int, layout: DungeonData) -> bool:
	if location != Location.OVERWORLD or not pending_encounter.is_empty():
		push_error("GameState.enter_dungeon: only from the overworld with no battle pending")
		return false
	if is_defeated():
		push_error("GameState.enter_dungeon: the commander is down")
		return false
	var dungeon_id := get_dungeon_entrance(object_id)
	if dungeon_id == &"":
		push_error("GameState.enter_dungeon: %d is not a dungeon entrance" % object_id)
		return false
	if overworld.objects[object_id]["tile"] != overworld.get_party_tile():
		push_error("GameState.enter_dungeon: the party is not on entrance %d" % object_id)
		return false
	if layout == null or not layout.is_valid() or layout.id != dungeon_id:
		push_error("GameState.enter_dungeon: entrance %d needs a valid layout of '%s'" % [object_id, dungeon_id])
		return false
	progress.settle_cleared_place(layout)
	dungeon = DungeonState.new()
	dungeon.enter(dungeon_id, overworld.get_party_tile(), layout.start_position(), layout.start_yaw,
		layout.get_boss(), progress.get_place(dungeon_id))
	if not layout.chest.is_empty():
		for encounter_id in dungeon.place.beaten:
			dungeon.mark_encounter_defeated(encounter_id)
	elif progress.is_dungeon_cleared(dungeon_id):
		for encounter in layout.encounters:
			dungeon.mark_encounter_defeated(encounter["id"])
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
	if dungeon.place.chest_taken:
		dungeon.place.beaten = dungeon.defeated_encounters.duplicate()
	dungeon = null
	location = Location.OVERWORLD
	return true


## Takes the ability card and a hero's equipment out of the chest of the dungeon the party is in, once, and clears the dungeon (4j.4). Null (nothing
## changes) when there is no chest here, it is empty, or a battle is pending.
func open_chest(layout: DungeonData, content: Content) -> Loot:
	if location != Location.DUNGEON or dungeon == null or layout == null or layout.id != dungeon.dungeon_id \
			or layout.chest.is_empty() or dungeon.place.chest_taken or not pending_encounter.is_empty():
		return null
	var card_id: StringName = layout.chest["card"]
	if not content.cards.has_id(card_id):
		push_error("GameState.open_chest: the chest of '%s' holds the unknown card '%s'" % [layout.id, card_id])
		return null
	dungeon.place.chest_taken = true
	progress.mark_dungeon_cleared(layout.id)
	var loot := Loot.new()
	loot.from_chest = true
	loot.add_card(card_id, collection)
	EncounterRewards.give_gear(EncounterRewards.pick_gear(content.rules.reward_boss_tier, self, content), self, loot)
	return loot


## Walks the party toward a point (OverworldState.move_party_to) while the enemy groups notice, chase and go home. When the
## party reaches the group that was clicked before its meter is full, it strikes first (4j.1): a share of the army's power
## taken off the group, and group_struck comes before the enemy_zone_entered that starts the battle with those left.
## When nobody is left there is no battle: the victory is already written into the game, and group_destroyed with its loot
## ends the events.
func move_party(point: Vector2, content: Content) -> ActionResult:
	if location != Location.OVERWORLD or is_battle_pending():
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var result := overworld.move_party_to(point, get_march_party(content))
	if not result.ok or result.events[-1]["type"] != OverworldState.EVENT_ENEMY_ZONE_ENTERED:
		return result
	var battle: Dictionary = result.events[-1]
	var object_id: int = battle["object_id"]
	var march := overworld.marches[object_id]
	if not battle["is_target"] or march.meter.is_full():
		return result
	var power := PowerRating.army_power(army, commander, collection.get_average_tier(content.cards), content.rules, Ids.ARENA_OVERWORLD)
	var enemy_ids := get_enemy_army(object_id)
	var whole: Array[StringName] = []
	if march.is_guard:
		whole = enemy_ids + EnemyArmy.ids_from({EnemyArmy.KEY: march.killed})
	var strike := FirstStrike.strike(enemy_ids, FirstStrike.strength(power, Ids.ARENA_OVERWORLD, content.rules), content, whole)
	if strike == null or strike.killed.is_empty():
		return result
	overworld.apply_strike(object_id, strike)
	var killed: Dictionary[StringName, int] = {}
	for unit_id in strike.killed:
		killed[unit_id] = killed.get(unit_id, 0) + 1
	result.events.pop_back()
	result.events.append({"type": OverworldState.EVENT_GROUP_STRUCK, "object_id": object_id, "killed": killed,
		"left": strike.left.size()})
	if strike.left.is_empty():
		var all_killed := EnemyArmy.ids_from({EnemyArmy.KEY: march.killed})
		pending_encounter = {"source": SOURCE_OVERWORLD, "id": object_id}
		var loot := apply_battle_result(FirstStrike.won_outright(all_killed, commander, content), content)
		result.events.append({"type": OverworldState.EVENT_GROUP_DESTROYED, "object_id": object_id, "loot": loot})
	else:
		result.events.append(battle)
	return result


## One hit of the sword on a group in the dungeon (4j.1): a share of the army's power taken off it. What is too little for
## the next creature counts for the next hit. A boss keeps half of its army. Events: group_struck {"encounter_id",
## "killed": {unit id: int}, "left": int}, and when nobody is left group_destroyed {"encounter_id", "loot"}: the victory is
## then already written into the game. Fails when no such group stands here or a battle is pending.
func strike_dungeon_group(encounter_id: StringName, layout: DungeonData, content: Content) -> ActionResult:
	var encounter := layout.get_encounter(encounter_id) if layout != null else {}
	if location != Location.DUNGEON or dungeon == null or is_battle_pending() or encounter.is_empty() \
			or layout.id != dungeon.dungeon_id or dungeon.is_encounter_defeated(encounter_id):
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var power := PowerRating.army_power(army, commander, collection.get_average_tier(content.cards), content.rules, Ids.ARENA_DUNGEON)
	var strength: float = FirstStrike.strength(power, Ids.ARENA_DUNGEON, content.rules) + dungeon.strike_leftover.get(encounter_id, 0.0)
	var whole: Array[StringName] = []
	if encounter.has("boss"):
		whole = EnemyArmy.ids_from(encounter)
	var strike := FirstStrike.strike(dungeon.get_army(encounter), strength, content, whole)
	if strike == null:
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	dungeon.apply_strike(encounter_id, strike)
	var killed: Dictionary[StringName, int] = {}
	for unit_id in strike.killed:
		killed[unit_id] = killed.get(unit_id, 0) + 1
	var events: Array[Dictionary] = [{"type": OverworldState.EVENT_GROUP_STRUCK, "encounter_id": encounter_id,
		"killed": killed, "left": strike.left.size()}]
	if strike.left.is_empty():
		pending_encounter = {"source": SOURCE_DUNGEON, "id": encounter_id}
		var result := FirstStrike.won_outright(dungeon.get_killed(encounter_id), commander, content)
		events.append({"type": OverworldState.EVENT_GROUP_DESTROYED, "encounter_id": encounter_id,
			"loot": apply_battle_result(result, content)})
	return ActionResult.success(events)


## Ends the day (OverworldState.end_day) with the enemy groups' part of it. on_new_day comes after it.
func end_day(content: Content) -> ActionResult:
	return overworld.end_day(content.rules, commander, get_march_party(content))


## What the enemy groups on the map see of this army.
func get_march_party(content: Content) -> EnemyMarch.Party:
	var party := EnemyMarch.Party.new()
	party.stealth = army.get_stealth(commander, Ids.ARENA_OVERWORLD, content.rules)
	party.speed = commander.get_speed()
	party.units = content.units
	party.rules = content.rules
	return party


## Object id of the base (the `town` object, 4b.4.12) the party is standing on, or -1. Only on the overworld.
func get_base_at_party() -> int:
	if location != Location.OVERWORLD:
		return -1
	var object_id := overworld.get_object_at(overworld.get_party_tile())
	if object_id == -1 or overworld.objects[object_id]["type"] != Ids.OBJECT_TOWN:
		return -1
	return object_id


## Visiting the base (M12-T4): the champions and the commander are healed to full (4b.4.13).
## Creature stacks are not changed. Returns false and changes nothing when the party is not on the base, a
## battle is pending or the content did not load.
func visit_base(content: Content) -> bool:
	if content == null or not content.is_valid():
		push_error("GameState.visit_base: content did not load")
		return false
	if not pending_encounter.is_empty() or get_base_at_party() == -1:
		return false
	for champion in army.champions:
		champion.top_hp = BaseStats.max_hp(champion.type, commander)
	commander.current_hp = commander.get_max_hp(content.rules)
	return true


## Where a battle against `source_id` (as in begin_battle) is fought, for its looks (PlaceLook, M18-T2): the dungeon id,
## Ids.PLACE_RED_CASTLE, or the region the party is in (&"" on a map without regions). It changes no rules: those
## follow the arena.
func get_battle_place(source_id: Variant) -> StringName:
	if location == Location.DUNGEON:
		return dungeon.dungeon_id if dungeon != null else &""
	if typeof(source_id) == TYPE_INT and overworld.objects.has(source_id) \
			and overworld.objects[source_id]["type"] == Ids.OBJECT_RED_CASTLE:
		return Ids.PLACE_RED_CASTLE
	return overworld.region_at(overworld.get_party_tile())


## Builds a building of the town or improves it by a level (Settlement.build), from anywhere. A new shop has its stock at
## once. Refused during a battle (ERR_INVALID_ACTION).
func build(building_id: StringName, content: Content) -> ActionResult:
	if is_battle_pending():
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	var result := settlement.build(content.buildings.get_by_id(building_id) as BuildingData, overworld)
	if result.ok and building_id == Ids.BUILDING_EQUIPMENT_SHOP:
		restock_shop(content)
	return result


## The ability cards a building sells at its level, by tier and then name. Also those the commander cannot use yet.
func get_cards_for_sale(building_id: StringName, content: Content) -> Array[CardData]:
	var building := content.buildings.get_by_id(building_id) as BuildingData
	var cards: Array[CardData] = []
	for card: CardData in content.cards.get_all():
		if building != null and building.sells(card, settlement.get_level(building_id)):
			cards.append(card)
	cards.sort_custom(func(a: CardData, b: CardData) -> bool:
		return a.tier < b.tier if a.tier != b.tier else a.display_name < b.display_name)
	return cards


## Buys a copy of an ability card from a building of the town, from anywhere. Event: card_bought {"card": StringName, "cost": int,
## "gold_left": int}. Fails and changes nothing, checked in this order: during a battle (ERR_INVALID_ACTION), the building
## does not stand (ERR_NOT_BUILT) or does not sell it at its level (ERR_NOT_AVAILABLE), too little gold (ERR_NOT_ENOUGH_GOLD).
func buy_card(building_id: StringName, card_id: StringName, content: Content) -> ActionResult:
	if is_battle_pending():
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	if not settlement.has_building(building_id):
		return ActionResult.failure(ActionResult.ERR_NOT_BUILT)
	var card := content.cards.get_by_id(card_id) as CardData
	if not get_cards_for_sale(building_id, content).has(card):
		return ActionResult.failure(ActionResult.ERR_NOT_AVAILABLE)
	var price := content.rules.card_prices[card.tier - 1]
	if price > overworld.get_resource(Ids.RESOURCE_GOLD):
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_GOLD)
	overworld.add_resource(Ids.RESOURCE_GOLD, -price)
	collection.add_card(card_id)
	return ActionResult.success([{"type": EVENT_CARD_BOUGHT, "card": card_id, "cost": price,
		"gold_left": overworld.get_resource(Ids.RESOURCE_GOLD)}])


## Buys an item the shop has in stock, from anywhere, for the inventory. Event: item_bought {"item": StringName, "cost": int,
## "gold_left": int}. Fails and changes nothing, checked in this order: during a battle (ERR_INVALID_ACTION), without the
## shop (ERR_NOT_BUILT), not in stock (ERR_NOT_AVAILABLE), too little gold (ERR_NOT_ENOUGH_GOLD).
func buy_item(item_id: StringName, content: Content) -> ActionResult:
	if is_battle_pending():
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	if not settlement.has_building(Ids.BUILDING_EQUIPMENT_SHOP):
		return ActionResult.failure(ActionResult.ERR_NOT_BUILT)
	var item := content.gear.get_by_id(item_id) as GearData
	# A fight may have given a special piece since it was put on the shelf.
	if not settlement.stock.has(item_id) or ItemPool.is_taken(item, self):
		return ActionResult.failure(ActionResult.ERR_NOT_AVAILABLE)
	var price := ItemPool.price(item, content.rules)
	if price > overworld.get_resource(Ids.RESOURCE_GOLD):
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_GOLD)
	overworld.add_resource(Ids.RESOURCE_GOLD, -price)
	settlement.stock.erase(item_id)
	army.add_gear(item)
	return ActionResult.success([{"type": EVENT_ITEM_BOUGHT, "item": item_id, "cost": price,
		"gold_left": overworld.get_resource(Ids.RESOURCE_GOLD)}])


## New random items for the shop: shop_size different ones the player can still get, of tiers up to the level of the town.
func restock_shop(content: Content) -> void:
	var left := ItemPool.get_left(settlement.get_town_level(), self, content)
	settlement.stock.clear()
	settlement.stock_day = overworld.day
	while settlement.stock.size() < content.rules.shop_size and not left.is_empty():
		settlement.stock.append(left.pop_at(rng.roll(0, left.size() - 1)).id)


## What a unit of the party wears: the commander or a hero by its type id, a creature stack by its own (StackState.get_deploy_id).
func get_worn(wearer: StringName) -> Array[GearData]:
	var stack := army.find_stack(wearer)
	return stack.gear if stack != null else commander.gear.get_worn(wearer)


## Places for equipment a unit of the party has now: a stack opens them with its level.
func get_gear_places(wearer: StringName, rules: RulesConfig) -> int:
	var stack := army.find_stack(wearer)
	return stack.get_gear_places(rules) if stack != null else rules.equipment_slots


## True when this unit of the party could put the item on now, in a free place or in that of `instead_of`, which it wears.
func can_wear(wearer: StringName, item: GearData, rules: RulesConfig, instead_of: GearData = null) -> bool:
	var unit := army.find_unit(wearer)
	var type := unit.type if unit != null else (commander.type if wearer == commander.type.id else null)
	var worn := get_worn(wearer)
	return item != null and item.fits(type) and not worn.has(item) \
		and (worn.has(instead_of) or worn.size() < get_gear_places(wearer, rules))


## A unit of the party puts on an item from the bag; `instead_of` goes back there. More HP raises only the maximum, and the
## HP of the commander or a hero never stay above it. False (nothing changes) when the bag has none, when can_wear()
## says no, and during a battle.
func equip_item(wearer: StringName, item: GearData, rules: RulesConfig, instead_of: GearData = null) -> bool:
	if is_battle_pending() or not army.gear_bag.has(item) or not can_wear(wearer, item, rules, instead_of):
		return false
	var worn := get_worn(wearer)
	var place := worn.find(instead_of)
	if place == -1:
		worn.append(item)
	else:
		worn[place] = item
		army.add_gear(instead_of)
	army.take_gear(item)
	_set_worn(wearer, worn, rules)
	return true


## Takes an item off, into the bag, with the same HP rule. False when this unit does not wear it, and during a battle.
func unequip_item(wearer: StringName, item: GearData, rules: RulesConfig) -> bool:
	var worn := get_worn(wearer)
	if is_battle_pending() or not worn.has(item):
		return false
	worn.erase(item)
	army.add_gear(item)
	_set_worn(wearer, worn, rules)
	return true


func _set_worn(wearer: StringName, worn: Array[GearData], rules: RulesConfig) -> void:
	if army.find_stack(wearer) != null:
		return # its own list, changed already
	commander.gear.set_worn(wearer, worn)
	var hero := army.get_champion(wearer)
	if hero != null:
		hero.top_hp = mini(hero.top_hp, BaseStats.max_hp(hero.type, commander))
	else:
		commander.current_hp = mini(commander.current_hp, commander.get_max_hp(rules))


## Splits half of a stack off (rounded down) into a new stack (Army.split_stack). False when that cannot be done, and during a battle.
func split_stack(stack_id: StringName, rules: RulesConfig) -> bool:
	var stack := army.find_stack(stack_id)
	@warning_ignore("integer_division")
	return not is_battle_pending() and stack != null and army.split_stack(stack_id, stack.count / 2, rules) != null


## Joins two stacks of one type (Army.merge_stacks). False when that cannot be done, and during a battle.
func merge_stacks(from_id: StringName, into_id: StringName) -> bool:
	return not is_battle_pending() and army.merge_stacks(from_id, into_id)


## Picks one of the traits on offer for a stack that reached a level (UnitTraits), for good, and rolls the offer for its next
## open pick. False when it is not on offer.
func pick_trait(stack_id: StringName, trait_id: StringName, content: Content) -> bool:
	var stack := army.find_stack(stack_id)
	if is_battle_pending() or stack == null or not stack.has_open_trait(content.rules):
		return false
	for unit_trait in stack.trait_offer:
		if unit_trait.id == trait_id:
			stack.traits.append(unit_trait)
			stack.trait_offer.clear()
			UnitTraits.roll_offer(stack, content.unit_traits, overworld.get_taught_elements(content.rules), rng, content.rules)
			return true
	return false


## Picks every open trait of a stack by itself (UnitTraits.best_of).
func auto_pick_traits(stack_id: StringName, content: Content) -> void:
	var stack := army.find_stack(stack_id)
	while stack != null and not stack.trait_offer.is_empty():
		if not pick_trait(stack_id, UnitTraits.best_of(stack).id, content):
			return


## Rolls what the stacks with an open pick can choose from, where that is not done yet.
func roll_trait_offers(content: Content) -> void:
	for stack in army.stacks:
		UnitTraits.roll_offer(stack, content.unit_traits, overworld.get_taught_elements(content.rules), rng, content.rules)


## Recruits at the base (Recruiting.buy). Refused with ERR_OUT_OF_RANGE while the party is not there: everything else
## can be bought from afar. ERR_BARRACKS_LEVEL for a type that needs a better barracks.
func recruit(type_id: StringName, amount: int, content: Content) -> ActionResult:
	if get_base_at_party() == -1:
		return ActionResult.failure(ActionResult.ERR_OUT_OF_RANGE)
	if not is_unlocked(content.units.get_by_id(type_id) as UnitTypeData):
		return ActionResult.failure(ActionResult.ERR_BARRACKS_LEVEL)
	return recruiting.buy(type_id, amount, army, overworld, content.units, content.rules)


## True when the barracks is good enough to recruit this type. Also for what is never for sale: Recruiting.buy refuses that.
func is_unlocked(type: UnitTypeData) -> bool:
	return not Recruiting.is_for_sale(type) or type.barracks_level <= settlement.get_level(Ids.BUILDING_BARRACKS)


## Improves a creature stack (its get_deploy_id()) in the barracks by one tier (UnitTiers). Event: tier_improved {"unit": StringName, "tier":
## int (now), "cost": int, "gold_left": int}. Fails and changes nothing, checked in this order: during a battle (ERR_INVALID_ACTION),
## the party is not at the base (ERR_OUT_OF_RANGE), no such stack (ERR_INVALID_TARGET), it has the last tier
## (ERR_NOT_AVAILABLE), the barracks is too low (ERR_BARRACKS_LEVEL), too little gold (ERR_NOT_ENOUGH_GOLD).
func improve_tier(stack_id: StringName, content: Content) -> ActionResult:
	if is_battle_pending():
		return ActionResult.failure(ActionResult.ERR_INVALID_ACTION)
	if get_base_at_party() == -1:
		return ActionResult.failure(ActionResult.ERR_OUT_OF_RANGE)
	var stack := army.find_stack(stack_id)
	if stack == null:
		return ActionResult.failure(ActionResult.ERR_INVALID_TARGET)
	if stack.barracks_tier > content.rules.unit_tier_price_shares.size():
		return ActionResult.failure(ActionResult.ERR_NOT_AVAILABLE)
	if stack.barracks_tier >= UnitTiers.max_tier(settlement.get_level(Ids.BUILDING_BARRACKS), content.rules):
		return ActionResult.failure(ActionResult.ERR_BARRACKS_LEVEL)
	var cost := UnitTiers.next_price(stack, content.rules)
	if cost > overworld.get_resource(Ids.RESOURCE_GOLD):
		return ActionResult.failure(ActionResult.ERR_NOT_ENOUGH_GOLD)
	overworld.add_resource(Ids.RESOURCE_GOLD, -cost)
	stack.barracks_tier += 1
	return ActionResult.success([{"type": &"tier_improved", "unit": stack_id, "tier": stack.barracks_tier, "cost": cost,
		"gold_left": overworld.get_resource(Ids.RESOURCE_GOLD)}])


## Gold every End Day brings now.
func get_income(rules: RulesConfig) -> int:
	return rules.town_income[settlement.get_town_level() - 1]


## Object id of the base, wherever the party is, or -1 on a map without one.
func find_base() -> int:
	for object_id: int in overworld.objects:
		if overworld.objects[object_id]["type"] == Ids.OBJECT_TOWN:
			return object_id
	return -1


## Called when End Day has begun a new day: restocks the base (Recruiting.on_new_day) and, every shop_days days, the shop, and pays the
## daily gold (4g). Returns the gold paid.
func on_new_day(content: Content) -> int:
	recruiting.on_new_day(overworld.day, content.units, content.rules)
	if settlement.has_building(Ids.BUILDING_EQUIPMENT_SHOP) and overworld.day - settlement.stock_day >= content.rules.shop_days:
		restock_shop(content)
	overworld.add_resource(Ids.RESOURCE_GOLD, get_income(content.rules))
	return get_income(content.rules)


## Drops a pending battle without changing anything else (the battle could not be set up).
## Takes what the landmark the party stands on holds (MapEvent), once: gold, a piece of equipment, creatures for the army, or
## XP for the commander. The landmark stays as scenery. Null (nothing changes) when there is nothing to take, or the army has
## no place for the creatures.
func take_event(object_id: int, content: Content) -> Loot:
	var entry: Dictionary = overworld.objects.get(object_id, {})
	if location != Location.OVERWORLD or not pending_encounter.is_empty() or entry.get("type") != Ids.OBJECT_LANDMARK \
			or MapEvent.open_kind(entry) == &"" or entry["tile"] != overworld.get_party_tile():
		return null
	var key := MapEvent.key_of(entry)
	var loot := Loot.new()
	loot.event = MapEvent.open_kind(entry)
	match key:
		"gold":
			loot.gold = int(entry[key])
			overworld.add_resource(Ids.RESOURCE_GOLD, loot.gold)
		"item":
			EncounterRewards.give_gear(EncounterRewards.pick_gear(int(entry[key]), self, content), self, loot)
		"units":
			for type_id: Variant in entry[key]:
				var type := content.units.get_by_id(StringName(str(type_id))) as UnitTypeData
				if army.add_creatures(type, int(entry[key][type_id]), content.rules):
					loot.recruits[type.id] = int(entry[key][type_id])
			if loot.recruits.is_empty():
				return null
		"xp":
			loot.xp = int(entry[key])
			loot.levels_gained = HeroProgression.add_xp(commander, loot.xp, content.cards, rng, content.rules, content.skills,
				army, collection)
	entry.erase(key)
	return loot


func cancel_encounter() -> void:
	pending_encounter.clear()


## True when object_id is the red castle and the final battle can start there: the last stretch is beaten and the
## game is not won yet (a won save can be played on, but the castle has fallen).
func is_castle_ready(object_id: int) -> bool:
	return overworld.objects.get(object_id, {}).get("type") == Ids.OBJECT_RED_CASTLE \
		and RoadProgress.is_castle_open(overworld) and not progress.won


## The definition of an `encounter` object on the map (4d.4), or null when object_id is not one.
func get_encounter(object_id: int, content: Content) -> EncounterData:
	var entry: Dictionary = overworld.objects.get(object_id, {})
	if entry.get("type") != Ids.OBJECT_ENCOUNTER:
		return null
	return content.encounters.get_by_id(StringName(entry["encounter_id"])) as EncounterData


## The stacks that friendly factions send to a battle against `source_id` (as in begin_battle): one each at the red castle,
## none anywhere else. New objects on every call; deploy them like units of the army.
func get_allies(source_id: Variant, content: Content) -> Array[StackState]:
	if location != Location.OVERWORLD or typeof(source_id) != TYPE_INT \
			or overworld.objects.get(source_id, {}).get("type") != Ids.OBJECT_RED_CASTLE:
		return []
	return FactionAllies.make_stacks(progress.factions, content)


## Builds the battle for an enemy group, an encounter the party stands on or the red castle (overworld object
## id, int) or a dungeon encounter (StringName id), and records it in pending_encounter. The arena follows `location`. `placements` are the
## deployed stacks and champions, each a unit of this game's army, or at the red castle one of get_allies(); the commander always fights, at
## `commander_anchor` (BattleState picks the place by default). Each enemy id is one creature: the same id
## listed several times is one stack of that many. The battle uses the equipped cards and this game's Rng.
## Returns null (with push_error) and records nothing when a battle is already pending, the source is not a
## battle, an enemy id is unknown, a placement is neither from the army nor an ally here, or BattleState.check_setup() refuses the
## deployment.
func begin_battle(source_id: Variant, enemy_ids: Array[StringName], placements: Array[BattleState.Placement],
		content: Content, commander_anchor := BattleState.AUTO_ANCHOR) -> BattleState.Setup:
	if content == null or not content.is_valid():
		push_error("GameState.begin_battle: content did not load")
		return null
	if not pending_encounter.is_empty():
		push_error("GameState.begin_battle: a battle is already pending: %s" % pending_encounter)
		return null
	var problem := _check_battle_source(source_id, content)
	if not problem.is_empty():
		push_error("GameState.begin_battle: " + problem)
		return null
	var allies := get_allies(source_id, content)
	for placement in placements:
		if placement == null or not (army.stacks.has(placement.source) or army.champions.has(placement.source)
				or (not allies.is_empty() and FactionAllies.is_sent_by(progress.factions, placement.source, content))):
			push_error("GameState.begin_battle: a deployed unit is not in the army")
			return null
	var config := BattleState.Setup.new()
	var source := SOURCE_OVERWORLD if location == Location.OVERWORLD else SOURCE_DUNGEON
	config.arena = Ids.ARENA_OVERWORLD if source == SOURCE_OVERWORLD else Ids.ARENA_DUNGEON
	config.enemies = make_enemy_stacks(enemy_ids, content)
	if config.enemies.is_empty() and not enemy_ids.is_empty():
		return null
	if source == SOURCE_OVERWORLD and overworld.marches.has(source_id):
		config.killed_before = make_enemy_stacks(EnemyArmy.ids_from({EnemyArmy.KEY: overworld.marches[source_id].killed}), content)
	elif source == SOURCE_DUNGEON:
		config.killed_before = make_enemy_stacks(dungeon.get_killed(source_id), content)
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


## Enemy stacks for a battle: each id is one creature, and an id listed several times is one stack of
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


## Writes a finished battle back and clears pending_encounter. Every deployed stack gets the count it has
## left, after a win plus those that passives bring back (Field Medic) (top creature healed; 0 = the stack is gone
## from the army) and every deployed champion its HP, at least
## 1: a fallen champion always comes back (4b.4.13). The commander gets their HP, at least 1 after a victory.
## Victory also removes the enemy group or encounter or marks the dungeon encounter; an encounter's champion and faction
## join too; then the commander's XP for the creatures killed, with the levels and offers it brings (HeroProgression,
## M12-T1). It counts in progress.battles_won, and the red castle sets progress.won. Any other victory leaves a choice in
## pending_loot, for choose_loot(): the find of the fight's tier (EncounterRewards) or gold (victory_gold).
## Returns what was added, or null (changing nothing) when no battle is pending or the result is missing.
func apply_battle_result(result: BattleState.Result, content: Content) -> Loot:
	if pending_encounter.is_empty():
		push_error("GameState.apply_battle_result: no battle is pending")
		return null
	if result == null or content == null:
		push_error("GameState.apply_battle_result: needs a result and the content")
		return null
	var victory := result.outcome == Ids.SIDE_HERO
	var loot := Loot.new()
	for stack_id: StringName in result.counts_left:
		var stack := army.find_stack(stack_id)
		if stack == null:
			push_error("GameState.apply_battle_result: no stack '%s' in the army" % stack_id)
			continue
		var left := result.counts_left[stack_id]
		if victory:
			@warning_ignore("integer_division") # rounded down
			var recovered := (stack.count - left) * commander.get_passive_bonus(Ids.PASSIVE_RECOVER_PCT) / 100
			if recovered > 0:
				loot.recovered[stack_id] = recovered
				left += recovered
		army.set_creature_count(stack_id, left)
		if victory and left > 0:
			_train_stack(loot, stack, content.rules)
	for type_id: StringName in result.champion_hp:
		var champion := army.get_champion(type_id)
		if champion == null:
			push_error("GameState.apply_battle_result: no champion '%s' in the army" % type_id)
			continue
		champion.top_hp = clampi(result.champion_hp[type_id], 1, BaseStats.max_hp(champion.type, commander))
	commander.current_hp = clampi(result.commander_hp, 1 if victory else 0, commander.get_max_hp(content.rules))
	if victory:
		loot.offer_gold = victory_gold(result, content.rules, commander)
		loot.xp = HeroProgression.xp_for_victory(result.killed_enemy_power, content.rules, commander)
		var is_boss := result.defeated_enemies.any(func(enemy: StackState) -> bool:
			return enemy.type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER)
		_collect_victory(loot, is_boss, content)
		_train_heroes(loot, result, content.rules)
		loot.levels_gained = HeroProgression.add_xp(commander, loot.xp, content.cards, rng, content.rules,
			content.skills, army, collection)
		roll_trait_offers(content)
		pending_loot = loot if loot.offer_kind != &"" else null
	pending_encounter.clear()
	return loot


## The player's choice after a victory: the gold, or the random find. What was taken is then in the game and in the Loot
## of the battle. False (nothing changes) when there is nothing to choose.
func choose_loot(take_gold: bool, content: Content) -> bool:
	if pending_loot == null or content == null:
		return false
	var loot := pending_loot
	pending_loot = null
	if take_gold:
		loot.gold = loot.offer_gold
		overworld.add_resource(Ids.RESOURCE_GOLD, loot.gold)
	else:
		EncounterRewards.give_offer(self, content, loot)
	return true


## Gold a victory offers: battle_gold_fraction of the gold cost of every beaten creature, rounded, with the
## commander's passives (Spoils of War).
static func victory_gold(result: BattleState.Result, rules: RulesConfig, commander_state: CommanderState = null) -> int:
	var beaten_cost := 0
	for enemy: StackState in result.defeated_enemies:
		beaten_cost += enemy.type.gold_cost * enemy.start_count
	var amount := rules.battle_gold_fraction * beaten_cost
	return roundi(amount if commander_state == null else commander_state.raise_by_passive(amount, Ids.PASSIVE_GOLD_PCT))


## The army of an enemy group, an encounter or the red castle (EnemyArmy): one id per creature. Empty when object_id is
## none of them, and for the castle while it cannot be fought (is_castle_ready). An encounter's army is in its
## definition, so it needs `content`.
func get_enemy_army(object_id: int, content: Content = null) -> Array[StringName]:
	var encounter := get_encounter(object_id, content) if content != null else null
	if encounter != null:
		return EnemyArmy.ids_from({EnemyArmy.KEY: encounter.army})
	var entry: Dictionary = overworld.objects.get(object_id, {})
	if entry.get("type") != Ids.OBJECT_ENEMY_GROUP and not is_castle_ready(object_id):
		return [] as Array[StringName]
	return EnemyArmy.ids_from(entry)


## Picks one entry of the commander's oldest level-up offer (commander.get_offer()): a card joins the collection,
## equipped; an ability is learned. That offer is then gone. False (nothing changes) when it is not in the offer.
func choose_offer(offer_id: StringName, content: Content) -> bool:
	return HeroProgression.choose_offer(commander, offer_id, collection, content.skills, content.rules)


## True while a battle has been begun and not yet applied or cancelled (saving is refused then).
func is_battle_pending() -> bool:
	return not pending_encounter.is_empty()


## True after a defeat (game over: reload from a save): the commander is down.
func is_defeated() -> bool:
	return commander == null or commander.current_hp <= 0


## True when the last day of a main objective has passed and it is not done: the game is lost (reload from a save).
func is_out_of_time(rules: RulesConfig) -> bool:
	return progress.get_days_left(overworld, rules) < 0


## Rolls the find of the fight (4d.5), and removes the beaten enemy group or encounter or marks the dungeon encounter. The
## red castle stays on the map, gives nothing, and the game is won.
func _collect_victory(loot: Loot, is_boss: bool, content: Content) -> void:
	progress.battles_won += 1
	if pending_encounter["source"] == SOURCE_OVERWORLD:
		_collect_overworld_victory(pending_encounter["id"], is_boss, loot, content)
	else:
		_collect_dungeon_victory(StringName(pending_encounter["id"]), is_boss, loot, content)


func _collect_overworld_victory(object_id: int, is_boss: bool, loot: Loot, content: Content) -> void:
	var entry: Dictionary = overworld.objects[object_id]
	var tier: int = entry.get("reward_tier", EncounterRewards.DEFAULT_TIER)
	var event := &""
	match entry["type"]:
		Ids.OBJECT_RED_CASTLE:
			progress.won = true
			return
		Ids.OBJECT_ENCOUNTER:
			var encounter := get_encounter(object_id, content)
			loot.encounter_id = encounter.id
			tier = encounter.stars
			event = encounter.event
			_join_from(encounter, loot, content)
			overworld.free_settlements(encounter.id)
	EncounterRewards.roll_offer(tier, is_boss, self, content, loot, event)
	overworld.remove_object(object_id)


## A won battle for a creature stack that fought in it and has creatures left.
func _train_stack(loot: Loot, stack: StackState, rules: RulesConfig) -> void:
	var before := stack.get_level(rules)
	stack.xp += 1.0
	if stack.get_level(rules) > before:
		loot.stack_levels[stack.get_deploy_id()] = stack.get_level(rules)


## The XP of a victory for the heroes: all of it for those who fought, a share for the others. A new rank brings its extra HP
## at once.
func _train_heroes(loot: Loot, result: BattleState.Result, rules: RulesConfig) -> void:
	for champion in army.champions:
		if champion.type.id == loot.champion_id:
			continue
		var before := BaseStats.max_hp(champion.type, commander)
		var share := 1.0 if result.champion_hp.has(champion.type.id) else rules.hero_reserve_xp_share
		if commander.hero_ranks.add_xp(champion.type, roundi(loot.xp * share)):
			loot.promoted.append(champion.type.id)
			champion.top_hp += BaseStats.max_hp(champion.type, commander) - before


## The first champion of a won encounter who is not in the army joins it, at full HP and with the XP of a hero who was never deployed, and its faction becomes a friend.
func _join_from(encounter: EncounterData, loot: Loot, content: Content) -> void:
	for champion_id in encounter.champions:
		if army.add_champion(content.units.get_by_id(champion_id) as UnitTypeData):
			loot.champion_id = champion_id
			commander.hero_ranks.xp[champion_id] = roundi(commander.xp * content.rules.hero_reserve_xp_share)
			army.get_champion(champion_id).top_hp = BaseStats.max_hp(army.get_champion(champion_id).type, commander)
			break
	if progress.add_faction(encounter.faction):
		loot.faction = encounter.faction


## A fight in a dungeon has a find of reward_dungeon_tier. A boss with a card of its own has that one, once, and clears the
## dungeon. Where there is a chest, it holds that card and clears the dungeon instead.
func _collect_dungeon_victory(encounter_id: StringName, is_boss: bool, loot: Loot, content: Content) -> void:
	dungeon.mark_encounter_defeated(encounter_id)
	if dungeon.boss.get("id") != encounter_id or not dungeon.boss["boss"].has("card"):
		EncounterRewards.roll_offer(content.rules.reward_dungeon_tier, is_boss or dungeon.boss.get("id") == encounter_id,
			self, content, loot)
	elif progress.mark_dungeon_cleared(dungeon.dungeon_id):
		var card_id: StringName = dungeon.boss["boss"]["card"]
		if content.cards.has_id(card_id):
			EncounterRewards.offer_card(content.cards.get_by_id(card_id) as CardData, loot)
		else:
			push_error("GameState: the boss of '%s' gives the unknown card '%s'" % [dungeon.dungeon_id, card_id])


## Why `source_id` is not a battle the party can start where it is now. Empty = it is.
func _check_battle_source(source_id: Variant, content: Content) -> String:
	if location == Location.OVERWORLD:
		if typeof(source_id) == TYPE_INT and overworld.objects.get(source_id, {}).get("type") == Ids.OBJECT_RED_CASTLE:
			if progress.won:
				return "the red castle has already fallen"
			if not is_castle_ready(source_id):
				return "the red castle is closed until the last stretch is beaten"
		elif typeof(source_id) == TYPE_INT and overworld.objects.get(source_id, {}).get("type") == Ids.OBJECT_ENCOUNTER:
			if get_encounter(source_id, content) == null:
				return "unknown encounter '%s'" % overworld.objects[source_id]["encounter_id"]
			if overworld.objects[source_id]["tile"] != overworld.get_party_tile():
				return "the party is not on encounter %d" % source_id
		elif typeof(source_id) != TYPE_INT or not overworld.objects.has(source_id) \
				or overworld.objects[source_id]["type"] != Ids.OBJECT_ENEMY_GROUP:
			return "%s is not an enemy group or encounter on the overworld" % [source_id]
	elif dungeon == null:
		return "location is DUNGEON but there is no dungeon"
	elif typeof(source_id) != TYPE_STRING_NAME and typeof(source_id) != TYPE_STRING:
		return "a dungeon encounter needs a StringName id (got %s)" % [source_id]
	elif dungeon.is_encounter_defeated(StringName(source_id)):
		return "dungeon encounter '%s' is already defeated" % source_id
	return ""


## Fills `army` and `commander` from the rules' starter_* fields. False (with push_error) when one is not in
## the units catalog.
func _add_starter_army(content: Content, commander_id: StringName) -> bool:
	var problems := content.check_starter_units()
	if not problems.is_empty():
		push_error("GameState.new_game: " + "; ".join(problems))
		return false
	for type_id: StringName in content.rules.starter_army:
		army.add_creatures(content.units.get_by_id(type_id) as UnitTypeData, content.rules.starter_army[type_id],
			content.rules)
	for type_id in content.rules.starter_champions:
		army.add_champion(content.units.get_by_id(type_id) as UnitTypeData)
	commander = CommanderState.create(content.units.get_by_id(commander_id) as UnitTypeData, content.rules)
	return commander != null
