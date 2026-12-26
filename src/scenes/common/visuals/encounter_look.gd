class_name EncounterLook
extends Resource
## The small scene of one encounter (ROADMAP 4d.4), in `data/visuals/encounters/<encounter id>.tres`, or of one
## landmark (4d.3), in `data/visuals/landmarks/<landmark id>.tres`. An encounter's fighters are not in here: the map adds
## the strongest enemy of its army with the red ring and the threat flag at `enemy_position`. Landmarks ignore those fields.

@export var id: StringName
@export var pieces: Array[ScenePiece] = [] ## Who needs help, and the props that tell the story.

@export_group("Ground")
## Width and depth of an oval of bare ground under the scene, in world units. Zero = none.
@export var ground_size: Vector2 = Vector2.ZERO
@export var ground_color: StringName = &"road" ## A palette color. Pale, so that the place is found from afar.

@export_group("Enemy")
@export var enemy_position: Vector3 = Vector3.ZERO
@export_range(-180.0, 180.0) var enemy_turn: float = 0.0
@export var enemy_scale: float = 1.0 ## On top of the unit's own size, smaller than a guard's.


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if String(id).is_empty():
		problems.append("id is empty")
	if enemy_scale <= 0.0:
		problems.append("enemy_scale must be above 0 (got %s)" % enemy_scale)
	if not Palette.shared().get(ground_color) is Color:
		problems.append("ground_color: the palette has no color '%s'" % ground_color)
	for i in pieces.size():
		if pieces[i] == null:
			problems.append("pieces[%d] is empty" % i)
			continue
		for problem in pieces[i].validate():
			problems.append("pieces[%d]: %s" % [i, problem])
	return problems
