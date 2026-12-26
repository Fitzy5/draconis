class_name CardArt
extends RefCounted
## The picture of a card (M27-T7): `art/cards/<card id>.png` when there is one, else the sign of its kind of spell in
## `art/cards/signs/`. Pictures are 64x40 pixels, shown at whole multiples of that size (docs/art_guide.md).

const SIZE := Vector2(64, 40)
const FOLDER := "res://art/cards/"
const SIGN_FOLDER := "res://art/cards/signs/"
const SIGN_ANY := &"spell" ## For a card that fits no other sign.


## The texture to draw. `card` may be null (an ability, or an id missing from the catalog).
static func load_for(card: CardData) -> Texture2D:
	if card != null:
		var own := "%s%s.png" % [FOLDER, card.id]
		if ResourceLoader.exists(own):
			return load(own) as Texture2D
	return load("%s%s.png" % [SIGN_FOLDER, sign_for(card)]) as Texture2D


## Which sign tells what a card does: a file name in SIGN_FOLDER.
static func sign_for(card: CardData) -> StringName:
	if card == null:
		return SIGN_ANY
	match card.effect:
		Ids.EFFECT_DAMAGE:
			match card.damage_type:
				Ids.DAMAGE_FIRE:
					return &"fire"
				Ids.DAMAGE_ENERGY:
					return &"lightning"
				Ids.DAMAGE_PIERCING, Ids.DAMAGE_SLASH, Ids.DAMAGE_BLUNT:
					return &"arrows"
		Ids.EFFECT_HEAL:
			return &"heal"
		Ids.EFFECT_DRAW:
			return &"draw"
		Ids.EFFECT_ACT_NOW:
			return &"haste"
		Ids.EFFECT_DELAY:
			return &"slow"
		Ids.EFFECT_MODIFY_INITIATIVE:
			return _up_or_down(card, &"haste", &"slow")
		Ids.EFFECT_DAMAGE_PCT:
			return _up_or_down(card, &"attack_up", &"attack_down")
		Ids.EFFECT_MODIFY_STAT:
			match card.stat:
				Ids.STAT_ATK, Ids.STAT_ATTACK_RANGE, Ids.STAT_DAMAGE_PCT:
					return _up_or_down(card, &"attack_up", &"attack_down")
				Ids.STAT_RESIST:
					return _up_or_down(card, &"defense_up", &"defense_down")
				Ids.STAT_INI, Ids.STAT_MOV:
					return _up_or_down(card, &"haste", &"slow")
	return SIGN_ANY


## A node that shows the picture `times` as large as it is drawn.
static func picture(card: CardData, times := 1) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = "Picture"
	rect.texture = load_for(card)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.custom_minimum_size = SIZE * times
	rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func _up_or_down(card: CardData, up: StringName, down: StringName) -> StringName:
	return up if card.amount >= 0 else down
