extends Node
## Autoload "Audio": the one place that plays every sound, music track and background noise, by id.
## The ids are the files in `data/audio/` (SoundLook): `music/` and `ambience/` are tracks, all other folders are sounds.
## Sound is only a show: nothing waits for it, it changes no result, and an unknown id or a missing file is silent with
## one warning. It keeps playing while the game is paused and when the scene changes.
##
##   Audio.play(&"hit_slash")                  a sound, once
##   Audio.play_music(&"old_forest")           crossfades; the same id again changes nothing; &"" fades out
##   Audio.play_ambience(&"old_forest", true)  the same for background noise; true = quieter, for battles
##   Audio.set_music_ducked(&"pause", true)    quieter music until the same reason is set to false
##   Audio.attach_loop(&"torch_loop", node)    a loop heard near a Node3D
##   Audio.set_volume(&"music", 0.5)           the player's volume settings (SoundSettings), kept between runs

const DATA_DIR := "res://data/audio"
const MIX_PATH := "res://data/audio/mix.tres"
const MUSIC_GROUP := "music"
const AMBIENCE_GROUP := "ambience"

var mix: AudioMix
var sounds := DataCatalog.new() ## SoundLook by id, from every folder but the two of the tracks.
var music := DataCatalog.new()
var ambience := DataCatalog.new()
var settings := SoundSettings.new()
var settings_path := SoundSettings.PATH ## Tests point this elsewhere.

var _music_player := TrackPlayer.new()
var _ambience_player := TrackPlayer.new()
var _players: Array[AudioStreamPlayer] = [] ## One per sound playing at once; used again when it is over.
var _playing: Dictionary[AudioStreamPlayer, SoundLook] = {} ## What each of them played last.
var _last_take: Dictionary[StringName, int] = {}
var _duck_reasons: Dictionary[StringName, bool] = {}
var _warned: Dictionary[String, bool] = {}
var _rng := Rng.new() ## Its own, never the game's: a sound must not change a result.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.set_seed(Time.get_ticks_usec())
	load_settings()
	mix = load(MIX_PATH) as AudioMix
	for folder in ResourceLoader.list_directory(DATA_DIR):
		if folder.ends_with("/"):
			_catalog_of(folder.trim_suffix("/")).load_dir(DATA_DIR.path_join(folder), SoundLook)
	for problem in sounds.errors + music.errors + ambience.errors + mix.validate():
		push_warning("Audio: %s" % problem)
	_music_player.fade = mix.music_fade
	_ambience_player.fade = mix.ambience_fade
	for player: TrackPlayer in [_music_player, _ambience_player]:
		player.gain_fade = mix.gain_fade
		add_child(player)


## Lets go of what still plays, or the engine reports it as leaked when the game is closed.
func _exit_tree() -> void:
	for player: Node in find_children("*", "AudioStreamPlayer", true, false):
		(player as AudioStreamPlayer).stream = null


func _process(_delta: float) -> void:
	var ducked := not _duck_reasons.is_empty() or _is_jingle_playing()
	_music_player.gain = db_to_linear(mix.duck_db) if ducked else 1.0


## Reads the volume settings and sets the buses from them.
func load_settings() -> void:
	settings = SoundSettings.new()
	settings.load_file(settings_path)
	_apply_settings()


## `id` is a key of SoundSettings.BUSES. Heard at once and saved.
func set_volume(id: StringName, volume: float) -> void:
	settings.volumes[id] = clampf(volume, 0.0, 1.0)
	_keep_settings()


func set_muted(muted: bool) -> void:
	settings.muted = muted
	_keep_settings()


## Plays one of the sound's takes at a slightly random pitch. Left out when too many are playing already.
func play(id: StringName) -> void:
	var look := _find(sounds, id, "sound")
	if look == null or not _has_room(look):
		return
	var stream := look.load_take(_pick_take(look))
	if stream == null:
		return
	var player := _get_free_player()
	_playing[player] = look
	player.stream = stream
	player.bus = look.bus
	player.volume_db = look.volume_db
	player.pitch_scale = _rng.range_float(1.0 - look.pitch_spread, 1.0 + look.pitch_spread)
	player.play()


## Crossfades to this music. The track already playing goes on untouched, and one with `resumes` in its file goes on from
## where it stopped. &"" fades out.
func play_music(id: StringName) -> void:
	_play_track(_music_player, music, id, "music")


## The same for background noise. `quieter` is for battles; it can change while the same noise goes on.
func play_ambience(id: StringName, quieter: bool = false) -> void:
	_ambience_player.gain = db_to_linear(mix.quiet_ambience_db) if quieter else 1.0
	_play_track(_ambience_player, ambience, id, "background noise")


func get_music_id() -> StringName:
	return _music_player.get_current_id()


func get_ambience_id() -> StringName:
	return _ambience_player.get_current_id()


## Makes the music quieter for a reason of the caller's own, until the same reason is set to false. Jingles need no call.
func set_music_ducked(reason: StringName, ducked: bool) -> void:
	if ducked:
		_duck_reasons[reason] = true
	else:
		_duck_reasons.erase(reason)


## A sound that loops at `parent` and fades with distance (`hearing_distance` in its file). It goes away with `parent`.
func attach_loop(id: StringName, parent: Node3D) -> void:
	var look := _find(sounds, id, "sound")
	if look == null:
		return
	var stream := look.load_take(_pick_take(look))
	if stream == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = look.bus
	player.volume_db = look.volume_db
	player.max_distance = look.hearing_distance
	player.autoplay = true
	parent.add_child(player)


func _keep_settings() -> void:
	_apply_settings()
	var error := settings.save_file(settings_path)
	if error != OK:
		push_warning("Audio: could not save %s (%s)" % [settings_path, error_string(error)])


func _apply_settings() -> void:
	for id in SoundSettings.BUSES:
		for bus_name: StringName in SoundSettings.BUSES[id]:
			var bus := AudioServer.get_bus_index(bus_name)
			var volume := settings.volumes[id]
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
			AudioServer.set_bus_mute(bus, volume <= 0.0 or (settings.muted and bus_name == &"Master"))


func _catalog_of(group: String) -> DataCatalog:
	match group:
		MUSIC_GROUP:
			return music
		AMBIENCE_GROUP:
			return ambience
	return sounds


func _find(catalog: DataCatalog, id: StringName, kind: String) -> SoundLook:
	var look := catalog.get_by_id(id) as SoundLook
	if look == null:
		var problem := "Audio: no %s '%s' in %s" % [kind, id, DATA_DIR]
		if not _warned.has(problem):
			_warned[problem] = true
			push_warning(problem)
	return look


## An unknown id fades to silence: better than the music of another place.
func _play_track(player: TrackPlayer, catalog: DataCatalog, id: StringName, kind: String) -> void:
	var look := _find(catalog, id, kind) if id != &"" else null
	if look == null:
		player.stop()
	else:
		player.play(look)


## A random take, never the same one twice in a row.
func _pick_take(look: SoundLook) -> int:
	var count := look.takes.size()
	var take := 0
	if count > 1:
		take = _rng.roll(0, count - 1)
		if take == _last_take.get(look.id, -1):
			take = (take + _rng.roll(1, count - 1)) % count
	_last_take[look.id] = take
	return take


func _has_room(look: SoundLook) -> bool:
	if look.ducks_music:
		return true
	var total := 0
	var same := 0
	for player in _players:
		if player.playing:
			total += 1
			if _playing[player] == look:
				same += 1
	return total < mix.sounds_max and same < mix.same_sound_max


func _get_free_player() -> AudioStreamPlayer:
	for player in _players:
		if not player.playing:
			return player
	var player := AudioStreamPlayer.new()
	add_child(player)
	_players.append(player)
	return player


func _is_jingle_playing() -> bool:
	for player in _players:
		if player.playing and _playing[player].ducks_music:
			return true
	return false
