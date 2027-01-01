class_name MapEvent
extends RefCounted
## What the party finds at a place on the map, in plain words and without a story (M32-T3). Besides the places to explore
## (dungeon entrances) there are three kinds: treasure, recruits, and XP for the commander. A landmark holds one of them, in
## one of its KEYS, and is only scenery once it is taken (GameState.take_event). An encounter (EncounterData.event) has one
## behind a fight. Stateless.

const TREASURE := &"treasure"
const RECRUITS := &"recruits"
const XP := &"xp"
const KINDS: Array[StringName] = [TREASURE, RECRUITS, XP]
const TITLES: Dictionary[StringName, String] = {TREASURE: "Treasure", RECRUITS: "Recruits", XP: "Experience"}
## The field of a landmark that holds its event -> the kind. At most one per landmark.
## "gold": amount. "item": tier of the equipment (rolled when it is taken). "units": {creature type id: count}. "xp": amount.
const KEYS: Dictionary[String, StringName] = {"gold": TREASURE, "item": TREASURE, "units": RECRUITS, "xp": XP}


## The field that holds the event of a map object, or "" when it has none (left).
static func key_of(entry: Dictionary) -> String:
	for key in KEYS:
		if entry.has(key):
			return key
	return ""


## The kind of event the party can take at a landmark now; empty when it is taken, or while the enemy holds the place.
static func open_kind(entry: Dictionary) -> StringName:
	return &"" if entry.has("freed_by") else KEYS.get(key_of(entry), &"")


## Why the event fields of a landmark are refused. Empty = they are usable.
static func check(fields: Dictionary) -> String:
	var found := KEYS.keys().filter(func(key: String) -> bool: return fields.has(key))
	if found.size() > 1:
		return "can have only one of %s" % [found]
	if found.is_empty():
		return ""
	var key: String = found[0]
	var value: Variant = fields[key]
	match key:
		"units":
			if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
				return "'units' must be a non-empty object of unit id -> count"
			for type_id: Variant in value:
				if not _is_count(value[type_id]):
					return "'units' needs a whole count of at least 1 for '%s'" % type_id
		"item":
			if not _is_count(value) or value > GearData.MAX_TIER:
				return "'item' must be a tier from 1 to %d (got %s)" % [GearData.MAX_TIER, value]
		_:
			if not _is_count(value):
				return "'%s' must be a whole number of at least 1 (got %s)" % [key, value]
	return ""


## "Recruits: Pim, Rogue" for an encounter: who joins `army` after the win, if anybody is left to join.
static func title_of(encounter: EncounterData, army: Army, content: Content) -> String:
	var title := TITLES[encounter.event]
	for champion_id in encounter.champions:
		if army == null or army.get_champion(champion_id) == null:
			var champion := content.units.get_by_id(champion_id) as UnitTypeData
			return "%s: %s, %s" % [title, champion.display_name, champion.get_class_title()]
	if encounter.faction != &"":
		return "%s: %s" % [title, FactionAllies.get_faction_name(encounter.faction, content.rules)]
	return title


static func _is_count(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= 1 and value == floorf(value)
