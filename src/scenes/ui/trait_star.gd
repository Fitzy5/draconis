class_name TraitStar
extends TextureRect
## The star that marks a trait wherever the player meets one; its color is the rarity. Texts with no room for a picture
## start with UnitSheet.STAR instead.

const STAR: Texture2D = preload("res://art/ui/icons/trait.png")
const BUTTON_COLORS: Array[StringName] = [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color",
	&"icon_hover_pressed_color", &"icon_focus_color"]


static func create(rarity: StringName) -> TraitStar:
	var star := TraitStar.new()
	star.name = "TraitStar"
	star.texture = STAR
	star.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	star.modulate = color_of(rarity)
	return star


## Puts the star over the text of a button.
static func put_on(button: Button, rarity: StringName) -> void:
	button.icon = STAR
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	for color_name in BUTTON_COLORS:
		button.add_theme_color_override(color_name, color_of(rarity))


static func color_of(rarity: StringName) -> Color:
	return Palette.color(StringName("rarity_%s" % rarity))
