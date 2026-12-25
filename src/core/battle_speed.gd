class_name BattleSpeed
extends RefCounted
## Whether the player watches battles at the fast speed (M18-T8). Kept next to the sound settings, not in the save
## slots. How fast that is stands in BattleTiming.fast_rate.

const SECTION := "battle"
const KEY := "fast"


## False without a file or with a value of the wrong kind.
static func load_fast(path: String = SoundSettings.PATH) -> bool:
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return false
	var value: Variant = config.get_value(SECTION, KEY, false)
	return value is bool and value


## Keeps whatever else is in the file.
static func save_fast(fast: bool, path: String = SoundSettings.PATH) -> Error:
	var config := ConfigFile.new()
	if FileAccess.file_exists(path):
		config.load(path)
	config.set_value(SECTION, KEY, fast)
	return config.save(path)
