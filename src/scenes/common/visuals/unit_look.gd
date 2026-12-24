class_name UnitLook
extends Resource
## How one unit type looks and moves in 3D (ROADMAP 4c.3, 4c.9). One file per unit type in
## `data/visuals/units/<unit id>.tres`. Display only: nothing under src/core reads it.
## Every field may be left out: no model = the PrimitiveModels figure, no clip = the move is played by code,
## no projectile = a melee swing. So a missing file or animation never stops a battle.

# What a clip is for. `clips` maps these to animation names.
const CLIP_IDLE := &"idle"
const CLIP_WALK := &"walk" # flying units: the flying clip
const CLIP_ATTACK := &"attack"
const CLIP_ATTACK_DRAW := &"attack_draw" # played before `attack` (drawing the bow)
const CLIP_ATTACK_MELEE := &"attack_melee" # a shooter fighting in melee
const CLIP_HIT := &"hit"
const CLIP_DEATH := &"death"
const CLIP_DEFEND := &"defend"
const CLIP_CAST := &"cast"
const CLIPS: Array[StringName] = [
	CLIP_IDLE, CLIP_WALK, CLIP_ATTACK, CLIP_ATTACK_DRAW, CLIP_ATTACK_MELEE, CLIP_HIT, CLIP_DEATH, CLIP_DEFEND, CLIP_CAST,
]

@export var id: StringName ## Unit type id (data/units).

@export_group("Model")
@export_file var model: String = "" ## Scene (.glb, .gltf, .fbx or .tscn) standing on y = 0 and facing +z.
@export var scale: float = 1.0 ## For a 1x1 footprint; champions are 1.15.
@export_range(-180.0, 180.0) var turn_degrees: float = 0.0 ## Turns a model that does not face +z.
@export var tint: Color = Color.WHITE ## Multiplied with the model's own colours.
@export_file var texture: String = "" ## Replaces the model's texture (the white robes of Acolyte and Cleric).
@export var held: Dictionary[StringName, String] = {} ## Bone name -> scene attached to it (weapon, shield, staff).
@export_file var mount: String = "" ## Scene the unit rides (the commander's horse).
@export var mount_scale: float = 1.0
@export var mount_clips: Dictionary[StringName, StringName] = {} ## CLIP_ id -> animation name of the mount.
@export var seat: Vector3 = Vector3.ZERO ## Where the rider's feet go, in the unit's space.
@export var gold_trim: bool = false ## Gold belt and shoulder pieces: the champion of a stack unit.

@export_group("Animation")
@export var clip_sources: Array[String] = [] ## Scenes the clips are taken from when the model has none of its own.
@export var clips: Dictionary[StringName, StringName] = {} ## CLIP_ id -> animation name.
## Ground the walk clip covers at speed 1 by a 1x1 unit on a tile of 1 world unit, so feet do not slide. 0 = not set.
@export var walk_metres_per_second: float = 0.0

@export_group("Attack")
@export var strike_at: float = 0.5 ## Share of the attack clip (0..1) at which the weapon lands or the shot leaves.
@export var strikes: int = 1 ## Swings shown per attack (2 = two quick slashes). Only a show: the damage is one number.
@export var projectile: StringName = &"" ## ProjectileLook id, for shots. Empty = none.
@export_file var hit_effect: String = "" ## Scene played on the target when a melee attack lands.

## Sound ids (data/audio, played by Audio). Empty = silent. What a melee blow sounds like when it lands is the `sound`
## of its hit effect, and a shot's sounds are in its ProjectileLook.
@export_group("Sound")
@export var step_sound: StringName = &"" ## Once per tile walked, or per wing beat for a flyer.
@export var attack_sound: StringName = &"" ## The swing of a melee attack, also a shooter's.
@export var attack_voice: StringName = &"" ## A cry with every attack, melee or shot. Empty for people.
@export var hurt_sound: StringName = &""
@export var death_sound: StringName = &""


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if scale <= 0.0:
		problems.append("scale must be above 0 (got %s)" % scale)
	if strike_at < 0.0 or strike_at > 1.0:
		problems.append("strike_at must be 0 to 1 (got %s)" % strike_at)
	if strikes < 1:
		problems.append("strikes must be at least 1 (got %d)" % strikes)
	for clip: StringName in clips:
		if not CLIPS.has(clip):
			problems.append("clips: '%s' is not one of %s" % [clip, CLIPS])
	return problems
