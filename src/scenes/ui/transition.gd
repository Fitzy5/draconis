class_name BattleTransition
extends CanvasLayer
## The short effect between walking into dungeon enemies and the battle (M6-T2, M27-T6): a pale flash, then the picture
## smears down into black (transition.gdshader) while "Battle!" grows in the middle.
## play() starts it; `finished` fires once the screen is fully black. The scene that owns it then swaps
## to the battle, so the black screen is what the swap hides. Timings are [PLACEHOLDER] tuning set on the
## scene, like the cameras'.

signal finished

@export var flash_time := 0.12 ## Seconds of white flash fading out.
@export var close_time := 0.45 ## Seconds for the picture to smear to black.
@export var hold_time := 0.15 ## Seconds of black before `finished`.

var playing := false
var done := false
var _tween: Tween

@onready var flash: ColorRect = $Flash
@onready var smear: ColorRect = $Smear
@onready var title: Label = $Title


func _ready() -> void:
	flash.color = Palette.shared().menu_text
	(smear.material as ShaderMaterial).set_shader_parameter(&"black", Palette.shared().menu_back)
	_reset()


## Total length of the effect in seconds.
func duration() -> float:
	return flash_time + close_time + hold_time


## Starts the effect (a second call while playing or after it finished does nothing).
func play() -> void:
	if playing or done:
		return
	playing = true
	visible = true
	flash.modulate.a = 1.0
	var tween := create_tween()
	_tween = tween
	tween.tween_property(flash, "modulate:a", 0.0, flash_time)
	tween.tween_property(smear, "material:shader_parameter/progress", 1.0, close_time)
	tween.parallel().tween_property(title, "modulate:a", 1.0, close_time)
	tween.parallel().tween_property(title, "scale", Vector2.ONE, close_time).from(Vector2(0.4, 0.4))
	tween.tween_interval(hold_time)
	tween.tween_callback(_finish)


## Stops the effect and hides it (the battle could not be opened).
func stop() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_reset()


func _finish() -> void:
	playing = false
	done = true
	finished.emit()


func _reset() -> void:
	visible = false
	playing = false
	done = false
	flash.modulate.a = 0.0
	(smear.material as ShaderMaterial).set_shader_parameter(&"progress", 0.0)
	title.modulate.a = 0.0
