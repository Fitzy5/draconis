class_name CardsScreen
extends FloatingPanel
## The ability cards screen (ROADMAP 4f): the pool the player draws from in battle, one row per kind of card with its number
## of copies. Opened from the overworld HUD (C); X, Esc or C again closes it. It only shows CardCollection.

const LOCKED_ALPHA := 0.6 ## Of a card the commander cannot use yet.

var game: GameState
var content: Content

@onready var summary_label: Label = %Summary
@onready var rows: VBoxContainer = %Rows


func open(new_game_state: GameState, new_content: Content) -> void:
	game = new_game_state
	content = new_content
	refresh()
	open_panel()


## Rebuilds the list from the game.
func refresh() -> void:
	if game == null or content == null:
		return
	_clear(rows)
	var entries := describe_pool(game.collection, content, game.commander.skills)
	summary_label.text = "%d ability cards. You draw %d each turn in battle." % [
		game.collection.get_equipped_ids().filter(_is_usable).size(), game.commander.get_hand_size(content.rules)]
	for entry in entries:
		rows.add_child(_make_row(entry))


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


func _make_row(entry: Dictionary) -> Control:
	var card_id: StringName = entry["card_id"]
	var copy := CardFace.find_copy(game.collection, card_id)
	var row := _make_face(copy)
	row.name = "Row_%s" % card_id
	row.add_count("%d×" % entry["count"])
	if entry["locked"]:
		row.add_note("Locked", "Locked: %s" % String(entry["kind"]).to_lower())
		row.modulate.a = LOCKED_ALPHA
	elif entry["drawn"] < entry["count"]:
		row.add_note("Drawn", "%d not drawn" % (entry["count"] - entry["drawn"]))
	var text: String = entry["text"]
	if entry["arenas"] != "" and not text.contains(entry["arenas"]): # most rules texts already say it
		text += "  (%s)" % entry["arenas"]
	row.add_text(text)
	row.mouse_entered.connect(Audio.play.bind(&"card_hover"))
	return row


func _is_usable(instance_id: int) -> bool:
	var card := _card_of(instance_id)
	return card != null and game.commander.skills.can_use(card, content.rules)


func _make_face(instance_id: int) -> CardFace:
	var face := CardFace.create(_card_of(instance_id), _card_name(instance_id))
	face.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	return face


func _card_of(instance_id: int) -> CardData:
	return game.commander.skills.improve_card(
		content.cards.get_by_id(game.collection.get_card_id(instance_id)) as CardData, content.rules)


func _card_name(instance_id: int) -> String:
	var card := _card_of(instance_id)
	return card.display_name if card != null else String(game.collection.get_card_id(instance_id))


func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
