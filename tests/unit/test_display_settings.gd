extends GutTest

const PATH := "user://test_display_settings.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(PATH)


func test_the_resolutions_fit_the_screen_and_the_chosen_one_is_used() -> void:
	var settings := DisplaySettings.new()
	assert_eq(settings.resolution(Vector2i(2560, 1440)), Vector2i(2560, 1440), "a new install: 1440p fullscreen")
	assert_eq(settings.resolution(Vector2i(3840, 2160)), Vector2i(2560, 1440))
	assert_eq(settings.resolution(Vector2i(1920, 1080)), Vector2i(1920, 1080), "the largest a smaller screen has")
	assert_eq(settings.choices(Vector2i(1920, 1200)),
		[Vector2i(1152, 720), Vector2i(1440, 900), Vector2i(1728, 1080), Vector2i(1920, 1200)] as Array[Vector2i])
	settings.fullscreen = false
	assert_eq(settings.resolution(Vector2i(2560, 1360)), Vector2i(1920, 1080), "a window leaves room for the taskbar")
	assert_eq(settings.choices(Vector2i(1000, 600)), [Vector2i(1280, 720)] as Array[Vector2i], "never an empty list")


func test_settings_are_back_after_a_reload_and_a_bad_value_keeps_the_default() -> void:
	var config := ConfigFile.new()
	config.set_value(SoundSettings.SECTION, "music", 0.5)
	config.save(PATH)
	var settings := DisplaySettings.new()
	settings.fullscreen = false
	settings.height = 1080
	settings.save_file(PATH)
	var loaded := DisplaySettings.new()
	loaded.load_file(PATH)
	assert_false(loaded.fullscreen)
	assert_eq(loaded.height, 1080)
	config.load(PATH)
	assert_eq(config.get_value(SoundSettings.SECTION, "music"), 0.5, "the volumes stay in the file")

	config.set_value(DisplaySettings.SECTION, "fullscreen", "yes")
	config.set_value(DisplaySettings.SECTION, "height", "tall")
	config.save(PATH)
	loaded = DisplaySettings.new()
	loaded.load_file(PATH)
	assert_true(loaded.fullscreen)
	assert_eq(loaded.height, 1440)
