extends GutTest
## M12-T4: visiting the base heals the champions and the commander (ROADMAP 4b.4.13).

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
var _content: Content
var _game: GameState
var _base_tile: Vector2i


func before_each() -> void:
	_content = Content.load_default()
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), 7)
	AllChampions.add_to(_game, _content)
	for object_id: int in _game.overworld.objects:
		if _game.overworld.objects[object_id]["type"] == Ids.OBJECT_TOWN:
			_base_tile = _game.overworld.objects[object_id]["tile"]


func _hurt_everyone() -> void:
	for champion in _game.army.champions:
		champion.top_hp = 1
	_game.commander.current_hp = 1


func test_visiting_the_base_heals_champions_and_commander() -> void:
	_hurt_everyone()
	_game.overworld.place_party(_base_tile)
	assert_true(_game.visit_base(_content))
	assert_eq(_game.army.champions.size(), 6)
	for champion in _game.army.champions:
		assert_eq(champion.top_hp, champion.type.hp, String(champion.type.id))
	assert_eq(_game.commander.current_hp, _game.commander.get_max_hp(_content.rules))


func test_creature_stacks_are_left_alone() -> void:
	_game.army.set_creature_count(&"swordsman", 4)
	_game.overworld.place_party(_base_tile)
	_game.visit_base(_content)
	assert_eq(_game.army.find_stack(&"swordsman").count, 4)


func test_no_healing_away_from_the_base() -> void:
	_hurt_everyone()
	assert_eq(_game.get_base_at_party(), -1, "a new game does not start on the base")
	assert_false(_game.visit_base(_content))
	assert_eq(_game.army.champions[0].top_hp, 1)
	assert_eq(_game.commander.current_hp, 1)


func test_no_visit_while_a_battle_is_pending() -> void:
	_hurt_everyone()
	_game.overworld.place_party(_base_tile)
	_game.pending_encounter = {"source": GameState.SOURCE_OVERWORLD, "id": 1}
	assert_false(_game.visit_base(_content))
	assert_eq(_game.commander.current_hp, 1)
