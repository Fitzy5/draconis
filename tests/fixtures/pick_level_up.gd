extends RefCounted
## Test helper (M12-T2, M22-T7): after a victory the reward panel opens, then the level-up choice, then story moments; each
## pauses the game until it is read or something is picked. This goes through them like a player would: Continue, and
## the first choice offered for every offer waiting. Returns the number of picks.


static func pick_all() -> int:
	var picked := 0
	while StoryMenu.is_open() or LevelUpMenu.is_open():
		if StoryMenu.is_open():
			close_story_panel()
			continue
		var offer := GameManager.game.commander.get_offer()
		LevelUpMenu.screen.get_card_button(offer[0]).pressed.emit()
		picked += 1
	return picked


## Continue on the reward or story panel that is up, if any.
static func close_story_panel() -> void:
	if StoryMenu.reward_panel.visible:
		StoryMenu.reward_panel.continue_button.pressed.emit()
	elif StoryMenu.story_panel.visible:
		StoryMenu.story_panel.continue_button.pressed.emit()
