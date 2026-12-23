class_name Bobber
extends Node3D
## Lets its children float: a slow up-and-down movement and, optionally, a spin (the card pickup).

var height := 0.08 ## How far it moves from its resting place, in world units.
var speed := 2.0 ## Radians per second of the up-and-down wave.
var spin := 1.2 ## Radians per second around the up axis.

var _rest := 0.0
var _time := 0.0


func _ready() -> void:
	_rest = position.y


func _process(delta: float) -> void:
	_time += delta
	position.y = _rest + sin(_time * speed) * height
	rotate_y(spin * delta)
