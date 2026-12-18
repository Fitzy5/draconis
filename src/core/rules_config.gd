class_name RulesConfig
extends Resource
## Every rule number from ROADMAP section 2, loaded from data/rules/default_rules.tres.
## Core logic reads numbers from here instead of writing them in code (CLAUDE.md: numbers live in data).
## Defaults are 0 on purpose: a value missing from the data file fails validate().

@export_group("Combat")
@export var hit_chance_melee: float = 0.0 ## Chance a melee attack hits (0..1).
@export var hit_chance_ranged: float = 0.0 ## Chance a ranged attack hits (0..1).
@export var crit_chance: float = 0.0 ## Chance a hit is a critical (0..1).
@export var crit_multiplier: float = 0.0 ## Damage multiplier on a critical.
@export var variance_min: float = 0.0 ## Lowest random damage multiplier.
@export var variance_max: float = 0.0 ## Highest random damage multiplier.
@export var min_damage: int = 0 ## A hit never deals less than this.
@export var ranged_adjacent_multiplier: float = 0.0 ## Damage multiplier for a ranged attack on an adjacent target.
@export var defense_stat_divisor: float = 0.0 ## raw = attack * power / 100 - defense / this.
@export var defend_multiplier: float = 0.0 ## DEF and RES multiplier while defending.
@export var initiative_die: int = 0 ## Sides of the initiative die (d20 + SPD).
@export var max_party_size: int = 0 ## Heroes in the party.
@export var combat_grid_overworld := Vector2i.ZERO ## Battle grid size for arena overworld.
@export var combat_grid_dungeon := Vector2i.ZERO ## Battle grid size for arena dungeon.
@export var flee_stamina_cost: int = 0 ## Stamina spent to flee (overworld battles only).

@export_group("Cards")
@export var hand_size: int = 0 ## Cards drawn at the start of each round.
@export var energy_per_round: int = 0 ## Energy set at the start of each round.
@export var starter_card_count: int = 0 ## Cards in a new game's collection.
@export var loot_cards_min: int = 0 ## Fewest cards a battle victory drops.
@export var loot_cards_max: int = 0 ## Most cards a battle victory drops.

@export_group("Overworld")
@export var stamina_per_day: int = 0 ## Stamina after End Day.
@export var food_per_hero_per_day: int = 0 ## Food each hero eats at End Day.
@export var starvation_hp_fraction: float = 0.0 ## Fraction of max HP each hero loses when there is no food.
## Stamina cost to enter a tile of each passable terrain. Terrain not listed here is impassable.
@export var terrain_costs: Dictionary[StringName, int] = {}

@export_group("New game")
## Hero ids of a new game's party, in party order (unit ids 1..n follow this order).
@export var starter_party: Array[StringName] = []
## Card ids of a new game's collection, all equipped (one entry per copy; starter_card_count entries).
@export var starter_cards: Array[StringName] = []

@export_group("Army (phase 2)")
@export var army_max_stacks: int = 0 ## Creature stacks in the army; champions do not count (4b.2).
## Creature type id -> count of a new game's army (4b.5). Ids must be creature files in data/units.
@export var starter_army: Dictionary[StringName, int] = {}
## Champion type ids a new game starts with (4b.4.13: all 6). Ids must be champion files in data/units.
@export var starter_champions: Array[StringName] = []

@export_group("Saves")
@export var save_slot_count: int = 0 ## Save slots shown in the save/load menu (M7-T2).


## Battle grid size for an arena (one of Ids.ARENAS).
func get_combat_grid_size(arena: StringName) -> Vector2i:
	match arena:
		Ids.ARENA_OVERWORLD:
			return combat_grid_overworld
		Ids.ARENA_DUNGEON:
			return combat_grid_dungeon
	push_error("RulesConfig.get_combat_grid_size: unknown arena '%s'" % arena)
	return Vector2i.ZERO


## True when the party can walk onto this terrain.
func is_passable(terrain: StringName) -> bool:
	return terrain_costs.has(terrain)


## Returns a list of problems with these numbers. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	for field in ["hit_chance_melee", "hit_chance_ranged", "crit_chance", "starvation_hp_fraction"]:
		_check_probability(problems, field)
	for field in ["crit_multiplier", "variance_min", "variance_max", "ranged_adjacent_multiplier",
			"defense_stat_divisor", "defend_multiplier"]:
		if float(get(field)) <= 0.0:
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	if variance_min > variance_max:
		problems.append("variance_min (%s) is above variance_max (%s)" % [variance_min, variance_max])
	for field in ["min_damage", "initiative_die", "max_party_size", "hand_size", "stamina_per_day",
			"save_slot_count", "army_max_stacks"]:
		if int(get(field)) < 1:
			problems.append("%s must be at least 1 (got %s)" % [field, get(field)])
	for field in ["energy_per_round", "starter_card_count", "loot_cards_min", "food_per_hero_per_day",
			"flee_stamina_cost"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	if loot_cards_min > loot_cards_max:
		problems.append("loot_cards_min (%d) is above loot_cards_max (%d)" % [loot_cards_min, loot_cards_max])
	for field in ["combat_grid_overworld", "combat_grid_dungeon"]:
		var size: Vector2i = get(field)
		if size.x < 1 or size.y < 1:
			problems.append("%s must be at least 1x1 (got %s)" % [field, size])
	if starter_party.is_empty() or starter_party.size() > max_party_size:
		problems.append("starter_party must have 1 to max_party_size (%d) heroes (got %d)"
			% [max_party_size, starter_party.size()])
	if starter_cards.size() != starter_card_count:
		problems.append("starter_cards must list starter_card_count (%d) cards (got %d)"
			% [starter_card_count, starter_cards.size()])
	if starter_army.is_empty() or starter_army.size() > army_max_stacks:
		problems.append("starter_army must have 1 to army_max_stacks (%d) stacks (got %d)"
			% [army_max_stacks, starter_army.size()])
	for type_id: StringName in starter_army:
		if starter_army[type_id] < 1:
			problems.append("starter_army: %s must have at least 1 creature (got %d)" % [type_id, starter_army[type_id]])
	if starter_champions.is_empty():
		problems.append("starter_champions is empty")
	var seen_champions: Dictionary[StringName, bool] = {}
	for champion_id: StringName in starter_champions:
		if seen_champions.has(champion_id):
			problems.append("starter_champions: '%s' is listed more than once" % champion_id)
		seen_champions[champion_id] = true
	if terrain_costs.is_empty():
		problems.append("terrain_costs is empty")
	for terrain: StringName in terrain_costs:
		if not Ids.TERRAINS.has(terrain):
			problems.append("terrain_costs: unknown terrain '%s'" % terrain)
		elif terrain_costs[terrain] < 1:
			problems.append("terrain_costs: %s must cost at least 1 (got %d)" % [terrain, terrain_costs[terrain]])
	return problems


func _check_probability(problems: PackedStringArray, field: String) -> void:
	var value := float(get(field))
	if value < 0.0 or value > 1.0:
		problems.append("%s must be between 0 and 1 (got %s)" % [field, value])
