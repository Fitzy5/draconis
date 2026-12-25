class_name ProjectileLook
extends Resource
## One kind of projectile (arrow, fire ball, lightning), used by shots (UnitLook.projectile) and by spells
## (SpellLook.projectile). One file per kind in `data/visuals/projectiles/<id>.tres`. The one projectile scene
## (M18-T6) is set up from it.

@export var id: StringName
@export_file var scene: String = "" ## What flies, pointing along +z. Empty = a glowing square.
@export var color_name: StringName = &"magic_physical" ## Trail and glow: name of a color in data/visuals/palette.tres.
@export var core_color_name: StringName = &"" ## Its bright middle. Empty = a paler `color`.
@export var metres_per_second: float = 0.0 ## Above 0, or 0 for one that is there at once (lightning).
@export var arc: float = 0.0 ## Height of the curve as a share of the distance; 0 = straight.
@export_file var trail: String = "" ## Particle scene that follows it. Empty = none.
@export_file var burst: String = "" ## Scene played where it lands. Empty = none.

## Sound ids (data/audio). Empty = silent. A spell plays launch and land only where its SpellLook names no sound.
@export var draw_sound: StringName = &"" ## As the shooter starts to draw.
@export var launch_sound: StringName = &""
@export var land_sound: StringName = &""

var color: Color:
	get:
		return Palette.color(color_name)
var core_color: Color:
	get:
		return Palette.color(core_color_name) if core_color_name != &"" else GlowShapes.core(color)


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if metres_per_second < 0.0 or arc < 0.0:
		problems.append("metres_per_second and arc must not be negative (got %s, %s)" % [metres_per_second, arc])
	for used in [color_name, core_color_name]:
		if used != &"" and not Palette.has_color(used):
			problems.append("the palette has no color '%s'" % used)
	return problems
