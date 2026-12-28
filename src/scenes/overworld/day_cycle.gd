class_name DayCycle
extends Node3D
## Day and night on the map (M31-T5). The map rests in the morning light of WorldLight; when a day is passed, play() runs the
## light once through noon, sunset, a moonlit night and sunrise to the next morning. The light turns with the sun and the
## moon, and SunRays shows shafts of it. Only a show: no rule knows about it, and the player can go on playing meanwhile.

## How long the light takes from one morning to the next [PLACEHOLDER].
const SECONDS := 7.0
## The light at moments of the day, 0 to 1 from morning to morning: where it comes from (x east, y up, z south), its color and
## that of the shadows (Palette names), their strengths, how much of the fog is night, and how strong the rays are. The sun and the moon change places while the light is out.
const MOMENTS: Array[Dictionary] = [
	{"at": 0.0, "from": Vector3(0.787, 0.454, 0.418), "color": &"sun", "energy": 2.1, "ambient": &"ambient", "fill": 0.95, "night": 0.0, "rays": 0.16},
	{"at": 0.15, "from": Vector3(0.1, 0.95, -0.3), "color": &"sun", "energy": 1.9, "ambient": &"ambient", "fill": 1.0, "night": 0.0, "rays": 0.14},
	{"at": 0.3, "from": Vector3(-0.8, 0.4, 0.1), "color": &"sun_low", "energy": 2.3, "ambient": &"ambient", "fill": 0.85, "night": 0.2, "rays": 0.5},
	{"at": 0.39, "from": Vector3(-0.9, 0.26, 0.2), "color": &"sun_low", "energy": 0.0, "ambient": &"ambient_night", "fill": 0.95, "night": 0.9, "rays": 0.0},
	{"at": 0.4, "from": Vector3(0.85, 0.35, -0.2), "color": &"moon", "energy": 0.0, "ambient": &"ambient_night", "fill": 0.95, "night": 0.9, "rays": 0.0},
	{"at": 0.5, "from": Vector3(0.6, 0.65, -0.3), "color": &"moon", "energy": 1.1, "ambient": &"ambient_night", "fill": 0.95, "night": 1.0, "rays": 0.4},
	{"at": 0.68, "from": Vector3(-0.55, 0.65, -0.3), "color": &"moon", "energy": 1.1, "ambient": &"ambient_night", "fill": 0.95, "night": 1.0, "rays": 0.4},
	{"at": 0.77, "from": Vector3(-0.85, 0.35, -0.1), "color": &"moon", "energy": 0.0, "ambient": &"ambient_night", "fill": 0.95, "night": 0.9, "rays": 0.0},
	{"at": 0.78, "from": Vector3(0.93, 0.26, 0.25), "color": &"sun_low", "energy": 0.0, "ambient": &"ambient_night", "fill": 0.95, "night": 0.9, "rays": 0.0},
	{"at": 0.88, "from": Vector3(0.87, 0.36, 0.33), "color": &"sun_low", "energy": 2.2, "ambient": &"ambient", "fill": 0.85, "night": 0.2, "rays": 0.5},
	{"at": 1.0, "from": Vector3(0.787, 0.454, 0.418), "color": &"sun", "energy": 2.1, "ambient": &"ambient", "fill": 0.95, "night": 0.0, "rays": 0.16},
]

@export var world_light: WorldLight
@export var camera_rig: OverworldCamera

var time := 0.0 ## Of the day being shown, 0 to 1. 0 while the light rests.
var _goal := 0.0 ## Where `time` runs to: 0 at rest, 1 the next morning, 2 the one after.
var _rays: SunRays


func _ready() -> void:
	_rays = SunRays.new(camera_rig)
	add_child(_rays)
	show_time(0.0)


## A day has been passed. While the light still runs, it goes on: a day passed before midnight ends in the same morning.
func play() -> void:
	_goal = 1.0 if time < 0.5 else 2.0


func is_playing() -> bool:
	return _goal > 0.0


func _process(delta: float) -> void:
	if not is_playing():
		return
	time += delta / SECONDS
	if time >= 1.0:
		_goal -= 1.0
		time = time - 1.0 if is_playing() else 0.0
	show_time(time)


## Sets the light of a moment, 0 to 1 from morning to morning.
func show_time(at: float) -> void:
	time = at
	var next := 1
	while MOMENTS[next]["at"] < at:
		next += 1
	var a := MOMENTS[next - 1]
	var b := MOMENTS[next]
	var share := smoothstep(0.0, 1.0, inverse_lerp(a["at"], b["at"], at))
	var from := (a["from"] as Vector3).normalized().slerp((b["from"] as Vector3).normalized(), share)
	var color := Palette.color(a["color"]).lerp(Palette.color(b["color"]), share)
	world_light.show_moment(from, color, lerpf(a["energy"], b["energy"], share),
		Palette.color(a["ambient"]).lerp(Palette.color(b["ambient"]), share), lerpf(a["fill"], b["fill"], share),
		Palette.shared().fog.lerp(Palette.shared().fog_night, lerpf(a["night"], b["night"], share)))
	_rays.shine(from, color, lerpf(a["rays"], b["rays"], share))
