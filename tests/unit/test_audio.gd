extends GutTest
# M21-T1: every sound in data/audio can be played, and a bad id or a missing file is silent with one warning.

const DATA_DIR := "res://data/audio"
const AudioScript := preload("res://src/autoload/audio.gd")


func test_every_id_in_data_audio_loads():
	for problem in Audio.sounds.errors + Audio.music.errors + Audio.ambience.errors:
		fail_test(problem)
	var looks := Audio.sounds.get_all() + Audio.music.get_all() + Audio.ambience.get_all()
	var files := 0
	for folder in DirAccess.get_directories_at(DATA_DIR):
		files += DirAccess.get_files_at(DATA_DIR.path_join(folder)).size()
	assert_gt(files, 0, "data/audio has sounds")
	assert_eq(looks.size(), files, "every file in the folders of data/audio is a sound")
	for look: SoundLook in looks:
		assert_ne(AudioServer.get_bus_index(look.bus), -1, "%s: bus '%s' exists" % [look.id, look.bus])
		for take in look.takes.size():
			assert_not_null(look.load_take(take), "%s: %s loads" % [look.id, look.takes[take]])


func test_unknown_id_or_missing_file_is_silent_with_one_warning():
	var audio: Node = add_child_autofree(AudioScript.new())
	var lost := SoundLook.new()
	lost.id = &"lost_file"
	lost.takes = ["res://audio/no_such_file.ogg"]
	audio.sounds.add_resource(lost, SoundLook)
	audio.music.add_resource(lost.duplicate(), SoundLook)
	for time in 3:
		audio.play(&"no_such_id")
		audio.play(&"lost_file")
		audio.play_music(&"no_such_id")
		audio.play_music(&"lost_file")
	assert_push_warning_count(4, "one for each sound and track that cannot be played")
	assert_push_error_count(0)
	assert_engine_error_count(0)
	assert_eq(audio.get_music_id(), &"", "no music")
