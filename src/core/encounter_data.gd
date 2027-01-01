class_name EncounterData
extends Resource
## Definition of one encounter on the road (ROADMAP 4d.4): a fight for treasure, recruits or XP. One file per
## encounter in `data/encounters/<id>.tres`. Read-only at runtime. Where it stands is the map's business: an object of
## type `encounter` names it by `encounter_id`, and a beaten one leaves the map objects, which are saved.

const MAX_STARS := 3 ## A three-star encounter is a tough one (4d.5).

@export var id: StringName ## Unique across data/encounters, e.g. &"goblin_toll". Maps and saves refer to it.
## One of MapEvent.KINDS: what it is for. Treasure has equipment as its find and XP has extra XP; recruits are its champions or faction.
@export var event: StringName = MapEvent.TREASURE
@export var stars: int = 1 ## 1 to MAX_STARS: how tough the fight is, and the tier of its reward (4d.5).
@export var army: Dictionary[StringName, int] = {} ## Creature type id -> how many fight.
## Champion ids in order: the first one not in the army joins after the win. Empty = nobody joins.
@export var champions: Array[StringName] = []
@export var faction: StringName = &"" ## One of Ids.FACTIONS: becomes a friend after the win. Empty = none.


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads. Content checks the unit ids.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if not MapEvent.KINDS.has(event):
		problems.append("event '%s' is not one of %s" % [event, MapEvent.KINDS])
	elif (event == MapEvent.RECRUITS) != (not champions.is_empty() or faction != &""):
		problems.append("champions or a faction go with the event 'recruits', and only with it")
	if stars < 1 or stars > MAX_STARS:
		problems.append("stars must be 1 to %d (got %d)" % [MAX_STARS, stars])
	if army.is_empty():
		problems.append("army is empty")
	for type_id: StringName in army:
		if army[type_id] < 1:
			problems.append("army: %s must be at least 1 (got %d)" % [type_id, army[type_id]])
	for i in champions.size():
		if champions.find(champions[i]) != i:
			problems.append("champions: '%s' is listed twice" % champions[i])
	if faction != &"" and not Ids.FACTIONS.has(faction):
		problems.append("faction '%s' is not one of %s" % [faction, Ids.FACTIONS])
	return problems
