class_name Content
extends RefCounted
## All read-only game data in one object: the rules numbers and the catalogs of heroes,
## enemies and cards. Loaded once at startup (GameManager) or by a test, then passed to the
## core classes that need definitions. Nothing in here changes during play, and none of it is saved.

const DEFAULT_RULES_PATH := "res://data/rules/default_rules.tres"
const DEFAULT_HEROES_DIR := "res://data/heroes"
const DEFAULT_ENEMIES_DIR := "res://data/enemies"
const DEFAULT_CARDS_DIR := "res://data/cards"

var rules: RulesConfig
var heroes := DataCatalog.new() ## UnitData by id.
var enemies := DataCatalog.new() ## EnemyData by id.
var cards := DataCatalog.new() ## CardData by id.
var errors := PackedStringArray() ## Everything that failed to load or validate.


## Loads the rules file and the three data folders. Check `errors` (or is_valid()) afterwards.
static func load_from(rules_path: String, heroes_dir: String, enemies_dir: String, cards_dir: String) -> Content:
	var content := Content.new()
	var loaded: Resource = ResourceLoader.load(rules_path) if ResourceLoader.exists(rules_path) else null
	if loaded is RulesConfig:
		content.rules = loaded
		for problem in content.rules.validate():
			content.errors.append("%s: %s" % [rules_path, problem])
	else:
		content.errors.append("%s: missing or not a RulesConfig" % rules_path)
	content.heroes.load_dir(heroes_dir, UnitData)
	content.enemies.load_dir(enemies_dir, EnemyData)
	content.cards.load_dir(cards_dir, CardData)
	content.errors.append_array(content.heroes.errors)
	content.errors.append_array(content.enemies.errors)
	content.errors.append_array(content.cards.errors)
	return content


## Loads the game's real data from the default paths under res://data.
static func load_default() -> Content:
	return load_from(DEFAULT_RULES_PATH, DEFAULT_HEROES_DIR, DEFAULT_ENEMIES_DIR, DEFAULT_CARDS_DIR)


func is_valid() -> bool:
	return errors.is_empty()
