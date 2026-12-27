class_name UnitFigure
extends Node3D
## Somebody who only stands about in a place made as a scene (Leo in the camp): the model of `unit` with its idle.
## People in encounters and landmarks are ScenePieces instead.

@export var unit: StringName = &"" ## Id of a look in `data/visuals/units`; it needs no unit type in `data/units`.


func _ready() -> void:
	var model := ModelLibrary.unit(unit)
	ModelLibrary.rest_off_screen(model)
	add_child(model)
