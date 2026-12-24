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

@export_group("Battle v2")
## Initiative timeline (ROADMAP 4b.4.3): a unit acts every timeline_scale / INI time units.
@export var timeline_scale: float = 0.0
## Deployment (4b.2, M10-T3): stacks and champions the player may deploy per arena (the commander is extra).
@export var deploy_slots_overworld: int = 0
@export var deploy_slots_dungeon: int = 0
@export var deploy_columns: int = 0 ## The deployment zone is this many columns on the left of the grid.
@export var max_dungeon_unit_size: int = 0 ## Units with a bigger footprint do not fit in a dungeon battle.
## Safety cap (4b.4.4, M10-T4): a champion card cycle ends after this many timeline units even if a stack has not acted.
@export var cycle_cap_time: float = 0.0
## The most a unit ability can do is what its matching card does at this SP (4b.4.7, M10-T5).
@export var ability_sp_cap: int = 0
## Trait split: each of the two stacks gets this share of the creatures (0.66 = 10 become 7 and 7).
@export var split_share: float = 0.0
@export var split_min_count: int = 0 ## A stack with fewer creatures than this does not split.
@export var battle_gold_fraction: float = 0.0 ## Gold for a victory = this * the gold cost of the beaten creatures.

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

@export_group("Overworld free movement")
## M13-T1 (ROADMAP 4b.4.10). Stamina per unit of distance walked on each passable terrain (road 0.5,
## grass 1, forest 2, swamp 3). Terrain not listed here is impassable for free movement.
@export var move_costs: Dictionary[StringName, float] = {}
@export var nav_cells_per_unit: int = 0 ## Path search cells per world unit (one old tile).
@export var object_radius: float = 0.0 ## Map objects are circles of this radius that paths go around.
@export var enemy_zone_radius: float = 0.0 ## A path that comes this close to an enemy group stops there.
@export var stamina_base: int = 0 ## Daily stamina before the horse and the army's speed.
@export var stamina_horse: int = 0 ## Daily stamina the commander's horse adds.
@export var stamina_per_mov: int = 0 ## Daily stamina per point of the slowest stack's MOV above the pivot.
@export var stamina_mov_pivot: int = 0 ## Slowest MOV that neither adds nor removes stamina.
@export var stamina_mov_clamp: int = 0 ## The MOV difference counts at most this much either way.

@export_group("New game")
## Hero ids of a new game's party, in party order (unit ids 1..n follow this order).
@export var starter_party: Array[StringName] = []
## Card ids of a new game's collection, all equipped (one entry per copy; starter_card_count entries).
@export var starter_cards: Array[StringName] = []

@export_group("Army (phase 2)")
@export var army_max_stacks: int = 0 ## Creature stacks in the army; champions do not count (4b.2).
@export var battle_grid_overworld := Vector2i.ZERO ## v2 battle grid size for arena overworld (4b.2, M10-T1).
@export var battle_grid_dungeon := Vector2i.ZERO ## v2 battle grid size for arena dungeon (4b.2, M10-T1).
## Creature type id -> count of a new game's army (4b.5). Ids must be creature files in data/units.
@export var starter_army: Dictionary[StringName, int] = {}
## Champion type ids a new game starts with (4b.4.13: all 6). Ids must be champion files in data/units.
@export var starter_champions: Array[StringName] = []
@export var champion_card_slots: int = 0 ## Cards one champion can hold (4b.4.13, M10-T9).
@export var starter_commander: StringName = &"" ## Unit type id of the player's hero (a commander file in data/units).
@export var commander_start_spell_power: int = 0 ## SP of a level-1 commander (4b.4.5).
@export var commander_start_knowledge: int = 0 ## KN of a level-1 commander (4b.4.5).
@export var commander_hp_per_level: int = 0 ## Max HP gained per level above 1.
@export var commander_cards_per_turn: int = 0 ## Cards the commander may play in one of its turns (4b.4.4).
@export var commander_start_hand_size: int = 0 ## Cards a level-1 commander draws each turn (4b.4.4).
@export var hand_size_level_step: int = 0 ## One more card in hand every this many levels (2 = levels 2, 4, 6, ...).
@export var energy_base: int = 0 ## Max energy = this + floor(KN / energy_per_knowledge) (4b.4.4).
@export var energy_per_knowledge: int = 0 ## Points of KN for one more energy.
@export var stack_atk_weight: float = 0.0 ## mod = 1 + this * (ATK - target DEF), before the clamp (4b.4.2).
@export var stack_mod_min: float = 0.0 ## Lowest ATK/DEF damage multiplier for stacks.
@export var stack_mod_max: float = 0.0 ## Highest ATK/DEF damage multiplier for stacks.
@export var long_range_multiplier: float = 0.0 ## Damage multiplier for a shot beyond the shooter's RNG.
@export var shooter_adjacent_multiplier: float = 0.0 ## Damage multiplier for a shot while an enemy is next to the shooter.

@export_group("Power rating (phase 2)")
## Weights of the 4b.4.8 power formulas (PowerRating, M9-T4).
@export var power_scale: float = 0.0 ## creature_power = round(power_scale * sqrt(offense * defense) * ...).
@export var power_atk_weight: float = 0.0 ## offense *= 1 + this * ATK.
@export var power_def_weight: float = 0.0 ## defense = HP * (1 + this * DEF).
@export var power_ini_divisor: float = 0.0 ## offense *= INI / this.
@export var power_ranged_factor: float = 0.0 ## offense *= this for a ranged unit (RNG above 1).
## offense *= the factor of every trait the unit has. Traits not listed count 1.0.
@export var power_trait_factors: Dictionary[StringName, float] = {}
@export var power_ability_weight: float = 0.0 ## creature_power *= 1 + this * number of abilities.
@export var power_champion_slot_weight: float = 0.0 ## champion_power *= 1 + this * slotted cards.
@export var hero_bonus_sp_kn_weight: float = 0.0 ## hero_bonus += this * (SP + KN).
@export var hero_bonus_level_weight: float = 0.0 ## hero_bonus += this * level.
@export var hero_bonus_tier_weight: float = 0.0 ## hero_bonus += this * (average card tier - 1).
## Threat labels from enemy_power / player_power: below weak -> Weak, below even -> Even-ish,
## below strong -> Strong, else Deadly.
@export var threat_weak_below: float = 0.0
@export var threat_even_below: float = 0.0
@export var threat_strong_below: float = 0.0

@export_group("Auto combat (phase 2)")
## AutoCombat (ROADMAP 4b.4.9, M10-T7). r = player power / enemy power.
@export var auto_win_exponent: float = 0.0 ## Win chance = r^this / (r^this + 1).
## The winner loses clamp(scale * (loser power / winner power)^exponent, min, max) of its total HP.
@export var auto_loss_scale: float = 0.0
@export var auto_loss_exponent: float = 0.0
@export var auto_loss_min: float = 0.0
@export var auto_loss_max: float = 0.0 ## Below 1, so the winner always has somebody left.

@export_group("Levels (phase 2)")
## Commander XP and level-up offers (ROADMAP 4b.4.11, HeroProgression, M12-T1). HP per level is commander_hp_per_level.
@export var xp_power_divisor: float = 0.0 ## XP for a victory = power of the enemy creatures killed / this.
@export var xp_level_base: int = 0 ## XP from level L to L + 1 = this * L * (L + 1) / 2.
@export var spell_power_per_odd_level: int = 0 ## SP gained on reaching level 3, 5, 7, ...
@export var knowledge_per_even_level: int = 0 ## KN gained on reaching level 2, 4, 6, ...
@export var offer_card_count: int = 0 ## Different cards in one level-up offer.
@export var offer_tier_step: int = 0 ## Offers hold cards of tier 1 + floor(level / this) or lower.
## Rarity -> weight in an offer (common 60, uncommon 30, rare 10). Every one of Ids.RARITIES needs one.
@export var offer_rarity_weights: Dictionary[StringName, int] = {}

@export_group("Recruiting (phase 2)")
## Days between two growths of the creatures for sale at the base (4b.4.12, M12-T3): 7 = day 8, 15, ...
@export var growth_interval_days: int = 0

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


## v2 battle grid size for an arena (one of Ids.ARENAS). The v1 battle keeps get_combat_grid_size().
func get_battle_grid_size(arena: StringName) -> Vector2i:
	match arena:
		Ids.ARENA_OVERWORLD:
			return battle_grid_overworld
		Ids.ARENA_DUNGEON:
			return battle_grid_dungeon
	push_error("RulesConfig.get_battle_grid_size: unknown arena '%s'" % arena)
	return Vector2i.ZERO


## Stacks and champions the player may deploy in an arena (one of Ids.ARENAS).
func get_deploy_slots(arena: StringName) -> int:
	match arena:
		Ids.ARENA_OVERWORLD:
			return deploy_slots_overworld
		Ids.ARENA_DUNGEON:
			return deploy_slots_dungeon
	push_error("RulesConfig.get_deploy_slots: unknown arena '%s'" % arena)
	return 0


## True when the party can walk onto this terrain.
func is_passable(terrain: StringName) -> bool:
	return terrain_costs.has(terrain)


## Returns a list of problems with these numbers. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	for field in ["hit_chance_melee", "hit_chance_ranged", "crit_chance", "starvation_hp_fraction"]:
		_check_probability(problems, field)
	for field in ["crit_multiplier", "variance_min", "variance_max", "ranged_adjacent_multiplier",
			"defense_stat_divisor", "defend_multiplier", "timeline_scale", "cycle_cap_time", "stack_atk_weight", "stack_mod_min",
			"stack_mod_max", "long_range_multiplier", "shooter_adjacent_multiplier"]:
		if float(get(field)) <= 0.0:
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	if variance_min > variance_max:
		problems.append("variance_min (%s) is above variance_max (%s)" % [variance_min, variance_max])
	for field in ["min_damage", "initiative_die", "max_party_size", "hand_size", "stamina_per_day",
			"save_slot_count", "army_max_stacks", "deploy_slots_overworld", "deploy_slots_dungeon", "deploy_columns",
			"max_dungeon_unit_size", "energy_per_knowledge", "ability_sp_cap", "champion_card_slots",
			"commander_cards_per_turn", "commander_start_hand_size", "hand_size_level_step", "split_min_count"]:
		if int(get(field)) < 1:
			problems.append("%s must be at least 1 (got %s)" % [field, get(field)])
	for field in ["energy_per_round", "starter_card_count", "loot_cards_min", "food_per_hero_per_day",
			"flee_stamina_cost", "commander_start_spell_power", "commander_start_knowledge", "commander_hp_per_level",
			"energy_base"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	if stack_mod_min > stack_mod_max:
		problems.append("stack_mod_min (%s) is above stack_mod_max (%s)" % [stack_mod_min, stack_mod_max])
	if loot_cards_min > loot_cards_max:
		problems.append("loot_cards_min (%d) is above loot_cards_max (%d)" % [loot_cards_min, loot_cards_max])
	for field in ["combat_grid_overworld", "combat_grid_dungeon", "battle_grid_overworld", "battle_grid_dungeon"]:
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
	for field in ["battle_grid_overworld", "battle_grid_dungeon"]:
		if deploy_columns >= (get(field) as Vector2i).x:
			problems.append("deploy_columns (%d) must leave room for the enemy on %s (%s)"
				% [deploy_columns, field, get(field)])
	if split_share <= 0.0 or split_share > 1.0:
		problems.append("split_share must be above 0 and at most 1 (got %s)" % split_share)
	if battle_gold_fraction < 0.0:
		problems.append("battle_gold_fraction must not be negative (got %s)" % battle_gold_fraction)
	if starter_commander.is_empty():
		problems.append("starter_commander is empty")
	if starter_champions.is_empty():
		problems.append("starter_champions is empty")
	var seen_champions: Dictionary[StringName, bool] = {}
	for champion_id: StringName in starter_champions:
		if seen_champions.has(champion_id):
			problems.append("starter_champions: '%s' is listed more than once" % champion_id)
		seen_champions[champion_id] = true
	for field in ["nav_cells_per_unit", "stamina_base"]:
		if int(get(field)) < 1:
			problems.append("%s must be at least 1 (got %s)" % [field, get(field)])
	for field in ["stamina_horse", "stamina_per_mov", "stamina_mov_pivot", "stamina_mov_clamp"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	for field in ["object_radius", "enemy_zone_radius"]:
		if float(get(field)) <= 0.0:
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	if move_costs.is_empty():
		problems.append("move_costs is empty")
	for terrain: StringName in move_costs:
		if not Ids.TERRAINS.has(terrain):
			problems.append("move_costs: unknown terrain '%s'" % terrain)
		elif move_costs[terrain] <= 0.0:
			problems.append("move_costs: %s must cost above 0 (got %s)" % [terrain, move_costs[terrain]])
	for field in ["power_scale", "power_def_weight", "power_ini_divisor", "power_ranged_factor",
			"threat_weak_below"]:
		if float(get(field)) <= 0.0:
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	for field in ["power_atk_weight", "power_ability_weight", "power_champion_slot_weight",
			"hero_bonus_sp_kn_weight", "hero_bonus_level_weight", "hero_bonus_tier_weight"]:
		if float(get(field)) < 0.0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	if not (threat_weak_below < threat_even_below and threat_even_below < threat_strong_below):
		problems.append("threat thresholds must rise: weak (%s) < even (%s) < strong (%s)"
			% [threat_weak_below, threat_even_below, threat_strong_below])
	for trait_id: StringName in power_trait_factors:
		if not Ids.TRAITS.has(trait_id):
			problems.append("power_trait_factors: unknown trait '%s'" % trait_id)
		elif power_trait_factors[trait_id] <= 0.0:
			problems.append("power_trait_factors: %s must be above 0 (got %s)" % [trait_id, power_trait_factors[trait_id]])
	for field in ["auto_win_exponent", "auto_loss_scale", "auto_loss_exponent"]:
		if float(get(field)) <= 0.0:
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	if auto_loss_min < 0.0 or auto_loss_min > auto_loss_max or auto_loss_max <= 0.0 or auto_loss_max >= 1.0:
		problems.append("auto losses need 0 <= auto_loss_min <= auto_loss_max, and auto_loss_max between 0 and 1 (got %s, %s)"
			% [auto_loss_min, auto_loss_max])
	if xp_power_divisor <= 0.0:
		problems.append("xp_power_divisor must be above 0 (got %s)" % xp_power_divisor)
	for field in ["xp_level_base", "offer_card_count", "offer_tier_step"]:
		if int(get(field)) < 1:
			problems.append("%s must be at least 1 (got %s)" % [field, get(field)])
	for field in ["spell_power_per_odd_level", "knowledge_per_even_level"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	for rarity: StringName in Ids.RARITIES:
		if offer_rarity_weights.get(rarity, 0) < 1:
			problems.append("offer_rarity_weights: %s needs a weight of at least 1" % rarity)
	for rarity: StringName in offer_rarity_weights:
		if not Ids.RARITIES.has(rarity):
			problems.append("offer_rarity_weights: unknown rarity '%s'" % rarity)
	if growth_interval_days < 1:
		problems.append("growth_interval_days must be at least 1 (got %d)" % growth_interval_days)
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
