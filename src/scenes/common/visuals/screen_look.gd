class_name ScreenLook
extends Resource
## One setting of the filter over the 3D view (WorldFilter): how pixelated, smeared, dark, muted and short of
## colors it is.
## The files in `data/visuals/screen_looks/<id>.tres` are the ready-made ones on the Look panel, in the order of `order`.

## The properties a slider changes, with the ends of its range.
const VALUES: Dictionary[StringName, Vector2] = {
	&"pixel_size": Vector2(1, 16),
	&"smear": Vector2(0, 100),
	&"darkness": Vector2(0, 100),
	&"muted": Vector2(0, 100),
	&"colors": Vector2(2, 48),
}

@export var id: StringName
@export var display_name := ""
@export var order := 0
@export_range(1, 16) var pixel_size := 4.0 ## Side of a pixel in a window 720 high; it grows with the window: 1 is two real ones at 1440p.
@export_range(0, 100) var smear := 40.0 ## How far the paint is dragged, in percent. 0 = not at all.
@export_range(0, 100) var darkness := 40.0 ## 0 = as bright as the scene, 100 = almost black.
@export_range(0, 100) var muted := 0.0 ## 0 = the colors of the scene, 100 = gray.
@export_range(2, 48) var colors := 8.0 ## Shades from black to white.
@export_range(0.0, 1.0) var character_smear := 0.2 ## Share of the smear that is left on characters.
@export var map_softening: FilterSoftening ## What the map keeps of this look. Empty: `data/visuals/map_softening.tres`.


## Also takes the id, the softening and the share of the characters, which stay when a slider is moved afterwards.
func copy_values(other: ScreenLook) -> void:
	id = other.id
	map_softening = other.map_softening
	character_smear = other.character_smear
	for value in VALUES:
		set(value, other.get(value))


func has_same_values(other: ScreenLook) -> bool:
	return VALUES.keys().all(func(value: StringName) -> bool: return is_equal_approx(get(value), other.get(value)))

