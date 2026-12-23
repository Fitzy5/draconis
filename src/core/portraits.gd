class_name Portraits
extends RefCounted
## Finds the portrait of a unit (M11-T7). Pass the `portrait` field of a UnitTypeData or UnitData.
## A unit with no portrait, or with a path that does not load, gets the generic one.

const GENERIC := "res://art/portraits/generic.png"


## `portrait` when there is a resource at that path, else GENERIC.
static func path_for(portrait: String) -> String:
	if portrait.is_empty() or not ResourceLoader.exists(portrait):
		return GENERIC
	return portrait


## The texture to draw. Never null as long as GENERIC is in the project.
static func load_for(portrait: String) -> Texture2D:
	var texture := ResourceLoader.load(path_for(portrait)) as Texture2D
	if texture == null:
		texture = ResourceLoader.load(GENERIC) as Texture2D
	return texture
