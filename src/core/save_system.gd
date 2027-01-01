class_name SaveSystem
extends RefCounted
## Turns a GameState into JSON and back. The only place that knows the save format.
## Files: user://saves/slot_N.json with a top-level "version" field (SAVE_VERSION).
## Definitions are saved by id (unit type id, card id, map id, dungeon id) and resolved through
## Content and the data files on load. Implemented in M7-T1, version 2 in M14-T1, version 3 in M22-T9.
##
## Format, version 3 (every field is optional; see "Missing fields" below):
##   {"version": 3,
##    "saved_at": unix seconds (written by save_to_slot only, for the slot list),
##    "location": "overworld" or "dungeon",
##    "army": {"stacks": [{"type": unit type id, "count": int >= 1, "xp": won battles >= 0, "tier": int >= 1 (UnitTiers), "traits": [ids of the traits picked,
##                         in order], "offer": [trait ids to pick from now],
##                         "gear": [ids of the equipment it wears, in the order put on],
##                         "id": only for a stack that was split off: its type id, "#" and a number from 2}, ...],
##             "gear_bag": {gear id: int >= 1, how many of it nobody wears},
##             "champions": [{"type": unit type id, "hp": int >= 1}, ...]},
##    "tactics": {"chosen": id of a formation, one of the player's own, or "" (by hand),
##                "own": {own formation id: {arena: {unit id (of a split stack its "id") or "commander": [x, y] its anchor}}}},
##    "commander": {"type": unit type id, "level": int >= 1, "xp", "sp", "kn", "hp": int >= 0,
##                  "pending_offers": [[card ids], ...] level-up offers not picked yet, oldest first
##                                                     (ability ids of data/skills among them),
##                  "gear": {unit type id of the commander or a hero: [ids of the gear it wears, in the order put on]},
##                  "passives": {passive id: times found, int >= 1},
##                  "hero_xp": {champion type id: XP in its class, int >= 0},
##                  "skills": [ids of the abilities learned, in order]},
##    "settlement": {"levels": {building id: int >= 1}, "stock": [ids of the items in the shop], "stock_day": int >= 0},
##    "recruiting": {"available": {creature type id: int >= 0}, "last_growth_day": int >= 1},
##    "collection": {"cards": [{"instance": int >= 1, "card": card id}, ...],
##                   "equipped": [instance ids, in equip order], "next_instance": int},
##    "overworld": {"map": map id (data/maps/<id>.json), "party_pos": [x, y] floats, "stamina": number >= 0,
##                  "day": int >= 1, "resources": {resource id: int >= 0},
##                  "visited_regions": [region ids, in the order the party entered them],
##                  "objects": [{"id": int >= 1, "type", "tile": [x, y], ...fields as in a map file,
##                               "march": what an enemy_group has been up to, only when it is not as new: {"pos": [x, y]
##                                        where it is now ("tile" above is its home), "mode": "at_home",
##                                        "chasing" or "going_home", "meter": 0 to 1, "points": number >= 0 (missing =
##                                        a full day's), "killed": {unit id: int >= 1} (by strikes)}}],
##                  "sneaking": bool},
##    "progress": {"cleared_dungeons": [dungeon ids], "battles_won": int >= 0, "won": bool,
##                 "extra_days": int >= 0 (added to the last days of the main objectives),
##                 "factions": [friendly faction ids], "seen_beats": [ids of the story moments shown],
##                 "places": {dungeon id: {"switches": [ids that are on], "shortcut": bool, "chest": bool (taken),
##                                         "beaten": [encounter ids that stay away]}} only places where something was done},
##    "dungeon": null or {"id": dungeon id (data/dungeons/<id>.json), "entrance_tile": [x, y],
##                        "position": [x, y, z], "yaw": radians, "defeated": [encounter ids],
##                        "killed": {encounter id: {unit id: int >= 1}} (by strikes, in groups that still stand)},
##    "rng": {"seed": int as a string, "state": int as a string}}
## The Rng seed and state are 64-bit, so they are strings: JSON numbers are doubles and would lose digits.
## Floats are written at full precision, so a load gives back exactly the saved position and yaw.
##
## Missing fields: a field that is not in the file gets the value a new game would have: the starter army, champions
## and commander from the rules (starter_army, starter_champions, starter_commander), the starter cards
## (GameState.default_starter_cards), the default map with its party start, start resources and objects, the saved
## army's full day of stamina, day 1, location overworld (dungeon when there is a "dungeon" block), an Rng seeded with
## 0, heroes with the share of the XP that a hero in the reserve gets, no gear, no passives, no abilities, no formation, no progress on the road, untouched places, main objectives with time enough for the current one (RoadProgress.give_time), and a new game's stock for sale at the base (the same for a type missing from "available").
## Inside a block the same holds field by field: a champion or commander without "hp" has full HP (a stack without a
## "count" is an error); "equipped" missing = every card equipped;
## "next_instance" missing = highest instance id + 1; a dungeon without "position" / "yaw" stands at the layout's
## start; "entrance_tile" missing = the tile the party is on; an enemy
## group without "march" (every save from before M28-T2) is at home and has noticed nothing; "sneaking" missing = false; a
## dungeon without "killed" (before M28-T5) has lost nobody; an
## Rng without "state" starts at its seed; "visited_regions" missing = the start and where the party is. A file without "version" is read as the current version. A
## "last_growth_day" after the saved day counts as the saved day.
##
## A stack without "tier" (before M31-T3) has tier 1.
##
## A stack without "traits" (before they came) picks one for each of its levels; magic weapons and shapes of that time are
## dropped.
##
## The gear of the commander as {"owned", "equipped"} and "hero_gear" as {"owned", "worn": {item id: hero id}} (when each kind of
## unit had its own equipment) are read too: what nobody wears goes to the bag. "equipped" may be a list, or {slot: id}.
##
## A save without "settlement" has the free buildings; the free ones that a save does not list (the barracks, before M31-T3) stand at level 1. One with "built" (before buildings had levels) keeps its shop, whose
## stock comes with the next new day; its forge and the "upgrades" are dropped.
##
## Old saves: a version 1 file (the six-hero party, before M14-T1) or a version 2 file (the road before the story, with
## its chests and piles, before M22-T9) is refused with OLD_SAVE_ERROR and LoadResult.is_old_save = true, and nothing else in it is read. There is no conversion (ROADMAP 4b.7 #14).
##
## Corrupt files: invalid JSON, a field of the wrong type or out of range, an unknown id, a version newer
## than SAVE_VERSION, a map or dungeon that does not load, or objects/positions that do not fit the map
## return a LoadResult with ok = false and `error` saying what is wrong. Loading never crashes and never
## calls push_error (a bad save is an expected case the UI reports).
##
## Not saved: a pending battle (save_to_slot refuses while one is pending; M7-T2 disables saving in combat),
## battle-only unit state (modifiers, statuses, ability uses, place on the grid), and read-only data (Content, layouts, maps).

const SAVE_VERSION := 3
## Why a file with a version below SAVE_VERSION does not load, for the UI.
const OLD_SAVE_ERROR := "this save is from an older version of the game and can no longer be loaded"
const SAVE_DIR := "user://saves"
const LOCATION_OVERWORLD := "overworld"
const LOCATION_DUNGEON := "dungeon"
const MARCH_MODES: Dictionary[EnemyMarch.Mode, String] = {EnemyMarch.Mode.AT_HOME: "at_home",
	EnemyMarch.Mode.CHASING: "chasing", EnemyMarch.Mode.GOING_HOME: "going_home"}
## Seed of the Rng when a save has no "rng" block.
const DEFAULT_SEED := 0
## Read as a champion's HP when a save has none; capped at its maximum, which needs its rank.
const FULL_HP := 1000000


## Result of loading a save.
class LoadResult:
	extends RefCounted
	var ok: bool = false
	var error: String = "" ## Why loading failed, for the UI.
	var is_old_save: bool = false ## Refused only because an older version of the game wrote it (OLD_SAVE_ERROR).
	var state: GameState ## null unless ok.
	var saved_at: int = 0 ## Unix seconds from the file's "saved_at" (0 when it has none).

	static func failure(message: String) -> LoadResult:
		var result := LoadResult.new()
		result.error = message
		return result


static func slot_path(slot: int, dir: String = SAVE_DIR) -> String:
	return "%s/slot_%d.json" % [dir, slot]


## True when the state can be written now: there is a game, no battle is pending and the loot of the last one is chosen.
static func can_save(state: GameState) -> bool:
	return state != null and not state.is_battle_pending() and state.pending_loot == null


## Plain dictionary of everything in the state (JSON-safe values only). A pending battle is not included.
static func to_dict(state: GameState) -> Dictionary:
	var cards: Array = []
	for instance_id in state.collection.get_instance_ids():
		cards.append({"instance": instance_id, "card": String(state.collection.get_card_id(instance_id))})
	var stacks: Array = []
	for stack: StackState in state.army.stacks:
		stacks.append({"type": String(stack.type.id), "count": stack.count, "xp": stack.xp, "tier": stack.barracks_tier,
			"traits": _trait_ids(stack.traits), "offer": _trait_ids(stack.trait_offer),
			"gear": stack.gear.map(func(item: GearData) -> String: return String(item.id))})
		if stack.army_id != &"":
			stacks[-1]["id"] = String(stack.army_id)
	var gear_bag: Dictionary = {}
	for item: GearData in state.army.gear_bag:
		gear_bag[String(item.id)] = state.army.gear_bag[item]
	var champions: Array = []
	var hero_xp: Dictionary = {}
	for champion: StackState in state.army.champions:
		champions.append({"type": String(champion.type.id), "hp": champion.top_hp})
		hero_xp[String(champion.type.id)] = state.commander.hero_ranks.xp.get(champion.type.id, 0)
	var world := state.overworld
	var resources: Dictionary = {}
	for resource: StringName in world.resources:
		resources[String(resource)] = world.resources[resource]
	var object_ids: Array = world.objects.keys()
	object_ids.sort()
	var objects: Array = []
	for object_id: int in object_ids:
		var entry: Dictionary = {"id": object_id}
		var fields: Dictionary = world.objects[object_id]
		for key: String in fields:
			entry[key] = _to_json_value(fields[key])
		if world.marches.has(object_id) and world.marches[object_id].has_changed():
			var march := world.marches[object_id]
			entry["tile"] = _to_json_value(OverworldState.tile_of(march.home))
			entry["march"] = _march_to_dict(march)
		objects.append(entry)
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"location": LOCATION_DUNGEON if state.location == GameState.Location.DUNGEON else LOCATION_OVERWORLD,
		"army": {"stacks": stacks, "champions": champions, "gear_bag": gear_bag},
		"tactics": {"chosen": String(state.tactics.chosen), "own": _to_json_value(state.tactics.own)},
		"settlement": {"levels": _to_json_value(state.settlement.levels), "stock": _to_json_value(state.settlement.stock),
			"stock_day": state.settlement.stock_day},
		"commander": {
			"type": String(state.commander.type.id),
			"level": state.commander.level,
			"xp": state.commander.xp,
			"sp": state.commander.spell_power,
			"kn": state.commander.knowledge,
			"hp": state.commander.current_hp,
			"pending_offers": _to_json_value(state.commander.pending_offers),
			"gear": _gear_to_dict(state.commander.gear),
			"passives": _passives_to_dict(state.commander.passives),
			"hero_xp": hero_xp,
			"skills": state.commander.skills.learned.map(func(skill: SkillData) -> String: return String(skill.id)),
		},
		"recruiting": {
			"available": _to_json_value(state.recruiting.available),
			"last_growth_day": state.recruiting.last_growth_day,
		},
		"collection": {
			"cards": cards,
			"equipped": Array(state.collection.equipped),
			"next_instance": state.collection.get_next_instance_id(),
		},
		"overworld": {
			"map": String(world.map_id),
			"party_pos": _to_json_value(world.party_pos),
			"stamina": int(world.stamina) if world.stamina == floorf(world.stamina) else world.stamina,
			"day": world.day,
			"resources": resources,
			"visited_regions": _to_json_value(world.visited_regions),
			"objects": objects,
			"sneaking": world.is_sneaking,
		},
		"progress": {
			"cleared_dungeons": _to_json_value(state.progress.cleared_dungeons),
			"battles_won": state.progress.battles_won,
			"won": state.progress.won,
			"extra_days": state.progress.extra_days,
			"factions": _to_json_value(state.progress.factions),
			"seen_beats": _to_json_value(state.progress.seen_beats),
			"places": _places_to_dict(state.progress.places),
		},
		"dungeon": null,
		"rng": {"seed": str(state.rng.get_seed()), "state": str(state.rng.get_state())},
	}
	if state.dungeon != null:
		data["dungeon"] = {
			"id": String(state.dungeon.dungeon_id),
			"entrance_tile": _to_json_value(state.dungeon.entrance_tile),
			"position": _to_json_value(state.dungeon.player_position),
			"yaw": state.dungeon.player_yaw,
			"defeated": _to_json_value(state.dungeon.defeated_encounters),
			"killed": _to_json_value(state.dungeon.killed),
		}
	return data


static func _places_to_dict(places: Dictionary[StringName, RoadProgress.Place]) -> Dictionary:
	var data: Dictionary = {}
	for dungeon_id in places:
		var place := places[dungeon_id]
		if not place.is_untouched():
			data[String(dungeon_id)] = {"switches": _to_json_value(place.switches), "shortcut": place.shortcut_open,
				"chest": place.chest_taken, "beaten": _to_json_value(place.beaten)}
	return data


static func _march_to_dict(march: EnemyMarch) -> Dictionary:
	var data := {"pos": _to_json_value(march.pos), "mode": MARCH_MODES[march.mode], "meter": march.meter.value,
		"killed": _to_json_value(march.killed)}
	if march.points != EnemyMarch.FULL_POINTS:
		data["points"] = march.points
	return data


static func _gear_to_dict(gear: GearState) -> Dictionary:
	var worn: Dictionary = {}
	for wearer in gear.worn:
		worn[String(wearer)] = gear.get_worn(wearer).map(func(item: GearData) -> String: return String(item.id))
	return worn


static func _trait_ids(traits: Array[UnitTraitData]) -> Array:
	return traits.map(func(unit_trait: UnitTraitData) -> String: return String(unit_trait.id))


static func _passives_to_dict(passives: PassiveState) -> Dictionary:
	var times: Dictionary = {}
	for passive: PassiveData in passives.found:
		times[String(passive.id)] = passives.found[passive]
	return times


## The save file text for a state (tab-indented JSON, floats at full precision).
static func to_json(state: GameState, saved_at: int = 0) -> String:
	var data := to_dict(state)
	if saved_at > 0:
		data["saved_at"] = saved_at
	return JSON.stringify(data, "\t", false, true)


## Rebuilds a GameState from to_dict() output, using defaults for missing fields (see the top of this file).
static func from_dict(data: Dictionary, content: Content) -> LoadResult:
	if content == null or not content.is_valid():
		return LoadResult.failure("the game data did not load")
	var reader := _Reader.new(content)
	var state := reader.read(data)
	if state == null:
		var refused := LoadResult.failure("; ".join(reader.errors))
		refused.is_old_save = reader.is_old_save
		return refused
	var result := LoadResult.new()
	result.ok = true
	state.roll_trait_offers(content)
	result.state = state
	result.saved_at = reader.saved_at
	return result


## Parses save file text and rebuilds the state (see from_dict).
static func from_json(text: String, content: Content) -> LoadResult:
	var json := JSON.new()
	if json.parse(text) != OK:
		return LoadResult.failure("the save is not valid JSON (line %d: %s)" % [
			json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return LoadResult.failure("the save must be a JSON object")
	return from_dict(json.data, content)


## Writes the state to slot_path(slot, dir), creating the folder. The file is written next to the slot first
## and then moved over it, so a failed write never destroys the old save.
## Returns OK, ERR_INVALID_PARAMETER (no state, slot below 1), ERR_BUSY (a battle is pending),
## ERR_UNCONFIGURED (the overworld has no map id, so it could not be loaded again) or the file error.
static func save_to_slot(state: GameState, slot: int, dir: String = SAVE_DIR) -> Error:
	if state == null or slot < 1:
		push_error("SaveSystem.save_to_slot: needs a game and a slot of at least 1 (got slot %d)" % slot)
		return ERR_INVALID_PARAMETER
	if not can_save(state):
		push_error("SaveSystem.save_to_slot: cannot save while a battle is pending or its loot is not chosen")
		return ERR_BUSY
	if state.overworld.map_id == &"":
		push_error("SaveSystem.save_to_slot: the overworld has no map id")
		return ERR_UNCONFIGURED
	var made := DirAccess.make_dir_recursive_absolute(dir)
	if made != OK:
		push_error("SaveSystem.save_to_slot: cannot create %s (%s)" % [dir, error_string(made)])
		return made
	var path := slot_path(slot, dir)
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		var open_error := FileAccess.get_open_error()
		push_error("SaveSystem.save_to_slot: cannot write %s (%s)" % [temp_path, error_string(open_error)])
		return open_error
	file.store_string(to_json(state, int(Time.get_unix_time_from_system())))
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp_path)
		push_error("SaveSystem.save_to_slot: writing %s failed (%s)" % [temp_path, error_string(write_error)])
		return write_error
	var moved := DirAccess.rename_absolute(temp_path, path)
	if moved != OK:
		DirAccess.remove_absolute(temp_path)
		push_error("SaveSystem.save_to_slot: cannot replace %s (%s)" % [path, error_string(moved)])
	return moved


## Reads slot_path(slot, dir). An empty slot, an unreadable file or a corrupt save returns ok = false.
static func load_from_slot(slot: int, content: Content, dir: String = SAVE_DIR) -> LoadResult:
	var path := slot_path(slot, dir)
	if not FileAccess.file_exists(path):
		return LoadResult.failure("slot %d is empty" % slot)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return LoadResult.failure("cannot read slot %d (%s)" % [slot, error_string(FileAccess.get_open_error())])
	var text := file.get_as_text()
	file.close()
	var result := from_json(text, content)
	if not result.ok:
		result.error = "slot %d: %s" % [slot, result.error]
	return result


## Vector2i and Vector2 -> [x, y], Vector3 -> [x, y, z], StringName -> String, arrays and dictionaries converted inside.
static func _to_json_value(value: Variant) -> Variant:
	match typeof(value):
		TYPE_VECTOR2I, TYPE_VECTOR2:
			return [value.x, value.y]
		TYPE_VECTOR3:
			return [value.x, value.y, value.z]
		TYPE_STRING_NAME:
			return String(value)
		TYPE_ARRAY:
			var items: Array = []
			for item: Variant in value:
				items.append(_to_json_value(item))
			return items
		TYPE_DICTIONARY:
			var converted: Dictionary = {}
			for key: Variant in value:
				converted[str(key)] = _to_json_value(value[key])
			return converted
	return value


## Reads one save dictionary into a new GameState. Collects every problem in `errors`; read() returns null
## when there is any. Starts from a new game on the saved map (the defaults) and overwrites what the file has.
class _Reader:
	extends RefCounted
	var errors: Array[String] = []
	var saved_at: int = 0
	var is_old_save := false
	var _content: Content

	func _init(content: Content) -> void:
		_content = content

	func read(data: Dictionary) -> GameState:
		var version := _int(data, "version", SAVE_VERSION, 1, "")
		if not errors.is_empty():
			return null
		if version > SAVE_VERSION:
			errors.append("the save is version %d, newer than this game reads (%d)" % [version, SAVE_VERSION])
			return null
		if version < SAVE_VERSION:
			errors.append(OLD_SAVE_ERROR)
			is_old_save = true
			return null
		saved_at = _int(data, "saved_at", 0, 0, "")
		var world_data := _block(data, "overworld", "")
		var map_id := _id(world_data, "map", _default_map_id(), "overworld")
		if not errors.is_empty():
			return null
		var map_data := OverworldMapData.load_file(OverworldMapData.path_for(map_id))
		if not map_data.is_valid():
			errors.append("overworld map '%s' does not load: %s" % [map_id, "; ".join(map_data.errors)])
			return null
		if map_data.id != map_id:
			errors.append("overworld map file for '%s' has the id '%s'" % [map_id, map_data.id])
			return null
		var state := GameState.new_game(_content, GameState.default_starter_cards(_content), DEFAULT_SEED, map_data)
		if state == null:
			errors.append("a new game could not be built from the game data")
			return null
		_read_army(_block(data, "army", ""), state)
		_read_tactics(_block(data, "tactics", ""), state.tactics)
		_read_commander(_block(data, "commander", ""), state)
		_read_settlement(data, state)
		_read_collection(_block(data, "collection", ""), state.collection)
		_read_overworld(world_data, state)
		_read_recruiting(_block(data, "recruiting", ""), state)
		_read_progress(_block(data, "progress", ""), state)
		_read_location(data, state)
		_read_rng(_block(data, "rng", ""), state)
		return state if errors.is_empty() else null

	func _read_army(data: Dictionary, state: GameState) -> void:
		var army := Army.new()
		if data.has("stacks"):
			for entry: Dictionary in _unit_entries(data, "stacks", Ids.UNIT_KIND_CREATURE):
				if not (entry["raw"] as Dictionary).has("count"):
					errors.append("%s needs a 'count'" % entry["where"])
				elif army.stacks.size() >= _content.rules.army_max_stacks:
					errors.append("army.stacks has more than %d stacks" % _content.rules.army_max_stacks)
					break
				else:
					var definition: UnitTypeData = entry["type"]
					var stack := StackState.from_type(-1, definition, Ids.SIDE_HERO,
						_int(entry["raw"], "count", 1, 1, entry["where"]))
					if entry["id"] != definition.id:
						stack.army_id = entry["id"]
					army.stacks.append(stack)
					_read_training(entry, stack)
		else:
			army.stacks = state.army.stacks
		if data.has("champions"):
			for entry: Dictionary in _unit_entries(data, "champions", Ids.UNIT_KIND_CHAMPION):
				var definition: UnitTypeData = entry["type"]
				army.add_champion(definition)
				# Capped in _read_commander.
				army.get_champion(definition.id).top_hp = _int(entry["raw"], "hp", FULL_HP, 1, entry["where"])
		else:
			army.champions = state.army.champions
		var bag := _block(data, "gear_bag", "army")
		for item_id: Variant in bag:
			var item := _gear(item_id, "army.gear_bag")
			if item != null:
				army.gear_bag[item] = _int(bag, item_id, 1, 1, "army.gear_bag")
		state.army = army

	func _read_tactics(data: Dictionary, tactics: ArmyTactics) -> void:
		var own := _block(data, "own", "tactics")
		for own_id: Variant in own:
			if not ArmyTactics.is_own(StringName(str(own_id))):
				errors.append("tactics.own: '%s' is not one of the player's formations" % own_id)
				continue
			var where := "tactics.own.%s" % own_id
			var arenas := _block(own, own_id, "tactics.own")
			var layouts := {}
			for arena: Variant in arenas:
				if not Ids.ARENAS.has(StringName(str(arena))):
					errors.append("%s: unknown arena '%s'" % [where, arena])
				else:
					layouts[StringName(str(arena))] = _read_layout(_block(arenas, arena, where), "%s.%s" % [where, arena])
			tactics.own[StringName(str(own_id))] = layouts
		if not tactics.choose(_id(data, "chosen", ArmyTactics.BY_HAND, "tactics"), _content):
			errors.append("tactics.chosen: '%s' is not a known formation" % data["chosen"])

	## Whether an anchor is free and in the zone is checked when the formation is used.
	func _read_layout(data: Dictionary, where: String) -> Dictionary:
		var layout := {}
		for key: Variant in data:
			var unit_id := StringName(str(key))
			var anchor: Variant = _tile(data, key, Vector2i.ZERO, where)
			if unit_id != ArmyTactics.COMMANDER and not _content.units.has_id(Army.type_of_id(unit_id)):
				errors.append("%s: unknown unit '%s'" % [where, key])
			elif anchor != null:
				layout[unit_id] = anchor
		return layout

	## An item of data/gear; null, with an error, when there is none.
	func _gear(item_id: Variant, where: String) -> GearData:
		var item := _content.gear.get_by_id(StringName(str(item_id))) as GearData
		if item == null:
			errors.append("%s: '%s' is not known equipment" % [where, item_id])
		return item

	func _read_settlement(data: Dictionary, state: GameState) -> void:
		var saved := _block(data, "settlement", "")
		var town := state.settlement
		if saved.has("built") and _list(saved, "built", "settlement").has(String(Ids.BUILDING_EQUIPMENT_SHOP)):
			town.levels[Ids.BUILDING_EQUIPMENT_SHOP] = 1
		var levels := _block(saved, "levels", "settlement")
		for key: Variant in levels:
			var building := _content.buildings.get_by_id(StringName(str(key))) as BuildingData
			var level := _int(levels, key, 1, 1, "settlement.levels")
			if building == null or level > building.get_max_level():
				errors.append("settlement.levels: '%s' is not a known building with a level %d" % [key, level])
			else:
				town.levels[building.id] = level
		for value: Variant in _list(saved, "stock", "settlement") if saved.has("stock") else []:
			var item_id := StringName(str(value))
			if not _content.gear.has_id(item_id) or town.stock.has(item_id):
				errors.append("settlement.stock: '%s' is not a known item listed once" % [value])
			else:
				town.stock.append(item_id)
		town.stock_day = _int(saved, "stock_day", 0, 0, "settlement")

	## XP, the traits and the equipment of a creature stack.
	func _read_training(entry: Dictionary, stack: StackState) -> void:
		var raw: Dictionary = entry["raw"]
		stack.xp = _number(raw, "xp", 0.0, 0.0, entry["where"])
		stack.barracks_tier = _int(raw, "tier", 1, 1, entry["where"])
		if stack.barracks_tier > _content.rules.unit_tier_price_shares.size() + 1:
			errors.append("%s.tier: there is no tier %d" % [entry["where"], stack.barracks_tier])
		stack.traits = _read_traits(raw, "traits", entry["where"])
		stack.trait_offer = _read_traits(raw, "offer", entry["where"])
		for value: Variant in _list(raw, "gear", entry["where"]) if raw.has("gear") else []:
			var item := _gear(value, entry["where"] + ".gear")
			if item != null and stack.gear.has(item):
				errors.append("%s.gear: '%s' is listed twice" % [entry["where"], value])
			elif item != null:
				stack.gear.append(item)

	func _read_traits(raw: Dictionary, field: String, where: String) -> Array[UnitTraitData]:
		var traits: Array[UnitTraitData] = []
		for value: Variant in _list(raw, field, where) if raw.has(field) else []:
			var unit_trait := _content.unit_traits.get_by_id(StringName(str(value))) as UnitTraitData
			if unit_trait == null:
				errors.append("%s.%s: '%s' is not a known trait" % [where, field, value])
			else:
				traits.append(unit_trait)
		return traits

	func _read_commander(data: Dictionary, state: GameState) -> void:
		var type_id := _id(data, "type", state.commander.type.id, "commander")
		var definition := _content.units.get_by_id(type_id) as UnitTypeData
		if definition == null or definition.kind != Ids.UNIT_KIND_COMMANDER:
			errors.append("commander.type: '%s' is not a commander" % type_id)
			return
		var commander := state.commander
		commander.type = definition
		commander.level = _int(data, "level", commander.level, 1, "commander")
		commander.xp = _int(data, "xp", commander.xp, 0, "commander")
		commander.spell_power = _int(data, "sp", commander.spell_power, 0, "commander")
		commander.knowledge = _int(data, "kn", commander.knowledge, 0, "commander")
		# Gear and passives before the HP, whose maximum they change.
		if data.has("hero_gear") or (data.get("gear") is Dictionary and (data["gear"].has("owned") or data["gear"].has("equipped"))):
			_read_old_gear(data, state)
		else:
			_read_gear(_block(data, "gear", "commander"), state)
		commander.passives = _read_passives(_block(data, "passives", "commander"))
		commander.hero_ranks = _read_hero_ranks(data, state)
		for champion in state.army.champions:
			champion.top_hp = mini(champion.top_hp, BaseStats.max_hp(champion.type, commander))
		commander.skills = _read_skills(_list(data, "skills", "commander") if data.has("skills") else [])
		var max_hp := commander.get_max_hp(_content.rules)
		commander.current_hp = mini(_int(data, "hp", max_hp, 0, "commander"), max_hp)
		if data.has("pending_offers"):
			commander.pending_offers = _read_offers(_list(data, "pending_offers", "commander"))

	## A save from before the classes: every hero as if it had been in the reserve all along.
	func _read_hero_ranks(data: Dictionary, state: GameState) -> HeroRanks:
		var ranks := HeroRanks.new()
		var saved := _block(data, "hero_xp", "commander")
		for champion in state.army.champions:
			var never_deployed := roundi(state.commander.xp * _content.rules.hero_reserve_xp_share)
			ranks.xp[champion.type.id] = _int(saved, String(champion.type.id), never_deployed, 0, "commander.hero_xp")
		return ranks

	func _read_gear(data: Dictionary, state: GameState) -> void:
		for wearer: Variant in data:
			for value: Variant in _list(data, wearer, "commander.gear"):
				_wear(state, StringName(str(wearer)), _gear(value, "commander.gear"), "commander.gear")

	## Puts an item on the commander or a hero.
	func _wear(state: GameState, wearer: StringName, item: GearData, where: String) -> void:
		if item == null:
			return # reported already
		if state.army.find_stack(wearer) != null or not state.can_wear(wearer, item, _content.rules):
			errors.append("%s: '%s' cannot wear '%s'" % [where, wearer, item.id])
			return
		var worn := state.commander.gear.get_worn(wearer)
		worn.append(item)
		state.commander.gear.set_worn(wearer, worn)

	## From when the commander, the heroes and the stacks each had equipment of their own, once per game.
	func _read_old_gear(data: Dictionary, state: GameState) -> void:
		var wearers: Dictionary[StringName, StringName] = {} # item id -> who wears it
		var found: Array[GearData] = []
		var own := _block(data, "gear", "commander")
		var equipped: Array = []
		if own.get("equipped") is Dictionary:
			equipped = (own["equipped"] as Dictionary).values()
		elif own.has("equipped"):
			equipped = _list(own, "equipped", "commander.gear")
		for value: Variant in equipped:
			if wearers.has(StringName(str(value))):
				errors.append("commander.gear.equipped: '%s' is not an owned item listed once" % [value])
			wearers[StringName(str(value))] = state.commander.type.id
		var of_heroes := _block(data, "hero_gear", "commander")
		var worn := _block(of_heroes, "worn", "commander.hero_gear")
		for item_id: Variant in worn:
			wearers[StringName(str(item_id))] = StringName(str(worn[item_id]))
		for value: Variant in (_list(own, "owned", "commander.gear") if own.has("owned") else []) \
				+ (_list(of_heroes, "owned", "commander.hero_gear") if of_heroes.has("owned") else []):
			var item := _content.gear.get_by_id(StringName(str(value))) as GearData
			if item == null or found.has(item):
				errors.append("commander.gear.owned: '%s' is not a known item listed once" % [value])
				continue
			found.append(item)
			if wearers.has(item.id):
				_wear(state, wearers[item.id], item, "commander.gear")
				wearers.erase(item.id)
			else:
				state.army.add_gear(item)
		for item_id in wearers:
			errors.append("commander.gear.equipped: '%s' is not an owned item listed once" % item_id)

	func _read_passives(data: Dictionary) -> PassiveState:
		var passives := PassiveState.new()
		for key: Variant in data:
			var passive := _content.passives.get_by_id(StringName(str(key))) as PassiveData
			var times := _int(data, key, 1, 1, "commander.passives")
			if passive == null:
				errors.append("commander.passives: '%s' is not a known passive" % key)
			elif times > passive.max_times:
				errors.append("commander.passives: '%s' can be found %d times at most (got %d)" % [
					key, passive.max_times, times])
			else:
				passives.found[passive] = times
		return passives

	func _read_skills(entries: Array) -> SkillState:
		var skills := SkillState.new()
		for value: Variant in entries:
			if not skills.learn(_content.skills.get_by_id(StringName(str(value))) as SkillData):
				errors.append("commander.skills: '%s' is not a known ability listed once" % [value])
		return skills

	func _read_progress(data: Dictionary, state: GameState) -> void:
		var cleared: Array = _list(data, "cleared_dungeons", "progress") if data.has("cleared_dungeons") else []
		for value: Variant in cleared:
			var dungeon_id := StringName(str(value))
			if not FileAccess.file_exists(DungeonData.path_for(dungeon_id)) or not state.progress.mark_dungeon_cleared(dungeon_id):
				errors.append("progress.cleared_dungeons: '%s' is not a known dungeon listed once" % [value])
		state.progress.battles_won = _int(data, "battles_won", 0, 0, "progress")
		if typeof(data.get("won", false)) != TYPE_BOOL:
			errors.append("progress.won must be true or false")
		else:
			state.progress.won = data.get("won", false)
		var factions: Array = _list(data, "factions", "progress") if data.has("factions") else []
		for value: Variant in factions:
			if not state.progress.add_faction(StringName(str(value))):
				errors.append("progress.factions: '%s' is not a known faction listed once" % [value])
		var seen: Array = _list(data, "seen_beats", "progress") if data.has("seen_beats") else []
		for value: Variant in seen:
			var beat_id := StringName(str(value))
			if not _content.story.has_id(beat_id) or not state.progress.mark_beat_seen(beat_id):
				errors.append("progress.seen_beats: '%s' is not a known story moment listed once" % [value])
		_read_places(_block(data, "places", "progress"), state.progress)
		if data.has("extra_days"):
			state.progress.extra_days = _int(data, "extra_days", 0, 0, "progress")
		else:
			state.progress.give_time(state.overworld, _content.rules)

	## What was done in each place. Every id must be in its layout.
	func _read_places(data: Dictionary, progress: RoadProgress) -> void:
		for key: String in data:
			var where := "progress.places.%s" % key
			var layout := DungeonData.load_file(DungeonData.path_for(StringName(key)))
			if not layout.is_valid():
				errors.append("%s is not a known dungeon" % where)
				continue
			var entry := _block(data, key, "progress.places")
			var place := progress.get_place(StringName(key))
			place.switches = _read_known_ids(entry, "switches", where, layout.switches)
			place.beaten = _read_known_ids(entry, "beaten", where, layout.encounters)
			place.shortcut_open = _bool(entry, "shortcut", where)
			place.chest_taken = _bool(entry, "chest", where)

	## A list of ids, each of them the "id" of an entry of `known`, once.
	func _read_known_ids(data: Dictionary, key: String, where: String, known: Array[Dictionary]) -> Array[StringName]:
		var ids: Array[StringName] = []
		for value: Variant in _list(data, key, where) if data.has(key) else []:
			var id := StringName(str(value))
			if ids.has(id) or not known.any(func(entry: Dictionary) -> bool: return entry["id"] == id):
				errors.append("%s.%s: '%s' is not known here, or listed twice" % [where, key, value])
			else:
				ids.append(id)
		return ids

	## True or false; false when missing.
	func _bool(data: Dictionary, key: String, where: String) -> bool:
		if typeof(data.get(key, false)) != TYPE_BOOL:
			errors.append("%s must be true or false" % _name(key, where))
			return false
		return data.get(key, false)

	## Level-up offers: each a list of different known card or ability ids, at least one.
	func _read_offers(entries: Array) -> Array[Array]:
		var offers: Array[Array] = []
		for i in entries.size():
			var where := "commander.pending_offers[%d]" % i
			if typeof(entries[i]) != TYPE_ARRAY or (entries[i] as Array).is_empty():
				errors.append("%s must be a list of card ids" % where)
				continue
			var offer: Array[StringName] = []
			for value: Variant in entries[i]:
				var card_id := StringName(str(value))
				if not (_content.cards.has_id(card_id) or _content.skills.has_id(card_id)) or offer.has(card_id):
					errors.append("%s: '%s' is not a known card or ability listed once" % [where, value])
				else:
					offer.append(card_id)
			offers.append(offer)
		return offers

	## Read after the overworld: last_growth_day is capped at the saved day.
	func _read_recruiting(data: Dictionary, state: GameState) -> void:
		var available := _block(data, "available", "recruiting")
		for key: Variant in available:
			var type_id := StringName(str(key))
			var definition := _content.units.get_by_id(type_id) as UnitTypeData
			if definition == null or definition.kind != Ids.UNIT_KIND_CREATURE:
				errors.append("recruiting.available: '%s' is not a creature" % key)
				continue
			state.recruiting.available[type_id] = _int(available, key, 0, 0, "recruiting.available")
		state.recruiting.last_growth_day = mini(
			_int(data, "last_growth_day", state.recruiting.last_growth_day, 1, "recruiting"), state.overworld.day)

	## The usable entries of army.<key> as {"type": UnitTypeData, "raw": the saved entry, "where": its name}.
	## An entry that is not an object, or whose type is unknown, of another kind or listed twice, is an error.
	func _unit_entries(data: Dictionary, key: String, kind: StringName) -> Array[Dictionary]:
		var result: Array[Dictionary] = []
		var seen: Dictionary[StringName, bool] = {}
		var entries: Array = _list(data, key, "army")
		for i in entries.size():
			var where := "army.%s[%d]" % [key, i]
			if typeof(entries[i]) != TYPE_DICTIONARY:
				errors.append("%s must be an object" % where)
				continue
			var type_id := _id(entries[i], "type", &"", where)
			var definition := _content.units.get_by_id(type_id) as UnitTypeData
			if definition == null or definition.kind != kind:
				errors.append("%s: '%s' is not a %s" % [where, type_id, kind])
				continue
			var unit_id := _id(entries[i], "id", type_id, where) if kind == Ids.UNIT_KIND_CREATURE else type_id
			if not Army.is_stack_id(unit_id, type_id):
				errors.append("%s: '%s' is not an id for a stack of '%s'" % [where, unit_id, type_id])
			elif seen.has(unit_id):
				errors.append("%s: '%s' is listed twice" % [where, unit_id])
			else:
				seen[unit_id] = true
				result.append({"type": definition, "id": unit_id, "raw": entries[i], "where": where})
		return result

	## "slots", the cards heroes held before they had abilities of their own, is not read: those cards are the commander's again.
	func _read_collection(data: Dictionary, collection: CardCollection) -> void:
		var cards: Dictionary[int, StringName] = {}
		for instance_id in collection.get_instance_ids():
			cards[instance_id] = collection.get_card_id(instance_id)
		if data.has("cards"):
			cards.clear()
			var entries: Array = _list(data, "cards", "collection")
			for i in entries.size():
				var where := "collection.cards[%d]" % i
				if typeof(entries[i]) != TYPE_DICTIONARY:
					errors.append("%s must be an object" % where)
					continue
				var instance_id := _int(entries[i], "instance", -1, 1, where)
				var card_id := _id(entries[i], "card", &"", where)
				if instance_id < 1 or card_id == &"":
					errors.append("%s needs an 'instance' id and a 'card' id" % where)
				elif not _content.cards.has_id(card_id):
					errors.append("%s: unknown card '%s'" % [where, card_id])
				elif cards.has(instance_id):
					errors.append("%s: instance %d is listed twice" % [where, instance_id])
				else:
					cards[instance_id] = card_id
		var equipped: Array[int] = []
		if data.has("equipped"):
			var entries: Array = _list(data, "equipped", "collection")
			for value: Variant in entries:
				var instance_id: Variant = _whole(value)
				if instance_id == null or not cards.has(instance_id) or equipped.has(instance_id):
					errors.append("collection.equipped: %s is not an owned card listed once" % [value])
				else:
					equipped.append(instance_id)
		else:
			var ids: Array[int] = []
			ids.assign(cards.keys())
			ids.sort()
			equipped = ids
		var highest := 0
		for instance_id: int in cards:
			highest = maxi(highest, instance_id)
		var next_instance := _int(data, "next_instance", highest + 1, 1, "collection")
		if next_instance <= highest:
			errors.append("collection.next_instance %d must be above every instance id (%d)" % [next_instance, highest])
		if errors.is_empty():
			collection.restore(cards, equipped, next_instance)

	## Read after the army: a missing stamina is that army's full day.
	func _read_overworld(data: Dictionary, state: GameState) -> void:
		var world := state.overworld
		if data.has("party_pos"):
			var pos: Variant = OverworldMapData.read_point(data["party_pos"])
			if pos == null:
				errors.append("overworld.party_pos must be [x, y]")
			else:
				if world.nav.cost_at(pos) < 0.0:
					# In a save from before the hexes (2026-12-25) the tile was the square under the point, and a few tiles of
					# the big map have changed since: a tile beside it does as well.
					var old_tile := Vector2i(floori(pos.x), floori(pos.y))
					for step: Vector2i in [Vector2i.ZERO] + Hex.STEPS[old_tile.y & 1]:
						if world.is_passable(old_tile + step):
							pos = OverworldState.tile_centre(old_tile + step)
							break
				if world.nav.cost_at(pos) < 0.0:
					errors.append("overworld.party_pos %s is not on passable terrain of the map" % [pos])
				else:
					world.place_party_at(pos)
		if data.has("visited_regions"):
			world.visited_regions.clear()
			for value: Variant in _list(data, "visited_regions", "overworld"):
				var region := StringName(str(value))
				if not Ids.REGIONS.has(region) or world.visited_regions.has(region):
					errors.append("overworld.visited_regions: '%s' is not a known region listed once" % [value])
				else:
					world.visited_regions.append(region)
		world.mark_region_visited(world.party_pos)
		world.stamina = _number(data, "stamina", OverworldNav.daily_stamina(_content.rules, state.commander), 0.0, "overworld")
		world.day = _int(data, "day", world.day, 1, "overworld")
		var resources := _block(data, "resources", "overworld")
		for key: Variant in resources:
			if not Ids.RESOURCES.has(StringName(str(key))):
				errors.append("overworld.resources: unknown resource '%s'" % key)
		for resource: StringName in Ids.RESOURCES:
			world.resources[resource] = _int(resources, String(resource), world.resources[resource], 0,
				"overworld.resources")
		if typeof(data.get("sneaking", false)) != TYPE_BOOL:
			errors.append("overworld.sneaking must be true or false")
		else:
			world.is_sneaking = data.get("sneaking", false)
		if data.has("objects"):
			var entries: Array = _list(data, "objects", "overworld")
			var new_landmarks: Dictionary[Vector2i, Dictionary] = {}
			for entry: Dictionary in world.objects.values():
				if entry["type"] == Ids.OBJECT_LANDMARK:
					new_landmarks[entry["tile"]] = entry
			world.clear_objects()
			for i in entries.size():
				_update_landmark(entries[i], new_landmarks)
				_read_object(entries[i], "overworld.objects[%d]" % i, world)

	## In a save from before M32-T3 a landmark has a name and a story: both go, and it gets the event of the map file.
	func _update_landmark(raw: Variant, new_landmarks: Dictionary[Vector2i, Dictionary]) -> void:
		if typeof(raw) != TYPE_DICTIONARY or raw.get("type") != String(Ids.OBJECT_LANDMARK) or not raw.has("text"):
			return
		for key: String in ["name", "text", "freed_text"]:
			raw.erase(key)
		var tile: Variant = OverworldMapData.read_point(raw.get("tile"))
		var now: Dictionary = {} if tile == null else new_landmarks.get(Vector2i(tile), {})
		var event := MapEvent.key_of(now)
		if event != "":
			raw[event] = now[event]

	func _read_object(raw: Variant, where: String, world: OverworldState) -> void:
		if typeof(raw) != TYPE_DICTIONARY:
			errors.append("%s must be an object" % where)
			return
		var object_id := _int(raw, "id", -1, 1, where)
		var entry: Variant = OverworldMapData.read_object(raw)
		if object_id < 1 or entry == null:
			errors.append("%s needs an 'id' and a tile [x, y]" % where)
			return
		var fields: Dictionary = entry
		var object_type: StringName = fields["type"]
		var tile: Vector2i = fields["tile"]
		for key: String in ["id", "type", "tile", "march"]:
			fields.erase(key)
		var problem := ""
		if world.objects.has(object_id):
			problem = "id %d is used twice" % object_id
		elif not Ids.MAP_OBJECT_TYPES.has(object_type):
			problem = "unknown object type '%s'" % object_type
		elif not world.is_passable(tile):
			problem = "tile %s is not passable" % tile
		elif world.get_object_at(tile) != -1:
			problem = "tile %s already has object %d" % [tile, world.get_object_at(tile)]
		else:
			problem = OverworldState.check_object_fields(object_type, fields)
		if problem == "" and object_type in [Ids.OBJECT_ENEMY_GROUP, Ids.OBJECT_RED_CASTLE]:
			for enemy_id: Variant in fields["enemies"]:
				if not _content.units.has_id(StringName(str(enemy_id))):
					problem = "unknown enemy '%s'" % enemy_id
			for enemy_id: Variant in fields.get(EnemyArmy.KEY, {}):
				if not _content.units.has_id(StringName(str(enemy_id))):
					problem = "unknown enemy '%s'" % enemy_id
		if problem == "" and object_type == Ids.OBJECT_LANDMARK:
			for type_id: Variant in fields.get("units", {}):
				if not _content.units.has_id(StringName(str(type_id))):
					problem = "unknown creature '%s'" % type_id
		if problem == "" and object_type == Ids.OBJECT_ENCOUNTER \
				and not _content.encounters.has_id(StringName(str(fields["encounter_id"]))):
			problem = "unknown encounter '%s'" % fields["encounter_id"]
		if problem != "":
			errors.append("%s: %s" % [where, problem])
			return
		world.restore_object(object_id, object_type, tile, fields)
		if world.marches.has(object_id):
			_read_march(_block(raw, "march", where), where + ".march", world, object_id)

	## A group that somehow stands where nobody can walk is put back home.
	func _read_march(data: Dictionary, where: String, world: OverworldState, object_id: int) -> void:
		var march := world.marches[object_id]
		var mode: Variant = MARCH_MODES.find_key(data.get("mode", MARCH_MODES[EnemyMarch.Mode.AT_HOME]))
		var pos: Variant = OverworldMapData.read_point(data["pos"]) if data.has("pos") else march.home
		if mode == null or pos == null:
			errors.append("%s needs a known 'mode' and a 'pos' [x, y]" % where)
			return
		march.meter.value = _number(data, "meter", 0.0, 0.0, where)
		march.points = _number(data, "points", EnemyMarch.FULL_POINTS, 0.0, where)
		var killed := _block(data, "killed", where)
		for unit_id: Variant in killed:
			if not _content.units.has_id(StringName(str(unit_id))):
				errors.append("%s: unknown enemy '%s'" % [where, unit_id])
			else:
				march.killed[StringName(str(unit_id))] = _int(killed, unit_id, 1, 1, where + ".killed")
		if world.nav.cost_at(pos) >= 0.0:
			world.put_group(object_id, pos, mode)

	func _read_location(data: Dictionary, state: GameState) -> void:
		var has_dungeon := data.has("dungeon") and data["dungeon"] != null
		var default_location := LOCATION_DUNGEON if has_dungeon else LOCATION_OVERWORLD
		var location := String(_id(data, "location", StringName(default_location), ""))
		if location != LOCATION_OVERWORLD and location != LOCATION_DUNGEON:
			errors.append("'location' must be '%s' or '%s' (got '%s')" % [LOCATION_OVERWORLD, LOCATION_DUNGEON, location])
			return
		if location == LOCATION_OVERWORLD:
			if has_dungeon:
				errors.append("'location' is overworld but the save has a dungeon")
			return
		if not has_dungeon:
			errors.append("'location' is dungeon but the save has no dungeon")
			return
		var dungeon := _read_dungeon(_block(data, "dungeon", ""), state)
		if dungeon != null:
			state.dungeon = dungeon
			state.location = GameState.Location.DUNGEON

	func _read_dungeon(data: Dictionary, state: GameState) -> DungeonState:
		var dungeon_id := _id(data, "id", &"", "dungeon")
		if dungeon_id == &"":
			errors.append("dungeon needs an 'id'")
			return null
		var layout := DungeonData.load_file(DungeonData.path_for(dungeon_id))
		if not layout.is_valid():
			errors.append("dungeon '%s' does not load: %s" % [dungeon_id, "; ".join(layout.errors)])
			return null
		var entrance: Variant = _tile(data, "entrance_tile", state.overworld.get_party_tile(), "dungeon")
		if entrance != null and not state.overworld.is_passable(entrance):
			errors.append("dungeon.entrance_tile %s is not a passable tile of the map" % [entrance])
		var position := layout.start_position()
		if data.has("position"):
			var value: Variant = data["position"]
			if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3 \
					or (value as Array).any(func(part: Variant) -> bool: return typeof(part) not in [TYPE_INT, TYPE_FLOAT]):
				errors.append("dungeon.position must be [x, y, z]")
			else:
				position = Vector3(value[0], value[1], value[2])
				var cell := layout.world_to_cell(position)
				if not layout.in_bounds(cell) or layout.is_wall(cell):
					errors.append("dungeon.position %s is not on a floor cell of '%s'" % [position, dungeon_id])
		var yaw := layout.start_yaw
		if data.has("yaw"):
			if typeof(data["yaw"]) not in [TYPE_INT, TYPE_FLOAT]:
				errors.append("dungeon.yaw must be a number")
			else:
				yaw = float(data["yaw"])
		var defeated: Array[StringName] = []
		if data.has("defeated"):
			for value: Variant in _list(data, "defeated", "dungeon"):
				var encounter_id := StringName(str(value))
				if typeof(value) not in [TYPE_STRING, TYPE_STRING_NAME] or layout.get_encounter(encounter_id).is_empty():
					errors.append("dungeon.defeated: '%s' is not an encounter of '%s'" % [value, dungeon_id])
				elif not defeated.has(encounter_id):
					defeated.append(encounter_id)
		var killed: Dictionary[StringName, Dictionary] = {}
		var groups := _block(data, "killed", "dungeon")
		for key: Variant in groups:
			var encounter := layout.get_encounter(StringName(str(key)))
			var losses := _block(groups, key, "dungeon.killed")
			var counts: Dictionary[StringName, int] = {}
			for unit_id: Variant in losses:
				counts[StringName(str(unit_id))] = _int(losses, unit_id, 1, 1, "dungeon.killed.%s" % key)
			var whole := EnemyArmy.ids_from(encounter)
			var lost := 0
			for count: int in counts.values():
				lost += count
			if encounter.is_empty() or defeated.has(encounter["id"]) or lost >= whole.size() \
					or counts.keys().any(func(unit_id: StringName) -> bool: return counts[unit_id] > whole.count(unit_id)):
				errors.append("dungeon.killed: '%s' does not fit a group that still stands in '%s'" % [key, dungeon_id])
			elif not counts.is_empty():
				killed[encounter["id"]] = counts
		if not errors.is_empty():
			return null
		state.progress.settle_cleared_place(layout)
		var dungeon := DungeonState.new()
		dungeon.enter(dungeon_id, entrance, layout.start_position(), layout.start_yaw, layout.get_boss(),
			state.progress.get_place(dungeon_id))
		dungeon.player_position = position
		dungeon.player_yaw = yaw # set directly: set_player_pose would wrap PI to -PI
		for encounter_id in defeated:
			dungeon.mark_encounter_defeated(encounter_id)
		dungeon.killed = killed
		return dungeon

	func _read_rng(data: Dictionary, state: GameState) -> void:
		var seed_value: Variant = _big_int(data, "seed", DEFAULT_SEED)
		if seed_value != null:
			state.rng.set_seed(seed_value)
		var rng_state: Variant = _big_int(data, "state", state.rng.get_state())
		if rng_state != null:
			state.rng.set_state(rng_state)

	# --- field readers: each records an error and returns the default when the value is wrong ---

	## A block (object) inside `data`; {} when missing. A wrong type is an error.
	func _block(data: Dictionary, key: String, where: String) -> Dictionary:
		if not data.has(key) or data[key] == null:
			return {}
		if typeof(data[key]) != TYPE_DICTIONARY:
			errors.append("%s must be an object" % _name(key, where))
			return {}
		return data[key]

	func _list(data: Dictionary, key: String, where: String) -> Array:
		if typeof(data.get(key)) != TYPE_ARRAY:
			errors.append("%s must be a list" % _name(key, where))
			return []
		return data[key]

	func _int(data: Dictionary, key: String, default: int, min_value: int, where: String) -> int:
		if not data.has(key):
			return default
		var value: Variant = _whole(data[key])
		if value == null or value < min_value:
			errors.append("%s must be a whole number of at least %d (got %s)" % [_name(key, where), min_value, data[key]])
			return default
		return value

	func _number(data: Dictionary, key: String, default: float, min_value: float, where: String) -> float:
		if not data.has(key):
			return default
		var value: Variant = data[key]
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or value < min_value:
			errors.append("%s must be a number of at least %s (got %s)" % [_name(key, where), min_value, value])
			return default
		return float(value)

	func _id(data: Dictionary, key: String, default: StringName, where: String) -> StringName:
		if not data.has(key):
			return default
		if typeof(data[key]) not in [TYPE_STRING, TYPE_STRING_NAME]:
			errors.append("%s must be a string" % _name(key, where))
			return default
		return StringName(data[key])

	## [x, y] -> Vector2i; the default when missing; null (with an error) when it is not two whole numbers.
	func _tile(data: Dictionary, key: String, default: Vector2i, where: String) -> Variant:
		if not data.has(key):
			return default
		var value: Variant = data[key]
		if typeof(value) == TYPE_ARRAY and (value as Array).size() == 2:
			var x: Variant = _whole(value[0])
			var y: Variant = _whole(value[1])
			if x != null and y != null:
				return Vector2i(x, y)
		errors.append("%s must be [x, y]" % _name(key, where))
		return null

	## A 64-bit int saved as a string (or a whole number); the default when missing, null when wrong.
	func _big_int(data: Dictionary, key: String, default: int) -> Variant:
		if not data.has(key):
			return default
		var value: Variant = data[key]
		if typeof(value) == TYPE_STRING and (value as String).is_valid_int():
			return (value as String).to_int()
		if _whole(value) != null:
			return _whole(value)
		errors.append("rng.%s must be a whole number written as a string" % key)
		return null

	## An int, or a float with no fraction (JSON numbers are floats) -> int; anything else -> null.
	static func _whole(value: Variant) -> Variant:
		if typeof(value) == TYPE_INT:
			return value
		if typeof(value) == TYPE_FLOAT and is_finite(value) and value == floorf(value) and absf(value) < 9.0e15:
			return int(value)
		return null

	static func _name(key: String, where: String) -> String:
		return "'%s'" % key if where == "" else "%s.%s" % [where, key]

	static func _default_map_id() -> StringName:
		return StringName(GameState.DEFAULT_MAP_PATH.get_file().get_basename())
