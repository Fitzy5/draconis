class_name CardTile
extends PanelContainer
## A card as small as it gets, wherever the player owns or buys cards: its picture in the color of its kind, the mana cost on one
## corner, the number of copies on another, and what it does in icons (Glyph.effect) under it. The name and the rules text are
## the tooltip.

const BADGE := 18.0
const LOCKED_TINT := Color(0.5, 0.5, 0.55)

var picture: TextureRect
var brief: IconLine
var lines: VBoxContainer ## Callers put a price button under the rest.


## `card` may be null (an id missing from the catalog). `power`: the Ability Power that sizes the effect.
static func create(card: CardData, display_name: String, power: int) -> CardTile:
	var tile := CardTile.new()
	tile._build(card, display_name, power)
	return tile


## How many copies there are, on the lower corner of the picture.
func add_count(text: String) -> void:
	var badge := corner_badge("Count", text, &"")
	picture.add_child(badge)
	badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT, true)
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	badge.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Cannot be used yet: dark, with a lock. `reason` goes to the tooltip.
func lock(reason: String) -> void:
	picture.modulate = LOCKED_TINT
	brief.show_text(Glyph.LOCK + " " + brief.plain)
	add_hint(reason)


func add_hint(text: String) -> void:
	tooltip_text += "\n" + UnitSheet.break_lines(text)


## A number on a dark ground, for the corners of a picture.
static func corner_badge(node_name: String, text: String, variation: StringName) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.name = node_name + "Badge"
	badge.custom_minimum_size = Vector2(BADGE, BADGE)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ground := StyleBoxFlat.new()
	ground.bg_color = Palette.shared().menu_back
	ground.content_margin_left = 3.0
	ground.content_margin_right = 2.0
	badge.add_theme_stylebox_override("panel", ground)
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.theme_type_variation = variation
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(label)
	return badge


func _build(card: CardData, display_name: String, power: int) -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS # the wheel still scrolls the list
	theme_type_variation = &"CardFace"
	tooltip_text = display_name
	lines = VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 2)
	add_child(lines)
	picture = CardArt.picture(card)
	lines.add_child(picture)
	brief = IconLine.create("", "Brief")
	brief.mouse_filter = Control.MOUSE_FILTER_IGNORE # the tooltip is that of the card
	brief.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lines.add_child(brief)
	if card == null:
		return
	add_theme_stylebox_override("panel", CardKind.frame(CardKind.of(card)))
	picture.add_child(corner_badge("Cost", str(card.cost), &"CardCost"))
	if card.is_trait():
		var star := TraitStar.create(card.rarity)
		picture.add_child(star)
		star.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 1)
	brief.show_text(Glyph.effect(card, BattleCards.scaled_amount(card, power)))
	tooltip_text += "\n" + UnitSheet.break_lines(UnitSheet.card_text(card, power))
