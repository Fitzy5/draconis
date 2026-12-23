class_name EnemyArmy
extends RefCounted
## How big an enemy group or dungeon encounter is in the v2 battle (M11-T2). Map objects and dungeon
## encounters keep "enemies" (one creature per id) for the v1 battle and may add "army"
## ({unit id: creature count}), which only v2 reads. Without "army" (a save from before it existed) the
## v2 group is the "enemies" list.

const KEY := "army"


## The group as GameState.begin_battle() takes it: one id per creature, each type's creatures together.
static func ids_from(group: Dictionary) -> Array[StringName]:
	var ids: Array[StringName] = []
	var army: Dictionary = group.get(KEY, {})
	if army.is_empty():
		for enemy_id: Variant in group.get("enemies", []):
			ids.append(StringName(str(enemy_id)))
		return ids
	for type_id: Variant in army:
		for i in int(army[type_id]):
			ids.append(StringName(str(type_id)))
	return ids


## Why an "army" value from a file is refused. Empty = it is usable.
static func check(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		return "'army' must be a non-empty object of unit id -> count"
	for type_id: Variant in value:
		var count: Variant = value[type_id]
		if typeof(count) not in [TYPE_INT, TYPE_FLOAT] or count < 1 or count != floorf(count):
			return "'army' needs a whole count of at least 1 for '%s' (got %s)" % [type_id, count]
	return ""
