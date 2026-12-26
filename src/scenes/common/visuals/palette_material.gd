class_name PaletteMaterial
extends StandardMaterial3D
## A rough material in a color of the Palette, for scenes that build things from simple shapes: they name the color
## (`color_name = &"wood"`) instead of writing one. The editor shows it white, since the palette is read in the game.

@export var color_name: StringName:
	set(value):
		color_name = value
		albedo_color = Palette.color(value)
@export var glows := false: ## Full color whatever the light: flames, lanterns.
	set(value):
		glows = value
		shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if value else BaseMaterial3D.SHADING_MODE_PER_PIXEL


func _init() -> void:
	roughness = 1.0
