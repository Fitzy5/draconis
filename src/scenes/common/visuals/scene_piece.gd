class_name ScenePiece
extends Resource
## One thing standing in an EncounterLook: a unit, a person or a prop. Three ways to fill it in:
## `unit` = that unit type's own model; `model` with an `animation` = a person (a KayKit character); `model` alone = a
## prop. A model that is missing is left out of the scene.

@export var unit: StringName = &"" ## Unit type id (data/units), e.g. a champion.
@export_file var model: String = "" ## Scene standing on y = 0. Not used when `unit` is set.
@export var animation: StringName = &"" ## Played in a loop, from the KayKit animation files. Units: empty = their own idle.
@export var position: Vector3 = Vector3.ZERO ## From the middle of the scene; +z is towards the camera.
@export var turn: Vector3 = Vector3.ZERO ## Degrees around x, y and z. At zero a figure faces the camera.
@export var scale: Vector3 = Vector3.ONE ## Of a unit: 1 = its size in battle on a tile of 1 world unit.
@export var tint: Color = Color.WHITE ## Props and persons only.
@export var held: Dictionary[StringName, String] = {} ## Persons only: bone name -> scene, as in UnitLook.


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if unit == &"" and model == "":
		problems.append("needs a unit or a model")
	if scale.x <= 0.0 or scale.y <= 0.0 or scale.z <= 0.0:
		problems.append("scale must be above 0 (got %s)" % scale)
	return problems
