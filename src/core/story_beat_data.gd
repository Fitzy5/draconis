class_name StoryBeatData
extends Resource
## Definition of one story moment (ROADMAP 4d.3): a short text shown once. One file per moment in
## `data/story/<id>.tres`. Read-only at runtime; which ones were shown is RoadProgress.seen_beats.

@export var id: StringName ## Unique across data/story. Saves refer to it.
@export var title: String = ""
@export_multiline var text: String = ""
@export var order: int = 0 ## Place in the story, from 1, no two the same. Two due at once are shown in this order.
@export var trigger: StringName ## One of Ids.BEAT_TRIGGERS: what makes it due.
## What the trigger is about: a dungeon id, the `guard` name of an enemy group, or a region id. Empty for the others.
@export var trigger_id: StringName = &""


## Problems with this definition (empty = valid), checked by DataCatalog when a file loads.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	for field: String in ["title", "text"]:
		if String(get(field)).strip_edges().is_empty():
			problems.append("%s is empty" % field)
	if order < 1:
		problems.append("order must be at least 1 (got %d)" % order)
	if not Ids.BEAT_TRIGGERS.has(trigger):
		problems.append("trigger '%s' is not one of %s" % [trigger, Ids.BEAT_TRIGGERS])
	elif trigger in [Ids.BEAT_NEW_GAME, Ids.BEAT_CASTLE_TAKEN]:
		if trigger_id != &"":
			problems.append("trigger_id must be empty for '%s'" % trigger)
	elif trigger_id == &"":
		problems.append("trigger_id is empty")
	elif trigger == Ids.BEAT_REGION_ENTERED and not Ids.REGIONS.has(trigger_id):
		problems.append("trigger_id '%s' is not one of %s" % [trigger_id, Ids.REGIONS])
	return problems
