class_name YardMaterial
extends ShaderMaterial
## Trodden ground in a color of the Palette, for the flat disc under a place on the map: see yard.gdshader.

@export var color_name: StringName = &"road":
	set(value):
		color_name = value
		set_shader_parameter(&"color", Palette.color(value))
@export var radius := 0.5: ## Of the disc's top.
	set(value):
		radius = value
		set_shader_parameter(&"radius", value)


func _init() -> void:
	shader = load("res://src/scenes/overworld/yard.gdshader")
