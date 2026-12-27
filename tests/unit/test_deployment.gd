extends GutTest
## M11-T2: the Deployment layout, and the enemy group sizes it is fought against.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const BigArmy := preload("res://tests/fixtures/big_army.gd")
const DUNGEON_PATH := "res://data/dungeons/dungeon_01.json"
const BATTLES_AFTER_THE_FIRST_GUARD := 12.0 ## Won by a soldier who was there from the start (tools/simulate_run.gd: 13 is the middle).

var _content: Content
var _game: GameState


func before_all() -> void:
	_content = Content.load_default()


func before_each() -> void:
	_game = GameState.new_game(_content, GameState.default_starter_cards(_content), 3)
	AllChampions.add_to(_game, _content)


func _deployment(arena: StringName = Ids.ARENA_OVERWORLD) -> Deployment:
	var ids: Array[StringName] = [&"goblin", &"goblin"]
	return Deployment.create(arena, _game.army, _game.commander,
		GameState.make_enemy_stacks(ids, _content), _content.rules)


func test_a_refused_change_leaves_the_layout_alone() -> void:
	var layout := _deployment()
	var swords := _game.army.find_stack(&"swordsman")
	var bows := _game.army.find_stack(&"bowman")
	assert_eq(layout.place(swords, Vector2i(2, 2)), "")
	assert_ne(layout.place(bows, Vector2i(2, 2)), "")
	assert_ne(layout.place(swords, Vector2i(3, 2)), "")
	assert_ne(layout.move_commander(BattleState.AUTO_ANCHOR), "")
	assert_false(layout.is_deployed(bows))
	assert_eq(layout.get_anchor(swords), Vector2i(2, 2))
	assert_eq(layout.get_placements().size(), 1)


func test_the_preview_matches_the_layout_and_leaves_the_army_alone() -> void:
	var layout := _deployment()
	var swords := _game.army.find_stack(&"swordsman")
	layout.place(swords, Vector2i(2, 2))
	var preview := layout.make_preview()
	assert_eq(preview.stacks[BattleState.COMMANDER_UNIT_ID].anchor, layout.commander_anchor)
	assert_eq(preview.stacks[2].anchor, Vector2i(2, 2))
	assert_ne(preview.stacks[2], swords, "a copy")


func test_a_dungeon_has_three_stack_places_and_one_for_a_hero() -> void:
	BigArmy.add_to(_game, _content)
	_game.army.add_creatures(_content.units.get_by_id(&"wolf") as UnitTypeData, 5, _content.rules)
	var layout := _deployment(Ids.ARENA_DUNGEON)
	var units := layout.get_units()
	for i in 3:
		assert_eq(layout.place(units[i], Vector2i(2, i)), "")
	assert_ne(layout.place(units[3], Vector2i(2, 4)), "", "a fourth stack")
	assert_eq(layout.place(units[4], Vector2i(2, 4)), "", "a champion takes no stack place")
	assert_ne(layout.place(units[5], Vector2i(2, 5)), "", "a second champion")


func test_army_field_sizes_a_group_and_enemies_is_the_fallback() -> void:
	var sized := EnemyArmy.ids_from({"enemies": [&"wolf"], "army": {"wolf": 3.0, "goblin": 2.0}})
	assert_eq(sized, [&"wolf", &"wolf", &"wolf", &"goblin", &"goblin"] as Array[StringName])
	assert_eq(EnemyArmy.ids_from({"enemies": [&"wolf"]}), [&"wolf"] as Array[StringName])
	assert_eq(EnemyArmy.check({"wolf": 3}), "")
	for bad: Variant in [{}, [], {"wolf": 0}, {"wolf": 1.5}, {"wolf": "3"}]:
		assert_ne(EnemyArmy.check(bad), "", str(bad))


func test_army_sizes_survive_a_save() -> void:
	var dir := "user://test_deployment_saves"
	assert_eq(SaveSystem.save_to_slot(_game, 1, dir), OK)
	var loaded := SaveSystem.load_from_slot(1, _content, dir)
	assert_true(loaded.ok)
	for object_id: int in _game.overworld.objects:
		assert_eq(EnemyArmy.ids_from(loaded.state.overworld.objects[object_id]),
			EnemyArmy.ids_from(_game.overworld.objects[object_id]))
	DirAccess.remove_absolute(SaveSystem.slot_path(1, dir))


## A commander as a run has it at this level: with its Ability Power, its Knowledge and an ability from every offer that has
## one, since the level alone adds no power.
func _reach_level(level: int) -> void:
	# One level at a time, as in a run: what is on offer depends on the skills learned before. The sizes were measured
	# with skills for the army, so this player leaves the skills of the commander's own class.
	for next in range(_game.commander.level + 1, level + 1):
		HeroProgression.add_xp(_game.commander, HeroProgression.xp_for_level(next, _content.rules) - _game.commander.xp,
			_content.cards, _game.rng, _content.rules, _content.skills, _game.army, _game.collection)
		var offer := _game.commander.get_offer()
		var skills := offer.filter(func(id: StringName) -> bool: return _content.skills.has_id(id) \
			and not (_content.skills.get_by_id(id) as SkillData).is_class_skill())
		assert_true(_game.choose_offer((skills + offer)[0], _content))


## Enemy power / the power of the best layout a new army can field there.
func _ratio(group: Dictionary, arena: StringName) -> float:
	var ids := EnemyArmy.ids_from(group)
	var layout := Deployment.create(arena, _game.army, _game.commander,
		GameState.make_enemy_stacks(ids, _content), _content.rules)
	var units := layout.get_units()
	units.sort_custom(func(a: StackState, b: StackState) -> bool:
		return PowerRating.stack_power(a, _content.rules) > PowerRating.stack_power(b, _content.rules))
	var row := 0
	for unit in units: # the strongest stacks and champion that have a place
		if layout.place(unit, Vector2i(2, row)).is_empty():
			row += 1
	assert_eq(layout.get_deployed_heroes(), mini(layout.get_hero_places(), _game.army.champions.size()))
	var preview := layout.make_preview()
	return AutoCombat.enemy_power(preview) / AutoCombat.player_power(preview)


## What the walk to an enemy group costs from where the party stands.
func _road_to(entry: Dictionary) -> float:
	var world := _game.overworld
	return world.nav.path_cost(world.nav.find_path(world.party_pos, OverworldState.tile_centre(entry["tile"]),
		PackedVector2Array()))


func test_guards_are_sized_and_get_harder_along_the_road() -> void:
	# From the guard nearest the start to the farthest by walking cost, all against the same army: about what a run has at
	# the last stretch (docs/balance.md), where its heroes have climbed ranks too.
	AllChampions.add_to(_game, _content)
	BigArmy.add_to(_game, _content)
	_reach_level(6)
	for champion in _game.army.champions:
		_game.commander.hero_ranks.add_xp(champion.type, _game.commander.xp)
		champion.top_hp = BaseStats.max_hp(champion.type, _game.commander)
	for type_id: StringName in [&"swordsman", &"bowman"]:
		_game.army.add_creatures(_content.units.get_by_id(type_id) as UnitTypeData, 15, _content.rules)
		for item_id: StringName in [&"masterwork_weapons", &"plate_harness"]:
			_game.army.find_stack(type_id).gear.append(_content.gear.get_by_id(item_id) as GearData)
		_game.army.find_stack(type_id).xp = 4 * _content.rules.unit_battles_per_level # level 5: two places
	var groups: Array[Dictionary] = []
	for entry: Dictionary in _game.overworld.objects.values():
		if entry["type"] == Ids.OBJECT_ENEMY_GROUP:
			assert_true(entry.has("army"), "every group on the map is sized")
			assert_lt(_ratio(entry, Ids.ARENA_OVERWORLD), 0.9, "%s is winnable" % [entry["army"]])
			if entry.has("guard"):
				groups.append(entry)
	groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _road_to(a) < _road_to(b))
	assert_eq(groups.size(), 7)
	var last := 0.0
	for group in groups:
		var ratio := _ratio(group, Ids.ARENA_OVERWORLD)
		if group["guard"] == "g2":
			assert_almost_eq(ratio, last, 0.05, "the forest (g2) is about as hard as the marsh (g3)")
			continue
		assert_gt(ratio, last, "%s is harder than the one before" % [group["army"]])
		last = ratio


func test_dungeon_encounters_are_sized_and_winnable() -> void:
	# After the Green Fields and the guard behind them (docs/balance.md): level 3, the gold of that spent on recruits and
	# the first equipment, and what the battles until then taught the heroes and the soldiers. That is still less than most
	# simulated games have then (6,000 to 7,700 power).
	_reach_level(3)
	_game.army.add_creatures(_content.units.get_by_id(&"swordsman") as UnitTypeData, 9, _content.rules)
	_game.army.add_creatures(_content.units.get_by_id(&"bowman") as UnitTypeData, 5, _content.rules)
	for champion in _game.army.champions:
		_game.commander.hero_ranks.add_xp(champion.type, _game.commander.xp)
		champion.top_hp = BaseStats.max_hp(champion.type, _game.commander)
	for stack in _game.army.stacks:
		stack.xp = BATTLES_AFTER_THE_FIRST_GUARD
	_game.roll_trait_offers(_content)
	for stack in _game.army.stacks:
		_game.auto_pick_traits(stack.type.id, _content)
	for type_id: StringName in [&"swordsman", &"bowman"]:
		for item_id: StringName in [&"honed_weapons", &"padded_jackets"]:
			_game.army.find_stack(type_id).gear.append(_content.gear.get_by_id(item_id) as GearData)
	var layout := DungeonData.load_file(DUNGEON_PATH)
	assert_true(layout.is_valid())
	var last := _content.rules.threat_weak_below
	for encounter: Dictionary in layout.encounters:
		assert_true(encounter.has("army"))
		var ratio := _ratio(encounter, Ids.ARENA_DUNGEON)
		assert_gt(ratio, last)
		assert_lt(ratio, 0.9)
		last = ratio
