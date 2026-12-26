class_name CardKind
extends RefCounted
## What sort of ability card this is, so that the player tells them apart at a glance: damage, a buff, a hex, healing or
## something else. Every kind has a color (Palette `card_*`), an icon (`art/ui/icons/kind_*.png`, white, tinted with the
## color) and a word. CardFace and BattleHand color the whole card with frame().

const DAMAGE := &"damage"
const BUFF := &"buff"
const HEX := &"hex"
const HEAL := &"heal"
const OTHER := &"other" ## Drawing cards.
const NAMES: Dictionary[StringName, String] = {DAMAGE: "Damage", BUFF: "Buff", HEX: "Hex", HEAL: "Healing", OTHER: "Other"}
const TINT := 0.22 ## Share of the color in the card's ground: enough to see, dark enough to read on.
const STRIP := 8 ## Width of the strip at the left edge.
const EDGE := 2
const CHOSEN_EDGE := 4


static func of(card: CardData) -> StringName:
	match card.effect:
		Ids.EFFECT_DAMAGE:
			return DAMAGE
		Ids.EFFECT_HEAL:
			return HEAL
		Ids.EFFECT_DRAW:
			return OTHER
	return HEX if card.target == Ids.TARGET_ENEMY or card.target == Ids.TARGET_ALL_ENEMIES else BUFF


static func color_of(kind: StringName) -> Color:
	return Palette.color(StringName("card_%s" % kind))


static func icon(kind: StringName) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = "Kind"
	rect.texture = load("res://art/ui/icons/kind_%s.png" % kind) as Texture2D
	rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.modulate = color_of(kind)
	return rect


## The ground and edge of a card. `is_chosen`: the card being aimed has a thick pale edge.
static func frame(kind: StringName, is_chosen := false) -> StyleBoxFlat:
	var color := color_of(kind)
	var box := StyleBoxFlat.new()
	box.anti_aliasing = false
	box.bg_color = Palette.shared().menu_panel.lerp(color, TINT)
	box.border_color = Palette.shared().menu_text if is_chosen else color
	box.set_border_width_all(CHOSEN_EDGE if is_chosen else EDGE)
	box.border_width_left = STRIP
	box.content_margin_left = 14.0
	box.content_margin_right = 10.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 6.0
	return box
