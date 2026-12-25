class_name FireLight
extends OmniLight3D
## The warm light of a fire, torch or lantern, in the palette's color. Put it at the flame and set energy and range there.


func _init() -> void:
	light_color = Palette.shared().torch_light
