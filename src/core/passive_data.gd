class_name PassiveData
extends Resource
## Definition of one permanent passive (ROADMAP 4d.6): it counts from the moment it is found, for the whole game. One
## file per passive in `data/passives/<id>.tres`. Read-only at runtime; which ones the player has is PassiveState.

const RARITIES: Array[StringName] = [Ids.RARITY_COMMON, Ids.RARITY_RARE]

@export var id: StringName ## Unique across data/passives. Saves refer to it, so a new name changes only display_name.
@export var display_name: String = "" ## Shown in the UI. [PLACEHOLDER] names.
@export var description: String = "" ## What it does, for the player. Keep it in step with `effects`.
@export var rarity: StringName = Ids.RARITY_COMMON ## One of RARITIES. Rare ones come from tough fights only (4d.5).
@export var max_times: int = 1 ## How often it can be found. Each time adds its effects again.
@export var effects: Dictionary[StringName, int] = {} ## Ids.PASSIVE_EFFECTS -> amount, above 0.


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	for field: String in ["display_name", "description"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	if not RARITIES.has(rarity):
		problems.append("rarity '%s' is not one of %s" % [rarity, RARITIES])
	if max_times < 1:
		problems.append("max_times must be at least 1 (got %d)" % max_times)
	if effects.is_empty():
		problems.append("effects is empty")
	for effect: StringName in effects:
		if not Ids.PASSIVE_EFFECTS.has(effect):
			problems.append("effects: '%s' is not one of %s" % [effect, Ids.PASSIVE_EFFECTS])
		if effects[effect] < 1:
			problems.append("effects: %s must be above 0 (got %d)" % [effect, effects[effect]])
	return problems
