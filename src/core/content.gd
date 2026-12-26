class_name Content
extends RefCounted
## All read-only game data in one object: the rules numbers and the catalogs of cards,
## unit types, gear, encounters, story moments, passives and army upgrades. Loaded once at startup (GameManager) or by a test, then passed to the
## core classes that need definitions. Nothing in here changes during play, and none of it is saved.

const DEFAULT_RULES_PATH := "res://data/rules/default_rules.tres"
const DEFAULT_CARDS_DIR := "res://data/cards"
const DEFAULT_CLASSES_DIR := "res://data/classes"
const DEFAULT_UNITS_DIR := "res://data/units"
const DEFAULT_GEAR_DIR := "res://data/gear"
const DEFAULT_ENCOUNTERS_DIR := "res://data/encounters"
const DEFAULT_STORY_DIR := "res://data/story"
const DEFAULT_PASSIVES_DIR := "res://data/passives"
const DEFAULT_UPGRADES_DIR := "res://data/upgrades"
const DEFAULT_UNIT_TRAITS_DIR := "res://data/unit_traits"
const DEFAULT_SKILLS_DIR := "res://data/skills"
const DEFAULT_HERO_GEAR_DIR := "res://data/hero_gear"
const DEFAULT_BUILDINGS_DIR := "res://data/buildings"
const DEFAULT_ARMY_GEAR_DIR := "res://data/army_gear"

var rules: RulesConfig
var cards := DataCatalog.new() ## CardData by id.
var classes := DataCatalog.new() ## HeroClassData by id: the classes of the heroes and minibosses.
var units := DataCatalog.new() ## UnitTypeData by id: creatures, champions and the commander.
var gear := DataCatalog.new() ## GearData by id: the commander's items (4c.5.4).
var hero_gear := DataCatalog.new() ## HeroGearData by id: what the heroes wear.
var army_gear := DataCatalog.new() ## ArmyGearData by id: what the equipment shop sells for creature stacks.
var buildings := DataCatalog.new() ## BuildingData by id: the settlement.
var encounters := DataCatalog.new() ## EncounterData by id (4d.4).
var story := DataCatalog.new() ## StoryBeatData by id (4d.3).
var passives := DataCatalog.new() ## PassiveData by id (4d.6).
var upgrades := DataCatalog.new() ## UpgradePathData by id: weapons and armor of the army (4g).
var unit_traits := DataCatalog.new() ## UnitTraitData by id: what stacks pick at their level-ups.
var skills := DataCatalog.new() ## SkillData by id: the hidden skill tree (4e).
var errors := PackedStringArray() ## Everything that failed to load or validate.


## Loads the rules file and the data folders. Check `errors` (or is_valid()) afterwards.
## `units_dir` empty = no unit types (test fixtures); otherwise the rules' starter army and
## champions are checked against it, and so are the units of the encounters. Any other folder empty = none of those.
static func load_from(rules_path: String, cards_dir: String, units_dir: String = "", gear_dir: String = "",
		encounters_dir: String = "", story_dir: String = "", passives_dir: String = "",
		skills_dir: String = "", upgrades_dir: String = "", classes_dir: String = "",
		unit_traits_dir: String = "", hero_gear_dir: String = "", buildings_dir: String = "",
		army_gear_dir: String = "") -> Content:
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
	if not classes_dir.is_empty():
		content.classes.load_dir(classes_dir, HeroClassData)
		content.errors.append_array(content.classes.errors)
	if not units_dir.is_empty():
		content.units.load_dir(units_dir, UnitTypeData)
		content.errors.append_array(content.units.errors)
		content.raise_minibosses()
		if content.rules != null:
			for problem in content.check_starter_units():
				content.errors.append("%s: %s" % [rules_path, problem])
			for problem in content.check_faction_allies():
				content.errors.append("%s: %s" % [rules_path, problem])
			for problem in content.check_starter_cards():
				content.errors.append("%s: %s" % [rules_path, problem])
	if not gear_dir.is_empty():
		content.gear.load_dir(gear_dir, GearData)
		content.errors.append_array(content.gear.errors)
	if not hero_gear_dir.is_empty():
		content.hero_gear.load_dir(hero_gear_dir, HeroGearData)
		content.errors.append_array(content.hero_gear.errors)
	if not buildings_dir.is_empty():
		content.buildings.load_dir(buildings_dir, BuildingData)
		content.errors.append_array(content.buildings.errors)
	if not army_gear_dir.is_empty():
		content.army_gear.load_dir(army_gear_dir, ArmyGearData)
		content.errors.append_array(content.army_gear.errors)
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
		if content.rules != null and not content.passives.has_id(content.rules.first_tough_passive):
			content.errors.append("%s: first_tough_passive: unknown passive '%s'"
				% [rules_path, content.rules.first_tough_passive])
	if not upgrades_dir.is_empty():
		content.upgrades.load_dir(upgrades_dir, UpgradePathData)
		content.errors.append_array(content.upgrades.errors)
	if not unit_traits_dir.is_empty():
		content.unit_traits.load_dir(unit_traits_dir, UnitTraitData)
		content.errors.append_array(content.unit_traits.errors)
	if not skills_dir.is_empty():
		content.skills.load_dir(skills_dir, SkillData)
		content.errors.append_array(content.skills.errors)
		content.errors.append_array(content.check_skills())
	return content


## Loads the game's real data from the default paths under res://data.
static func load_default() -> Content:
	return load_from(DEFAULT_RULES_PATH, DEFAULT_CARDS_DIR, DEFAULT_UNITS_DIR, DEFAULT_GEAR_DIR,
		DEFAULT_ENCOUNTERS_DIR, DEFAULT_STORY_DIR, DEFAULT_PASSIVES_DIR, DEFAULT_SKILLS_DIR, DEFAULT_UPGRADES_DIR,
		DEFAULT_CLASSES_DIR, DEFAULT_UNIT_TRAITS_DIR, DEFAULT_HERO_GEAR_DIR, DEFAULT_BUILDINGS_DIR,
		DEFAULT_ARMY_GEAR_DIR)


## Gives every enemy commander with classes the stats and powers of its ranks. Their files hold what they have without them.
func raise_minibosses() -> void:
	for type: UnitTypeData in units.get_all():
		if type.kind == Ids.UNIT_KIND_ENEMY_COMMANDER and not type.hero_classes.is_empty():
			units.replace(HeroClassData.raise(type, type.class_ranks))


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


## Problems with the stacks the friendly factions send (empty = fine): each must be a creature.
func check_faction_allies() -> PackedStringArray:
	var problems := PackedStringArray()
	for faction: StringName in rules.faction_allies:
		var type_id := StringName(str(rules.faction_allies[faction].get("unit", "")))
		if not _unit_is_kind(type_id, Ids.UNIT_KIND_CREATURE):
			problems.append("faction_allies: '%s' of '%s' is not a creature in the units catalog" % [type_id, faction])
	return problems


## Problems with the cards a new game starts with (empty = fine): each must exist.
func check_starter_cards() -> PackedStringArray:
	var problems := PackedStringArray()
	for card_id: StringName in rules.starter_cards:
		if not cards.has_id(card_id):
			problems.append("starter cards: '%s' is not in the card catalog" % card_id)
	return problems


## Problems with the skill tree that one file cannot show (empty = fine): an id a card also has, an unknown card, or a
## requirement that is unknown, on the other path or not open earlier (which also rules out circles).
func check_skills() -> PackedStringArray:
	var problems := PackedStringArray()
	for skill: SkillData in skills.get_all():
		if cards.has_id(skill.id):
			problems.append("skill '%s': a card has the same id" % skill.id)
		if skill.card_id != &"" and not cards.has_id(skill.card_id):
			problems.append("skill '%s': unknown card '%s'" % [skill.id, skill.card_id])
		for required_id in skill.requires:
			var required := skills.get_by_id(required_id) as SkillData
			if required == null or required == skill or required.tree != skill.tree:
				problems.append("skill '%s': requires '%s', which is not another skill of its tree" % [skill.id, required_id])
	for tree in SkillData.TREES:
		for tier in range(1, CardData.MAX_TIER + 1):
			if skills.size() > 0 and not skills.get_all().any(func(skill: SkillData) -> bool:
					return skill.tree == tree and skill.opens_tier == tier):
				problems.append("skills: none opens tier %d of the tree '%s'" % [tier, tree])
	return problems


## The cards found by random chance (CardData.is_obtainable), by id: level-up offers and loot pick from these.
func obtainable_cards() -> Array[CardData]:
	var result: Array[CardData] = []
	for card: CardData in cards.get_all():
		if card.is_obtainable:
			result.append(card)
	return result


func is_card_obtainable(card_id: StringName) -> bool:
	var card := cards.get_by_id(card_id) as CardData
	return card != null and card.is_obtainable


## Problems with the units the encounters name (empty = fine): their armies are creatures, with one enemy commander at most, their champions champions.
func check_encounter_units() -> PackedStringArray:
	var problems := PackedStringArray()
	for encounter: EncounterData in encounters.get_all():
		for type_id: StringName in encounter.army:
			var leads := _unit_is_kind(type_id, Ids.UNIT_KIND_ENEMY_COMMANDER) and encounter.army[type_id] == 1
			if not leads and not _unit_is_kind(type_id, Ids.UNIT_KIND_CREATURE):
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
