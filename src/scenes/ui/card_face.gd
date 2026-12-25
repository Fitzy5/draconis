class_name CardFace
extends PanelContainer
## The one look of a card outside battle (M20-T5): its picture (CardArt), the energy cost in gold, the name and, under
## them, the rules text. The Spells screen, the army panel's card list and the champions' slots all use it. It also holds the
## drag data of a card, so a card dragged out of any panel can be dropped on any other.

## Where the picture goes.
enum Picture {
	BESIDE, ## Small, left of the texts: rows in a list.
	ABOVE, ## Large, over the texts: a choice between cards.
	NONE, ## No room for one.
}

const LARGE := 3 ## How many times its size the picture is ABOVE the texts.
const DRAG_KEY := "army_card" ## Key of the drag data: the card's instance id.

var head: HBoxContainer ## Cost and name; callers add counts and buttons here.
var name_label: Label
var _lines: VBoxContainer


## `data` may be null (a card id missing from the catalog): the name is shown without a cost.
static func create(data: CardData, display_name: String, name_node := "Name",
		picture := Picture.BESIDE) -> CardFace:
	var face := CardFace.new()
	face._build(data, display_name, name_node, picture)
	return face


## The copy of a card a drag takes: one outside the champions' slots, a copy in the commander's deck last.
## -1 when every copy is in a slot.
static func free_copy(cards: CardCollection, card_id: StringName) -> int:
	var found := -1
	for instance_id in cards.get_instance_ids():
		if cards.get_card_id(instance_id) != card_id or cards.get_slot_owner(instance_id) != &"":
			continue
		if not cards.is_equipped(instance_id):
			return instance_id
		if found == -1:
			found = instance_id
	return found


## Drag data for a card, with its face following the mouse; null when there is no card to drag.
static func drag(source: Control, instance_id: int, data: CardData, display_name: String,
		face_theme: Theme) -> Variant:
	if instance_id == -1:
		return null
	var preview := create(data, display_name)
	preview.theme = face_theme
	source.set_drag_preview(preview)
	return {DRAG_KEY: instance_id}


## The instance id in some drag data, or -1 when it is not a card.
static func dragged(data: Variant) -> int:
	return data[DRAG_KEY] if data is Dictionary and data.has(DRAG_KEY) else -1


## A label in front of the name (how many copies there are).
func add_count(text: String) -> Label:
	var label := _label("Count", text)
	head.add_child(label)
	head.move_child(label, name_label.get_index())
	return label


## A muted label after the name.
func add_note(node_name: String, text: String) -> Label:
	var label := _label(node_name, text)
	label.theme_type_variation = &"MutedLabel"
	head.add_child(label)
	return label


## The rules text, on its own lines.
func add_text(text: String) -> Label:
	var label := _label("Text", text)
	label.theme_type_variation = &"MutedLabel"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lines.add_child(label)
	return label


func _build(data: CardData, display_name: String, name_node: String, picture: Picture) -> void:
	theme_type_variation = &"CardFace"
	_lines = VBoxContainer.new()
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if picture == Picture.BESIDE:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		add_child(row)
		row.add_child(CardArt.picture(data))
		_lines.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(_lines)
	else:
		add_child(_lines)
		if picture == Picture.ABOVE:
			_lines.add_child(CardArt.picture(data, LARGE))
	head = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 8)
	_lines.add_child(head)
	if data != null:
		var cost := _label("Cost", str(data.cost))
		cost.theme_type_variation = &"CardCost"
		cost.custom_minimum_size = Vector2(14, 0)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_child(cost)
	name_label = _label(name_node, display_name)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)


func _label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label
