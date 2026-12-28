class_name DisplaySettings
extends RefCounted
## The player's choice of fullscreen or window and of a resolution, kept in the same config file as the volumes.
## Only the height is kept: the width follows from the shape of the screen, or is 16:9 in a window.
## `space` is what a picture can fill: the whole screen in fullscreen, the room for a window otherwise.

const PATH := "user://settings.cfg"
const SECTION := "display"
const HEIGHTS: Array[int] = [720, 900, 1080, 1440, 2160]
const WINDOW_SHAPE := 16.0 / 9.0
const UI_SPACE := Vector2(1280.0, 720.0) ## The least room the menus are laid out in.
const UI_FULL_HEIGHT := 1440.0 ## Window height at which menus are drawn at their own size (16 px text); higher windows enlarge them.
const MAP_FULL_HEIGHT := 900.0 ## The same for the map, dungeons and the town, whose menus are read at leisure and drawn larger.
const MAP_STEP := 0.25
const UI_STEP := 0.5 ## A dot of the menu font is 2 px, so only steps of a half keep every dot equally big.

var fullscreen := true
var height := 1440 ## On a smaller screen the largest that fits is used.


## The resolutions to choose from, smallest first. In fullscreen the last one is the screen's own.
func choices(space: Vector2i) -> Array[Vector2i]:
	var shape := float(space.x) / space.y if fullscreen else WINDOW_SHAPE
	var found: Array[Vector2i] = []
	for lines in HEIGHTS:
		var size := Vector2i(roundi(lines * shape), lines)
		if lines < space.y and size.x <= space.x:
			found.append(size)
	if fullscreen:
		found.append(space)
	elif found.is_empty():
		found.append(Vector2i(roundi(HEIGHTS[0] * WINDOW_SHAPE), HEIGHTS[0]))
	return found


## The resolution in use: the largest choice that is not above `height`.
func resolution(space: Vector2i) -> Vector2i:
	var all := choices(space)
	var best := all[0]
	for size in all:
		if size.y <= height:
			best = size
	return best


## How many screen pixels one menu pixel takes in a window of this size: 1 up to 1440p, 1.5 at 4K, and less only in
## a window too small for the menus. `on_map`: outside battle, 1.25 at 1080p, 1.5 at 1440p and 2.5 at 4K.
static func ui_scale(window: Vector2, on_map := false) -> float:
	var room := minf(window.x / UI_SPACE.x, window.y / UI_SPACE.y)
	var wanted := snappedf(window.y / MAP_FULL_HEIGHT, MAP_STEP) if on_map else snappedf(window.y / UI_FULL_HEIGHT, UI_STEP)
	return minf(room, maxf(1.0, wanted))


## A missing or broken file, or a value of the wrong kind, leaves the default.
func load_file(path: String = PATH) -> void:
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return
	var full: Variant = config.get_value(SECTION, "fullscreen", fullscreen)
	if full is bool:
		fullscreen = full
	var lines: Variant = config.get_value(SECTION, "height", height)
	if lines is int and lines > 0:
		height = lines


## Keeps whatever else is in the file.
func save_file(path: String = PATH) -> Error:
	var config := ConfigFile.new()
	if FileAccess.file_exists(path):
		config.load(path)
	config.set_value(SECTION, "fullscreen", fullscreen)
	config.set_value(SECTION, "height", height)
	return config.save(path)
