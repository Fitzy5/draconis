class_name SoundLook
extends Resource
## One sound, music track or background noise: its files, volume and bus. One file per id in `data/audio/<group>/<id>.tres`
## (fields in data/README.md, "Audio"). Played by the Audio autoload, which is the only reader. Display only.
## To swap a sound, replace the file in `audio/` or point `takes` at another one; no code changes.

const BUS_MUSIC := &"Music"
const BUS_EFFECTS := &"Effects"
const BUS_INTERFACE := &"Interface"
const BUS_BACKGROUND := &"Background"
const BUSES: Array[StringName] = [BUS_MUSIC, BUS_EFFECTS, BUS_INTERFACE, BUS_BACKGROUND]

@export var id: StringName
## Paths of the files. A sound plays one of them at random; a track takes them in turns. Paths, not streams, so that a
## missing file is only silent and music is not read before it is needed.
@export_file("*.ogg", "*.mp3", "*.wav") var takes: Array[String] = []
@export var bus: StringName = BUS_EFFECTS
@export var volume_db: float = 0.0
@export var pitch_spread: float = 0.0 ## Sounds: up to this share higher or lower each time (0.05 = 5%).
@export var ducks_music: bool = false ## Jingles: the music is quieter while it plays, and it is never left out.
## The file was made to loop without a seam. A track that was not crossfades into its next take, or its own start.
@export var loops: bool = false
@export var resumes: bool = false ## Tracks: goes on from where it stopped instead of starting over.
@export var hearing_distance: float = 0.0 ## Sounds put in the world (Audio.attach_loop): silent beyond this, in metres.

var _warned := false


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if takes.is_empty():
		problems.append("takes is empty")
	if not BUSES.has(bus):
		problems.append("bus '%s' is not one of %s" % [bus, BUSES])
	if pitch_spread < 0.0 or pitch_spread >= 1.0:
		problems.append("pitch_spread must be 0 or more and below 1 (got %s)" % pitch_spread)
	if hearing_distance < 0.0:
		problems.append("hearing_distance must not be negative (got %s)" % hearing_distance)
	return problems


## The stream of one take, or null when its file is missing (one warning per look).
func load_take(index: int) -> AudioStream:
	var path := takes[index]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		if not _warned:
			_warned = true
			push_warning("Audio: '%s' stays silent, no sound file at '%s'" % [id, path])
		return null
	if stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.set("loop", loops)
	return stream
