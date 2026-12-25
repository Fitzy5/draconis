extends RefCounted
## Test helper: a new game starts with a very small army (RulesConfig.starter_army). This gives the game three stacks
## instead, for tests about battles, losses, deployment and saves that need more creatures than that.

const COUNTS: Dictionary[StringName, int] = {&"swordsman": 30, &"bowman": 20, &"acolyte": 10}


static func add_to(game: GameState, content: Content) -> void:
	game.army.stacks.clear()
	for id in COUNTS:
		game.army.add_creatures(content.units.get_by_id(id) as UnitTypeData, COUNTS[id], content.rules)
