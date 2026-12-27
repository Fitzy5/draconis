#!/usr/bin/env python3
"""Makes the Blender models of the people: Jan, Leo, the heroes and the soldiers that can be recruited.

Needs Blender's Python module (`pip install bpy`, made with 5.3) or Blender itself:
    python3 tools/blender_units/make.py [unit id ...] [--blend FOLDER]
    blender --background --python tools/blender_units/make.py -- [unit id ...] [--blend FOLDER]
Without ids it makes everyone. Writes art/models/units/<unit id>.glb over the old file; --blend also saves a .blend of each to
work on by hand (keep that folder outside the project, see docs/art_guide.md).
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy  # noqa: E402

import kit  # noqa: E402
import people  # noqa: E402
import rig  # noqa: E402


def make(unit_id, folder):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    dress, clips = people.PEOPLE[unit_id]
    armature, joints = rig.build(clips)
    person = people.Person(joints)
    dress(person)
    body = person.mesh(unit_id)
    kit.bake(body, unit_id)
    person.bind(body, armature)
    out = rig.MODELS / "units" / f"{unit_id}.glb"
    out.parent.mkdir(exist_ok=True)
    body.data.calc_loop_triangles()
    armature.animation_data_create()
    idle = bpy.data.actions[clips[0]]
    armature.animation_data.action = idle
    armature.animation_data.action_slot = idle.slots[0]
    kit.export(out)
    if folder:
        bpy.ops.wm.save_as_mainfile(filepath=str(folder / f"{unit_id}.blend"), compress=True)
    print(f"{unit_id}: {len(body.data.loop_triangles)} triangles, {out.stat().st_size // 1024} KB")


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    folder = None
    if "--blend" in args:
        at = args.index("--blend")
        folder = Path(args[at + 1]).resolve()
        folder.mkdir(parents=True, exist_ok=True)
        del args[at:at + 2]
    for unit_id in args or people.PEOPLE:
        make(unit_id, folder)


if __name__ == "__main__":
    main()
