extends GutTest
# The cheat code "testarmy".

var _content: Content
var _game: GameState


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), 5)


func _types() -> Array:
	return _game.army.stacks.map(func(stack: StackState) -> StringName: return stack.type.id)


func test_testarmy_twice_shows_every_creature_and_every_card_can_be_played() -> void:
	assert_ne(Cheats.run(" TestArmy ", _game, _content), "")
	var seen := _types()
	assert_eq(seen.size(), _content.rules.army_max_stacks)
	Cheats.run("testarmy", _game, _content)
	for type_id: StringName in _types():
		if not seen.has(type_id):
			seen.append(type_id)
	var creatures := _content.units.get_all().filter(func(type: UnitTypeData) -> bool: return type.kind == Ids.UNIT_KIND_CREATURE)
	assert_eq(seen.size(), creatures.size())
	for card: CardData in _content.cards.get_all():
		assert_gt(_game.collection.count_of(card.id), 0, card.id)
		assert_true(_game.commander.skills.can_use(card, _content.rules), card.id)
	for stack in _game.army.stacks:
		assert_eq(stack.gear.size(), stack.get_gear_places(_content.rules), "%s wears all it can" % stack.type.id)
		assert_false(stack.has_open_trait(_content.rules))


func test_a_game_with_the_test_army_can_be_saved_and_loaded() -> void:
	Cheats.run("testarmy", _game, _content)
	var text := SaveSystem.to_json(_game)
	var loaded := SaveSystem.from_json(text, _content)
	assert_true(loaded.ok, loaded.error)
	if loaded.ok:
		assert_eq(loaded.state.army.stacks.size(), _game.army.stacks.size())
		assert_eq(loaded.state.commander.level, _game.commander.level)
		assert_eq(loaded.state.army.champions.size(), _game.army.champions.size())


func test_an_unknown_code_changes_nothing() -> void:
	var before := _types()
	assert_eq(Cheats.run("nothing", _game, _content), "")
	assert_eq(_types(), before)
