class_name UnitState
extends RefCounted
## One unit at runtime: a hero in the party, or any unit in a battle.
## Points at its read-only definition (UnitData / EnemyData) and holds everything that changes:
## current HP, down flag, grid position, stat modifiers and status effects.
## Owners: GameState.party holds the heroes between battles. CombatState holds its own copies
## for a battle (see CombatState.Setup) and reports HP back through CombatState.Result.

var unit_id: int = -1 ## Unique within a battle. Heroes keep their party id; lower id wins the last tie.
var data: UnitData ## Read-only definition.
var side: StringName = Ids.SIDE_HERO ## One of Ids.SIDES.
var current_hp: int = 0
var is_down: bool = false ## True once HP reaches 0. A down unit takes no turns.
var grid_pos := Vector2i.ZERO ## Tile on the battle grid (only meaningful inside a battle).
var statuses := StatusEffects.new() ## Buffs and debuffs with durations (M1-T6).
## Stat modifiers by source id (for example a status effect kind). Each entry:
## {"stat": StringName, "add": int, "mult": float}. A source may hold several stats.
var _modifiers: Dictionary[StringName, Array] = {}


## A new unit at full HP from its definition. Returns null (and reports an error) when the
## definition is missing or has no stats, or the side is unknown.
static func from_data(new_unit_id: int, definition: UnitData, new_side: StringName) -> UnitState:
	if definition == null or definition.stats == null:
		push_error("UnitState.from_data: unit %d needs a definition with stats" % new_unit_id)
		return null
	if not Ids.SIDES.has(new_side):
		push_error("UnitState.from_data: unknown side '%s' for unit %d" % [new_side, new_unit_id])
		return null
	var unit := UnitState.new()
	unit.unit_id = new_unit_id
	unit.data = definition
	unit.side = new_side
	unit.current_hp = definition.stats.max_hp
	unit.is_down = false
	return unit


## A separate copy (same id, data, side, HP and down flag; no modifiers or statuses) for use in a battle.
## Changing the copy never changes this unit.
func copy_for_battle() -> UnitState:
	var copy := UnitState.new()
	copy.unit_id = unit_id
	copy.data = data
	copy.side = side
	copy.current_hp = current_hp
	copy.is_down = is_down
	copy.grid_pos = grid_pos
	return copy


## Base value of a stat from the definition, without modifiers.
func get_base_stat(stat: StringName) -> int:
	return data.stats.get_stat(stat)


## Current value of a stat: base stat with every modifier applied
## (sum of adds, then product of mults, rounded, never below 0).
func get_stat(stat: StringName) -> int:
	var total_add := 0
	var total_mult := 1.0
	for source: StringName in _modifiers:
		for entry: Dictionary in _modifiers[source]:
			if entry["stat"] == stat:
				total_add += int(entry["add"])
				total_mult *= float(entry["mult"])
	var value := roundi((get_base_stat(stat) + total_add) * total_mult)
	return maxi(0, value)


## Current max HP with modifiers. Never below 1, so a debuff alone can never down a unit.
func get_max_hp() -> int:
	return maxi(1, get_stat(Ids.STAT_MAX_HP))


## Lowers HP, never below 0; at 0 sets is_down. Returns the HP actually lost.
## Zero or negative amounts and hits on a down unit change nothing and return 0.
func take_damage(amount: int) -> int:
	if amount <= 0 or is_down:
		return 0
	var lost := mini(amount, current_hp)
	current_hp -= lost
	if current_hp == 0:
		is_down = true
	return lost


## Raises HP, never above max HP. A down unit is not healed [PLACEHOLDER]. Returns HP actually gained.
## Zero or negative amounts change nothing and return 0.
func heal(amount: int) -> int:
	if amount <= 0 or is_down:
		return 0
	var gained := mini(amount, get_max_hp() - current_hp)
	gained = maxi(0, gained)
	current_hp += gained
	return gained


## Adds (or replaces) the modifiers of one source. `add` is added to the stat, `mult` multiplies it.
## A source may hold several stats; calling again with the same source and stat replaces that one entry
## (so re-applying a buff never stacks). If max HP drops below current HP, current HP is lowered to it.
func set_modifier(source: StringName, stat: StringName, add: int, mult: float = 1.0) -> void:
	if not Ids.STATS.has(stat):
		push_error("UnitState.set_modifier: unknown stat '%s' from source '%s'" % [stat, source])
		return
	if mult < 0.0:
		push_error("UnitState.set_modifier: mult must not be negative (got %s from '%s')" % [mult, source])
		return
	var entries: Array = _modifiers.get(source, [])
	var replaced := false
	for entry: Dictionary in entries:
		if entry["stat"] == stat:
			entry["add"] = add
			entry["mult"] = mult
			replaced = true
	if not replaced:
		entries.append({"stat": stat, "add": add, "mult": mult})
	_modifiers[source] = entries
	_clamp_hp_to_max()


## Removes every modifier of a source. Stats return exactly to what they were without it.
## Current HP is lowered if max HP drops below it; HP lost that way does not come back.
func remove_modifier(source: StringName) -> void:
	_modifiers.erase(source)
	_clamp_hp_to_max()


func has_modifier(source: StringName) -> bool:
	return _modifiers.has(source)


## Sources with at least one modifier, sorted, for the HUD and for tests.
func get_modifier_sources() -> Array[StringName]:
	var sources: Array[StringName] = []
	sources.assign(_modifiers.keys())
	sources.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return sources


func _clamp_hp_to_max() -> void:
	if current_hp > get_max_hp():
		current_hp = get_max_hp()


func is_hero() -> bool:
	return side == Ids.SIDE_HERO
