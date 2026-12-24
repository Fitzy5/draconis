class_name Content
extends RefCounted
## All read-only game data in one object: the rules numbers and the catalogs of cards
## unit types and gear. Loaded once at startup (GameManager) or by a test, then passed to the
## core classes that need definitions. Nothing in here changes during play, and none of it is saved.

const DEFAULT_RULES_PATH := "res://data/rules/default_rules.tres"
const DEFAULT_CARDS_DIR := "res://data/cards"
const DEFAULT_UNITS_DIR := "res://data/units"
const DEFAULT_GEAR_DIR := "res://data/gear"

var rules: RulesConfig
var cards := DataCatalog.new() ## CardData by id.
var units := DataCatalog.new() ## UnitTypeData by id: creatures, champions and the commander.
var gear := DataCatalog.new() ## GearData by id (4c.5.4).
var errors := PackedStringArray() ## Everything that failed to load or validate.


## Loads the rules file and the data folders. Check `errors` (or is_valid()) afterwards.
## `units_dir` empty = no unit types (test fixtures); otherwise the rules' starter army and
## champions are checked against it. `gear_dir` empty = no gear.
static func load_from(rules_path: String, cards_dir: String, units_dir: String = "", gear_dir: String = "") -> Content:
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
			for problem in content.check_starter_cards():
				content.errors.append("%s: %s" % [rules_path, problem])
	if not gear_dir.is_empty():
		content.gear.load_dir(gear_dir, GearData)
		content.errors.append_array(content.gear.errors)
	return content


## Loads the game's real data from the default paths under res://data.
static func load_default() -> Content:
	return load_from(DEFAULT_RULES_PATH, DEFAULT_CARDS_DIR, DEFAULT_UNITS_DIR, DEFAULT_GEAR_DIR)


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


## Problems with the cards a new game starts with (empty = fine): each must exist and be obtainable.
func check_starter_cards() -> PackedStringArray:
	var problems := PackedStringArray()
	var ids := rules.starter_cards.duplicate()
	for champion_id: StringName in rules.starter_champion_cards:
		ids.append_array(rules.starter_champion_cards[champion_id])
	for card_id: StringName in ids:
		if not is_card_obtainable(card_id):
			problems.append("starter cards: '%s' is not an obtainable card" % card_id)
	return problems


## The cards the game gives out now (CardData.is_obtainable), by id: level-up offers and loot pick from these.
func obtainable_cards() -> Array[CardData]:
	var result: Array[CardData] = []
	for card: CardData in cards.get_all():
		if card.is_obtainable:
			result.append(card)
	return result


func is_card_obtainable(card_id: StringName) -> bool:
	var card := cards.get_by_id(card_id) as CardData
	return card != null and card.is_obtainable


func _unit_is_kind(type_id: StringName, kind: StringName) -> bool:
	var definition := units.get_by_id(type_id) as UnitTypeData
	return definition != null and definition.kind == kind
