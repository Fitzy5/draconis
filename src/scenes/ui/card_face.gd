class_name CardFace
extends PanelContainer
## The one look of a card outside battle (M20-T5), colored by its kind (CardKind): its picture (CardArt), the mana
## cost in gold, the name and, under them, the rules text. The ability cards screen, the inventory and the level-up screen use it.

## Where the picture goes.
enum Picture {
	BESIDE, ## Small, left of the texts: rows in a list.
	ABOVE, ## Large, over the texts: a choice between cards.
	NONE, ## No room for one.
}

const LARGE := 3 ## How many times its size the picture is ABOVE the texts.

var head: HBoxContainer ## Cost and name; callers add counts and buttons here.
var name_label: Label
var _lines: VBoxContainer


## `data` may be null (a card id missing from the catalog): the name is shown without a cost.
static func create(data: CardData, display_name: String, name_node := "Name",
		picture := Picture.BESIDE) -> CardFace:
	var face := CardFace.new()
	face._build(data, display_name, name_node, picture)
	return face


## A copy of a card the party owns, or -1.
static func find_copy(cards: CardCollection, card_id: StringName) -> int:
	for instance_id in cards.get_instance_ids():
		if cards.get_card_id(instance_id) == card_id:
			return instance_id
	return -1


## A label in front of the name (how many copies there are).
func add_count(text: String) -> Label:
	var label := _label("Count", text)
	head.add_child(label)
	head.move_child(label, name_label.get_index())
	return label


## The star of a trait in front of the name.
func add_star(rarity: StringName) -> void:
	var star := TraitStar.create(rarity)
	head.add_child(star)
	if name_label.get_parent() == head:
		head.move_child(star, name_label.get_index())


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
	if data != null:
		add_theme_stylebox_override("panel", CardKind.frame(CardKind.of(data)))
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
		head.add_child(CardKind.icon(CardKind.of(data)))
		var cost := _label("Cost", str(data.cost))
		cost.theme_type_variation = &"CardCost"
		cost.custom_minimum_size = Vector2(14, 0)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_child(cost)
	name_label = _label(name_node, display_name)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if data != null and data.is_trait():
		add_star(data.rarity)
	head.add_child(name_label)
	if data != null and picture == Picture.BESIDE:
		var kind := _label("KindName", CardKind.NAMES[CardKind.of(data)])
		kind.modulate = CardKind.color_of(CardKind.of(data)).lerp(Color.WHITE, 0.35)
		head.add_child(kind)


func _label(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label
