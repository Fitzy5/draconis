class_name CharacterScreen
extends FloatingPanel
## The character screen of the commander: who they are with level and XP, their stats, the skills learned at level-ups, their
## abilities and the passives found, and the pool of ability cards they draw from in battle (ROADMAP 4f), one tile (CardTile) per
## kind of card with its number of copies. Texts are in the tooltips. PartyPanels opens it (C). It only shows the game.

const COLUMNS := 4.0 ## Tiles in a row.
const TILE_STEP := 74.0 ## The height of a row with its gap.
const MOST_HEIGHT := 440.0 ## The cards scroll from there.

var game: GameState
var content: Content

@onready var portrait: TextureRect = %Portrait
@onready var name_label: Label = %Name
@onready var class_label: Label = %Class
@onready var xp_bar: StatBar = %Xp
@onready var hp_bar: StatBar = %Hp
@onready var stats_grid: GridContainer = %Stats
@onready var skills_title: Label = %SkillsTitle
@onready var skill_list: VBoxContainer = %Skills
@onready var abilities_title: Label = %AbilitiesTitle
@onready var ability_list: VBoxContainer = %Abilities
@onready var summary_line: IconLine = %Summary
@onready var pool_scroll: ScrollContainer = %PoolScroll
@onready var tiles: HFlowContainer = %Tiles


func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	refresh()
	open_panel()


## Rebuilds everything from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	_refresh_person()
	_refresh_skills()
	_clear(tiles)
	var entries := describe_pool(game.collection, content, game.commander.skills)
	var usable := game.collection.get_equipped_ids().filter(_is_usable).size()
	var hand := game.commander.get_hand_size(content.rules)
	summary_line.hint = "%d ability cards. You draw %d each turn in battle." % [usable, hand]
	summary_line.show_text("%s %d  %d a turn" % [Glyph.CARDS, usable, hand])
	for entry in entries:
		tiles.add_child(_make_tile(entry))
	pool_scroll.custom_minimum_size.y = minf(ceilf(entries.size() / COLUMNS) * TILE_STEP, MOST_HEIGHT)


func _refresh_person() -> void:
	var commander := game.commander
	var rules := content.rules
	portrait.texture = Portraits.load_for(commander.type.portrait)
	name_label.text = commander.type.display_name
	class_label.text = "%s, level %d" % [commander.type.get_class_title(), commander.level]
	hp_bar.show_amount(commander.current_hp, commander.get_max_hp(rules))
	var reached := HeroProgression.xp_for_level(commander.level, rules)
	xp_bar.show_amount(commander.xp - reached, HeroProgression.xp_for_level(commander.level + 1, rules) - reached)
	xp_bar.tooltip_text = "XP to level %d" % (commander.level + 1)
	_clear(stats_grid)
	var stack := commander.make_battle_stack(-1, rules)
	if stack == null:
		return
	_add_stat("Attack", UnitSheet.attack_brief(stack, rules))
	_add_stat("Ability Power", "%s %d" % [Glyph.POWER, commander.get_spell_power()])
	_add_stat("Mana", "%s %d" % [Glyph.MANA, commander.get_max_mana(rules)], "For a whole battle")
	_add_stat("Initiative", "%s %d" % [Glyph.INI, stack.get_stat(Ids.STAT_INI)])
	_add_stat("Speed", "%s %d" % [Glyph.SPEED, commander.get_speed()])
	_add_stat("Range", "%s %s" % [Glyph.RANGE, UnitSheet.range_text(stack)])
	_add_stat("Stealth", "%s %d" % [Glyph.STEALTH, commander.type.stealth])
	_add_stat("Heroes", "%s %d" % [Glyph.HERO, commander.get_hero_places(Ids.ARENA_OVERWORLD, rules)], "Heroes that can fight at once on the map")
	_add_stat("Stacks", "%s %d" % [Glyph.STACK, commander.get_stack_places(Ids.ARENA_OVERWORLD, rules)], "Stacks that can fight at once on the map")
	var physical: int = Ids.PHYSICAL_TYPES.map(func(type: StringName) -> int: return stack.get_resistance(type)).min()
	_add_stat("Resist", "%s %d" % [Glyph.RESIST, physical], UnitSheet.resistance_list(stack))


func _add_stat(stat_name: String, value: String, words := "") -> void:
	stats_grid.add_child(_muted(stat_name, words))
	stats_grid.add_child(IconLine.create(value, "Value_%s" % stat_name))


func _muted(text: String, words := "") -> TermLabel:
	var label := TermLabel.create(text, words)
	label.theme_type_variation = &"MutedLabel"
	return label


## The skills learned at level-ups in the order they came, then the abilities of the class and the passives found.
func _refresh_skills() -> void:
	_clear(skill_list)
	_clear(ability_list)
	var commander := game.commander
	for skill in commander.skills.learned:
		skill_list.add_child(ListRow.create("Skill_%s" % skill.id, TraitStar.STAR, skill.display_name, "",
			UnitSheet.skill_text(skill, commander, content.rules), TraitStar.color_of(rarity_of(skill))))
	var stack := commander.make_battle_stack(-1, content.rules)
	var abilities: Dictionary[String, String] = {}
	if stack != null:
		abilities = UnitSheet.skills(stack, content.rules, false)
		for card_trait in UnitSheet.card_traits(stack, content.rules):
			abilities[card_trait.name] = card_trait.words
	for ability_name in abilities:
		ability_list.add_child(ListRow.create("Ability", null, ability_name, "", abilities[ability_name]))
	for passive: PassiveData in commander.passives.found:
		var times := commander.passives.found[passive]
		ability_list.add_child(ListRow.create("Passive_%s" % passive.id, TraitStar.STAR, passive.display_name,
			"" if times == 1 else "×%d" % times, passive.description, TraitStar.color_of(passive.rarity)))
	skills_title.text = "Skills" if skill_list.get_child_count() > 0 else "No skills yet: level up to learn one"
	abilities_title.visible = ability_list.get_child_count() > 0


## The color of a skill's star: combos and the skills of the commander's class stand out.
static func rarity_of(skill: SkillData) -> StringName:
	if skill.is_combo():
		return Ids.RARITY_LEGENDARY
	return Ids.RARITY_RARE if skill.is_class_skill() else Ids.RARITY_COMMON


## One entry per kind of card owned, in card id order: {"card_id", "name", "count" (copies),
## "drawn" (how many of them are in the combat deck), "cost", "text", "arenas"} ("arenas" is "" when usable in both, else
## e.g. "Overworld only"), "kind" (CardData.describe_kind), "locked" (the commander cannot play it yet, so it is not drawn). Ids missing from the catalog are listed with their id as the name.
static func describe_pool(cards: CardCollection, catalog: Content, learned: SkillState = null) -> Array[Dictionary]:
	var counts: Dictionary[StringName, int] = {}
	var drawn: Dictionary[StringName, int] = {}
	for instance_id in cards.get_instance_ids():
		var card_id := cards.get_card_id(instance_id)
		counts[card_id] = counts.get(card_id, 0) + 1
		if cards.is_equipped(instance_id):
			drawn[card_id] = drawn.get(card_id, 0) + 1
	var ids := counts.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var entries: Array[Dictionary] = []
	for card_id: StringName in ids:
		var data := catalog.cards.get_by_id(card_id) as CardData
		if learned != null:
			data = learned.improve_card(data, catalog.rules)
		entries.append({
			"card_id": card_id,
			"name": data.display_name if data != null else String(card_id),
			"count": counts[card_id],
			"drawn": drawn.get(card_id, 0),
			"locked": data != null and learned != null and not learned.can_use(data, catalog.rules),
			"kind": data.describe_kind() if data != null else "",
			"cost": data.cost if data != null else 0,
			"text": data.description if data != null else "",
			"arenas": describe_arenas(data.allowed_arenas) if data != null else "",
		})
	return entries


## "" when a card works in every arena, else "Overworld only" / "Dungeon only".
static func describe_arenas(arenas: Array[StringName]) -> String:
	if arenas.has(Ids.ARENA_OVERWORLD) and arenas.has(Ids.ARENA_DUNGEON):
		return ""
	var names: PackedStringArray = []
	for arena in arenas:
		names.append(String(arena).capitalize())
	return "%s only" % " and ".join(names)


func _make_tile(entry: Dictionary) -> CardTile:
	var card_id: StringName = entry["card_id"]
	var copy := CardFace.find_copy(game.collection, card_id)
	var tile := CardTile.create(_card_of(copy), entry["name"], game.commander.get_spell_power())
	tile.name = "Card_%s" % card_id
	if entry["arenas"] != "" and not String(entry["text"]).contains(entry["arenas"]): # most rules texts already say it
		tile.add_hint("(%s)" % entry["arenas"])
	if entry["locked"]:
		tile.add_count(str(entry["count"]))
		tile.lock("Locked until a level-up opens it: %s" % String(entry["kind"]).to_lower())
	elif entry["drawn"] < entry["count"]:
		tile.add_count("%d/%d" % [entry["drawn"], entry["count"]])
		tile.add_hint("%d not drawn" % (entry["count"] - entry["drawn"]))
	else:
		tile.add_count(str(entry["count"]))
	tile.mouse_entered.connect(Audio.play.bind(&"card_hover"))
	return tile


func _is_usable(instance_id: int) -> bool:
	var card := _card_of(instance_id)
	return card != null and game.commander.skills.can_use(card, content.rules)


func _card_of(instance_id: int) -> CardData:
	return game.commander.skills.improve_card(
		content.cards.get_by_id(game.collection.get_card_id(instance_id)) as CardData, content.rules)


func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
