extends RefCounted
## Test helper (M12-T2): a victory that levels the commander up opens the level-up screen, which pauses the game
## until a card is picked. This picks like a player would: the first card offered, for every offer waiting.
## Returns the number of cards picked.


static func pick_all() -> int:
	var picked := 0
	while LevelUpMenu.is_open():
		var offer := GameManager.game.commander.get_offer()
		LevelUpMenu.screen.get_card_button(offer[0]).pressed.emit()
		picked += 1
	return picked
