extends GutTest
## The formations an army starts its battles in (ArmyTactics).

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const BigArmy := preload("res://tests/fixtures/big_army.gd")

var _content: Content
var _game: GameState


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), 5)
	AllChampions.add_to(_game, _content)
	BigArmy.add_to(_game, _content)


func _plan(arena: StringName) -> Deployment:
	return Deployment.create_plan(arena, _game.army, _game.commander, _content.rules)


func test_every_ready_made_formation_fills_the_places_in_both_arenas() -> void:
	for type_id: StringName in [&"griffin", &"wolf", &"cave_bear"]:
		_game.army.add_creatures(_content.units.get_by_id(type_id) as UnitTypeData, 4, _content.rules)
	assert_gt(_content.get_formations().size(), 0)
	for arena in Ids.ARENAS:
		var layouts: Array[Dictionary] = []
		for formation in _content.get_formations():
			var plan := _plan(arena)
			assert_true(_game.tactics.choose(formation.id, _content))
			_game.tactics.apply(plan, _content)
			var label := "%s, %s" % [formation.id, arena]
			assert_eq(plan.get_deployed_stacks(), mini(plan.get_stack_places(), _game.army.stacks.size()), label)
			assert_eq(plan.get_deployed_heroes(), plan.get_hero_places(), label)
			assert_eq(BattleState.check_setup(plan.make_setup()), "", label)
			var layout := ArmyTactics._read_layout(plan)
			assert_does_not_have(layouts, layout, "%s is a formation of its own" % label)
			layouts.append(layout)


func test_an_own_formation_puts_units_back_and_remembers_the_lost_ones() -> void:
	var tactics := _game.tactics
	tactics.choose(&"pincer", _content)
	tactics.start_own(&"own_1", _game.army, _game.commander, _content)
	var plan := _plan(Ids.ARENA_OVERWORLD)
	tactics.apply(plan, _content)
	var bows := _game.army.find_stack(&"bowman")
	plan.remove(_game.army.find_stack(&"acolyte"))
	assert_eq(plan.place(bows, Vector2i(0, 12)), "")
	tactics.store_own(&"own_1", plan)
	_game.army.remove_stack(&"bowman")
	plan = _plan(Ids.ARENA_OVERWORLD)
	tactics.apply(plan, _content)
	assert_eq(plan.get_deployed_stacks(), 1, "the acolytes stay in reserve and the bowmen are gone")
	tactics.store_own(&"own_1", plan)
	_game.army.add_creatures(_content.units.get_by_id(&"bowman") as UnitTypeData, 3, _content.rules)
	tactics.apply(plan, _content)
	assert_eq(plan.get_anchor(_game.army.find_stack(&"bowman")), Vector2i(0, 12), "recruited again: the old place")


func test_formations_survive_a_save() -> void:
	_game.tactics.start_own(&"own_2", _game.army, _game.commander, _content)
	var loaded := SaveSystem.from_json(SaveSystem.to_json(_game), _content)
	assert_true(loaded.ok, loaded.error)
	assert_eq(loaded.state.tactics.chosen, &"own_2")
	assert_eq(loaded.state.tactics.own, _game.tactics.own)
	var data := SaveSystem.to_dict(_game)
	data["tactics"]["chosen"] = "own_3"
	assert_false(SaveSystem.from_dict(data, _content).ok, "a formation that is not there")
