class_name StatBar
extends ProgressBar
## A slim bar with its icon and numbers written on it: hit points, stamina, mana.

const SIZE := Vector2(116, 18)

@export var glyph_name := "HP" ## The constant of Glyph in front of the numbers.
@export var fill_color: StringName = &"card_damage" ## A color of the palette.

var plain := "" ## What is written on it.
var _fill := StyleBoxFlat.new()
var _label := Label.new()


func _init() -> void:
	show_percentage = false
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_PASS
	_fill.anti_aliasing = false
	_fill.set_border_width_all(2)
	_fill.border_color = Color.TRANSPARENT
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func _ready() -> void:
	add_theme_stylebox_override("fill", _fill)
	set_fill(Palette.color(fill_color))


## Dimmed, so that the numbers on it stay readable.
func set_fill(color: Color) -> void:
	_fill.bg_color = color.darkened(0.45)


## `now` as it should be read: "12", "17.6".
func show_amount(amount: float, most: float, now := "") -> void:
	max_value = maxf(most, 0.001)
	step = 0.0
	value = amount
	var icon: String = Glyph.BY_NAME[glyph_name]
	plain = "%s %s/%d" % [icon, now if now != "" else str(roundi(amount)), roundi(most)]
	_label.text = plain
	tooltip_text = Glyph.MEANINGS[icon]
