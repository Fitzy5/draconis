class_name TermLabel
extends Label
## A name with something to say about it: a skill, a trait, an item. It is underlined, and `words` are its tooltip, only while the
## mouse is on the name itself. Clicks go on to what is under it. Names inside a longer text are the `terms` of IconLine.

const LINE_ALPHA := 0.55

@export_multiline var words := "": ## What it does. Empty: a plain label.
	set(value):
		words = value
		tooltip_text = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS


static func create(new_text: String, new_words := "", node_name := "Name") -> TermLabel:
	var label := TermLabel.new()
	label.name = node_name
	label.text = new_text
	label.words = new_words
	return label


func _has_point(point: Vector2) -> bool:
	return _get_text_rect().has_point(point)


func _draw() -> void:
	if words.is_empty():
		return
	var rect := _get_text_rect()
	var y := rect.position.y + get_theme_font("font").get_ascent(get_theme_font_size("font_size")) + 2.0
	draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), Color(get_theme_color("font_color"), LINE_ALPHA), 1.0)


## Where the letters are; the label may be wider.
func _get_text_rect() -> Rect2:
	var font := get_theme_font("font")
	var letters := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size"))
	letters.x = minf(letters.x, size.x)
	var at := Vector2.ZERO
	if horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		at.x = (size.x - letters.x) / 2.0
	if vertical_alignment == VERTICAL_ALIGNMENT_CENTER:
		at.y = (size.y - letters.y) / 2.0
	return Rect2(at.floor(), letters)
