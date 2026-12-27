class_name CardsScreen
extends FloatingPanel
## The ability cards screen (ROADMAP 4f): the pool the player draws from in battle, one tile (CardTile) per kind of card with its
## number of copies; the tooltips have the names and the rules texts. Opened from the overworld HUD (C); X, Esc or C again closes it. It only shows CardCollection.

const COLUMNS := 5.0 ## Tiles in a row.
const TILE_STEP := 74.0 ## The height of a row with its gap.
const MOST_HEIGHT := 370.0 ## The list scrolls from there.

var game: GameState
var content: Content

@onready var summary_line: IconLine = %Summary
@onready var pool_scroll: ScrollContainer = %PoolScroll
@onready var tiles: HFlowContainer = %Tiles


func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	refresh()
	open_panel()


## Rebuilds the list from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	_clear(tiles)
	var entries := describe_pool(game.collection, content, game.commander.skills)
	var usable := game.collection.get_equipped_ids().filter(_is_usable).size()
	var hand := game.commander.get_hand_size(content.rules)
	summary_line.hint = "%d ability cards. You draw %d each turn in battle." % [usable, hand]
	summary_line.show_text("%s %d  %d a turn" % [Glyph.CARDS, usable, hand])
	for entry in entries:
		tiles.add_child(_make_tile(entry))
	pool_scroll.custom_minimum_size.y = minf(ceilf(entries.size() / COLUMNS) * TILE_STEP, MOST_HEIGHT)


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
