class_name StoryBeats
extends RefCounted
## When the story moments (StoryBeatData, ROADMAP 4d.3) are due. Stateless: everything is read from the saved game, so a
## moment that was due and not shown before saving is due again after loading. Whoever shows one calls
## RoadProgress.mark_beat_seen(), and it never comes back.


## The first moment in story order whose trigger has happened and that was not shown yet, or null. Ask again after
## showing it: two can be due at once. The moment of the city's fall is never returned; the victory screen shows it.
static func next_due(game: GameState, content: Content) -> StoryBeatData:
	var next: StoryBeatData = null
	for beat: StoryBeatData in content.story.get_all():
		if beat.trigger != Ids.BEAT_CASTLE_TAKEN and is_due(beat, game) and (next == null or beat.order < next.order):
			next = beat
	return next


## True when the moment's trigger has happened and it was not shown yet.
static func is_due(beat: StoryBeatData, game: GameState) -> bool:
	return not game.progress.seen_beats.has(beat.id) and _has_happened(beat, game)


static func _has_happened(beat: StoryBeatData, game: GameState) -> bool:
	match beat.trigger:
		Ids.BEAT_NEW_GAME:
			return true
		Ids.BEAT_DUNGEON_CLEARED:
			return game.progress.is_dungeon_cleared(beat.trigger_id)
		Ids.BEAT_GUARD_BEATEN:
			return RoadProgress.is_guard_beaten(beat.trigger_id, game.overworld)
		Ids.BEAT_REGION_ENTERED:
			return game.overworld.visited_regions.has(beat.trigger_id)
		Ids.BEAT_CASTLE_TAKEN:
			return game.progress.won
	return false
