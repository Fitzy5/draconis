class_name UnitTypeData
extends Resource
## Definition of one unit type for phase 2 (ROADMAP 4b.4.1): a stack creature, a champion (4b.4.13)
## the commander's own stat block (4b.4.5) or an enemy commander (4k). One file per type in `data/units/<id>.tres` (M9-T5).
## Read-only at runtime; everything that changes lives in StackState or CommanderState.
## Numbers are per creature: a stack of 20 has 20 times the damage, never 20 times the ATK.

const IMMUNE := 100 ## Resistance from which a damage type does nothing.

const MAX_TIER := 5
const MAX_COMMANDER_SPELLS := 3 ## Spells an enemy commander knows at most (its `abilities`).
const MAX_COMMANDER_PASSIVES := 3 ## Passives an enemy commander has at most, `special` included.

@export var id: StringName ## Unique across data/units, e.g. &"swordsman". Saves refer to it.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var kind: StringName = Ids.UNIT_KIND_CREATURE ## One of Ids.UNIT_KINDS.

@export_group("Stats")
@export var hp: int = 0 ## HP of one creature (at least 1).
@export var atk: float = 0.0 ## Damage of one creature's attack (above 0). One decimal at most: raise_atk() rounds to it.
@export var ini: int = 0 ## Initiative: interval on the timeline = timeline_scale / INI (at least 1).
@export var mov: int = 0 ## Tiles per turn.
@export var stealth: int = 0 ## 0 to 100: how well it hides outside battle (Army.get_stealth, 4j.1).
@export var attack_range: int = 1 ## Range: how many tiles away it can attack. 1 = melee, above 1 = ranged.
@export var shots: int = 0 ## Ranged attacks per battle (0 for melee units).
@export var size: int = 1 ## Footprint: 1 (one tile), 2 (three tiles) or 3 (seven tiles). See Grid.footprint_tiles.
@export var damage_type: StringName = Ids.DAMAGE_SLASH ## The physical type of its attack, one of Ids.PHYSICAL_TYPES.
@export var element: StringName = &"" ## Extra damage of its attack by nature (RulesConfig.element_share): one of Ids.ELEMENTS, or empty.
@export var mag: int = 0 ## Champions: the power of their abilities. Enemy commanders: the power of their spells. Commander: Ability Power it starts with on top of the rules' number.

## PNG shown in the UI. Empty or missing = the generic one (Portraits).
@export_file("*.png") var portrait: String = ""

@export_group("Traits and abilities")
@export var traits: Array[StringName] = [] ## Each one of Ids.TRAITS.
@export var special: TraitData = null ## The special trait of this unit (4h). Every unit in data/units has one.
@export var passives: Array[TraitData] = [] ## What enemy commanders, and a few creatures, have besides `special`.
## Resistance to each damage type, in percent: 20 takes off a fifth, 100 = immune, below 0 = weak. Types not listed are 0.
@export var resistances: Dictionary[StringName, int] = {}
@export var abilities: Array[AbilityData] = [] ## Lesser spells (4b.4.7).
var shape: StringName = &"" ## The attack shape a hero has learned (HeroClassData.raise). Never in a file.
@export var ai_profile: StringName = &"" ## One of Ids.AI_PROFILES or empty. A label only: BattleAI goes by the shots left.

@export_group("Hero classes")
## Champions: their one class, whose ranks they climb with XP (HeroRanks). Commander: its one class, whose skill tree
## (SkillData.hero_class) its level-ups offer; it has no ranks. Minibosses: two or more, at `class_ranks`.
@export var hero_classes: Array[HeroClassData] = []
@export var class_ranks: Array[int] = [] ## The rank in each class. In a file only for enemy commanders: Content raises them when it loads.

@export_group("Recruiting")
@export var tier: int = 1 ## 1 to MAX_TIER: how strong this kind of creature is. Orders the recruits. What the barracks makes of a stack is StackState.barracks_tier.
@export var power_factor: float = 1.0 ## What PowerRating.creature_power is multiplied by: what the unit proved to be worth in simulated battles (tools/measure_power.gd) beyond its stats.
@export var gold_cost: int = 0 ## What one creature is worth in gold: beating it pays a share of it (battle_gold_fraction), recruiting it costs a share of it (recruit_price_share).
@export var barracks_level: int = 1 ## Level of the barracks that sells it, for creatures with weekly_growth.
@export var weekly_growth: int = 0 ## Creatures added to the base's availability every 7 days.


## Percent of a damage type that does nothing to the unit, below 0 for a weakness.
func get_resistance(damage_type_id: StringName) -> int:
	return resistances.get(damage_type_id, 0)


## Adds points to the resistance to every physical type. Only for a copy: a definition is read-only.
func add_physical_resistance(points: int) -> void:
	resistances = resistances.duplicate()
	for damage_type_id in Ids.PHYSICAL_TYPES:
		resistances[damage_type_id] = get_resistance(damage_type_id) + points


## Raises the attack of one creature by a percentage, to one decimal: what the player reads is what counts. Only for a
## copy: a definition is read-only.
func raise_atk(percent: float) -> void:
	atk = snappedf(atk * (1.0 + percent / 100.0), 0.1)


## Every special trait of this unit: `special`, then `passives`.
func get_specials() -> Array[TraitData]:
	var specials: Array[TraitData] = []
	if special != null:
		specials.append(special)
	specials.append_array(passives)
	return specials


## The special trait or passive with this id, or null when this unit does not have it.
func get_special(trait_id: StringName) -> TraitData:
	for candidate in get_specials():
		if candidate.id == trait_id:
			return candidate
	return null


## "Arch Knight", or for a miniboss "Arch Knight and High Rogue". Empty without a class.
func get_class_title() -> String:
	var titles: PackedStringArray = []
	for i in hero_classes.size():
		titles.append(hero_classes[i].get_rank_name(class_ranks[i] if i < class_ranks.size() else 1))
	return " and ".join(titles)


## True when `trait_id` (one of Ids.TRAITS) is listed in traits.
func has_trait(trait_id: StringName) -> bool:
	return traits.has(trait_id)


## The ability with this id, or null when this unit does not know it.
func get_ability(ability_id: StringName) -> AbilityData:
	for ability: AbilityData in abilities:
		if ability.id == ability_id:
			return ability
	return null


## Base range above 1.
func is_ranged() -> bool:
	return attack_range > 1


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
## Rules are listed in data/README.md, "Unit types".
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name is empty")
	if not Ids.UNIT_KINDS.has(kind):
		problems.append("kind '%s' is not one of %s" % [kind, Ids.UNIT_KINDS])
	if hp < 1:
		problems.append("hp must be at least 1 (got %d)" % hp)
	for field in ["mov", "mag", "gold_cost", "weekly_growth"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %s)" % [field, get(field)])
	if stealth < 0 or stealth > 100:
		problems.append("stealth must be 0 to 100 (got %d)" % stealth)
	if atk <= 0.0:
		problems.append("atk must be above 0 (got %s)" % atk)
	if ini < 1:
		problems.append("ini must be at least 1 (got %d)" % ini)
	if attack_range < 1:
		problems.append("attack_range must be at least 1 (got %d)" % attack_range)
	elif is_ranged() and shots < 1:
		problems.append("shots must be at least 1 for a ranged unit (attack_range %d, got %d)" % [attack_range, shots])
	elif not is_ranged() and shots != 0:
		problems.append("shots must be 0 for a melee unit (got %d)" % shots)
	if size < 1 or size > 3:
		problems.append("size must be 1, 2 or 3 (got %d)" % size)
	if not Ids.PHYSICAL_TYPES.has(damage_type):
		problems.append("damage_type '%s' is not one of %s" % [damage_type, Ids.PHYSICAL_TYPES])
	if element != &"" and not Ids.ELEMENTS.has(element):
		problems.append("element '%s' is not empty or one of %s" % [element, Ids.ELEMENTS])
	if kind not in [Ids.UNIT_KIND_CHAMPION, Ids.UNIT_KIND_COMMANDER, Ids.UNIT_KIND_ENEMY_COMMANDER] and mag != 0:
		problems.append("mag must be 0 unless the unit is a champion or a commander (got %d)" % mag)
	if tier < 1 or tier > MAX_TIER:
		problems.append("tier must be 1 to %d (got %d)" % [MAX_TIER, tier])
	if power_factor <= 0.0:
		problems.append("power_factor must be above 0 (got %s)" % power_factor)
	if barracks_level < 1:
		problems.append("barracks_level must be at least 1 (got %d)" % barracks_level)
	if kind == Ids.UNIT_KIND_CREATURE and gold_cost < 1:
		problems.append("gold_cost must be above 0 for a creature (got %d)" % gold_cost)
	if kind == Ids.UNIT_KIND_CHAMPION and (gold_cost != 0 or weekly_growth != 0):
		problems.append("a champion is never recruited: gold_cost and weekly_growth must be 0 (got %d, %d)"
			% [gold_cost, weekly_growth])
	_validate_classes(problems)
	_validate_commander_fields(problems)
	_validate_passives(problems)
	var seen_traits: Dictionary[StringName, bool] = {}
	for trait_id: StringName in traits:
		if not Ids.TRAITS.has(trait_id):
			problems.append("traits: unknown trait '%s'" % trait_id)
		if seen_traits.has(trait_id):
			problems.append("traits: '%s' is listed more than once" % trait_id)
		seen_traits[trait_id] = true
	for damage_type_id: StringName in resistances:
		if not Ids.DAMAGE_TYPES.has(damage_type_id):
			problems.append("resistances: unknown damage type '%s'" % damage_type_id)
	if special != null:
		for problem in special.validate():
			problems.append("special: %s: %s" % [special.id, problem])
	var seen_abilities: Dictionary[StringName, bool] = {}
	for ability: AbilityData in abilities:
		if ability == null:
			problems.append("abilities: an entry is empty")
			continue
		for problem in ability.validate():
			problems.append("abilities: %s: %s" % [ability.id, problem])
		if kind == Ids.UNIT_KIND_CHAMPION and ability.mana_cost < 1:
			problems.append("abilities: %s: a hero's ability needs a mana_cost" % ability.id)
		if seen_abilities.has(ability.id):
			problems.append("abilities: '%s' is listed more than once" % ability.id)
		seen_abilities[ability.id] = true
	if not ai_profile.is_empty() and not Ids.AI_PROFILES.has(ai_profile):
		problems.append("ai_profile '%s' is not empty or one of %s" % [ai_profile, Ids.AI_PROFILES])
	return problems


## A champion and the commander have one class at most and its rank is the game's business; an enemy commander has a rank in each of its classes.
func _validate_classes(problems: PackedStringArray) -> void:
	if hero_classes.has(null):
		problems.append("hero_classes: an entry is empty")
	elif kind == Ids.UNIT_KIND_ENEMY_COMMANDER:
		if class_ranks.size() != hero_classes.size():
			problems.append("class_ranks needs one rank for each of its %d classes (got %d)" % [hero_classes.size(), class_ranks.size()])
	elif hero_classes.size() > (0 if kind == Ids.UNIT_KIND_CREATURE else 1) or not class_ranks.is_empty():
		problems.append("only a champion or commander has a class, one, and only an enemy commander has class_ranks")
	for rank in class_ranks:
		if rank < 1 or rank > HeroClassData.RANKS:
			problems.append("class_ranks must be 1 to %d (got %d)" % [HeroClassData.RANKS, rank])


## What an enemy commander needs and what only it may have (4k).
func _validate_commander_fields(problems: PackedStringArray) -> void:
	if kind != Ids.UNIT_KIND_ENEMY_COMMANDER:
		return
	if gold_cost < 1 or weekly_growth != 0:
		problems.append("an enemy commander needs a gold_cost above 0 (what beating it is worth) and no weekly_growth (got %d, %d)"
			% [gold_cost, weekly_growth])
	var spells := abilities.size()
	for i in mini(hero_classes.size(), class_ranks.size()):
		if hero_classes[i] != null:
			spells += hero_classes[i].get_powers(class_ranks[i]).size()
	if spells < 1 or spells > MAX_COMMANDER_SPELLS:
		problems.append("an enemy commander knows 1 to %d spells (got %d)" % [MAX_COMMANDER_SPELLS, spells])
	var count := get_specials().size()
	if count < 1 or count > MAX_COMMANDER_PASSIVES:
		problems.append("an enemy commander has 1 to %d passives (got %d)" % [MAX_COMMANDER_PASSIVES, count])


func _validate_passives(problems: PackedStringArray) -> void:
	if passives.has(null):
		problems.append("passives: an entry is empty")
		return
	if not passives.is_empty() and kind != Ids.UNIT_KIND_ENEMY_COMMANDER and kind != Ids.UNIT_KIND_CREATURE:
		problems.append("passives are only for enemy commanders and creatures")
	var seen: Dictionary[StringName, bool] = {}
	for passive in get_specials():
		if passive != special:
			for problem in passive.validate():
				problems.append("passives: %s: %s" % [passive.id, problem])
		# TraitRules.find() gives the first trait with an effect, so only auras may be there twice.
		var key := passive.id if passive.effect == Ids.SPECIAL_AURA else passive.effect
		if seen.has(key):
			problems.append("passives: '%s' is there twice" % key)
		seen[key] = true
