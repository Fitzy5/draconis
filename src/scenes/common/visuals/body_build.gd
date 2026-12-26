class_name BodyBuild
extends Resource
## The proportions a model is given when it is loaded: long legs, a narrow waist, a small head on the round
## figures of the KayKit packs. One file per kind of body in `data/visuals/builds/`; a UnitLook names one. The model file
## itself is not changed, and a model without a build stays as it was drawn.
## Every bone stretches the part of the body that hangs on it, and moves the bones that come after it along. Clips made
## for the drawn proportions are fitted the same way, so hands and feet keep their places. Nothing of this costs time
## while the game runs: it is done once per model.

## Bone name without its side (".l", ".r") -> how much wider, longer and deeper its part is, along the bone's own axes:
## y runs along a limb, and up for hips, spine, chest and head.
@export var bones: Dictionary[StringName, Vector3] = {}
## Meshes that need more than their bones give, by a pattern of their name ("*_Cape"): on top of the bone's stretch.
@export var parts: Dictionary[StringName, Vector3] = {}
@export var hips_bone: StringName = &"hips" ## Raised or lowered so that the feet stay on the ground.
@export var foot_bone: StringName = &"foot.l" ## Empty for an animal whose legs keep their length: the hips stay too.

static var _skins: Dictionary[Array, Skin] = {}
static var _clips: Dictionary[Array, Animation] = {}


## The stretch of a bone; ONE for a bone that is not listed.
func stretch_of(bone: String) -> Vector3:
	return bones.get(StringName(bone.trim_suffix(".l").trim_suffix(".r").trim_suffix(".L").trim_suffix(".R")), Vector3.ONE)


## Reshapes a model that was just loaded. Call it before anything is attached to its bones.
func apply_to(body: Node3D) -> void:
	for skeleton: Skeleton3D in body.find_children("*", "Skeleton3D", true, false):
		if skeleton.find_bone(hips_bone) >= 0:
			_move_joints(skeleton)
			for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
				if mesh.skin != null and mesh.get_node_or_null(mesh.skeleton) == skeleton:
					mesh.skin = _shaped_skin(mesh, skeleton)
					mesh.extra_cull_margin = 1.0 # the engine still reckons with the drawn proportions
			for attachment: BoneAttachment3D in skeleton.find_children("*", "BoneAttachment3D", false, false):
				for worn: Node3D in attachment.get_children(): # a helmet or hat without bones of its own
					worn.transform = Transform3D(Basis.from_scale(stretch_of(attachment.bone_name))) * worn.transform


## The clip for this build: every joint moves in proportion to the part it hangs on.
func fit_clip(animation: Animation, skeleton: Skeleton3D) -> Animation:
	if skeleton == null or skeleton.find_bone(hips_bone) < 0:
		return animation
	var key := [self, animation]
	if not _clips.has(key):
		var fitted := animation.duplicate() as Animation
		for track in fitted.get_track_count():
			if fitted.track_get_type(track) != Animation.TYPE_POSITION_3D:
				continue
			var bone := skeleton.find_bone(fitted.track_get_path(track).get_concatenated_subnames())
			if bone < 0:
				continue
			var stretch := _stretch_before(skeleton, bone)
			for i in fitted.track_get_key_count(track):
				fitted.track_set_key_value(track, i, (fitted.track_get_key_value(track, i) as Vector3) * stretch)
		_clips[key] = fitted
	return _clips[key]


func _move_joints(skeleton: Skeleton3D) -> void:
	skeleton.set_meta(&"hips_lift", 1.0)
	var foot := skeleton.find_bone(foot_bone) if foot_bone != &"" else -1
	var drawn := skeleton.get_bone_global_rest(foot).origin.y if foot >= 0 else 0.0
	var rests: Array[Transform3D] = []
	for bone in skeleton.get_bone_count():
		rests.append(skeleton.get_bone_rest(bone))
		_set_joint(skeleton, bone, rests[bone])
	if foot < 0:
		return
	var hips := skeleton.find_bone(hips_bone)
	var short := drawn * stretch_of(foot_bone).y - skeleton.get_bone_global_rest(foot).origin.y
	skeleton.set_meta(&"hips_lift", (rests[hips].origin.y + short) / rests[hips].origin.y)
	_set_joint(skeleton, hips, rests[hips])


func _set_joint(skeleton: Skeleton3D, bone: int, rest: Transform3D) -> void:
	rest.origin *= _stretch_before(skeleton, bone)
	skeleton.set_bone_rest(bone, rest)
	skeleton.set_bone_pose_position(bone, rest.origin)


## How far the joint at the start of a bone is moved: by the stretch of the bone it hangs on.
func _stretch_before(skeleton: Skeleton3D, bone: int) -> Vector3:
	if skeleton.get_bone_name(bone) == hips_bone:
		return Vector3.ONE * float(skeleton.get_meta(&"hips_lift", 1.0))
	var parent := skeleton.get_bone_parent(bone)
	return stretch_of(skeleton.get_bone_name(parent)) if parent >= 0 else Vector3.ONE


func _shaped_skin(mesh: MeshInstance3D, skeleton: Skeleton3D) -> Skin:
	var key := [self, mesh.skin, _part_stretch(mesh.name)]
	if not _skins.has(key):
		var skin := mesh.skin.duplicate() as Skin
		for i in skin.get_bind_count():
			var bone := String(skin.get_bind_name(i))
			if bone == "":
				bone = skeleton.get_bone_name(skin.get_bind_bone(i))
			var stretch: Vector3 = stretch_of(bone) * key[2]
			skin.set_bind_pose(i, Transform3D(Basis.from_scale(stretch)) * skin.get_bind_pose(i))
		_skins[key] = skin
	return _skins[key]


func _part_stretch(mesh_name: String) -> Vector3:
	for pattern: StringName in parts:
		if mesh_name.match(pattern):
			return parts[pattern]
	return Vector3.ONE
