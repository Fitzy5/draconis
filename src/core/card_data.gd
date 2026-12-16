class_name CardData
extends Resource
## Definition of a card type, loaded from data/cards/*.tres. Read-only at runtime:
## the party owns card instances (CardCollection) that point at a CardData by id.
## One card = one effect [PLACEHOLDER]. Which fields an effect uses is in data/README.md.

@export var id: StringName ## Unique id across all cards, e.g. &"fire_bolt". Saves refer to cards by it.
@export var display_name: String = "" ## Shown on the card. [PLACEHOLDER] names.
@export_multiline var description: String = "" ## Rules text shown on the card.
@export var cost: int = 0 ## Energy needed to play it.
@export var effect: StringName = &"" ## One of Ids.CARD_EFFECTS.
@export var target: StringName = &"" ## One of Ids.CARD_TARGETS.
@export var amount: int = 0 ## X: stat change (negative for debuffs), HP healed, damage dealt, or cards drawn.
@export var stat: StringName = &"" ## modify_stat only: which stat (one of Ids.STATS).
@export var duration_rounds: int = 0 ## modify_stat only: how many of the target's turns it lasts.
@export var damage_type: StringName = &"" ## damage only: one of Ids.DAMAGE_TYPES.
## Arenas the card can be played in. A card blocked in the current arena shows greyed out.
@export var allowed_arenas: Array[StringName] = [Ids.ARENA_OVERWORLD, Ids.ARENA_DUNGEON]

# Which targets each effect accepts.
const _TARGETS_BY_EFFECT := {
	Ids.EFFECT_MODIFY_STAT: [Ids.TARGET_ALLY, Ids.TARGET_ENEMY, Ids.TARGET_ALL_ALLIES, Ids.TARGET_ALL_ENEMIES],
	Ids.EFFECT_HEAL: [Ids.TARGET_ALLY, Ids.TARGET_ALL_ALLIES],
	Ids.EFFECT_DAMAGE: [Ids.TARGET_ENEMY, Ids.TARGET_ALL_ENEMIES],
	Ids.EFFECT_DRAW: [Ids.TARGET_NONE],
}


## Returns a list of problems with this definition. Empty means valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name is empty")
	if cost < 0:
		problems.append("cost must not be negative (got %d)" % cost)
	if not Ids.CARD_EFFECTS.has(effect):
		problems.append("effect '%s' is not one of %s" % [effect, Ids.CARD_EFFECTS])
	else:
		var targets: Array = _TARGETS_BY_EFFECT[effect]
		if not targets.has(target):
			problems.append("target '%s' is not allowed for effect %s (allowed: %s)" % [target, effect, targets])
		_validate_effect_fields(problems)
	if allowed_arenas.is_empty():
		problems.append("allowed_arenas is empty")
	for arena in allowed_arenas:
		if not Ids.ARENAS.has(arena):
			problems.append("allowed_arenas: unknown arena '%s'" % arena)
		elif allowed_arenas.count(arena) > 1:
			problems.append("allowed_arenas: '%s' is listed more than once" % arena)
	return problems


func _validate_effect_fields(problems: PackedStringArray) -> void:
	match effect:
		Ids.EFFECT_MODIFY_STAT:
			if not Ids.STATS.has(stat):
				problems.append("modify_stat needs stat to be one of %s (got '%s')" % [Ids.STATS, stat])
			if amount == 0:
				problems.append("modify_stat needs a non-zero amount")
			if duration_rounds < 1:
				problems.append("modify_stat needs duration_rounds of at least 1 (got %d)" % duration_rounds)
		Ids.EFFECT_DAMAGE:
			if not Ids.DAMAGE_TYPES.has(damage_type):
				problems.append("damage needs damage_type to be one of %s (got '%s')" % [Ids.DAMAGE_TYPES, damage_type])
			if amount < 1:
				problems.append("damage needs amount of at least 1 (got %d)" % amount)
		Ids.EFFECT_HEAL, Ids.EFFECT_DRAW:
			if amount < 1:
				problems.append("%s needs amount of at least 1 (got %d)" % [effect, amount])
