class_name RulesConfig
extends Resource
## Every rule number from ROADMAP section 2, loaded from data/rules/default_rules.tres.
## Core logic reads numbers from here instead of writing them in code (CLAUDE.md: numbers live in data).
## Defaults are 0 on purpose: a value missing from the data file fails validate().

@export_group("Combat")
@export var min_damage: int = 0 ## A hit never deals less than this.
@export var defend_resist: int = 0 ## Physical resistance while defending.

@export_group("Battle")
## Initiative timeline (ROADMAP 4b.4.3): a unit acts every timeline_scale / INI time units.
@export var timeline_scale: float = 0.0
## Actions of a unit's turn by unit kind (4b.4.3). Moving, shooting, an ability and a card cost one; melee is free.
@export var actions_per_turn: Dictionary[StringName, int] = {}
@export var ranged_actions_per_turn: int = 0 ## The most a unit with a ranged attack gets, whatever its kind.
## Deployment (4b.2): creature stacks the player may deploy per arena, before passives (CommanderState.get_stack_places).
@export var deploy_slots_overworld: int = 0
@export var deploy_slots_dungeon: int = 0
## Hero places (4d.6): champions the player may deploy, on top of the stacks and the commander.
@export var hero_places_start: int = 0
@export var hero_place_levels: Array[int] = [] ## Levels of the commander that each bring one more hero place.
@export var hero_places_max: int = 0 ## Never more than this, whatever the levels and passives add.
@export var hero_places_dungeon_max: int = 0 ## The most in a dungeon.
@export var deploy_columns: int = 0 ## The deployment zone is this many columns on the left of the grid.
@export var max_dungeon_unit_size: int = 0 ## Units with a bigger footprint do not fit in a dungeon battle.
## The most a unit ability can do is what its matching card does at this SP (4b.4.7, M10-T5).
@export var ability_sp_cap: int = 0
## Trait split: each of the two stacks gets this share of the creatures (0.66 = 10 become 7 and 7).
@export var split_share: float = 0.0
@export var split_min_count: int = 0 ## A stack with fewer creatures than this does not split.
## What each friendly faction sends to the battle for the city (4d.3, FactionAllies): Ids.FACTIONS -> {"name": what players
## call it, "unit": creature type id, "count": creatures}.
@export var faction_allies: Dictionary[StringName, Dictionary] = {}
@export var battle_gold_fraction: float = 0.0 ## Gold offered for a victory = this * the gold cost of the beaten creatures.

@export_group("Cards")
@export var starter_card_count: int = 0 ## Cards in a new game's collection.

@export_group("Rewards")
## The find of a won fight (4d.5, EncounterRewards), by its reward tier (1 to 3). Tier -> {Ids.REWARDS: weight}. Cards are
## then rolled by offer_rarity_weights.
@export var reward_kind_weights: Dictionary[int, Dictionary] = {}
## Reward tier -> {tier of the equipment: weight}.
@export var reward_gear_tier_weights: Dictionary[int, Dictionary] = {}
@export var reward_xp_share: float = 0.0 ## Extra XP as a find = this * the XP of the fight.
@export var reward_dungeon_tier: int = 0 ## The reward tier of a fight in a dungeon...
@export var reward_boss_tier: int = 0 ## ...and that of the equipment from enemy commanders and chests.

@export_group("Overworld")

@export_group("Overworld movement")
## M13-T1 (ROADMAP 4b.4.10). Stamina per unit of distance walked on each passable terrain (road 0.5,
## grass 1, forest 2, swamp 3). Terrain not listed here is impassable.
@export var move_costs: Dictionary[StringName, float] = {}
@export var object_radius: float = 0.0 ## A click this close to a map object means the object.
@export var enemy_zone_radius: float = 0.0 ## A path that comes this close to an enemy group stops there.
@export var stamina_base: int = 0 ## Daily stamina of a commander with the normal Speed.
@export var stamina_normal_speed: int = 0 ## Speed of the commander that neither adds nor removes stamina.
@export var stamina_per_speed: int = 0 ## Daily stamina per point of the commander's Speed above the normal one.

@export_group("Enemy groups on the move")
## 4j.2. The slowest Speed of a group counts from march_mov_pivot and at most march_mov_clamp either way.
@export var march_points_base: float = 0.0 ## Movement points a group has per day; terrain costs them as move_costs says.
@export var march_points_per_mov: float = 0.0 ## Points per point of the group's slowest Speed above the pivot.
@export var march_mov_pivot: int = 0 ## Slowest Speed that neither adds nor removes points.
@export var march_mov_clamp: int = 0 ## The difference counts at most this much either way.
@export var march_lose_distance: float = 0.0 ## A chasing group gives up when the party is this far away.
@export var march_home_distance: float = 0.0 ## And when it is this far from its home.

@export_group("Stealth and first strikes")
## 4j.1. Dictionaries by arena (Ids.ARENAS): the map counts per unit the party walks, a dungeon per second.
@export var stealth_hero_weight: int = 0 ## The commander and each champion count as this many creatures in the army's average.
@export var stealth_army_size: Dictionary[StringName, float] = {} ## Army stealth = average * this / (this + creatures and heroes).
@export var notice_range: Dictionary[StringName, float] = {} ## A group notices the party this far away: map units, meters.
@export var notice_fill: Dictionary[StringName, float] = {} ## What the notice meter (0 to 1) gains, before closeness and stealth.
@export var notice_fall: Dictionary[StringName, float] = {} ## What it loses while the party is out of range or not seen.
@export var notice_closeness_near: float = 0.0 ## Factor on the fill right next to the group.
@export var notice_closeness_far: float = 0.0 ## Factor on the fill at the edge of the range.
@export var notice_chase_at: float = 0.0 ## Meter at which a group starts to chase.
@export var notice_fleeing_factor: float = 1.0 ## Factor on the fill of a chasing group on the map while the party walks away from it.
@export var sneak_notice_factor: Dictionary[StringName, float] = {} ## Factor on the fill while sneaking.
@export var sneak_stamina_factor: float = 0.0 ## Factor on the stamina walking costs while sneaking on the map.
@export var sneak_speed_factor: float = 0.0 ## Factor on the walking speed while sneaking in a dungeon.
@export var strike_power_share: Dictionary[StringName, float] = {} ## Strength of one strike = this * the army's power.
@export var strike_guard_share: float = 0.0 ## Strikes leave guards, bosses and the castle at least this share of their power.
@export var strike_notice_fill: float = 0.0 ## What each hit in a dungeon adds to the meter.
@export var strike_reach: float = 0.0 ## Meters the sword reaches in a dungeon.
@export var strike_interval: float = 0.0 ## Seconds between two hits in a dungeon.
@export var strike_angle: float = 0.0 ## Degrees in front of the player that the sword sweeps.
@export var strike_stagger: float = 0.0 ## Seconds a hit keeps a group on the spot. Longer than strike_interval, so that it does not run into the player who goes on hitting it.
@export var watch_view_angle: float = 0.0 ## Degrees in front of a dungeon group in which it sees the player.
@export var watch_walk_speed: float = 0.0 ## Meters per second on its round and on the way back.
@export var watch_chase_speed: float = 0.0
@export var watch_turn_speed: float = 0.0 ## Degrees per second.
@export var watch_look_seconds: float = 0.0 ## How long a group without a round looks the same way.
@export var watch_lose_seconds: float = 0.0 ## A chasing group gives up when it has not seen the player for this long.

@export_group("New game")
## Card ids of a new game's collection, all equipped (one entry per copy; starter_card_count entries).
@export var starter_cards: Array[StringName] = []

@export_group("Army (phase 2)")
@export var army_max_stacks: int = 0 ## Creature stacks in the army; champions do not count (4b.2).
@export var battle_grid_overworld := Vector2i.ZERO ## Battle grid size for arena overworld (4b.2, M10-T1).
@export var battle_grid_dungeon := Vector2i.ZERO ## Battle grid size for arena dungeon (4b.2, M10-T1).
## Creature type id -> count of a new game's army (4b.5). Ids must be creature files in data/units.
@export var starter_army: Dictionary[StringName, int] = {}
## Champion type ids a new game starts with (4b.4.13). Ids must be champion files in data/units.
@export var starter_champions: Array[StringName] = []
## Share of the XP of a victory for heroes in the army who did not fight, and of all XP so far for one who joins.
@export var hero_reserve_xp_share: float = 0.0
@export var starter_commander: StringName = &"" ## Unit type id of the player's hero (a commander file in data/units).
@export var commander_start_spell_power: int = 0 ## SP of a level-1 commander (4b.4.5).
@export var commander_start_knowledge: int = 0 ## KN of a level-1 commander (4b.4.5).
@export var commander_hp_per_level: int = 0 ## Max HP gained per level above 1.
@export var commander_cards_per_turn: int = 0 ## Cards the commander may play in one of its turns (4b.4.4).
@export var commander_start_hand_size: int = 0 ## Cards the commander draws each turn at level 1.
@export var commander_levels_per_card: int = 0 ## Levels the commander needs for 1 more card a turn.
@export var mana_per_battle: int = 0 ## Mana for a whole battle = this + floor(KN / mana_per_knowledge). No turn brings more.
@export var mana_per_knowledge: int = 0 ## Points of KN for 1 more mana in a battle.
@export var element_share: float = 0.0 ## Extra damage of an attack that carries an element, as a share of the hit (0.25 = +25%).
@export var cone_share: float = 0.0 ## Part of a mass attack that the other enemies in its cone take.
@export var cone_half_angle: float = 0.0 ## Degrees from the middle of the cone to its edge.
@export var cone_max_length: int = 0 ## Tiles the cone reaches at most, however far the unit shoots.
@export var concentrated_bonus: float = 0.0 ## Extra damage of a concentrated attack (0.25 = +25%).
@export var concentrated_resist_ignored: float = 0.0 ## Part of the target's resistance a concentrated attack ignores.
@export var shooter_adjacent_multiplier: float = 0.0 ## Damage multiplier for a shot while an enemy is next to the shooter.

@export_group("Power rating (phase 2)")
## Weights of the 4b.4.8 power formulas (PowerRating, M9-T4).
@export var power_scale: float = 0.0 ## creature_power = round(power_scale * sqrt(offense * defense) * ...).
@export var power_min_through: float = 0.0 ## defense = HP / the part of physical damage that gets through, never counted below this.
@export var power_ini_divisor: float = 0.0 ## offense *= INI / this.
@export var power_ranged_factor: float = 0.0 ## offense *= this for a ranged unit (RNG above 1).
## offense *= the factor of every trait the unit has. Traits not listed count 1.0.
@export var power_shape_factor: float = 0.0 ## Factor on the power of a stack that knows mass or concentrated attacks.
@export var power_trait_factors: Dictionary[StringName, float] = {}
@export var power_ability_weight: float = 0.0 ## creature_power *= 1 + this * number of abilities.
## Powers of units that fight together: (sum of power^this)^(1/this). 1 = plain sum; above 1, many small units count less.
@export var power_combine_exponent: float = 0.0
@export var hero_bonus_sp_kn_weight: float = 0.0 ## hero_bonus += this * (SP + KN).
@export var hero_bonus_skill_weight: float = 0.0 ## hero_bonus += this for every learned ability (4e).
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
@export var offer_card_count: int = 0 ## Different choices in one level-up offer: abilities and cards together.
@export var offer_started_skills: int = 0 ## How many of them come from trees the player has started; the rest from new trees.
@export var offer_class_skills: int = 0 ## Skills of the class tree of the commander in one offer, on top of offer_card_count.
@export var combo_tree_skills: int = 0 ## Skills in each of its two trees that a combo needs.
## Level of the commander from which a level-up may offer the skills that open tier 1, 2 and 3, and then the last ones of the trees.
@export var skill_row_levels: Array[int] = []
@export var card_strength_per_skill: int = 0 ## % that every skill of its tree adds to a card.
@export var max_hex_percent: int = 0 ## A card never lowers a stat by more % than this.
@export var offer_tier_step: int = 0 ## Offers hold cards of tier 1 + floor(level / this) or lower.
## Rarity -> weight in an offer (common 60, uncommon 30, rare 10). Every one of Ids.RARITIES needs one.
@export var offer_rarity_weights: Dictionary[StringName, int] = {}

@export_group("Recruiting (phase 2)")
## Days between two growths of the creatures for sale at the base (4b.4.12, M12-T3): 7 = day 8, 15, ...
@export var growth_interval_days: int = 0

@export_group("Town")
## Gold every End Day brings (4g) by level of the town (Settlement.get_town_level). The last days of the main objectives
## are what makes waiting dear.
@export var town_income: Array[int] = []
@export var recruit_price_share: float = 1.0 ## A recruit costs this share of its gold_cost.
## Gold for the next tier of a stack in the barracks (UnitTiers), for each creature, as a share of the price of a recruit.
## One entry per level of the barracks: the first is tier 2.
@export var unit_tier_price_shares: Array[float] = []
@export var unit_tier_stat_percent: int = 0 ## Percent more attack and hit points for every tier above 1.
@export var unit_tier_ini: int = 0 ## Initiative for every tier above 1.
@export var card_prices: Array[int] = [] ## Gold for an ability card in the town, by its tier.
@export var item_prices: Array[int] = [] ## Gold for equipment in the shop, by its tier.
@export var shop_size: int = 0 ## Items the shop has in stock, of tiers up to the level of the town.
@export var shop_days: int = 0 ## Days until the stock changes.

@export_group("Main objectives")
## What has to be done on the road, in this order, each until the end of its last day, or the game is lost:
## {"title": String, "guards": [names of the guards on the map, beating one of them is enough; none = take the castle],
## "last_day": int}.
@export var main_objectives: Array[Dictionary] = []
@export var deadline_warning_days: int = 0 ## From this many days left on, the game warns the player.

@export_group("Enemy AI")
@export var ai_battle_turns: int = 0 ## Turns that BattleAI counts for a trait that lasts the whole battle.

@export_group("Unit levels")
@export var unit_battles_per_level: float = 0.0 ## Won battles for one level of a creature stack.
@export var unit_max_level: int = 0
## Equipment the commander and each hero can wear at once. Any item fits any slot.
@export var equipment_slots: int = 0
## The levels at which a creature stack gets another place for equipment (GearData), rising.
@export var army_gear_levels: Array[int] = []
@export var trait_offer_size: int = 0 ## Traits to pick from at each level-up (UnitTraits).
## Rarity (Ids.TRAIT_RARITIES) -> weight in the offer for level 2, and for the level before the last. In between they move
## from one to the other. The last level offers the highest rarity only.
@export var trait_weights_first: Dictionary[StringName, float] = {}
@export var trait_weights_last: Dictionary[StringName, float] = {}
@export var trait_tower_factor: float = 0.0 ## How much more often a trait of an element comes up once its settlement is free.
## Look of a free settlement (landmark id) -> the element of its mage tower.
@export var settlement_elements: Dictionary[StringName, StringName] = {}

@export_group("Saves")
@export var save_slot_count: int = 0 ## Save slots shown in the save/load menu (M7-T2).


## Battle grid size for an arena (one of Ids.ARENAS).
func get_battle_grid_size(arena: StringName) -> Vector2i:
	match arena:
		Ids.ARENA_OVERWORLD:
			return battle_grid_overworld
		Ids.ARENA_DUNGEON:
			return battle_grid_dungeon
	push_error("RulesConfig.get_battle_grid_size: unknown arena '%s'" % arena)
	return Vector2i.ZERO


## Creature stacks the player may deploy in an arena (one of Ids.ARENAS), before passives.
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
	return move_costs.has(terrain)


## Returns a list of problems with these numbers. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	for field in ["timeline_scale", "element_share", "shooter_adjacent_multiplier", "cone_share", "cone_half_angle", "concentrated_bonus",
			"concentrated_resist_ignored", "unit_battles_per_level", "power_shape_factor"]:
		if float(get(field)) <= 0.0:
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	for field in ["min_damage", "save_slot_count", "army_max_stacks", "deploy_slots_overworld", "deploy_slots_dungeon", "deploy_columns",
			"hero_places_start", "hero_places_dungeon_max",
			"max_dungeon_unit_size", "mana_per_knowledge", "mana_per_battle", "ability_sp_cap",
			"ranged_actions_per_turn", "commander_cards_per_turn", "commander_start_hand_size", "commander_levels_per_card", "split_min_count", "cone_max_length",
			"unit_max_level", "shop_size", "shop_days", "trait_offer_size", "ai_battle_turns"]:
		if int(get(field)) < 1:
			problems.append("%s must be at least 1 (got %s)" % [field, get(field)])
	for field in ["starter_card_count",
			"commander_start_spell_power", "commander_start_knowledge", "commander_hp_per_level",
			"deadline_warning_days"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	for i in main_objectives.size():
		var objective := main_objectives[i]
		var day_before: Variant = main_objectives[i - 1].get("last_day") if i > 0 else 0
		if str(objective.get("title", "")).is_empty() or typeof(objective.get("guards")) != TYPE_ARRAY \
				or typeof(objective.get("last_day")) != TYPE_INT or typeof(day_before) != TYPE_INT or objective["last_day"] <= day_before:
			problems.append("main_objectives: each needs a title, guards and a last_day after the one before (got %s)" % objective)
	_check_reward_weights(problems, "reward_kind_weights", Ids.REWARDS)
	_check_reward_weights(problems, "reward_gear_tier_weights", range(1, GearData.MAX_TIER + 1))
	if equipment_slots < 1:
		problems.append("equipment_slots must be at least 1 (got %d)" % equipment_slots)
	for i in army_gear_levels.size():
		if army_gear_levels[i] <= (army_gear_levels[i - 1] if i > 0 else 0) or army_gear_levels[i] > unit_max_level:
			problems.append("army_gear_levels must rise from 1 to unit_max_level at most (got %s)" % [army_gear_levels])
			break
	if reward_xp_share <= 0.0:
		problems.append("reward_xp_share must be above 0 (got %s)" % reward_xp_share)
	for field in ["reward_dungeon_tier", "reward_boss_tier"]:
		if int(get(field)) < 1 or int(get(field)) > EncounterRewards.MAX_TIER:
			problems.append("%s must be 1 to %d (got %s)" % [field, EncounterRewards.MAX_TIER, get(field)])
	if hero_places_max < maxi(hero_places_start, hero_places_dungeon_max):
		problems.append("hero_places_max (%d) is below hero_places_start (%d) or hero_places_dungeon_max (%d)"
			% [hero_places_max, hero_places_start, hero_places_dungeon_max])
	if hero_place_levels.any(func(level: int) -> bool: return level < 2):
		problems.append("hero_place_levels must be levels from 2 on (got %s)" % [hero_place_levels])
	for field in ["battle_grid_overworld", "battle_grid_dungeon"]:
		var size: Vector2i = get(field)
		if size.x < 1 or size.y < 1:
			problems.append("%s must be at least 1x1 (got %s)" % [field, size])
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
	for kind: StringName in Ids.UNIT_KINDS:
		if actions_per_turn.get(kind, 0) < 1:
			problems.append("actions_per_turn: %s needs at least 1" % kind)
	if split_share <= 0.0 or split_share > 1.0:
		problems.append("split_share must be above 0 and at most 1 (got %s)" % split_share)
	for faction in Ids.FACTIONS:
		var sent: Dictionary = faction_allies.get(faction, {})
		if str(sent.get("name", "")).is_empty() or str(sent.get("unit", "")).is_empty() \
				or typeof(sent.get("count")) != TYPE_INT or sent["count"] < 1:
			problems.append("faction_allies: '%s' needs a name, a unit and a count of at least 1 (got %s)" % [faction, sent])
	for faction: StringName in faction_allies:
		if not Ids.FACTIONS.has(faction):
			problems.append("faction_allies: unknown faction '%s'" % faction)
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
	for field in ["stamina_base", "stamina_normal_speed", "march_mov_pivot"]:
		if int(get(field)) < 1:
			problems.append("%s must be at least 1 (got %s)" % [field, get(field)])
	for field in ["stamina_per_speed", "march_mov_clamp"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	for field in ["object_radius", "enemy_zone_radius", "march_lose_distance", "march_home_distance"]:
		if float(get(field)) <= 0.0:
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	for field in ["stealth_army_size", "notice_range", "notice_fill", "notice_fall", "sneak_notice_factor", "strike_power_share"]:
		var by_arena: Dictionary[StringName, float] = get(field)
		for arena in Ids.ARENAS:
			if by_arena.get(arena, 0.0) <= 0.0:
				problems.append("%s: %s must be above 0" % [field, arena])
	if stealth_hero_weight < 1:
		problems.append("stealth_hero_weight must be at least 1 (got %d)" % stealth_hero_weight)
	for field in ["notice_closeness_near", "notice_closeness_far", "sneak_stamina_factor", "sneak_speed_factor",
			"strike_notice_fill", "strike_reach", "strike_interval", "strike_angle", "strike_stagger", "watch_view_angle",
			"watch_walk_speed", "watch_chase_speed", "watch_turn_speed", "watch_look_seconds", "watch_lose_seconds"]:
		if float(get(field)) <= 0.0:
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	if notice_chase_at <= 0.0 or notice_chase_at > 1.0:
		problems.append("notice_chase_at must be above 0 and at most 1 (got %s)" % notice_chase_at)
	_check_probability(problems, "notice_fleeing_factor")
	_check_probability(problems, "strike_guard_share")
	if march_points_per_mov < 0.0 or march_points_base <= march_points_per_mov * march_mov_clamp:
		problems.append("march_points_base must leave the slowest group some points (got %s and %s per Speed)" % [
			march_points_base, march_points_per_mov])
	if move_costs.is_empty():
		problems.append("move_costs is empty")
	for terrain: StringName in move_costs:
		if not Ids.TERRAINS.has(terrain):
			problems.append("move_costs: unknown terrain '%s'" % terrain)
		elif move_costs[terrain] <= 0.0:
			problems.append("move_costs: %s must cost above 0 (got %s)" % [terrain, move_costs[terrain]])
	for field in ["power_scale", "power_min_through", "power_ini_divisor", "power_ranged_factor",
			"threat_weak_below"]:
		if float(get(field)) <= 0.0:
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	for field in ["power_ability_weight",
			"hero_bonus_sp_kn_weight", "hero_bonus_tier_weight",
			"hero_bonus_skill_weight"]:
		if float(get(field)) < 0.0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	if not (threat_weak_below < threat_even_below and threat_even_below < threat_strong_below):
		problems.append("threat thresholds must rise: weak (%s) < even (%s) < strong (%s)"
			% [threat_weak_below, threat_even_below, threat_strong_below])
	if power_combine_exponent < 1.0:
		problems.append("power_combine_exponent must be at least 1 (got %s)" % power_combine_exponent)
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
	for field in ["xp_level_base", "offer_card_count", "offer_tier_step", "combo_tree_skills", "max_hex_percent"]:
		if int(get(field)) < 1:
			problems.append("%s must be at least 1 (got %s)" % [field, get(field)])
	if skill_row_levels.size() != CardData.MAX_TIER + 1:
		problems.append("skill_row_levels needs %d levels (got %s)" % [CardData.MAX_TIER + 1, skill_row_levels])
	for field in ["spell_power_per_odd_level", "knowledge_per_even_level", "offer_started_skills", "offer_class_skills", "card_strength_per_skill"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	for rarity: StringName in Ids.RARITIES:
		if offer_rarity_weights.get(rarity, 0) < 1:
			problems.append("offer_rarity_weights: %s needs a weight of at least 1" % rarity)
	for rarity: StringName in offer_rarity_weights:
		if not Ids.RARITIES.has(rarity):
			problems.append("offer_rarity_weights: unknown rarity '%s'" % rarity)
	if town_income.is_empty():
		problems.append("town_income needs one entry per level of the town")
	if recruit_price_share <= 0.0:
		problems.append("recruit_price_share must be above 0 (got %s)" % recruit_price_share)
	if unit_tier_price_shares.size() > UnitTiers.NUMERALS.size() - 2 \
			or unit_tier_price_shares.any(func(share: float) -> bool: return share <= 0.0):
		problems.append("unit_tier_price_shares needs at most %d shares above 0 (got %s)" % [
			UnitTiers.NUMERALS.size() - 2, unit_tier_price_shares])
	for field in ["unit_tier_stat_percent", "unit_tier_ini"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %d)" % [field, get(field)])
	for field in ["town_income", "card_prices", "item_prices"]:
		if (get(field) as Array[int]).any(func(value: int) -> bool: return value < 1):
			problems.append("%s must be above 0 (got %s)" % [field, get(field)])
	if card_prices.size() != CardData.MAX_TIER or item_prices.size() != GearData.MAX_TIER:
		problems.append("card_prices and item_prices need one price per tier (got %d and %d)" % [card_prices.size(), item_prices.size()])
	for weights: Dictionary[StringName, float] in [trait_weights_first, trait_weights_last]:
		if weights.size() != Ids.TRAIT_RARITIES.size() or not weights.has_all(Ids.TRAIT_RARITIES) or weights.values().min() < 0.0:
			problems.append("trait_weights_first and trait_weights_last need a weight of 0 or more for each of %s" % [Ids.TRAIT_RARITIES])
	if trait_tower_factor < 1.0:
		problems.append("trait_tower_factor must be at least 1 (got %s)" % trait_tower_factor)
	for look: StringName in settlement_elements:
		if not Ids.ELEMENTS.has(settlement_elements[look]):
			problems.append("settlement_elements: unknown element '%s'" % settlement_elements[look])
	if growth_interval_days < 1:
		problems.append("growth_interval_days must be at least 1 (got %d)" % growth_interval_days)
	if hero_reserve_xp_share <= 0.0 or hero_reserve_xp_share > 1.0:
		problems.append("hero_reserve_xp_share must be above 0 and at most 1 (got %s)" % hero_reserve_xp_share)
	return problems


## Every reward tier needs weights of 0 or more for some of `keys`, at least one of them above 0.
func _check_reward_weights(problems: PackedStringArray, field: String, keys: Array) -> void:
	var by_tier: Dictionary[int, Dictionary] = get(field)
	for tier in range(1, EncounterRewards.MAX_TIER + 1):
		var total := 0
		var weights: Dictionary = by_tier.get(tier, {})
		for key: Variant in weights:
			if not keys.has(key) or typeof(weights[key]) != TYPE_INT or weights[key] < 0:
				problems.append("%s: tier %d has a bad entry '%s': %s" % [field, tier, key, weights[key]])
			else:
				total += weights[key]
		if total < 1:
			problems.append("%s: tier %d needs a weight above 0" % [field, tier])


func _check_probability(problems: PackedStringArray, field: String) -> void:
	var value := float(get(field))
	if value < 0.0 or value > 1.0:
		problems.append("%s must be between 0 and 1 (got %s)" % [field, value])
