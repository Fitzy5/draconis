extends GutTest

const PATH := "user://test_settings.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(PATH)
	Audio.settings_path = SoundSettings.PATH
	Audio.load_settings()


func test_settings_are_back_after_a_reload_and_set_the_buses() -> void:
	Audio.settings_path = PATH
	Audio.load_settings()
	Audio.set_volume(&"effects", 0.5)
	Audio.set_volume(&"music", 0.0)
	Audio.set_muted(true)

	Audio.load_settings()

	assert_eq(Audio.settings.volumes[&"effects"], 0.5)
	for bus_name: String in ["Effects", "Interface"]:
		assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus_name)), linear_to_db(0.5), 0.01)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "0 is silent")
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")))


func test_a_bad_value_keeps_the_default() -> void:
	var config := ConfigFile.new()
	config.set_value(SoundSettings.SECTION, "master", "loud")
	config.set_value(SoundSettings.SECTION, "music", 7.0)
	config.save(PATH)
	var settings := SoundSettings.new()

	settings.load_file(PATH)

	assert_eq(settings.volumes[&"master"], 1.0)
	assert_eq(settings.volumes[&"music"], 1.0)
	assert_false(settings.muted)
