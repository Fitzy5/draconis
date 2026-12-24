class_name EncounterData
extends Resource
## Definition of one encounter on the road (ROADMAP 4d.4): a small scene with a fight and a reward. One file per
## encounter in `data/encounters/<id>.tres`. Read-only at runtime. Where it stands is the map's business: an object of
## type `encounter` names it by `encounter_id`, and a beaten one leaves the map objects, which are saved.

const MAX_STARS := 3 ## A three-star encounter is a tough one (4d.5).

@export var id: StringName ## Unique across data/encounters, e.g. &"goblin_toll". Maps and saves refer to it.
@export var title: String = ""
@export_multiline var text: String = "" ## The story shown before the player steps in or walks on.
@export_multiline var closing_text: String = "" ## Shown after the win. See get_closing_text.
@export var stars: int = 1 ## 1 to MAX_STARS: how tough the fight is, and the tier of its reward (4d.5).
@export var army: Dictionary[StringName, int] = {} ## Creature type id -> how many fight.
## Champion ids in order: the first one not in the army joins after the win. Empty = nobody joins.
@export var champions: Array[StringName] = []
## Champion id -> the closing text when that champion joins, where it differs from `closing_text`.
@export var champion_closing_texts: Dictionary[StringName, String] = {}
@export var faction: StringName = &"" ## One of Ids.FACTIONS: becomes a friend after the win. Empty = none.


## The text after the win. `joined` is the champion who joined, empty when nobody did.
func get_closing_text(joined: StringName = &"") -> String:
	return champion_closing_texts.get(joined, closing_text)


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads. Content checks the unit ids.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	for field: String in ["title", "text", "closing_text"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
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
	for champion_id: StringName in champion_closing_texts:
		if not champions.has(champion_id):
			problems.append("champion_closing_texts: '%s' is not one of its champions" % champion_id)
		if champion_closing_texts[champion_id].strip_edges().is_empty():
			problems.append("champion_closing_texts: the text for '%s' is empty" % champion_id)
	if faction != &"" and not Ids.FACTIONS.has(faction):
		problems.append("faction '%s' is not one of %s" % [faction, Ids.FACTIONS])
	return problems
