class_name DeckPile
extends Control
## The commander's cards that are not in the hand, left of it: their backs and how many they are, used ones too, because they are
## shuffled in again. It stays on the screen between the commander's turns, so that everybody sees where the hand comes from.
## BattleHand lets the cards fly out of it and back. An empty place keeps its outline.

const EDGE := 2
const SHEETS := 3 ## Cards drawn under each other at most.
const SHEET_STEP := Vector2(3.0, -3.0)

var shown_count := -1 ## Cards on the badge.
var _sheets: Array[Panel] = []
var _badge := Label.new()
var _bump: Tween


## The back of a card, as big as its parent.
static func make_back() -> Panel:
	var box := StyleBoxFlat.new()
	box.anti_aliasing = false
	box.bg_color = Palette.shared().menu_raised
	box.border_color = Palette.shared().menu_accent
	box.set_border_width_all(EDGE)
	var back := Panel.new()
	back.name = "Back"
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_theme_stylebox_override("panel", box)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sign_label := Label.new()
	sign_label.text = Glyph.CARDS
	sign_label.add_theme_font_size_override("font_size", 40)
	sign_label.add_theme_color_override("font_color", Palette.shared().menu_accent)
	sign_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sign_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.add_child(sign_label)
	return back


func _ready() -> void:
	pivot_offset = size * 0.5
	var place := make_back()
	place.modulate.a = 0.3
	add_child(place)
	for i in SHEETS:
		var sheet := make_back()
		add_child(sheet)
		sheet.position = SHEET_STEP * i
		_sheets.append(sheet)
	_badge.name = "Count"
	_badge.theme_type_variation = &"HintLabel"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_badge)
	_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_badge.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Shows the pile of this battle. Hidden without a deck and once the commander has fallen.
func show_state(state: BattleState) -> void:
	visible = state.deck != null and state.deck.size() > 0 and not state.is_battle_over and not state.is_commander_down()
	if not visible:
		return
	tooltip_text = "Deck: %d cards to draw, %d used ones that are shuffled in again after them\n%s draws %d cards every turn" % [
		state.deck.draw_pile.size(), state.deck.discard_pile.size(), state.commander.type.display_name,
		state.commander.get_hand_size(state.rules)]
	show_count(count_of(state.deck))


static func count_of(deck: Deck) -> int:
	return deck.draw_pile.size() + deck.discard_pile.size()


func show_count(count: int) -> void:
	shown_count = count
	_badge.text = str(count)
	for i in SHEETS:
		_sheets[i].visible = count > i


## A card leaves the pile.
func take_one() -> void:
	show_count(maxi(shown_count - 1, 0))
	if _bump != null:
		_bump.kill()
	scale = Vector2(1.12, 1.12)
	_bump = create_tween()
	_bump.set_ignore_time_scale(true)
	_bump.tween_property(self, "scale", Vector2.ONE, 0.12)
