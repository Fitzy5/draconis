class_name StarRow
extends HBoxContainer
## The stars of an encounter (ROADMAP 4d.4): one gold star per tier, the missing ones dark. Used by the encounter panel
## and the map tooltip.

const STAR: Texture2D = preload("res://art/ui/icons/star.png")
const EMPTY_COLOR := Color(0.35, 0.35, 0.4) ## Tint of a star the encounter does not have.


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 2)
	for index in EncounterData.MAX_STARS:
		var star := TextureRect.new()
		star.texture = STAR
		star.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(star)


func show_stars(count: int) -> void:
	for index in get_child_count():
		(get_child(index) as TextureRect).modulate = Color.WHITE if index < count else EMPTY_COLOR
