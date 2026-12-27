class_name ModelLibrary
extends RefCounted
## The one lookup for the 3D model of a unit or a map object (M15-T2). The looks come from `data/visuals`; a look or a
## file that is missing falls back to the M13-T3 figure in PrimitiveModels. Display only: nothing here knows any rules.
##
## Unit models are sized for a 1x1 footprint on a tile of 1 world unit, stand on y = 0 and face +z. A screen that
## draws bigger tiles or footprints scales the returned node.

const RIG_PLAYER := "Clips" ## Name of the AnimationPlayer the library builds for a model.
## Bones a rider keeps in the sitting pose whatever clip it plays.
const SEATED_BONES: Array[String] = ["hips", "upperleg.l", "upperleg.r", "lowerleg.l", "lowerleg.r", "foot.l",
	"foot.r", "toes.l", "toes.r"]
const LOOPED: Array[StringName] = [UnitLook.CLIP_IDLE, UnitLook.CLIP_WALK]
const CODE_SECONDS: Dictionary = {UnitLook.CLIP_HIT: 0.35, UnitLook.CLIP_DEATH: 0.5, UnitLook.CLIP_ATTACK: 0.55,
	UnitLook.CLIP_ATTACK_MELEE: 0.55} ## See _move_by_code.

## Where a person of an EncounterLook gets its animation from.
const PERSON_CLIPS: Array[String] = ["res://art/models/animations/Rig_Medium_General.glb",
	"res://art/models/animations/Rig_Medium_Simulation.glb", "res://art/models/animations/Rig_Medium_CombatMelee.glb",
	"res://art/models/animations/Rig_Medium_CombatRanged.glb"]

const PERSON_BUILD: BodyBuild = preload("res://data/visuals/builds/human.tres")

static var _clip_cache: Dictionary = {} # source scene path -> {animation name: Animation}
static var _library_cache: Dictionary[Array, AnimationLibrary] = {} # what _make_player made it from -> its clips


## The model of a unit type id. Its meta "unit_id" is the id.
static func unit(unit_id: StringName, visuals: Visuals = null) -> UnitModel:
	if visuals == null:
		visuals = Visuals.shared()
	return _unit_from(unit_id, visuals.units.get_by_id(unit_id) as UnitLook)


static func _unit_from(unit_id: StringName, look: UnitLook) -> UnitModel:
	var model := UnitModel.new()
	model.name = "Unit"
	model.set_meta("unit_id", unit_id)
	var pose := Node3D.new()
	pose.name = "Pose"
	model.add_child(pose)
	model.pose = pose
	var body := _instance(look.model) if look != null else null
	if body == null:
		pose.add_child(_fallback_unit(unit_id, look))
		return model
	body.name = "Body"
	body.scale = look.stretch * look.scale
	body.rotation.y = deg_to_rad(look.turn_degrees)
	if look.build != null:
		look.build.apply_to(body)
	_recolour(body, look.tint)
	_hold(body, look.held, look.held_scale)
	_paint(body, look)
	_add_glow_points(body, look)
	if look.gold_trim:
		_add_gold_trim(body, look.build)
	pose.add_child(body)
	var mount := _instance(look.mount)
	if mount != null:
		mount.name = "Mount"
		mount.scale = look.mount_stretch * look.mount_scale
		_paint(mount, look)
		pose.add_child(mount)
		body.position = look.seat
		model.add_player(_make_player(mount, look.mount, [], look.mount_clips, false, null), look.mount_clips)
	model.add_player(_make_player(body, look.model, look.clip_sources, look.clips, mount != null, look.build), look.clips)
	return model


## Stops the clips of a unit that only stands or walks about while the camera does not see it. `model` must not be told
## anything that matters by the end of a clip.
static func rest_off_screen(model: UnitModel) -> void:
	if DisplayServer.get_name() == "headless": # nothing is ever on screen there
		return
	var watcher := VisibleOnScreenEnabler3D.new()
	watcher.name = "OnScreen"
	watcher.aabb = AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3.0, 4.0, 3.0))
	model.add_child(watcher) # enable_node_path is its parent when nothing else is set


## The model of an entry of OverworldState.objects. Enemy groups are shown by the screen with unit().
static func object(entry: Dictionary, visuals: Visuals = null) -> Node3D:
	if visuals == null:
		visuals = Visuals.shared()
	if entry["type"] == Ids.OBJECT_LANDMARK:
		var landmark := visuals.landmarks.get_by_id(entry["landmark_id"]) as EncounterLook
		var scenery := scene(landmark, visuals) if landmark != null else PrimitiveModels.flag(Color.WHITE)
		scenery.name = "Landmark"
		return scenery
	var look := visuals.get_object_look(entry)
	var body := _instance(look.model) if look != null else null
	if body == null and entry["type"] == Ids.OBJECT_DUNGEON_ENTRANCE:
		var entrance := visuals.get_entrance(StringName(entry.get("dungeon_id", "")))
		if entrance != null:
			var place := scene(entrance, visuals)
			place.name = "Entrance"
			return place
	if body == null:
		return _fallback_object(entry)
	var model := Node3D.new()
	model.name = String(entry["type"]).to_pascal_case()
	body.name = "Body"
	body.scale = Vector3.ONE * look.scale
	body.rotation.y = deg_to_rad(look.turn_degrees)
	_recolour(body, look.tint)
	model.add_child(body)
	return model


## The people, props and ground of an encounter or a landmark, without the enemy. Without a look, or with models that
## are missing, it has less in it or nothing.
static func scene(look: EncounterLook, visuals: Visuals = null) -> Node3D:
	if visuals == null:
		visuals = Visuals.shared()
	var root := Node3D.new()
	root.name = "Scene"
	if look == null:
		return root
	if look.ground_size != Vector2.ZERO:
		root.add_child(PrimitiveModels.ground_patch(look.ground_color, look.ground_size))
	for piece in look.pieces:
		var node := _piece(piece, visuals)
		if node == null:
			continue
		if node is UnitModel:
			rest_off_screen(node)
		node.name = "Piece"
		node.position = piece.position
		node.rotation_degrees = piece.turn
		node.scale = piece.scale
		root.add_child(node, true)
	return root


static func _piece(piece: ScenePiece, visuals: Visuals) -> Node3D:
	if piece.unit != &"":
		var look := visuals.units.get_by_id(piece.unit) as UnitLook
		if look != null and piece.animation != &"":
			look = look.duplicate() as UnitLook
			look.clips = {UnitLook.CLIP_IDLE: piece.animation}
		return _unit_from(piece.unit, look)
	if not ResourceLoader.exists(piece.model):
		return null
	if piece.animation != &"":
		var person := UnitLook.new()
		person.build = PERSON_BUILD
		person.model = piece.model
		person.tint = piece.tint
		person.held = piece.held
		person.clip_sources = PERSON_CLIPS
		person.clips = {UnitLook.CLIP_IDLE: piece.animation}
		return _unit_from(&"", person)
	var prop := _instance(piece.model)
	if prop != null:
		if piece.model.begins_with(PrimitiveModels.NATURE):
			PrimitiveModels.paint_nature(prop)
		_recolour(prop, piece.tint)
	return prop


static func _fallback_object(entry: Dictionary) -> Node3D:
	match entry["type"]:
		Ids.OBJECT_DUNGEON_ENTRANCE:
			return PrimitiveModels.cave()
		Ids.OBJECT_ENEMY_GROUP:
			var group := PrimitiveModels.unit(&"")
			group.name = "EnemyGroup"
			return group
		_:
			return PrimitiveModels.keep()


## Bear, griffin and hydra have no CC0 model, so they are built here (4c.3) unless their look names a file.
static func _fallback_unit(unit_id: StringName, look: UnitLook) -> Node3D:
	var built: Node3D = null
	if look != null and look.model == "":
		match unit_id:
			&"cave_bear":
				built = BuiltBeasts.bear()
			&"griffin":
				built = BuiltBeasts.griffin()
			&"hydra":
				built = BuiltBeasts.hydra()
	if built == null:
		return PrimitiveModels.unit(unit_id)
	built.name = "Body"
	built.scale = look.stretch * look.scale
	return built


static func _instance(path: String) -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


## Gives the model its own materials with the tint multiplied in.
static func _recolour(body: Node3D, tint: Color) -> void:
	if tint == Color.WHITE:
		return
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as BaseMaterial3D
			if material == null:
				continue
			material = material.duplicate() as BaseMaterial3D
			material.albedo_color *= tint
			mesh.set_surface_override_material(surface, material)


## Gives the parts named in the look's `paint` and `glow` flat materials in those palette colors.
static func _paint(body: Node3D, look: UnitLook) -> void:
	if look.paint.is_empty() and look.glow.is_empty():
		return
	var worn: Texture2D = load(look.texture) if look.texture != "" and ResourceLoader.exists(look.texture) else null
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in mesh.mesh.get_surface_count():
			var old := mesh.get_active_material(surface)
			var names: Array[String] = [String(mesh.name), old.resource_name if old != null else ""]
			var glowing := _color_for(names, look.glow)
			if glowing != &"":
				mesh.set_surface_override_material(surface, PrimitiveModels.glowing(Palette.color(glowing)))
				continue
			var painted := _color_for(names, look.paint)
			if painted == &"":
				continue
			var material := PrimitiveModels.matte(Palette.color(painted))
			if mesh.skin != null: # what it holds is painted from another sheet
				material.albedo_texture = worn
			mesh.set_surface_override_material(surface, material)


static func _color_for(names: Array[String], colors: Dictionary[StringName, StringName]) -> StringName:
	for pattern: StringName in colors:
		for part in names:
			if part.match(pattern):
				return colors[pattern] # &"" leaves the part as it is
	return &""


static func _add_glow_points(body: Node3D, look: UnitLook) -> void:
	var skeleton := _skeleton(body)
	for bone: StringName in look.glow_points:
		var attachment := _attach(skeleton, String(bone))
		if attachment == null:
			continue
		for point in look.glow_points[bone]:
			var ball := SphereMesh.new()
			ball.radius = look.glow_point_size
			ball.height = look.glow_point_size * 2.0
			ball.radial_segments = 8
			ball.rings = 3
			var glow := _add_trim(attachment, "Glow", ball, PrimitiveModels.glowing(Palette.color(look.glow_point_color)))
			glow.scale = _stretch_of(look.build, bone)
			glow.position = point * glow.scale


static func _skeleton(body: Node3D) -> Skeleton3D:
	var found := body.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


static func _attach(skeleton: Skeleton3D, bone: String) -> BoneAttachment3D:
	if skeleton == null or skeleton.find_bone(bone) < 0:
		return null
	var attachment := BoneAttachment3D.new()
	attachment.name = "At_" + bone.replace(".", "_")
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	return attachment


static func _hold(body: Node3D, held: Dictionary[StringName, String], size: Vector3) -> void:
	var skeleton := _skeleton(body)
	for bone: StringName in held:
		var item := _instance(held[bone])
		if item == null:
			continue
		var attachment := _attach(skeleton, String(bone))
		if attachment == null:
			item.free()
			continue
		item.name = "Held"
		item.scale = size
		attachment.add_child(item)


static func _add_gold_trim(body: Node3D, build: BodyBuild) -> void:
	var skeleton := _skeleton(body)
	var gold := PrimitiveModels.matte(Palette.shared().gold)
	for bone: String in ["upperarm.l", "upperarm.r"]:
		var shoulder := _attach(skeleton, bone)
		if shoulder != null:
			var ball := SphereMesh.new()
			ball.radius = 0.19
			ball.height = 0.24
			_add_trim(shoulder, "Trim", ball, gold).scale = _stretch_of(build, bone)
	var waist := _attach(skeleton, "spine")
	if waist != null:
		var belt := CylinderMesh.new()
		belt.top_radius = 0.43
		belt.bottom_radius = 0.43
		belt.height = 0.07
		_add_trim(waist, "Trim", belt, gold).scale = _stretch_of(build, "spine")


static func _stretch_of(build: BodyBuild, bone: String) -> Vector3:
	return build.stretch_of(bone) if build != null else Vector3.ONE


static func _add_trim(parent: Node3D, node_name: String, mesh: PrimitiveMesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	mesh.material = material
	node.mesh = mesh
	parent.add_child(node)
	return node


## An AnimationPlayer for `body`, an instance of `path`, holding the clips the look names, taken from the model itself and
## from `sources`. Figures made from the same things share the clips. Null when there is nothing to play.
static func _make_player(body: Node3D, path: String, sources: Array[String], clips: Dictionary[StringName, StringName],
		seated: bool, build: BodyBuild) -> AnimationPlayer:
	var root := NodePath("..")
	var holder: Node = body
	var own: AnimationPlayer = null
	var players := body.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		own = players[0]
		root = own.root_node
		holder = own.get_parent()
	var key := [path, sources.duplicate(), clips.duplicate(), seated, build]
	if not _library_cache.has(key):
		_library_cache[key] = _make_library(body, own, sources, clips, seated, build)
	var library := _library_cache[key]
	if library.get_animation_list().is_empty():
		return null
	var result := AnimationPlayer.new()
	result.name = RIG_PLAYER
	holder.add_child(result)
	result.root_node = root
	result.add_animation_library(&"", library)
	return result


static func _make_library(body: Node3D, own: AnimationPlayer, sources: Array[String],
		clips: Dictionary[StringName, StringName], seated: bool, build: BodyBuild) -> AnimationLibrary:
	var found := {}
	if own != null:
		for animation in own.get_animation_list():
			found[StringName(animation)] = own.get_animation(animation)
	for source in sources:
		found.merge(_clips_of(source))
	if build != null:
		for animation_name: StringName in found:
			if clips.values().has(animation_name): # once each, also when two clips are the same animation
				found[animation_name] = build.fit_clip(found[animation_name], _skeleton(body))
	var library := AnimationLibrary.new()
	var sit: Animation = found.get(clips.get(UnitLook.CLIP_IDLE, &""))
	for clip: StringName in clips:
		var animation_name := clips[clip]
		if not found.has(animation_name) or library.has_animation(animation_name):
			continue
		var animation := (found[animation_name] as Animation).duplicate() as Animation
		var looped: bool = clips.get(UnitLook.CLIP_IDLE) == animation_name or clips.get(UnitLook.CLIP_WALK) == animation_name
		animation.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
		if seated and sit != null and clip != UnitLook.CLIP_DEATH and not LOOPED.has(clip):
			_keep_seated(animation, sit)
		library.add_animation(animation_name, animation)
	return library


## Replaces the legs' and hips' tracks of `animation` with those of the sitting clip.
static func _keep_seated(animation: Animation, sit: Animation) -> void:
	for track in range(animation.get_track_count() - 1, -1, -1):
		if SEATED_BONES.has(String(animation.track_get_path(track).get_concatenated_subnames())):
			animation.remove_track(track)
	for track in sit.get_track_count():
		if SEATED_BONES.has(String(sit.track_get_path(track).get_concatenated_subnames())):
			sit.copy_track(track, animation)


static func _clips_of(path: String) -> Dictionary:
	if not _clip_cache.has(path):
		var found := {}
		var scene := _instance(path)
		if scene != null:
			for node in scene.find_children("*", "AnimationPlayer", true, false):
				var player := node as AnimationPlayer
				for animation in player.get_animation_list():
					found[StringName(animation)] = player.get_animation(animation)
			scene.free()
		_clip_cache[path] = found
	return _clip_cache[path]


## A unit's model. play() runs the pack's clip when the model has one and otherwise moves the whole figure by code,
## so every model idles, walks, attacks, is hit and dies.
class UnitModel:
	extends Node3D

	var pose: Node3D ## Moved by the code animations; the node itself is the screen's to place and scale.
	var current: StringName = UnitLook.CLIP_IDLE
	var idle_rate := 1.0 ## The pace of the idle clip: a hastened or slowed unit (M18-T7).
	var _players: Array[AnimationPlayer] = []
	var _names: Array[Dictionary] = [] # per player: CLIP_ id -> animation name
	var _tween: Tween
	var _speed := 1.0

	func add_player(player: AnimationPlayer, names: Dictionary[StringName, StringName]) -> void:
		if player == null:
			return
		_players.append(player)
		_names.append(names)
		player.animation_finished.connect(_on_finished.bind(player))

	## True when a pack clip, not code, plays this CLIP_ id.
	func has_clip(clip: StringName) -> bool:
		for i in _players.size():
			if _players[i].has_animation(_names[i].get(clip, &"")):
				return true
		return false

	## Seconds a CLIP_ id takes at speed 1: the pack clip's length, else that of the move by code.
	func clip_length(clip: StringName) -> float:
		for i in _players.size():
			var animation: StringName = _names[i].get(clip, &"")
			if _players[i].has_animation(animation):
				return _players[i].get_animation(animation).length
		return CODE_SECONDS.get(clip, 0.5)

	## `speed` hurries the clip, except one that is also the idle (a rider sitting, a dragon flying).
	func play(clip: StringName, speed := 1.0) -> void:
		if clip == UnitLook.CLIP_IDLE:
			speed *= idle_rate
		current = clip
		_speed = speed
		if not is_inside_tree():
			return # _ready() starts it
		if _tween != null:
			_tween.kill()
			_tween = null
		pose.transform = Transform3D.IDENTITY
		var played := false
		for i in _players.size():
			var animation: StringName = _names[i].get(clip, &"")
			if _players[i].has_animation(animation):
				_players[i].stop()
				_players[i].play(animation, -1.0,
					1.0 if clip == UnitLook.CLIP_WALK and animation == _names[i].get(UnitLook.CLIP_IDLE, &"") else speed)
				_players[i].advance(0.0) # takes the pose now, also when the game is paused (a story on screen)
				played = true
		if not played:
			_move_by_code(clip)
			_tween.set_speed_scale(speed)

	func _ready() -> void:
		play(current, 1.0 if current == UnitLook.CLIP_IDLE else _speed)

	func _on_finished(_animation: StringName, player: AnimationPlayer) -> void:
		if current != UnitLook.CLIP_DEATH and player == _players[0]:
			play(UnitLook.CLIP_IDLE)

	func _move_by_code(clip: StringName) -> void:
		_tween = create_tween()
		match clip:
			UnitLook.CLIP_IDLE:
				_tween.set_loops()
				_tween.tween_property(pose, "scale", Vector3(1.02, 0.97, 1.02), 0.9).set_trans(Tween.TRANS_SINE)
				_tween.tween_property(pose, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_SINE)
			UnitLook.CLIP_WALK:
				_tween.set_loops()
				for side: float in [1.0, -1.0]:
					_tween.tween_property(pose, "position:y", 0.08, 0.16)
					_tween.parallel().tween_property(pose, "rotation:z", 0.09 * side, 0.16)
					_tween.tween_property(pose, "position:y", 0.0, 0.16)
			UnitLook.CLIP_HIT:
				_tween.tween_property(pose, "rotation:x", -0.3, 0.1)
				_tween.tween_property(pose, "rotation:x", 0.0, 0.25)
				_tween.tween_callback(play.bind(UnitLook.CLIP_IDLE))
			UnitLook.CLIP_DEATH:
				_tween.tween_property(pose, "rotation:z", PI * 0.5, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			_: # attack and everything else: lean back, then lunge
				_tween.tween_property(pose, "rotation:x", -0.2, 0.18)
				_tween.tween_property(pose, "position:z", 0.3, 0.12)
				_tween.parallel().tween_property(pose, "rotation:x", 0.35, 0.12)
				_tween.tween_property(pose, "position:z", 0.0, 0.25)
				_tween.parallel().tween_property(pose, "rotation:x", 0.0, 0.25)
				_tween.tween_callback(play.bind(UnitLook.CLIP_IDLE))
