class_name HeroClassData
extends Resource
## One class of heroes (Wizard, Knight, ...) with its five ranks, from the plain name to the draconic one. One file per class
## in `data/classes/<id>.tres`. Read-only at runtime.
## A hero of the player has one class and climbs its ranks with XP (HeroRanks). A miniboss is built from the same classes
## but has more than one, at fixed ranks (UnitTypeData.class_ranks). raise() turns either into a stat block.

const RANKS := 5
const POWER_RANK := 3 ## The rank that brings `power`. The last rank brings `ultimate`.
const BONUS_HP_PCT := &"hp_pct" ## Percent more HP.
const BONUS_DMG_PCT := &"dmg_pct" ## Percent more damage.
const FLAT_BONUSES: Array[StringName] = [&"atk", &"ini", &"mov", &"mag"] ## Also names of UnitTypeData fields.

@export var id: StringName ## Unique across data/classes, e.g. &"wizard".
## How the player's commander plays in this class, for the choice at the start of a game (ClassPanel).
@export var commander_text: String = ""
@export var rank_names: PackedStringArray = [] ## RANKS names, lowest first: "Wizard" ... "Draconic Wizard".
@export var rank_xp: Array[int] = [] ## XP of the hero at which each rank begins: RANKS numbers, from 0, rising.
## What each rank gives in total, not on top of the one before: RANKS entries, the first one empty.
@export var rank_bonuses: Array[Dictionary] = []
@export var power: AbilityData = null ## Learned at POWER_RANK.
@export var shape: StringName = &"" ## The attack shape a hero of the player learns at POWER_RANK, one of Ids.SHAPES.
@export var ultimate: AbilityData = null ## Learned at the last rank.


## True for what `rank_bonuses` may hold.
static func is_bonus(bonus: StringName) -> bool:
	return bonus == BONUS_HP_PCT or bonus == BONUS_DMG_PCT or bonus == Ids.STAT_RESIST or FLAT_BONUSES.has(bonus)


## The rank (1 to RANKS) a hero of this class has with this much XP.
func rank_for(xp: int) -> int:
	var rank := 1
	while rank < RANKS and xp >= rank_xp[rank]:
		rank += 1
	return rank


func get_rank_name(rank: int) -> String:
	return rank_names[rank - 1]


## The powers a hero of this rank has learned.
func get_powers(rank: int) -> Array[AbilityData]:
	var powers: Array[AbilityData] = []
	if rank >= POWER_RANK:
		powers.append(power)
	if rank >= RANKS:
		powers.append(ultimate)
	return powers


## The stat block of a unit with its classes at these ranks (same order as type.hero_classes): bonuses of several classes
## add up, and it knows the powers of all of them. The same block when nothing changes, otherwise a copy that remembers
## the ranks (class_ranks). Only a hero of the player learns the attack shape: a miniboss mixes classes.
static func raise(type: UnitTypeData, ranks: Array[int]) -> UnitTypeData:
	if type.hero_classes.is_empty() or ranks.max() <= 1:
		return type
	var raised := type.duplicate() as UnitTypeData
	raised.class_ranks = ranks.duplicate()
	raised.abilities = type.abilities.duplicate()
	var totals: Dictionary[StringName, int] = {}
	for i in type.hero_classes.size():
		var bonuses := type.hero_classes[i].rank_bonuses[ranks[i] - 1]
		for bonus: StringName in bonuses:
			totals[bonus] = totals.get(bonus, 0) + int(bonuses[bonus])
		raised.abilities.append_array(type.hero_classes[i].get_powers(ranks[i]))
		if type.kind == Ids.UNIT_KIND_CHAMPION and ranks[i] >= POWER_RANK:
			raised.shape = type.hero_classes[i].shape
	for stat in FLAT_BONUSES:
		raised.set(stat, int(type.get(stat)) + totals.get(stat, 0))
	if totals.has(Ids.STAT_RESIST):
		raised.add_physical_resistance(totals[Ids.STAT_RESIST])
	raised.hp = roundi(type.hp * (1.0 + totals.get(BONUS_HP_PCT, 0) / 100.0))
	for field: String in ["dmg_min", "dmg_max"]:
		raised.set(field, roundi(int(type.get(field)) * (1.0 + totals.get(BONUS_DMG_PCT, 0) / 100.0)))
	return raised


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if rank_names.size() != RANKS or rank_names.has(""):
		problems.append("rank_names needs %d names" % RANKS)
	if rank_xp.size() != RANKS or rank_xp[0] != 0:
		problems.append("rank_xp needs %d numbers, the first one 0" % RANKS)
	for i in range(1, rank_xp.size()):
		if rank_xp[i] <= rank_xp[i - 1]:
			problems.append("rank_xp must rise (got %s)" % [rank_xp])
	if rank_bonuses.size() != RANKS or not rank_bonuses[0].is_empty():
		problems.append("rank_bonuses needs %d entries, the first one empty" % RANKS)
	for bonuses in rank_bonuses:
		for bonus: Variant in bonuses:
			if not is_bonus(bonus):
				problems.append("rank_bonuses: unknown bonus '%s'" % bonus)
			elif int(bonuses[bonus]) < 1:
				problems.append("rank_bonuses: %s must be above 0 (got %s)" % [bonus, bonuses[bonus]])
	for field: String in ["power", "ultimate"]:
		var ability := get(field) as AbilityData
		if ability == null:
			problems.append("%s is missing" % field)
			continue
		for problem in ability.validate():
			problems.append("%s: %s" % [field, problem])
		if ability.mana_cost < 1:
			problems.append("%s: a hero's ability needs a mana_cost" % field)
	if not Ids.SHAPES.has(shape):
		problems.append("shape '%s' is not an attack shape" % shape)
	return problems
