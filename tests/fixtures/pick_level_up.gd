extends RefCounted
## Test helper (M12-T2, M22-T7): after a victory the reward panel opens, then the level-up choice, then story moments; each
## pauses the game until it is read or something is picked. This goes through them like a player would: the gold, Continue, and
## the first choice offered for every offer waiting. Returns the number of picks.


static func pick_all() -> int:
	var picked := 0
	while StoryMenu.is_open() or LevelUpMenu.is_open():
		if StoryMenu.is_open():
			close_story_panel()
			continue
		if LevelUpMenu.screen.continue_button.visible: # a combo was unlocked
			LevelUpMenu.screen.continue_button.pressed.emit()
			continue
		var offer := GameManager.game.commander.get_offer()
		LevelUpMenu.screen.get_card_button(offer[0]).pressed.emit()
		picked += 1
	return picked


## Take gold or Continue on the reward or story panel that is up, if any. Step in at the entrance of a place.
static func close_story_panel() -> void:
	if StoryMenu.encounter_panel.visible:
		StoryMenu.encounter_panel.step_in_button.pressed.emit()
	elif StoryMenu.reward_panel.visible and GameManager.game.pending_loot != null:
		StoryMenu.reward_panel.choose(true)
	elif StoryMenu.reward_panel.visible:
		StoryMenu.reward_panel.continue_button.pressed.emit()
	elif StoryMenu.story_panel.visible:
		StoryMenu.story_panel.continue_button.pressed.emit()


## Marks the opening of the story as read, for tests that are about something else.
static func skip_opening(game: GameState) -> void:
	for beat: StoryBeatData in GameManager.get_content().story.get_all():
		if beat.trigger == Ids.BEAT_NEW_GAME:
			game.progress.mark_beat_seen(beat.id)
