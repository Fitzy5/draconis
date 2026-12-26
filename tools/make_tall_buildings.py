#!/usr/bin/env python3
"""Makes the houses, castles and trees of the packs slim and tall, by moving the points of their models. Needs numpy.

The packs draw them short and wide. This narrows every model and lengthens it the more the higher a point lies, so that
walls grow a little and roofs and spires a lot. The files are changed in place and marked, so running it again changes
nothing; to try other numbers, first get the pack's files back (`git show <commit>^:<file>`, the commit that added this).

Walls and gates keep their width, since they stand in a row, and the castle pieces are lengthened evenly, since they are
stacked: a scene puts the next piece 1.45 times as high as in the pack.

Usage: python3 tools/make_tall_buildings.py
"""
import json
import struct
from pathlib import Path

import numpy as np

MODELS = Path(__file__).resolve().parent.parent / "art" / "models"
MARK = "draconis_tall"

# Pattern: width, how much taller at the ground, how much more at the top. The first that fits counts.
SHAPES = [
    ("buildings/wall_*.gltf", 1.0, 1.55, 0.0),
    ("buildings/building_well_*.gltf", 0.8, 1.3, 0.3),
    ("buildings/building_market_*.gltf", 0.85, 1.5, 0.2),
    ("buildings/building_grain.gltf", 1.0, 1.0, 0.0),
    ("buildings/building_destroyed.gltf", 0.85, 1.6, 0.3),
    ("buildings/building_castle_*.gltf", 0.78, 1.25, 0.5),
    ("buildings/building_tower_*.gltf", 0.72, 1.4, 0.45),
    ("buildings/building_church_*.gltf", 0.75, 1.3, 0.75),
    ("buildings/*.gltf", 0.76, 1.35, 0.5),
    ("castle/wall.glb", 1.0, 1.45, 0.0),
    ("castle/flag.glb", 1.0, 1.3, 0.0),
    ("castle/tower-*-roof*.glb", 0.8, 1.9, 0.0),
    ("castle/tower-*.glb", 0.8, 1.45, 0.0),
    ("nature/tent_*.glb", 0.88, 1.3, 0.1),
    ("props/tent.gltf", 0.88, 1.3, 0.1),
    ("nature/tree_*.glb", 0.84, 1.3, 0.1),
]
DTYPES = {5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read(path):
    data = path.read_bytes()
    if path.suffix == ".gltf":
        doc = json.loads(data)
        return doc, bytearray((path.parent / doc["buffers"][0]["uri"]).read_bytes())
    size = struct.unpack("<I", data[12:16])[0]
    return json.loads(data[20:20 + size]), bytearray(data[28 + size:])


def write(path, doc, blob):
    if path.suffix == ".gltf":
        (path.parent / doc["buffers"][0]["uri"]).write_bytes(blob)
        path.write_text(json.dumps(doc, indent="\t") + "\n")
        return
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON")
                     + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def points(doc, blob, index):
    """An accessor's numbers, as a view into the file's bytes."""
    accessor = doc["accessors"][index]
    view = doc["bufferViews"][accessor["bufferView"]]
    wide = WIDTH[accessor["type"]]
    start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    stride = view.get("byteStride", wide * 4)
    return np.ndarray((accessor["count"], wide), DTYPES[accessor["componentType"]], blob, start, (stride, 4))


def placed(doc):
    """[node, its place in the model] of every node with a mesh. The packs only move nodes, or scale them alike."""
    found = []

    def walk(index, at, size):
        node = doc["nodes"][index]
        size = size * node.get("scale", [1.0])[0]
        at = at + np.array(node.get("translation", [0.0, 0.0, 0.0])) * (size / node.get("scale", [1.0])[0])
        if "mesh" in node:
            found.append((node, at, size))
        for child in node.get("children", []):
            walk(child, at, size)

    for root in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        walk(root, np.zeros(3), 1.0)
    return found


def reshape(path, width, low, more):
    doc, blob = read(path)
    if doc["asset"].get("extras", {}).get(MARK):
        return False
    nodes = placed(doc)
    if any(node.get("rotation", [0, 0, 0, 1]) != [0, 0, 0, 1] for node in doc["nodes"]):
        raise SystemExit(f"{path.name} has turned parts, which this tool does not know")
    top = 0.0
    for node, at, size in nodes:
        for part in doc["meshes"][node["mesh"]]["primitives"]:
            top = max(top, at[1] + size * doc["accessors"][part["attributes"]["POSITION"]]["max"][1])

    def height(y):
        return y * low + more * np.maximum(y, 0.0) ** 2 / top

    done = set()
    for node, at, size in nodes:
        for part in doc["meshes"][node["mesh"]]["primitives"]:
            index = part["attributes"]["POSITION"]
            if index in done:
                continue
            done.add(index)
            where = points(doc, blob, index)
            before = where.astype(np.float64)
            turning = "fan" in node.get("name", "")  # the sails turn, so they stay round
            slope = low + 2.0 * more * np.maximum(at[1] + size * before[:, 1], 0.0) / top
            if turning:
                after = before * 1.25
            else:
                after = before * [width, 1.0, width]
                after[:, 1] = (height(at[1] + size * before[:, 1]) - height(at[1])) / size
                normal = points(doc, blob, part["attributes"]["NORMAL"])
                bent = normal / np.stack([np.full_like(slope, width), slope, np.full_like(slope, width)], axis=1)
                normal[:] = bent / np.maximum(np.linalg.norm(bent, axis=1, keepdims=True), 1e-9)
            where[:] = after
            doc["accessors"][index]["min"] = where.min(axis=0).tolist()
            doc["accessors"][index]["max"] = where.max(axis=0).tolist()
    parents = {child: parent for parent, node in enumerate(doc["nodes"]) for child in node.get("children", [])}
    drawn = [node.get("translation", [0.0, 0.0, 0.0]) for node in doc["nodes"]]

    def level(index):
        """How high a node lies in the model, before the change."""
        return drawn[index][1] + (level(parents[index]) if index in parents else 0.0)

    for index, node in enumerate(doc["nodes"]):
        if "translation" in node:
            start = float(height(np.float64(level(parents[index])))) if index in parents else 0.0
            node["translation"] = [drawn[index][0] * width, float(height(np.float64(level(index)))) - start, drawn[index][2] * width]
    doc["asset"].setdefault("extras", {})[MARK] = True
    write(path, doc, blob)
    return True


seen = set()
for pattern, *shape in SHAPES:
    for model in sorted(MODELS.glob(pattern)):
        if model not in seen:
            seen.add(model)
            print(model.relative_to(MODELS), "changed" if reshape(model, *shape) else "already tall")
