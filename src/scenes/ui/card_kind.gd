class_name CardKind
extends RefCounted
## What sort of ability card this is, so that the player tells them apart at a glance: damage, a buff, a hex, healing or
## something else. Every kind has a color (Palette `card_*`). CardFace, CardTile and BattleHand color the
## whole card with frame().

const DAMAGE := &"damage"
const BUFF := &"buff"
const HEX := &"hex"
const HEAL := &"heal"
const OTHER := &"other" ## Drawing cards.
const TINT := 0.22 ## Share of the color in the card's ground: enough to see, dark enough to read on.
const STRIP := 4 ## Width of the strip at the left edge.
const EDGE := 2
const CHOSEN_EDGE := 3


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


## The ground and edge of a card. `is_chosen`: the card being aimed has a thick pale edge.
static func frame(kind: StringName, is_chosen := false) -> StyleBoxFlat:
	var color := color_of(kind)
	var box := StyleBoxFlat.new()
	box.anti_aliasing = false
	box.bg_color = Palette.shared().menu_panel.lerp(color, TINT)
	box.border_color = Palette.shared().menu_text if is_chosen else color
	box.set_border_width_all(CHOSEN_EDGE if is_chosen else EDGE)
	box.border_width_left = STRIP
	box.content_margin_left = 8.0
	box.content_margin_right = 6.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 3.0
	return box
