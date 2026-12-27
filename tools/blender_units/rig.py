"""The skeleton of the people and their clips.

Bones and clips are those of the KayKit packs in art/models (CC0), so our people move like the pack's. The joints are moved to
slim, tall proportions once, here, and the clips are fitted to them, so the finished .glb needs no BodyBuild in the game.
Lengths in this folder are the pack's own (a person is about 2.8 high); SCALE brings them to metres.
"""
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parent.parent.parent
MODELS = ROOT / "art" / "models"
SCALE = 0.46  # a soldier; the looks draw heroes at 1.15
FPS = 30

# Bone without its side: how much wider, longer and deeper than in the pack, along the bone's own axes.
STRETCH = {
    "hips": (0.62, 1.45, 0.55), "spine": (0.6, 1.3, 0.55), "chest": (0.9, 1.25, 0.6), "head": (0.52, 0.52, 0.52),
    "upperarm": (0.5, 2.05, 0.55), "lowerarm": (0.5, 1.95, 0.52), "wrist": (0.6, 0.9, 0.6), "hand": (0.6, 0.75, 0.6),
    "upperleg": (0.54, 2.7, 0.54), "lowerleg": (0.5, 3.7, 0.5), "foot": (0.58, 0.8, 0.72), "toes": (0.58, 0.8, 0.72),
}
CALM = ("Idle_A", "Walking_A", "Running_A")  # clips with the arms at the sides
UPRIGHT = "_Staff"  # added to a clip's name: the right arm holds a staff upright instead of pointing it at the ground
RIDING = "_Riding"  # added to a clip's name: the legs go round a horse


def stretch(bone):
    return Vector(STRETCH.get(bone.rsplit(".", 1)[0], (1, 1, 1)))


def _scaled(matrix, factor):
    out = matrix.copy()
    out.translation = Vector(a * b for a, b in zip(matrix.translation, factor))
    return out


def _use(armature, action):
    armature.animation_data_create()
    armature.animation_data.action = action
    armature.animation_data.action_slot = action.slots[0]


def _read_clips(wanted):
    """{clip: [one {bone: matrix relative to its parent} for every frame]} as drawn in the pack."""
    clips = {}
    for path in sorted((MODELS / "animations").glob("*.glb")):
        before = set(bpy.data.objects)
        actions = set(bpy.data.actions)
        bpy.ops.import_scene.gltf(filepath=str(path))
        new = [o for o in bpy.data.objects if o not in before]
        armature = next(o for o in new if o.type == "ARMATURE")
        for track in list(armature.animation_data.nla_tracks):
            armature.animation_data.nla_tracks.remove(track)
        for action in [a for a in bpy.data.actions if a not in actions]:
            name = action.name.split(".")[0]
            if name in wanted and name not in clips:
                _use(armature, action)
                frames = []
                for frame in range(round(action.frame_range[1]) + 1):
                    bpy.context.scene.frame_set(frame)
                    frames.append({b.name: b.parent.matrix.inverted() @ b.matrix if b.parent else b.matrix.copy()
                                   for b in armature.pose.bones})
                clips[name] = frames
        for thing in new:
            bpy.data.objects.remove(thing)
        for action in [a for a in bpy.data.actions if a not in actions]:
            bpy.data.actions.remove(action)
    return clips


def _lower_arms(local, rests):
    """The pack's arms stand off from its round bodies; ours hang closer."""
    chest = rests["chest"].to_3x3()
    for side, sign in (("l", 1), ("r", -1)):
        turn = chest.inverted() @ Matrix.Rotation(sign * 0.2, 3, "Y") @ chest
        bone = f"upperarm.{side}"
        matrix = (turn @ local[bone].to_3x3()).to_4x4()
        matrix.translation = local[bone].translation
        local[bone] = matrix


def _hold_upright(local, rests):
    """The right arm bent, with what it holds pointing up. `rests`: rest matrices in armature space."""
    down = Matrix(((0, 0, -1), (0, 1, 0), (1, 0, 0)))  # the upper arm hangs
    ahead = Matrix(((0, 0, -1), (1, 0, 0), (0, -1, 0)))  # the lower arm points forward, the staff up
    out = Matrix.Rotation(0.16, 3, "Y") @ Matrix.Rotation(-0.1, 3, "X")
    turned = {"chest": Matrix.Identity(3), "upperarm.r": out @ down, "lowerarm.r": Matrix.Rotation(0.35, 3, "X") @ ahead,
              "wrist.r": ahead, "hand.r": ahead}
    parent = "chest"
    for bone in ("upperarm.r", "lowerarm.r", "wrist.r", "hand.r"):
        # rotation of the bone in armature space, then relative to its parent
        own = turned[bone] @ rests[bone].to_3x3()
        above = turned[parent] @ rests[parent].to_3x3()
        matrix = (above.inverted() @ own).to_4x4()
        matrix.translation = local[bone].translation
        local[bone] = matrix
        parent = bone


def _sit_astride(local, rests):
    """`local`: a sitting pose. The thighs go out and forward, the shins hang down beside the horse."""
    for side, sign in (("l", 1), ("r", -1)):
        turned = {"hips": Matrix.Identity(3), f"upperleg.{side}": Matrix.Rotation(-sign * 0.95, 3, "Y") @ Matrix.Rotation(-0.75, 3, "X"),
                  f"lowerleg.{side}": Matrix.Rotation(-sign * 0.04, 3, "Y") @ Matrix.Rotation(0.12, 3, "X"),
                  f"foot.{side}": Matrix.Rotation(-0.1, 3, "X")}
        parent = "hips"
        for bone in list(turned)[1:]:
            matrix = ((turned[parent] @ rests[parent].to_3x3()).inverted() @ turned[bone] @ rests[bone].to_3x3()).to_4x4()
            matrix.translation = local[bone].translation
            local[bone] = matrix
            parent = bone


def _drawn_name(clip):
    return clip.removesuffix(UPRIGHT).removesuffix(RIDING)


def build(clip_names):
    """Makes the armature "Rig" with an Action for every clip. Returns it with its joints (in pack lengths)."""
    bpy.context.scene.render.fps = FPS
    wanted = {_drawn_name(name) for name in clip_names}
    clips = _read_clips(wanted)
    missing = wanted - set(clips)
    assert not missing, f"no such clips: {missing}"

    bpy.ops.import_scene.gltf(filepath=str(MODELS / "characters" / "Knight.glb"))
    pack = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    order = [b.name for b in pack.data.bones]
    parents = {b.name: b.parent.name if b.parent else None for b in pack.data.bones}
    lengths = {b.name: b.length for b in pack.data.bones}
    drawn = {b.name: b.matrix_local.copy() for b in pack.data.bones}
    local = {b: drawn[parents[b]].inverted() @ drawn[b] if parents[b] else drawn[b].copy() for b in order}

    def place(lift):
        factors, rests = {}, {}
        for bone in order:
            parent = parents[bone]
            factors[bone] = Vector((lift,) * 3) if bone == "hips" else stretch(parent) if parent else Vector((1, 1, 1))
            own = _scaled(local[bone], factors[bone])
            rests[bone] = rests[parent] @ own if parent else own
        return factors, rests

    _, rests = place(1.0)
    short = drawn["foot.l"].translation.z * stretch("foot.l").y - rests["foot.l"].translation.z
    factors, rests = place((drawn["hips"].translation.z + short) / drawn["hips"].translation.z)

    for thing in list(bpy.data.objects):
        bpy.data.objects.remove(thing)
    data = bpy.data.armatures.new("Rig")
    rig = bpy.data.objects.new("Rig", data)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in order:
        edit = data.edit_bones.new(bone)
        edit.head, edit.tail = (0, 0, 0), (0, lengths[bone] * stretch(bone).y * SCALE, 0)
        matrix = rests[bone].copy()
        matrix.translation *= SCALE
        edit.matrix = matrix
        if parents[bone]:
            edit.parent = data.edit_bones[parents[bone]]
    bpy.ops.object.mode_set(mode="OBJECT")

    rest_local = {b: rests[parents[b]].inverted() @ rests[b] if parents[b] else rests[b] for b in order}
    for name in sorted(clip_names):
        frames = clips[_drawn_name(name)]
        poses = {bone: [] for bone in order}
        for frame in frames:
            fitted = {bone: _scaled(frame[bone], factors[bone]) for bone in order}
            if name.startswith(CALM):
                _lower_arms(fitted, rests)
            if name.endswith(UPRIGHT):
                _hold_upright(fitted, rests)
            if name.endswith(RIDING):
                _sit_astride(fitted, rests)
            for bone in order:
                poses[bone].append(rest_local[bone].inverted() @ fitted[bone])
        _write_action(rig, name, poses)
    joints = {bone: rests[bone].copy() for bone in order}
    return rig, joints


def _write_action(rig, name, poses):
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    slot = action.slots.new(id_type="OBJECT", name="Rig")
    strip = action.layers.new("Layer").strips.new(type="KEYFRAME")
    curves = strip.channelbag(slot, ensure=True).fcurves
    for bone, matrices in poses.items():
        rotations = [m.to_quaternion() for m in matrices]
        for before, after in zip(rotations, rotations[1:]):
            if before.dot(after) < 0:
                after.negate()
        for path, size, values in (("location", 3, [m.translation * SCALE for m in matrices]),
                                   ("rotation_quaternion", 4, rotations)):
            if path == "location" and bone not in ("root", "hips") and max(v.length for v in values) < 1e-4:
                continue
            for index in range(size):
                curve = curves.new(f'pose.bones["{bone}"].{path}', index=index)
                curve.keyframe_points.add(len(values))
                flat = [x for frame, value in enumerate(values) for x in (frame, value[index])]
                curve.keyframe_points.foreach_set("co", flat)
                for point in curve.keyframe_points:
                    point.interpolation = "LINEAR"
                curve.update()
