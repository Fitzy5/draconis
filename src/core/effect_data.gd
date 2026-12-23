class_name EffectData
extends Resource
## What a card or a unit ability does: one effect, its target and numbers, and the arenas it may be
## used in. Base class of CardData (adds the energy cost) and AbilityData (an action a unit takes on
## its turn). Read-only at runtime. CardEffects applies it in the v1 battle, BattleCards in the v2 battle.
## Format documented in data/README.md.
## One definition = one effect [PLACEHOLDER].

@export var id: StringName ## Unique id within its folder, e.g. &"fire_bolt". Saves refer to it by id.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export_multiline var description: String = "" ## Rules text shown in the UI.
@export var effect: StringName = &"" ## One of Ids.BATTLE_CARD_EFFECTS (the v1 battle knows only Ids.CARD_EFFECTS).
@export var target: StringName = &"" ## One of Ids.BATTLE_CARD_TARGETS, as seen from the side that uses it.
@export var amount: int = 0 ## X: stat change (negative for debuffs), HP healed, damage dealt, cards drawn, or % damage.
@export var stat: StringName = &"" ## modify_stat only: which stat (one of Ids.STATS, or ini in v2).
## modify_stat only: how many rounds it lasts, counting the round it is used in [PLACEHOLDER]:
## 1 = until the end of this round, 2 = this round and the next.
@export var duration_rounds: int = 0
@export var damage_type: StringName = &"" ## damage only: one of Ids.DAMAGE_TYPES.
## Arenas it can be used in. Blocked in the current arena = greyed out and rejected.
@export var allowed_arenas: Array[StringName] = [Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON]

@export_group("Battle v2")
## Fields only BattleCards reads (ROADMAP 4b.4.6, M10-T4). The v1 battle ignores them.
## X in the v2 battle, for a card whose v1 number must stay until M14-T1. 0 = same as `amount`.
@export var battle_amount: int = 0
@export var per_sp: int = 0 ## damage and heal: added to X per point of SP (or of a champion's MAG).
## How many of the affected unit's own turns a stat, initiative or % damage effect lasts. 0 = duration_rounds.
@export var duration_turns: int = 0
@export var area_size: int = 0 ## Target area only: side of the square in tiles, odd (3 = 3x3).
@export var chain_count: int = 0 ## damage to one enemy only: it jumps to this many other enemies, nearest first.
@export var chain_percent: int = 0 ## Share of the damage each chained enemy takes (50 = half).

# Which targets each effect accepts.
const _TARGETS_BY_EFFECT := {
	Ids.EFFECT_MODIFY_STAT: [Ids.TARGET_ALLY, Ids.TARGET_ENEMY, Ids.TARGET_ALL_ALLIES, Ids.TARGET_ALL_ENEMIES],
	Ids.EFFECT_HEAL: [Ids.TARGET_ALLY, Ids.TARGET_ALL_ALLIES],
	Ids.EFFECT_DAMAGE: [Ids.TARGET_ENEMY, Ids.TARGET_ALL_ENEMIES, Ids.TARGET_AREA],
	Ids.EFFECT_DRAW: [Ids.TARGET_NONE],
	Ids.EFFECT_DAMAGE_PCT: [Ids.TARGET_ALLY, Ids.TARGET_ENEMY, Ids.TARGET_ALL_ALLIES, Ids.TARGET_ALL_ENEMIES],
	Ids.EFFECT_MODIFY_INITIATIVE: [Ids.TARGET_ALLY, Ids.TARGET_ENEMY, Ids.TARGET_ALL_ALLIES, Ids.TARGET_ALL_ENEMIES],
	Ids.EFFECT_ACT_NOW: [Ids.TARGET_ALLY],
	Ids.EFFECT_DELAY: [Ids.TARGET_ENEMY],
}


## True when it may be used in this arena (one of Ids.ARENAS).
func is_allowed_in(arena: StringName) -> bool:
	return allowed_arenas.has(arena)


## True when the user picks one unit (ally or enemy); false for the all_* targets, area and none.
func needs_target_choice() -> bool:
	return target == Ids.TARGET_ALLY or target == Ids.TARGET_ENEMY


## True when the user picks the tile an area is centred on.
func needs_tile_choice() -> bool:
	return target == Ids.TARGET_AREA


## X in the v2 battle, before SP.
func get_battle_amount() -> int:
	return battle_amount if battle_amount != 0 else amount


## Duration in the v2 battle, in the affected unit's own turns.
func get_battle_turns() -> int:
	return duration_turns if duration_turns > 0 else duration_rounds


## False when it needs something only the v2 battle has (a new effect, INI, an area, a chain, no v1 duration).
func works_in_v1() -> bool:
	if not Ids.CARD_EFFECTS.has(effect) or target == Ids.TARGET_AREA or chain_count > 0:
		return false
	return effect != Ids.EFFECT_MODIFY_STAT or (Ids.STATS.has(stat) and duration_rounds >= 1)


## Returns a list of problems with this definition. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name is empty")
	_validate_own_fields(problems)
	if not Ids.BATTLE_CARD_EFFECTS.has(effect):
		problems.append("effect '%s' is not one of %s" % [effect, Ids.BATTLE_CARD_EFFECTS])
	else:
		var targets: Array = _TARGETS_BY_EFFECT[effect]
		if not targets.has(target):
			problems.append("target '%s' is not allowed for effect %s (allowed: %s)" % [target, effect, targets])
		_validate_effect_fields(problems)
		_validate_battle_fields(problems)
	if allowed_arenas.is_empty():
		problems.append("allowed_arenas is empty")
	for arena in allowed_arenas:
		if not Ids.ARENAS.has(arena):
			problems.append("allowed_arenas: unknown arena '%s'" % arena)
		elif allowed_arenas.count(arena) > 1:
			problems.append("allowed_arenas: '%s' is listed more than once" % arena)
	return problems


## Subclasses check their own fields here (CardData: cost; AbilityData: effects it may not use).
func _validate_own_fields(_problems: PackedStringArray) -> void:
	return


func _validate_effect_fields(problems: PackedStringArray) -> void:
	match effect:
		Ids.EFFECT_MODIFY_STAT:
			if not Ids.STATS.has(stat) and stat != Ids.STAT_INI:
				problems.append("modify_stat needs stat to be one of %s or ini (got '%s')" % [Ids.STATS, stat])
			if amount == 0:
				problems.append("modify_stat needs a non-zero amount")
			if get_battle_turns() < 1:
				problems.append("modify_stat needs duration_rounds or duration_turns of at least 1 (got %d, %d)"
					% [duration_rounds, duration_turns])
		Ids.EFFECT_MODIFY_INITIATIVE, Ids.EFFECT_DAMAGE_PCT:
			if amount == 0:
				problems.append("%s needs a non-zero amount" % effect)
			if effect == Ids.EFFECT_DAMAGE_PCT and get_battle_amount() <= -100:
				problems.append("damage_pct must stay above -100 (got %d)" % get_battle_amount())
			if duration_turns < 1:
				problems.append("%s needs duration_turns of at least 1 (got %d)" % [effect, duration_turns])
		Ids.EFFECT_ACT_NOW, Ids.EFFECT_DELAY:
			if amount != 0:
				problems.append("%s does not use amount (got %d, leave it 0)" % [effect, amount])
		Ids.EFFECT_DAMAGE:
			if not Ids.DAMAGE_TYPES.has(damage_type):
				problems.append("damage needs damage_type to be one of %s (got '%s')" % [Ids.DAMAGE_TYPES, damage_type])
			if amount < 1:
				problems.append("damage needs amount of at least 1 (got %d)" % amount)
		Ids.EFFECT_HEAL, Ids.EFFECT_DRAW:
			if amount < 1:
				problems.append("%s needs amount of at least 1 (got %d)" % [effect, amount])


## The v2 fields (0 = not used), each only where it means something.
func _validate_battle_fields(problems: PackedStringArray) -> void:
	for field in ["per_sp", "duration_turns", "chain_count"]:
		if int(get(field)) < 0:
			problems.append("%s must not be negative (got %d)" % [field, get(field)])
	if battle_amount != 0 and signi(battle_amount) != signi(amount):
		problems.append("battle_amount (%d) must have the sign of amount (%d)" % [battle_amount, amount])
	if per_sp != 0 and effect != Ids.EFFECT_DAMAGE and effect != Ids.EFFECT_HEAL:
		problems.append("per_sp is only for damage and heal")
	if target == Ids.TARGET_AREA:
		if area_size < 1 or area_size % 2 == 0:
			problems.append("target area needs an odd area_size of at least 1 (got %d)" % area_size)
	elif area_size != 0:
		problems.append("area_size is only for target area (got %d)" % area_size)
	if chain_count > 0:
		if effect != Ids.EFFECT_DAMAGE or target != Ids.TARGET_ENEMY:
			problems.append("chain_count is only for damage to one enemy")
		if chain_percent < 1:
			problems.append("chain_count needs chain_percent of at least 1 (got %d)" % chain_percent)
	elif chain_percent != 0:
		problems.append("chain_percent needs chain_count (got %d)" % chain_percent)
