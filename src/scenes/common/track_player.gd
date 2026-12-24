class_name TrackPlayer
extends Node
## Plays one long track at a time (music or background noise) and crossfades to the next one. The Audio autoload has
## two, so tracks outlive the scenes. A track that does not loop by itself crossfades into its next take or its start.

const LONGEST_STEP := 0.1 ## Seconds of fade per frame at most: loading a scene must not cut a fade short.


class Voice:
	var look: SoundLook
	var take: int
	var player: AudioStreamPlayer
	var level := 0.0 ## 0 silent to 1 full.


var fade := 1.0 ## Seconds from one track to the next.
var gain := 1.0 ## Volume factor of everything here; changes smoothly.
var gain_fade := 1.0 ## Seconds for `gain` to go from 0 to 1.

var _gain_now := 1.0
var _voices: Array[Voice] = [] ## The current track and those still fading out, oldest first.
var _current: Voice = null
var _stopped_at: Dictionary[StringName, float] = {} ## Seconds, for looks with `resumes`.
var _last_take: Dictionary[StringName, int] = {}


## Id of the track that is playing or fading in, &"" when there is none.
func get_current_id() -> StringName:
	return _current.look.id if _current != null else &""


## Crossfades to this track. The one already playing goes on untouched.
func play(look: SoundLook) -> void:
	if get_current_id() == look.id:
		return
	_current = null
	if look.resumes:
		for voice in _voices:
			if voice.look.id == look.id:
				_current = voice # still fading out: turn it up again
		if _current != null:
			return
		_start(look, _last_take.get(look.id, 0), _stopped_at.get(look.id, 0.0))
	else:
		_start(look, _next_take(look), 0.0)


## Fades out to silence.
func stop() -> void:
	_current = null


func _process(delta: float) -> void:
	var step := minf(delta, LONGEST_STEP)
	_gain_now = move_toward(_gain_now, gain, step / gain_fade)
	if _current != null and _is_ending(_current):
		_start(_current.look, _next_take(_current.look), 0.0)
	for voice: Voice in _voices.duplicate():
		voice.level = move_toward(voice.level, 1.0 if voice == _current else 0.0, step / fade)
		if voice != _current and voice.level <= 0.0:
			_remove(voice)
		else:
			_apply_volume(voice)


func _next_take(look: SoundLook) -> int:
	return (_last_take.get(look.id, -1) + 1) % look.takes.size()


## Makes this the current track. Without its file there is no current track.
func _start(look: SoundLook, take: int, from: float) -> void:
	_current = null
	_last_take[look.id] = take
	var stream := look.load_take(take)
	if stream == null:
		return
	var voice := Voice.new()
	voice.look = look
	voice.take = take
	voice.player = AudioStreamPlayer.new()
	voice.player.stream = stream
	voice.player.bus = look.bus
	add_child(voice.player)
	_apply_volume(voice)
	voice.player.play(from)
	_voices.append(voice)
	_current = voice


func _is_ending(voice: Voice) -> bool:
	var length := voice.player.stream.get_length()
	if length <= 0.0:
		return false
	if not voice.player.playing:
		return true
	return not voice.look.loops and voice.player.get_playback_position() >= length - minf(fade, length / 2.0)


func _apply_volume(voice: Voice) -> void:
	# A quarter sine keeps two crossfading tracks together as loud as one.
	voice.player.volume_linear = sin(voice.level * PI / 2.0) * db_to_linear(voice.look.volume_db) * _gain_now


func _remove(voice: Voice) -> void:
	if voice.look.resumes and get_current_id() != voice.look.id:
		_stopped_at[voice.look.id] = voice.player.get_playback_position()
	_voices.erase(voice)
	voice.player.queue_free()
