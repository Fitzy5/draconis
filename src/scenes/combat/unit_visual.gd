class_name UnitVisual
extends RefCounted
## How one unit attacks on the field (M18-T6, ROADMAP 4c.9): the clips, the moment they land and what appears there,
## read from its UnitLook. A shooter striking in melee chops, and lands a small thud. Display only.

const SHOOTER_MELEE_EFFECT := "res://src/scenes/combat/effects/hit_thud.tscn"
const CRIT_EFFECT := "res://src/scenes/combat/effects/hit_crit.tscn"
const SWEEP_EFFECT := "res://src/scenes/combat/effects/hit_sweep.tscn" ## Around a unit that hits all its neighbours.

var type: UnitTypeData
var look: UnitLook ## Null when the unit has no file in data/visuals.


static func of(unit_type: UnitTypeData) -> UnitVisual:
	var visual := UnitVisual.new()
	visual.type = unit_type
	visual.look = Visuals.shared().units.get_by_id(unit_type.id) as UnitLook
	return visual


## The clip of a blow. A shooter has its own for melee.
func melee_clip(model: ModelLibrary.UnitModel) -> StringName:
	if type.shots > 0 and model.has_clip(UnitLook.CLIP_ATTACK_MELEE):
		return UnitLook.CLIP_ATTACK_MELEE
	return UnitLook.CLIP_ATTACK


## Share of the attack clip at which the blow lands or the shot leaves.
func strike_at(clip: StringName) -> float:
	if clip == UnitLook.CLIP_ATTACK_MELEE or look == null:
		return 0.45
	return look.strike_at


func melee_effect() -> String:
	if type.shots > 0:
		return SHOOTER_MELEE_EFFECT
	return look.hit_effect if look != null else ""


func strikes() -> int:
	return look.strikes if look != null and type.shots == 0 else 1


func projectile() -> ProjectileLook:
	return Visuals.shared().projectiles.get_by_id(look.projectile) as ProjectileLook if look != null else null
