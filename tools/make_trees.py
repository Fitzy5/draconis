#!/usr/bin/env python3
"""Makes the four trees of art/models/nature/ (tree_default, tree_oak, tree_pineRoundA, tree_pineTallA). Needs numpy.

Slim trees with a thin trunk: pines of many ragged tiers, broadleaf trees of many small clumps of leaves on branches.
They stand in for the pack's trees and keep their file names and the names of their materials, by which the game gives
them the colors of a place. Vertex colors make the inside of a crown dark. Under 330 triangles each, since a map shows
hundreds. Always the same trees, from a fixed seed.

Usage: python3 tools/make_trees.py
"""
import json
import struct
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parent.parent / "art" / "models" / "nature"
PHI = (1 + 5 ** 0.5) / 2
BALL = np.array([(-1, PHI, 0), (1, PHI, 0), (-1, -PHI, 0), (1, -PHI, 0), (0, -1, PHI), (0, 1, PHI), (0, -1, -PHI), (0, 1, -PHI),
                 (PHI, 0, -1), (PHI, 0, 1), (-PHI, 0, -1), (-PHI, 0, 1)]) / (1 + PHI ** 2) ** 0.5
BALL_FACES = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
              (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]


class Part:
    """Triangles of one material, each with its own corners, so that every side is flat."""

    def __init__(self):
        self.points, self.normals, self.colors = [], [], []

    def triangle(self, corners, shades, middle=None):
        a, b, c = corners = [np.asarray(p, float) for p in corners]
        normal = np.cross(b - a, c - a)
        normal /= max(np.linalg.norm(normal), 1e-9)
        for point, shade in zip(corners, shades):
            soft = normal
            if middle is not None:  # partly round, so that a crown does not glitter
                out = point - middle
                soft = normal + out / max(np.linalg.norm(out), 1e-9)
                soft = soft / np.linalg.norm(soft)
            self.points.append(point)
            self.normals.append(soft)
            self.colors.append((shade, shade, shade, 1.0))


def limb(bark, foot, tip, thick, thin, sides=5):
    foot, tip = np.asarray(foot, float), np.asarray(tip, float)
    along = (tip - foot) / np.linalg.norm(tip - foot)
    side = np.cross(along, (0, 0, 1) if abs(along[2]) < 0.9 else (1, 0, 0))
    side /= np.linalg.norm(side)
    other = np.cross(side, along)
    ring = [np.cos(t) * side + np.sin(t) * other for t in np.arange(sides) * 2 * np.pi / sides]
    for i in range(sides):
        a, b = ring[i], ring[(i + 1) % sides]
        low_a, low_b, high_a, high_b = foot + a * thick, foot + b * thick, tip + a * thin, tip + b * thin
        bark.triangle((low_a, high_b, low_b), (0.75, 1, 0.75))
        bark.triangle((low_a, high_a, high_b), (0.75, 1, 1))


def clump(leaves, rng, middle, size, shade):
    """An uneven ball of leaves, light on top."""
    points = BALL * (1 + (rng.random((12, 1)) - 0.5) * 0.55) * size
    turn = rng.random() * 6.283
    points = points @ np.array([(np.cos(turn), 0, np.sin(turn)), (0, 1, 0), (-np.sin(turn), 0, np.cos(turn))])
    light = shade * (0.78 + 0.3 * points[:, 1] / np.max(size))
    for a, b, c in BALL_FACES:
        leaves.triangle([points[i] + middle for i in (a, b, c)], light[[a, b, c]], np.asarray(middle) - (0, size[1] * 0.4, 0))


def tier(leaves, rng, y, tall, reach, points):
    """One ragged ring of drooping branches around the trunk."""
    top = np.array((0, y + tall, 0))
    start = rng.random() * 6.283
    rim = []
    for i in range(points * 2):
        turn = start + i * np.pi / points
        far = reach * (rng.uniform(0.85, 1.15) if i % 2 == 0 else 0.55)
        rim.append((np.cos(turn) * far, y + (rng.uniform(-0.05, 0.03) if i % 2 == 0 else tall * 0.25), np.sin(turn) * far))
    for i in range(points * 2):
        j = (i + 1) % (points * 2)
        leaves.triangle((top, rim[j], rim[i]), (0.5, 1.05 if j % 2 == 0 else 0.6, 1.05 if i % 2 == 0 else 0.6), np.array((0, y, 0)))


def pine(rng, height, reach, tiers, bare, points):
    bark, leaves = Part(), Part()
    limb(bark, (0, 0, 0), (0, height * 0.85, 0), 0.045, 0.012)
    for i in range(tiers):
        part = i / (tiers - 1)
        step = (height - bare) / tiers
        tier(leaves, rng, bare + i * step * 0.98, step * 1.75 if i < tiers - 1 else step * 1.1,
             reach * (1 - part) ** 0.8 + 0.055, points)
    return bark, leaves


def broadleaf(rng, height, reach, bare, clumps, size):
    bark, leaves = Part(), Part()
    limb(bark, (0, 0, 0), (0.02, height * 0.72, 0), 0.055, 0.02)
    golden = 2.39996
    for i in range(clumps):
        part = (i + 0.5) / clumps
        y = bare + (height - bare) * (0.08 + part * 0.8)
        out = reach * np.sin(np.pi * (0.2 + part * 0.72)) * rng.uniform(0.6, 1.0) * (0.0 if i == clumps - 1 else 1.0)
        middle = np.array((np.cos(i * golden) * out, y, np.sin(i * golden) * out))
        big = size * rng.uniform(0.8, 1.15) * (1.12 - part * 0.35)
        if part < 0.45:
            limb(bark, (0.01, y - 0.28, 0), middle, 0.022, 0.01, 3)
        clump(leaves, rng, middle, np.array((big, big * 1.2, big)), 0.8 + part * 0.25)
    return bark, leaves


def write(name, parts):
    blob, views, accessors, primitives = b"", [], [], []
    for index, part in enumerate(parts.values()):
        attributes = {}
        for key, kind, values in (("POSITION", "VEC3", part.points), ("NORMAL", "VEC3", part.normals), ("COLOR_0", "VEC4", part.colors)):
            data = np.asarray(values, np.float32)
            views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": 34962})
            accessors.append({"bufferView": len(views) - 1, "componentType": 5126, "count": len(data), "type": kind,
                              "min": data.min(0).tolist(), "max": data.max(0).tolist()})
            attributes[key] = len(accessors) - 1
            blob += data.tobytes()
        primitives.append({"attributes": attributes, "material": index})
    doc = {
        "asset": {"version": "2.0", "generator": "tools/make_trees.py"},
        "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": name, "mesh": 0}],
        "meshes": [{"name": name, "primitives": primitives}],
        "materials": [{"name": material, "pbrMetallicRoughness": {"baseColorFactor": color, "metallicFactor": 0, "roughnessFactor": 1}}
                      for material, color in zip(parts, ([0.13, 0.07, 0.05, 1], [0.06, 0.12, 0.05, 1]))],
        "buffers": [{"byteLength": len(blob)}], "bufferViews": views, "accessors": accessors,
    }
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    (OUT / f"{name}.glb").write_bytes(b"glTF" + struct.pack("<II", 2, 28 + len(text) + len(blob))
                                      + struct.pack("<I", len(text)) + b"JSON" + text + struct.pack("<I", len(blob)) + b"BIN\0" + blob)
    print(name, sum(len(part.points) for part in parts.values()) // 3, "triangles")


rng = np.random.default_rng(27)
write("tree_default", dict(zip(("woodBark", "leafsGreen"), broadleaf(rng, 2.45, 0.2, 0.55, 12, 0.2))))
write("tree_oak", dict(zip(("woodBark", "leafsGreen"), broadleaf(rng, 1.95, 0.3, 0.6, 11, 0.21))))
write("tree_pineRoundA", dict(zip(("woodBarkDark", "leafsDark"), pine(rng, 2.0, 0.34, 8, 0.32, 8))))
write("tree_pineTallA", dict(zip(("woodBarkDark", "leafsDark"), pine(rng, 2.35, 0.26, 10, 0.4, 7))))
