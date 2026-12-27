class_name TraitStar
extends TextureRect
## The star that marks a trait wherever the player meets one; its color is the rarity. Texts with no room for a picture
## start with UnitSheet.STAR instead.

const STAR: Texture2D = preload("res://art/ui/icons/trait.png")


static func create(rarity: StringName) -> TraitStar:
	var star := TraitStar.new()
	star.name = "TraitStar"
	star.texture = STAR
	star.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	star.modulate = color_of(rarity)
	return star


static func color_of(rarity: StringName) -> Color:
	return Palette.color(StringName("rarity_%s" % rarity))
