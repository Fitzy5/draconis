class_name CardsScreen
extends FloatingPanel
## Cards panel (M8-T1, a floating panel since M20-T1): lists the party's card collection, one row per kind of
## card with how many copies the party owns, how many are equipped, the energy cost, the rules text and where
## it can be played. A row is dragged onto a champion's slot in the army panel (M20-T5). Opened from the overworld HUD (Cards button or C); X, Esc or C again closes it. It only
## shows the collection.

var collection: CardCollection
var content: Content
var skills: SkillState ## The commander's abilities, which change cards; null = none.

@onready var summary_label: Label = %Summary
@onready var rows: VBoxContainer = %Rows


## Shows a collection (cards looked up in content's catalog, with the changes of `new_skills`).
func open(new_collection: CardCollection, new_content: Content, new_skills: SkillState = null) -> void:
	collection = new_collection
	content = new_content
	skills = new_skills
	refresh()
	open_panel()


## Rebuilds the rows from the collection.
func refresh() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free() # a row may be the source of the drop that caused this
	if collection == null or content == null:
		summary_label.text = "No cards."
		return
	var entries := describe_collection(collection, content, skills)
	summary_label.text = "%d cards, %d equipped" % [collection.size(), collection.get_equipped_ids().size()]
	for entry in entries:
		rows.add_child(_make_row(entry))


## One entry per card id the collection holds, in catalog id order:
## {"card_id", "name", "count", "equipped", "cost", "text", "arenas"} ("arenas" is "" when usable in both,
## else e.g. "Overworld only"). Ids missing from the catalog are listed with their id as the name.
static func describe_collection(cards: CardCollection, catalog: Content,
		learned: SkillState = null) -> Array[Dictionary]:
	var counts := {}
	var equipped := {}
	for instance_id in cards.get_instance_ids():
		var card_id := cards.get_card_id(instance_id)
		counts[card_id] = int(counts.get(card_id, 0)) + 1
		if cards.is_equipped(instance_id):
			equipped[card_id] = int(equipped.get(card_id, 0)) + 1
	var ids: Array = counts.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var entries: Array[Dictionary] = []
	for card_id: StringName in ids:
		var data := catalog.cards.get_by_id(card_id) as CardData
		if learned != null:
			data = learned.improve_card(data)
		entries.append({
			"card_id": card_id,
			"name": data.display_name if data != null else String(card_id),
			"count": counts[card_id],
			"equipped": int(equipped.get(card_id, 0)),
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
	var data := content.cards.get_by_id(card_id) as CardData
	if skills != null:
		data = skills.improve_card(data)
	var card_name: String = entry["name"]
	var row := CardFace.create(data, card_name)
	row.name = "Row_%s" % card_id
	row.mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	row.add_count("%d×" % entry["count"])
	row.add_note("Equipped", "Equipped %d / %d" % [entry["equipped"], entry["count"]])
	var text: String = entry["text"]
	if entry["arenas"] != "" and not text.contains(entry["arenas"]): # most rules texts already say it
		text += "  (%s)" % entry["arenas"]
	row.add_text(text)
	row.mouse_entered.connect(Audio.play.bind(&"card_hover"))
	var copy := CardFace.free_copy(collection, card_id)
	row.set_meta("instance_id", copy)
	if copy == -1:
		row.tooltip_text = "Every copy is in a champion's slot"
		return row
	row.tooltip_text = "Drag onto a champion's slot in the Army panel"
	row.mouse_default_cursor_shape = Control.CURSOR_DRAG
	row.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return CardFace.drag(row, copy, data, card_name, theme),
		Callable(), Callable())
	return row
