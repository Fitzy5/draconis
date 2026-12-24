extends RefCounted
## Test helper: a new game starts with one champion, and later encounters give out the others. This gives the army all
## six at full HP, in the order of IDS, for tests about champions, slots, deployment and saves that need several of them.

const IDS: Array[StringName] = [&"knight", &"archer", &"mage", &"cleric", &"rogue", &"shaman"]


static func add_to(game: GameState, content: Content) -> void:
	game.army.champions.clear()
	for id in IDS:
		game.army.add_champion(content.units.get_by_id(id) as UnitTypeData)
