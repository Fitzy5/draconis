class_name Content
extends RefCounted
## All read-only game data in one object: the rules numbers and the catalogs of cards,
## unit types, gear, encounters, story moments and passives. Loaded once at startup (GameManager) or by a test, then passed to the
## core classes that need definitions. Nothing in here changes during play, and none of it is saved.

const DEFAULT_RULES_PATH := "res://data/rules/default_rules.tres"
const DEFAULT_CARDS_DIR := "res://data/cards"
const DEFAULT_UNITS_DIR := "res://data/units"
const DEFAULT_GEAR_DIR := "res://data/gear"
const DEFAULT_ENCOUNTERS_DIR := "res://data/encounters"
const DEFAULT_STORY_DIR := "res://data/story"
const DEFAULT_PASSIVES_DIR := "res://data/passives"

var rules: RulesConfig
var cards := DataCatalog.new() ## CardData by id.
var units := DataCatalog.new() ## UnitTypeData by id: creatures, champions and the commander.
var gear := DataCatalog.new() ## GearData by id: the commander's items (4c.5.4) and the army's (4d.7).
var encounters := DataCatalog.new() ## EncounterData by id (4d.4).
var story := DataCatalog.new() ## StoryBeatData by id (4d.3).
var passives := DataCatalog.new() ## PassiveData by id (4d.6).
var errors := PackedStringArray() ## Everything that failed to load or validate.


## Loads the rules file and the data folders. Check `errors` (or is_valid()) afterwards.
## `units_dir` empty = no unit types (test fixtures); otherwise the rules' starter army and
## champions are checked against it, and so are the units of the encounters. Any other folder empty = none of those.
static func load_from(rules_path: String, cards_dir: String, units_dir: String = "", gear_dir: String = "",
		encounters_dir: String = "", story_dir: String = "", passives_dir: String = "") -> Content:
	var content := Content.new()
	var loaded: Resource = ResourceLoader.load(rules_path) if ResourceLoader.exists(rules_path) else null
	if loaded is RulesConfig:
		content.rules = loaded
		for problem in content.rules.validate():
			content.errors.append("%s: %s" % [rules_path, problem])
	else:
		content.errors.append("%s: missing or not a RulesConfig" % rules_path)
	content.cards.load_dir(cards_dir, CardData)
	content.errors.append_array(content.cards.errors)
	if not units_dir.is_empty():
		content.units.load_dir(units_dir, UnitTypeData)
		content.errors.append_array(content.units.errors)
		if content.rules != null:
			for problem in content.check_starter_units():
				content.errors.append("%s: %s" % [rules_path, problem])
	if not gear_dir.is_empty():
		content.gear.load_dir(gear_dir, GearData)
		content.errors.append_array(content.gear.errors)
	if not encounters_dir.is_empty():
		content.encounters.load_dir(encounters_dir, EncounterData)
		content.errors.append_array(content.encounters.errors)
		content.errors.append_array(content.check_encounter_units())
	if not story_dir.is_empty():
		content.story.load_dir(story_dir, StoryBeatData)
		content.errors.append_array(content.story.errors)
		content.errors.append_array(content.check_story_order())
	if not passives_dir.is_empty():
		content.passives.load_dir(passives_dir, PassiveData)
		content.errors.append_array(content.passives.errors)
	return content


## Loads the game's real data from the default paths under res://data.
static func load_default() -> Content:
	return load_from(DEFAULT_RULES_PATH, DEFAULT_CARDS_DIR, DEFAULT_UNITS_DIR, DEFAULT_GEAR_DIR,
		DEFAULT_ENCOUNTERS_DIR, DEFAULT_STORY_DIR, DEFAULT_PASSIVES_DIR)


func is_valid() -> bool:
	return errors.is_empty()


## Problems with the rules' starter army and champions against the units catalog (empty = fine):
## every starter_army id must be a creature type, every starter_champions id a champion type and
## starter_commander the commander type.
func check_starter_units() -> PackedStringArray:
	var problems := PackedStringArray()
	for type_id: StringName in rules.starter_army:
		if not _unit_is_kind(type_id, Ids.UNIT_KIND_CREATURE):
			problems.append("starter_army: '%s' is not a creature in the units catalog" % type_id)
	for type_id: StringName in rules.starter_champions:
		if not _unit_is_kind(type_id, Ids.UNIT_KIND_CHAMPION):
			problems.append("starter_champions: '%s' is not a champion in the units catalog" % type_id)
	if not _unit_is_kind(rules.starter_commander, Ids.UNIT_KIND_COMMANDER):
		problems.append("starter_commander: '%s' is not a commander in the units catalog" % rules.starter_commander)
	return problems


## Problems with the units the encounters name (empty = fine): their armies are creatures, their champions champions.
func check_encounter_units() -> PackedStringArray:
	var problems := PackedStringArray()
	for encounter: EncounterData in encounters.get_all():
		for type_id: StringName in encounter.army:
			if not _unit_is_kind(type_id, Ids.UNIT_KIND_CREATURE):
				problems.append("encounter '%s': army: '%s' is not a creature in the units catalog" % [encounter.id, type_id])
		for type_id in encounter.champions:
			if not _unit_is_kind(type_id, Ids.UNIT_KIND_CHAMPION):
				problems.append("encounter '%s': '%s' is not a champion in the units catalog" % [encounter.id, type_id])
	return problems


## Problems with the order of the story moments (empty = fine): no two may have the same place.
func check_story_order() -> PackedStringArray:
	var problems := PackedStringArray()
	var by_order: Dictionary[int, StringName] = {}
	for beat: StoryBeatData in story.get_all():
		if by_order.has(beat.order):
			problems.append("story '%s': order %d is already used by '%s'" % [beat.id, beat.order, by_order[beat.order]])
		by_order[beat.order] = beat.id
	return problems


func _unit_is_kind(type_id: StringName, kind: StringName) -> bool:
	var definition := units.get_by_id(type_id) as UnitTypeData
	return definition != null and definition.kind == kind
