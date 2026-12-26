class_name FilterSoftening
extends Resource
## How much of the player's look (ScreenLook) is left where everything is small and seen from far away: the map
## (`data/visuals/map_softening.tres`, unless the look has its own). Each number is multiplied with the value of the same name, so every ready-made look
## and every slider still changes the map.

@export_range(0.1, 1.0) var pixel_size := 1.0
@export_range(0.0, 1.0) var smear := 1.0
@export_range(0.0, 1.0) var darkness := 1.0
@export_range(0.0, 1.0) var muted := 1.0
@export_range(0.5, 4.0) var colors := 1.0


func apply_to(look: ScreenLook, value: StringName) -> float:
	return clampf(look.get(value) * get(value), ScreenLook.VALUES[value].x, ScreenLook.VALUES[value].y)
