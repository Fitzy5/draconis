class_name AudioMix
extends Resource
## The numbers of the whole mix (ROADMAP 4c.10), in `data/audio/mix.tres`. Volumes of single sounds are in their SoundLook.

@export var same_sound_max: int = 0 ## The same sound at most this many times at once; more are left out.
@export var sounds_max: int = 0 ## All sounds together. Jingles always play.
@export var music_fade: float = 0.0 ## Seconds from one music track to the next.
@export var ambience_fade: float = 0.0 ## The same for background noise.
@export var duck_db: float = 0.0 ## Music under a jingle or the pause menu.
@export var quiet_ambience_db: float = 0.0 ## Background noise during a battle.
@export var gain_fade: float = 0.0 ## Seconds to get quieter or back to full volume.


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if same_sound_max < 1 or sounds_max < same_sound_max:
		problems.append("same_sound_max must be at least 1 and sounds_max not below it")
	if music_fade <= 0.0 or ambience_fade <= 0.0 or gain_fade <= 0.0:
		problems.append("music_fade, ambience_fade and gain_fade must be above 0")
	if duck_db > 0.0 or quiet_ambience_db > 0.0:
		problems.append("duck_db and quiet_ambience_db must not be above 0")
	return problems
