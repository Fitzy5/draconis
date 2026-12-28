class_name SpellLook
extends Resource
## How one card or unit ability looks (ROADMAP 4c.9): what travels from the caster and what plays on the targets. One file per card
## or ability in `data/visuals/spells/<id>.tres`. Nothing stays on a unit while a buff or debuff lasts: that is on its stat card.
## Card ids and ability ids share the folder, so they must differ.

const DELIVERY_TARGET := &"target" # plays on each target, all at once
const DELIVERY_PROJECTILE := &"projectile" # flies from the caster to the target
const DELIVERY_CHAIN := &"chain" # from the caster to the first target, then from each to the next
const DELIVERY_SKY := &"sky" # falls on each target from above
const DELIVERY_AREA := &"area" # covers the tiles of an area card
const DELIVERY_CONE := &"cone" # from the caster out to the area
const DELIVERY_CASTER := &"caster" # only on the caster (draw cards)
const DELIVERIES: Array[StringName] = [
	DELIVERY_TARGET, DELIVERY_PROJECTILE, DELIVERY_CHAIN, DELIVERY_SKY, DELIVERY_AREA, DELIVERY_CONE, DELIVERY_CASTER,
]

const SOUND_BUFF := &"buff_generic"
const SOUND_DEBUFF := &"debuff_generic"

@export var id: StringName ## Card id or ability id.
@export var delivery: StringName = DELIVERY_TARGET
@export var projectile: StringName = &"" ## ProjectileLook id, for deliveries projectile and chain.
@export_file var effect: String = "" ## Scene played once: on each target, over the area or on the caster.
@export var color_name: StringName = &"magic_physical" ## Name of a color in data/visuals/palette.tres.

## Sound ids (data/audio), after the caster's own cast sound. Each is heard once, however many units are hit; only a
## chain lands with a sound at every jump. Empty = the default of get_launch_sound() and get_land_sound().
@export var launch_sound: StringName = &"" ## As the spell leaves the caster.
@export var land_sound: StringName = &"" ## As it reaches its first target, or the buff or debuff settles.

@export var leaves_status: bool = false ## It gives a buff or debuff that lasts, and sounds like one.
@export var is_debuff: bool = false


var color: Color:
	get:
		return Palette.color(color_name)


## The projectile's own launch sound when the spell names none.
func get_launch_sound(shot: ProjectileLook) -> StringName:
	return shot.launch_sound if launch_sound == &"" and shot != null else launch_sound


## The projectile's own landing sound when the spell names none; without a projectile, the common sound of a buff or
## debuff.
func get_land_sound(shot: ProjectileLook) -> StringName:
	if land_sound != &"":
		return land_sound
	if shot != null:
		return shot.land_sound
	if not leaves_status:
		return &""
	return SOUND_DEBUFF if is_debuff else SOUND_BUFF


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if not DELIVERIES.has(delivery):
		problems.append("delivery '%s' is not one of %s" % [delivery, DELIVERIES])
	if delivery in [DELIVERY_PROJECTILE, DELIVERY_CHAIN] and projectile == &"":
		problems.append("delivery '%s' needs a projectile" % delivery)
	if not Palette.has_color(color_name):
		problems.append("the palette has no color '%s'" % color_name)
	return problems
