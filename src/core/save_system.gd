class_name SaveSystem
extends RefCounted
## Turns a GameState into JSON and back. The only place that knows the save format.
## Files: user://saves/slot_N.json with a top-level "version" field (SAVE_VERSION).
## Definitions are saved by id (hero id, card id, enemy id, map id, dungeon id) and resolved through
## Content and the data files on load. Implemented in M7-T1.
##
## Format, version 1 (every field is optional; see "Missing fields" below):
##   {"version": 1,
##    "saved_at": unix seconds (written by save_to_slot only, for the slot list),
##    "location": "overworld" or "dungeon",
##    "party": [{"unit_id": int >= 1, "hero": hero id, "hp": int >= 0}, ...],
##    "army": {"stacks": [{"type": unit type id, "count": int >= 1}, ...],
##             "champions": [{"type": unit type id, "hp": int >= 1}, ...]},                     (M10-T3)
##    "commander": {"type": unit type id, "level": int >= 1, "xp", "sp", "kn", "hp": int >= 0, (M10-T3)
##                  "pending_offers": [[card ids], ...] level-up offers not picked yet, oldest first}, (M12-T1)
##    "recruiting": {"available": {creature type id: int >= 0}, "last_growth_day": int >= 1},   (M12-T3)
##    "collection": {"cards": [{"instance": int >= 1, "card": card id}, ...],
##                   "equipped": [instance ids, in equip order], "next_instance": int,
##                   "slots": [{"instance": owned instance id, "champion": id of a champion in the army}, ...]}, (M10-T9)
##    "overworld": {"map": map id (data/maps/<id>.json), "party_tile": [x, y],
##                  "party_pos": [x, y] floats inside party_tile (M13-T1), "stamina": number >= 0,
##                  "day": int >= 1, "resources": {resource id: int >= 0},
##                  "objects": [{"id": int >= 1, "type", "tile": [x, y], "pos": [x, y] floats inside the tile,
##                               ...fields as in a map file}]},
##    "dungeon": null or {"id": dungeon id (data/dungeons/<id>.json), "entrance_tile": [x, y],
##                        "position": [x, y, z], "yaw": radians, "defeated": [encounter ids]},
##    "rng": {"seed": int as a string, "state": int as a string}}
## The Rng seed and state are 64-bit, so they are strings: JSON numbers are doubles and would lose digits.
## Floats are written at full precision, so a load gives back exactly the saved position and yaw.
##
## Missing fields: a field that is not in the file gets the value a new game would have: the
## [PLACEHOLDER] default party at full HP and starter cards (GameState.default_hero_ids /
## default_starter_cards), the default map with its party start, start resources and objects, a full day of
## stamina, day 1, location overworld (dungeon when there is a "dungeon" block), and an Rng seeded with 0. The
## default army, champions and commander come from the rules (starter_army, starter_champions, starter_commander),
## and the base has a new game's stock for sale (the same for a type missing from "available").
## Inside a block the same holds field by field: a hero, champion or commander without "hp" has full HP (a
## stack without a "count" is an error); "equipped" missing = every card equipped; "slots" missing = no card on a champion; "next_instance" missing = highest instance id + 1; a dungeon without "position" / "yaw"
## stands at the layout's start; "entrance_tile" missing = the party tile; "party_pos" missing = the centre
## of the party tile (and "party_tile" missing with a "party_pos" = the tile under it); an object without
## "pos" stands on its tile centre; an Rng without "state" starts
## at its seed. A file without "version" is read as the current version. A "last_growth_day" after the saved day
## counts as the saved day.
##
## Corrupt files: invalid JSON, a field of the wrong type or out of range, an unknown id, a version newer
## than SAVE_VERSION, a map or dungeon that does not load, or objects/positions that do not fit the map
## return a LoadResult with ok = false and `error` saying what is wrong. Loading never crashes and never
## calls push_error (a bad save is an expected case the UI reports).
##
## Not saved: a pending battle (save_to_slot refuses while one is pending; M7-T2 disables saving in combat),
## battle-only unit state (modifiers, statuses, grid position), and read-only data (Content, layouts, maps).

const SAVE_VERSION := 1
const SAVE_DIR := "user://saves"
const LOCATION_OVERWORLD := "overworld"
const LOCATION_DUNGEON := "dungeon"
## Seed of the Rng when a save has no "rng" block.
const DEFAULT_SEED := 0


## Result of loading a save.
class LoadResult:
	extends RefCounted
	var ok: bool = false
	var error: String = "" ## Why loading failed, for the UI.
	var state: GameState ## null unless ok.
	var saved_at: int = 0 ## Unix seconds from the file's "saved_at" (0 when it has none).

	static func failure(message: String) -> LoadResult:
		var result := LoadResult.new()
		result.error = message
		return result


static func slot_path(slot: int, dir: String = SAVE_DIR) -> String:
	return "%s/slot_%d.json" % [dir, slot]


## True when the state can be written now: there is a game and no battle is pending.
static func can_save(state: GameState) -> bool:
	return state != null and not state.is_battle_pending()


## Plain dictionary of everything in the state (JSON-safe values only). A pending battle is not included.
static func to_dict(state: GameState) -> Dictionary:
	var party: Array = []
	for hero: UnitState in state.party:
		party.append({"unit_id": hero.unit_id, "hero": String(hero.data.id), "hp": hero.current_hp})
	var cards: Array = []
	for instance_id in state.collection.get_instance_ids():
		cards.append({"instance": instance_id, "card": String(state.collection.get_card_id(instance_id))})
	var slots: Array = []
	for instance_id in state.collection.get_instance_ids():
		if state.collection.get_slot_owner(instance_id) != &"":
			slots.append({"instance": instance_id, "champion": String(state.collection.get_slot_owner(instance_id))})
	var stacks: Array = []
	for stack: StackState in state.army.stacks:
		stacks.append({"type": String(stack.type.id), "count": stack.count})
	var champions: Array = []
	for champion: StackState in state.army.champions:
		champions.append({"type": String(champion.type.id), "hp": champion.top_hp})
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
		entry["pos"] = _to_json_value(world.get_object_pos(object_id))
		objects.append(entry)
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"location": LOCATION_DUNGEON if state.location == GameState.Location.DUNGEON else LOCATION_OVERWORLD,
		"party": party,
		"army": {"stacks": stacks, "champions": champions},
		"commander": {
			"type": String(state.commander.type.id),
			"level": state.commander.level,
			"xp": state.commander.xp,
			"sp": state.commander.spell_power,
			"kn": state.commander.knowledge,
			"hp": state.commander.current_hp,
			"pending_offers": _to_json_value(state.commander.pending_offers),
		},
		"recruiting": {
			"available": _to_json_value(state.recruiting.available),
			"last_growth_day": state.recruiting.last_growth_day,
		},
		"collection": {
			"cards": cards,
			"equipped": Array(state.collection.equipped),
			"next_instance": state.collection.get_next_instance_id(),
			"slots": slots,
		},
		"overworld": {
			"map": String(world.map_id),
			"party_tile": _to_json_value(world.party_tile),
			"party_pos": _to_json_value(world.party_pos),
			"stamina": int(world.stamina) if world.stamina == floorf(world.stamina) else world.stamina,
			"day": world.day,
			"resources": resources,
			"objects": objects,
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
		}
	return data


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
		return LoadResult.failure("; ".join(reader.errors))
	var result := LoadResult.new()
	result.ok = true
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
		push_error("SaveSystem.save_to_slot: cannot save while a battle is pending")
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
		var state := GameState.new_game(_content, GameState.default_hero_ids(_content),
			GameState.default_starter_cards(_content), DEFAULT_SEED, map_data)
		if state == null:
			errors.append("a new game could not be built from the game data")
			return null
		_read_party(data, state)
		_read_army(_block(data, "army", ""), state)
		_read_commander(_block(data, "commander", ""), state)
		_read_collection(_block(data, "collection", ""), state)
		_read_overworld(world_data, state)
		_read_recruiting(_block(data, "recruiting", ""), state)
		_read_location(data, state)
		_read_rng(_block(data, "rng", ""), state)
		return state if errors.is_empty() else null

	func _read_party(data: Dictionary, state: GameState) -> void:
		if not data.has("party"):
			return
		if typeof(data["party"]) != TYPE_ARRAY:
			errors.append("'party' must be a list")
			return
		var entries: Array = data["party"]
		if entries.is_empty() or entries.size() > _content.rules.max_party_size:
			errors.append("'party' must have 1 to %d heroes (has %d)" % [_content.rules.max_party_size, entries.size()])
			return
		var party: Array[UnitState] = []
		for i in entries.size():
			var where := "party[%d]" % i
			if typeof(entries[i]) != TYPE_DICTIONARY:
				errors.append("%s must be an object" % where)
				continue
			var entry: Dictionary = entries[i]
			var unit_id := _int(entry, "unit_id", i + 1, 1, where)
			var hero_id := _id(entry, "hero", &"", where)
			if hero_id == &"":
				errors.append("%s needs a 'hero' id" % where)
				continue
			if not _content.heroes.has_id(hero_id):
				errors.append("%s: unknown hero '%s'" % [where, hero_id])
				continue
			for other: UnitState in party:
				if other.unit_id == unit_id:
					errors.append("%s: unit_id %d is used twice" % [where, unit_id])
			var hero := UnitState.from_data(unit_id, _content.heroes.get_by_id(hero_id) as UnitData, Ids.SIDE_HERO)
			hero.current_hp = mini(_int(entry, "hp", hero.get_max_hp(), 0, where), hero.get_max_hp())
			hero.is_down = hero.current_hp == 0
			party.append(hero)
		party.sort_custom(func(a: UnitState, b: UnitState) -> bool: return a.unit_id < b.unit_id)
		state.party = party

	func _read_army(data: Dictionary, state: GameState) -> void:
		var army := Army.new()
		if data.has("stacks"):
			for entry: Dictionary in _unit_entries(data, "stacks", Ids.UNIT_KIND_CREATURE):
				if not (entry["raw"] as Dictionary).has("count"):
					errors.append("%s needs a 'count'" % entry["where"])
				elif not army.add_creatures(entry["type"], _int(entry["raw"], "count", 1, 1, entry["where"]), _content.rules):
					errors.append("army.stacks has more than %d stacks" % _content.rules.army_max_stacks)
					break
		else:
			army.stacks = state.army.stacks
		if data.has("champions"):
			for entry: Dictionary in _unit_entries(data, "champions", Ids.UNIT_KIND_CHAMPION):
				var definition: UnitTypeData = entry["type"]
				army.add_champion(definition)
				army.get_champion(definition.id).top_hp = mini(
					_int(entry["raw"], "hp", definition.hp, 1, entry["where"]), definition.hp)
		else:
			army.champions = state.army.champions
		state.army = army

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
		var max_hp := commander.get_max_hp(_content.rules)
		commander.current_hp = mini(_int(data, "hp", max_hp, 0, "commander"), max_hp)
		if data.has("pending_offers"):
			commander.pending_offers = _read_offers(_list(data, "pending_offers", "commander"))

	## Level-up offers: each a list of different known card ids, at least one.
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
				if not _content.cards.has_id(card_id) or offer.has(card_id):
					errors.append("%s: '%s' is not a known card listed once" % [where, value])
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
			elif seen.has(type_id):
				errors.append("%s: '%s' is listed twice" % [where, type_id])
			else:
				seen[type_id] = true
				result.append({"type": definition, "raw": entries[i], "where": where})
		return result

	## Read after the army: a card can only be slotted on a champion the army has.
	func _read_collection(data: Dictionary, state: GameState) -> void:
		var collection := state.collection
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
		var slots := _read_slots(data, cards, state.army)
		if errors.is_empty():
			collection.restore(cards, equipped, next_instance, slots)

	## collection.slots as instance id -> champion id. None when the save has no "slots".
	func _read_slots(data: Dictionary, cards: Dictionary[int, StringName], army: Army) -> Dictionary[int, StringName]:
		var slots: Dictionary[int, StringName] = {}
		if not data.has("slots"):
			return slots
		var entries: Array = _list(data, "slots", "collection")
		for i in entries.size():
			var where := "collection.slots[%d]" % i
			if typeof(entries[i]) != TYPE_DICTIONARY:
				errors.append("%s must be an object" % where)
				continue
			var instance_id := _int(entries[i], "instance", -1, 1, where)
			var champion_id := _id(entries[i], "champion", &"", where)
			if not cards.has(instance_id) or slots.has(instance_id):
				errors.append("%s: instance %d is not an owned card listed once" % [where, instance_id])
			elif army.get_champion(champion_id) == null:
				errors.append("%s: '%s' is not a champion of the army" % [where, champion_id])
			elif slots.values().count(champion_id) >= _content.rules.champion_card_slots:
				errors.append("%s: '%s' has more than %d cards" % [where, champion_id, _content.rules.champion_card_slots])
			else:
				slots[instance_id] = champion_id
		return slots

	func _read_overworld(data: Dictionary, state: GameState) -> void:
		var world := state.overworld
		var tile: Variant = _tile(data, "party_tile", world.party_tile, "overworld")
		if tile != null and not world.is_passable(tile):
			errors.append("overworld.party_tile %s is not a passable tile of the map" % [tile])
		elif tile != null:
			world.party_tile = tile
			world.party_pos = OverworldState.tile_centre(tile)
		if data.has("party_pos"):
			var pos: Variant = OverworldMapData.read_point(data["party_pos"])
			if pos == null:
				errors.append("overworld.party_pos must be [x, y]")
			elif world.nav.cost_at(pos) < 0.0:
				errors.append("overworld.party_pos %s is not on passable terrain of the map" % [pos])
			elif data.has("party_tile") and OverworldState.tile_of(pos) != world.party_tile:
				errors.append("overworld.party_pos %s is not inside party_tile %s" % [pos, world.party_tile])
			else:
				world.party_pos = pos
				world.party_tile = OverworldState.tile_of(pos)
		world.stamina = _number(data, "stamina", world.stamina, 0.0, "overworld")
		world.day = _int(data, "day", world.day, 1, "overworld")
		var resources := _block(data, "resources", "overworld")
		for key: Variant in resources:
			if not Ids.RESOURCES.has(StringName(str(key))):
				errors.append("overworld.resources: unknown resource '%s'" % key)
		for resource: StringName in Ids.RESOURCES:
			world.resources[resource] = _int(resources, String(resource), world.resources[resource], 0,
				"overworld.resources")
		if data.has("objects"):
			var entries: Array = _list(data, "objects", "overworld")
			world.clear_objects()
			for i in entries.size():
				_read_object(entries[i], "overworld.objects[%d]" % i, world)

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
		for key: String in ["id", "type", "tile"]:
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
		elif fields.has("pos") and (typeof(fields["pos"]) != TYPE_VECTOR2
				or OverworldState.tile_of(fields["pos"]) != tile):
			problem = "'pos' must be [x, y] inside tile %s" % tile
		else:
			problem = OverworldState.check_object_fields(object_type, fields)
		if problem == "" and object_type == Ids.OBJECT_ENEMY_GROUP:
			for enemy_id: Variant in fields["enemies"]:
				if not _content.enemies.has_id(StringName(str(enemy_id))):
					problem = "unknown enemy '%s'" % enemy_id
		if problem == "" and object_type == Ids.OBJECT_CARD_PICKUP \
				and not _content.cards.has_id(StringName(str(fields["card_id"]))):
			problem = "unknown card '%s'" % fields["card_id"]
		if problem != "":
			errors.append("%s: %s" % [where, problem])
			return
		world.restore_object(object_id, object_type, tile, fields)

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
		var entrance: Variant = _tile(data, "entrance_tile", state.overworld.party_tile, "dungeon")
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
		if not errors.is_empty():
			return null
		var dungeon := DungeonState.new()
		dungeon.enter(dungeon_id, entrance, layout.start_position(), layout.start_yaw)
		dungeon.player_position = position
		dungeon.player_yaw = yaw # set directly: set_player_pose would wrap PI to -PI
		for encounter_id in defeated:
			dungeon.mark_encounter_defeated(encounter_id)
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
