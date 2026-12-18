class_name CardsScreen
extends Control
## Cards screen (M8-T1): lists the party's card collection, one row per kind of card with how many copies
## the party owns, how many are equipped, the energy cost, the rules text and where it can be played.
## Opened from the overworld HUD (Cards button or C); Close, Esc or C again closes it. While open, a
## backdrop takes every click so the map underneath is not clicked. It only shows the collection.

signal closed

var collection: CardCollection
var content: Content

@onready var title_label: Label = %Title
@onready var summary_label: Label = %Summary
@onready var rows: VBoxContainer = %Rows
@onready var close_button: Button = %CloseButton


func _ready() -> void:
	hide()
	close_button.pressed.connect(close)


## Shows a collection (cards looked up in content's catalog).
func open(new_collection: CardCollection, new_content: Content) -> void:
	collection = new_collection
	content = new_content
	refresh()
	show()
	close_button.grab_focus.call_deferred()


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


## Rebuilds the rows from the collection.
func refresh() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.free()
	if collection == null or content == null:
		summary_label.text = "No cards."
		return
	var entries := describe_collection(collection, content)
	summary_label.text = "%d cards, %d equipped" % [collection.size(), collection.get_equipped_ids().size()]
	for entry in entries:
		rows.add_child(_make_row(entry))


## One entry per card id the collection holds, in catalog id order:
## {"card_id", "name", "count", "equipped", "cost", "text", "arenas"} ("arenas" is "" when usable in both,
## else e.g. "Overworld only"). Ids missing from the catalog are listed with their id as the name.
static func describe_collection(cards: CardCollection, catalog: Content) -> Array[Dictionary]:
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
	var row := PanelContainer.new()
	row.name = "Row_%s" % entry["card_id"]
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	row.add_child(line)
	line.add_child(_label("Count", "%d×" % entry["count"], 40))
	line.add_child(_label("Cost", "Cost %d" % entry["cost"], 64))
	line.add_child(_label("Name", entry["name"], 130))
	var text: String = entry["text"]
	if entry["arenas"] != "" and not text.contains(entry["arenas"]): # most rules texts already say it
		text += "  (%s)" % entry["arenas"]
	var text_label := _label("Text", text, 360)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text_label)
	line.add_child(_label("Equipped", "Equipped %d / %d" % [entry["equipped"], entry["count"]], 120))
	return row


func _label(node_name: String, text: String, min_width: float) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.custom_minimum_size = Vector2(min_width, 0)
	return label


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_ESCAPE or key == KEY_C:
		close()
		get_viewport().set_input_as_handled()
