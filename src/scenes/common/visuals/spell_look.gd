class_name SpellLook
extends Resource
## How one card or unit ability looks (ROADMAP 4c.9): what travels from the caster, what plays on the targets and
## what stays on them while its buff or debuff lasts. One file per card or ability in `data/visuals/spells/<id>.tres`,
## plus `defend.tres` for the Defend order. Card ids and ability ids share the folder, so they must differ.

const DELIVERY_TARGET := &"target" # plays on each target, all at once
const DELIVERY_PROJECTILE := &"projectile" # flies from the caster to the target
const DELIVERY_CHAIN := &"chain" # from the caster to the first target, then from each to the next
const DELIVERY_SKY := &"sky" # falls on each target from above
const DELIVERY_AREA := &"area" # covers the square of an area card
const DELIVERY_CONE := &"cone" # from the caster out to the square
const DELIVERY_CASTER := &"caster" # only on the caster (draw cards)
const DELIVERIES: Array[StringName] = [
	DELIVERY_TARGET, DELIVERY_PROJECTILE, DELIVERY_CHAIN, DELIVERY_SKY, DELIVERY_AREA, DELIVERY_CONE, DELIVERY_CASTER,
]

@export var id: StringName ## Card id, ability id, or &"defend".
@export var delivery: StringName = DELIVERY_TARGET
@export var projectile: StringName = &"" ## ProjectileLook id, for deliveries projectile and chain.
@export_file var effect: String = "" ## Scene played once: on each target, over the square or on the caster.
@export var color: Color = Color.WHITE

@export_group("While it lasts")
## Scene that stays on the unit until the status is removed (for Stall: until the unit's next turn). Empty = none.
@export_file var lasting_effect: String = ""
@export var is_debuff: bool = false ## Debuffs sink and are dark or cold; buffs rise and are warm or bright.


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if not DELIVERIES.has(delivery):
		problems.append("delivery '%s' is not one of %s" % [delivery, DELIVERIES])
	if delivery in [DELIVERY_PROJECTILE, DELIVERY_CHAIN] and projectile == &"":
		problems.append("delivery '%s' needs a projectile" % delivery)
	return problems
