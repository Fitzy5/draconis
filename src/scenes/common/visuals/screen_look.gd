class_name ScreenLook
extends Resource
## One setting of the filter over the 3D view (WorldFilter): how pixelated, smeared, dark and short of colors it is.
## The files in `data/visuals/screen_looks/<id>.tres` are the ready-made ones on the Look panel, in the order of `order`.

## The properties a slider changes, with the ends of its range.
const VALUES: Dictionary[StringName, Vector2] = {
	&"pixel_size": Vector2(1, 16),
	&"smear": Vector2(0, 100),
	&"darkness": Vector2(0, 100),
	&"colors": Vector2(2, 32),
}

@export var id: StringName
@export var display_name := ""
@export var order := 0
@export_range(1, 16) var pixel_size := 4.0 ## Side of a pixel in a window 720 high; it grows with the window. 1 = sharp.
@export_range(0, 100) var smear := 40.0 ## How far the paint is dragged, in percent. 0 = not at all.
@export_range(0, 100) var darkness := 40.0 ## 0 = as bright as the scene, 100 = almost black.
@export_range(2, 32) var colors := 8.0 ## Shades each of red, green and blue can have.


func copy_values(other: ScreenLook) -> void:
	for value in VALUES:
		set(value, other.get(value))


func has_same_values(other: ScreenLook) -> bool:
	return VALUES.keys().all(func(value: StringName) -> bool: return is_equal_approx(get(value), other.get(value)))
