extends GutTest
# The abilities of the player's heroes: they cost mana from the pool the commander's cards use, as often as there is mana,
# and the third rank of a class brings an attack shape.
#
# Battles use the real champions and cards (the Mage has MAG 4, the Rogue MAG 1) without crits.
# Unit ids: 1 = the commander, then the placements, then the enemies.

const AllChampions := preload("res://tests/fixtures/all_champions.gd")
const HERO := Ids.SIDE_HERO
const ENEMY := Ids.SIDE_ENEMY
const COMMANDER := BattleState.COMMANDER_UNIT_ID

var _content: Content
var _rules: RulesConfig ## The real rules without crits.


func before_all():
	_content = Content.load_default()
	_rules = AllChampions.with_places(_content.rules)
	_rules.crit_chance = 0.0
	_rules.card_tier_skills = [0, 0, 0] as Array[int] # these tests play every card without learning its tree


# --- Helpers --------------------------------------------------------------------------------

## A collection holding these cards as instances 1, 2, ...
func _collection(card_ids: Array) -> CardCollection:
	var collection := CardCollection.new()
	for card_id: StringName in card_ids:
		collection.add_card(card_id)
	return collection


func _champion(id: StringName) -> StackState:
	return StackState.from_type(-1, _content.units.get_by_id(id) as UnitTypeData, HERO, 1)


## 10 damage-3 creatures of 10 HP (or as `fields` says), no resistances.
func _made(id: StringName, side: StringName, fields: Dictionary = {}) -> StackState:
	var type := UnitTypeData.new()
	type.id = id
	type.display_name = String(id)
	var all := {"hp": 10, "atk": 5, "dmg_min": 3, "dmg_max": 3, "ini": 10, "mov": 4, "gold_cost": 1}
	all.merge(fields, true)
	for field: String in all:
		type.set(field, all[field])
	assert_eq(type.validate(), PackedStringArray(), "test type %s is legal" % id)
	return StackState.from_type(-1, type, side, 10)


## A battle on its first turn. Player units stand in column 2, two rows apart.
func _battle(collection: CardCollection, player: Array, enemies: Array, seed_value: int = 1,
		arena: StringName = Ids.ARENA_OVERWORLD) -> BattleState:
	var config := BattleState.Setup.new()
	config.arena = arena
	config.commander = CommanderState.create(_content.units.get_by_id(&"commander") as UnitTypeData, _rules)
	for i in player.size():
		var placement := BattleState.Placement.new()
		placement.source = player[i]
		placement.anchor = Vector2i(2, 2 * i)
		config.placements.append(placement)
	config.enemies.assign(enemies)
	config.rng = Rng.new()
	config.rng.set_seed(seed_value)
	config.rules = _rules
	config.collection = collection
	config.cards = _content.cards
	var battle := BattleState.new()
	assert_eq(BattleState.check_setup(config), "")
	assert_true(battle.setup(config), "sets up")
	assert_true(battle.start().ok, "starts")
	return battle


## Everybody DEFENDs until it is this unit's turn.
func _run_to(battle: BattleState, unit_id: int) -> void:
	for i in 500:
		if battle.active_unit_id == unit_id or battle.is_battle_over:
			break
		_defend(battle)
	assert_eq(battle.active_unit_id, unit_id, "unit %d gets a turn" % unit_id)


func _defend(battle: BattleState) -> void:
	assert_true(battle.apply_action(CombatAction.defend(battle.active_unit_id)).ok)


func _of_type(events: Array[Dictionary], type: StringName) -> Array[Dictionary]:
	return events.filter(func(event: Dictionary) -> bool: return event["type"] == type)


# --- Mana -----------------------------------------------------------------------------------

func test_a_hero_pays_mana_and_is_refused_without_it():
	var battle := _battle(_collection([&"spark", &"spark"]), [_champion(&"rogue")], [_made(&"foe", ENEMY, {"hp": 100})])
	_run_to(battle, 2)
	var knife := battle.stacks[2].type.get_ability(&"thrown_knife")
	assert_eq(battle.get_mana_cost(battle.stacks[2], knife), knife.mana_cost)
	battle.deck.mana = 2 * knife.mana_cost + 1
	# As often as there is mana, whatever uses_per_battle says for others.
	battle.stacks[2].ability_uses[knife.id] = 0
	for turn in 2:
		_run_to(battle, 2)
		var before := battle.deck.mana
		assert_true(battle.apply_action(CombatAction.ability(2, knife.id, 3)).ok)
		assert_eq(battle.deck.mana, before - knife.mana_cost)
		_defend(battle)
	_run_to(battle, 2)
	battle.deck.mana = knife.mana_cost - 1
	var log_size := battle.event_log.size()
	var refused := battle.apply_action(CombatAction.ability(2, knife.id, 3))
	assert_eq(refused.error, ActionResult.ERR_NOT_ENOUGH_MANA)
	assert_eq([battle.deck.mana, battle.event_log.size()], [knife.mana_cost - 1, log_size], "nothing changed")
	for action in BattleAI.choose_actions(battle, 2):
		assert_ne(action.type, CombatAction.ABILITY, "the AI does not try what the hero cannot pay")


func test_heroes_spend_what_is_left_after_the_commander_falls():
	var battle := _battle(_collection([&"spark"]), [_champion(&"rogue")], [_made(&"foe", ENEMY, {"hp": 100})])
	battle.deck.mana = 3
	battle.deal_damage(battle.stacks[COMMANDER], 100000)
	_run_to(battle, 2)
	assert_eq(battle.deck.mana, 3, "no new mana")
	assert_true(battle.apply_action(CombatAction.ability(2, &"thrown_knife", 3)).ok)


# --- Ranks ----------------------------------------------------------------------------------

func test_the_third_rank_brings_an_attack_shape_and_every_ability_of_a_hero_has_a_price():
	for id in AllChampions.IDS:
		var type := _content.units.get_by_id(id) as UnitTypeData
		for rank in range(1, HeroClassData.RANKS + 1):
			var raised := HeroClassData.raise(type, [rank] as Array[int])
			assert_eq(raised.shape, type.hero_classes[0].shape if rank >= HeroClassData.POWER_RANK else &"", "%s, rank %d" % [id, rank])
			assert_eq(raised.abilities.size(), 1 + int(rank >= 3) + int(rank >= 5), "%s, rank %d" % [id, rank])
			for ability in raised.abilities:
				assert_gt(ability.mana_cost, 0, "%s: %s" % [id, ability.id])


# --- Old saves ------------------------------------------------------------------------------

func test_cards_heroes_held_in_an_old_save_are_the_commanders_again():
	var data := SaveSystem.to_dict(GameState.new_game(_content, [&"spark", &"jinx"] as Array[StringName], 1))
	data["collection"]["slots"] = [{"instance": 1, "champion": "cleric"}]
	var result := SaveSystem.from_dict(data, _content)
	assert_true(result.ok, result.error)
	assert_eq(result.state.collection.get_equipped_ids(), [1, 2] as Array[int])
