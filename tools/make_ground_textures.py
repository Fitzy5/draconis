#!/usr/bin/env python3
"""Makes the ground and wall textures of the battlefields and dungeons in art/textures/ (M27-T8). Needs Pillow and numpy.

- ground_<place>.png: 128x128, one battle tile: close colors in soft patches, with fine blades, grains, joints and cracks
  one or two pixels wide. Edges meet on all sides.
- wall_blocks.png, wall_rock.png, wall_leaves.png, wall_bark.png: 128x128, pale gray, multiplied with the color of walls,
  rocks and trees.
- dungeon_<crypt|mine|tower>.png: the color sheet of the KayKit dungeon pieces (8x4 swatches) in the palette's colors.

Colors are read from data/visuals/palette.tres. A picture that exists is kept, since it may be painted by hand; --force makes it
again, for example after changing a color.

Usage: python3 tools/make_ground_textures.py [--force] [name ...]      for example: --force ground_old_crypt wall_blocks
"""
import re
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "textures"
SHEET = ROOT / "art" / "models" / "dungeon" / "dungeon_texture.png"
SIZE = 128
PALETTE = {
    name: tuple(float(part) for part in value.split(",")[:3])
    for name, value in re.findall(r"^(\w+) = Color\(([^)]*)\)", (ROOT / "data/visuals/palette.tres").read_text(), re.M)
}

# Place: how it is laid, its color, the color of its patches and how far they go towards it.
GROUNDS = {
    "green_fields": ("patches", "ground_fields", "grass_tuft", 0.35),
    "old_forest": ("patches", "ground_forest", "dirt", 0.3),
    "river_marsh": ("patches", "ground_marsh", "water", 0.3),
    "ash_mountains": ("cracks", "ground_ash", "stone_pale", 0.2),
    "red_lands": ("cracks", "ground_red", "stone_red", 0.6),
    "old_crypt": ("slabs", "ground_crypt", "stone", 0.35),
    "ember_mine": ("patches", "ground_mine", "stone_dark", 0.35),
    "red_castle": ("cobbles", "ground_castle", "straw", 0.3),
    "cave": ("patches", "shore", "water", 0.35),
    "tower": ("planks", "straw", "road", 0.4),
    "town_street": ("cobbles", "stone", "stone_pale", 0.6),
    "camp": ("patches", "dirt", "straw", 0.35),
    "ruin": ("slabs", "stone_pale", "grass_tuft", 0.45),
    "burnt_town": ("cracks", "stone_dark", "stone", 0.35),
}

# The pack's swatches, row by row from the top left; what differs between the sheets comes after.
SWATCHES = [
    "stone_dark", "stone", "wood", "stone_dark", "wood", "stone", "straw", "stone",
    "stone_pale", "straw", "steel", "cloth_dark", "leaf_red", "steel_dark", "leaf_marsh", "skin",
    "leaf_dead", "leaf_forest", "stone_red", "leaf_red", "gold", "gold", "steel_dark", "gold",
    "bone", "straw", "steel_dark", "leaf_forest", "leaf_forest", "stone", "stone", "stone",
]
SHEETS = {
    "crypt": {5: "ground_crypt"},
    "mine": {0: "bark", 1: "brick", 5: "ground_mine", 7: "ground_mine", 16: "leaf_marsh"},
    "tower": {0: "stone", 1: "stone_pale", 3: "stone", 5: "stone_pale", 7: "stone_pale", 16: "stone"},
}


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def shade(color, amount):
    return tuple(min(c * amount, 1.0) for c in color)


def to_bytes(color):
    return tuple(round(c * 255) for c in color)


def noise(rng, cells):
    """Smooth noise from 0 to 1 that repeats after SIZE pixels, in `cells` waves."""
    grid = rng.random((cells, cells))
    at = np.arange(SIZE) * cells / SIZE
    low = at.astype(int)
    part = at - low
    part = part * part * (3 - 2 * part)
    high = (low + 1) % cells
    across = grid[:, low] * (1 - part) + grid[:, high] * part
    return across[low] * (1 - part[:, None]) + across[high] * part[:, None]


def rough(rng, cells, layers=4):
    """Noise with ever finer noise on top, 0 to 1 with its middle at 0.5."""
    total = sum(noise(rng, cells * 2 ** i) * 0.5 ** i for i in range(layers))
    return (total - total.min()) / (total.max() - total.min())


def cells(rng, count, jitter=0.8):
    """Uneven stones on a grid of count x count, over the edges too: [a number per stone, how near its joint a pixel is]."""
    step = SIZE / count
    middles = (np.stack(np.meshgrid(np.arange(count), np.arange(count), indexing="ij"), -1) + 0.5
               + (rng.random((count, count, 2)) - 0.5) * jitter) * step
    tones = rng.random((count, count))
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    first = np.full((SIZE, SIZE), 1e9)
    second = first.copy()
    tone = np.zeros((SIZE, SIZE))
    for (row, column), value in np.ndenumerate(tones):
        away = [np.abs(axis - middle) for axis, middle in ((y, middles[row, column, 0]), (x, middles[row, column, 1]))]
        far = np.hypot(*(np.minimum(d, SIZE - d) for d in away))
        nearest = far < first
        second = np.where(nearest, first, np.minimum(second, far))
        tone = np.where(nearest, value, tone)
        first = np.where(nearest, far, first)
    return tone, second - first


def bricks(rng, columns, rows, joint):
    """Rows of cut stones, every other one shifted by half: [a number per stone, light at its top edge and shadow at its
    bottom edge from 1 to -1, whether a pixel is a joint]."""
    wide, high = SIZE // columns, SIZE // rows
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    row = y // high
    x = (x + row % 2 * (wide // 2)) % SIZE
    tone = rng.random((rows, columns))[row, x // wide]
    left, up = x % wide, y % high
    edge = ((up < joint + 2) | (left < joint + 2)) * 1.0 - ((up >= high - 2) | (left >= wide - 2)) * 1.0
    return tone, edge, (left < joint) | (up < joint)


def blades(rng, light, count, longest):
    """Draws short upright strokes, light at the tip and dark at the root, into an array of shades."""
    for _ in range(count):
        x, y, tall = rng.integers(SIZE), rng.integers(SIZE), rng.integers(3, longest + 1)
        lean = rng.integers(-1, 2)
        strength = rng.uniform(0.5, 1.0)
        for i in range(tall):
            light[(y - i) % SIZE, (x + (lean if i > tall // 2 else 0)) % SIZE] = strength * (i / (tall - 1) * 1.6 - 0.6)


def specks(rng, light, count, amount):
    """Small stones: a light pixel or two with a dark one below."""
    for _ in range(count):
        x, y, wide = rng.integers(SIZE), rng.integers(SIZE), rng.integers(1, 4)
        for i in range(wide):
            light[y, (x + i) % SIZE] = amount
            light[(y + 1) % SIZE, (x + i) % SIZE] = -amount


def picture(colors, light, steps=0.035):
    """Colors (0 to 1) times 1 + light, cut into even steps, so that it stays pixel art."""
    light = np.round(light / steps) * steps
    return Image.fromarray((np.clip(colors * (1 + light[..., None]), 0, 1) * 255).round().astype(np.uint8), "RGB")


def ground(name):
    kind, base_name, patch_name, amount = GROUNDS[name]
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    base = np.array(PALETTE[base_name])
    pale = np.array(mix(PALETTE[base_name], PALETTE[patch_name], amount))
    patches = rough(rng, 4)
    grain = rng.random((SIZE, SIZE)) - 0.5
    light = (rough(rng, 6) - 0.5) * 0.16 + grain * 0.07
    share = np.clip((patches - 0.45) * 4 + grain * 0.6, 0, 1)
    if kind in ("slabs", "cobbles", "planks"):
        if kind == "slabs":
            tone, edge, joint = bricks(rng, 2, 2, 2)
        elif kind == "planks":
            tone, edge, joint = bricks(rng, 1, 8, 1)
            light += (np.repeat(rng.random((SIZE, 1)), SIZE, 1) - 0.5) * 0.12 + (noise(rng, 32).T - 0.5) * 0.04
        else:
            tone, near = cells(rng, 9)
            edge, joint = np.clip(1 - near / 5, 0, 1) * -1.0, near < 1.6
        share = np.clip(tone + (patches - 0.5) * 0.5, 0, 1)
        cracks = np.abs(rough(rng, 3) - 0.5) < 0.008
        light += (tone - 0.5) * 0.14 + edge * 0.07
        light = np.where(cracks, light - 0.14, light)
        light = np.where(joint, -0.3 + grain * 0.08, light)
    elif kind == "cracks":
        tone, near = cells(rng, 4, 1.0)
        light += (tone - 0.5) * 0.08
        light = np.where(near < 1.3, -0.24, np.where(near < 2.6, light + 0.07, light))
        specks(rng, light, 70, 0.14)
    else:
        drawn = np.full((SIZE, SIZE), np.nan)
        if patch_name in ("grass_tuft", "dirt", "water") and name != "cave":
            blades(rng, drawn, 620, 6)
        specks(rng, drawn, 40, 0.7)
        light = np.where(np.isnan(drawn), light, light + np.nan_to_num(drawn) * 0.17)
    return picture(base + (pale - base) * np.round(share * 3)[..., None] / 3, light)


def wall(name):
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    grain = rng.random((SIZE, SIZE)) - 0.5
    if name == "blocks":
        tone, edge, joint = bricks(rng, 2, 4, 2)
        light = 0.86 + (tone - 0.5) * 0.16 + edge * 0.08 + (rough(rng, 8) - 0.5) * 0.16 + grain * 0.05
        light = np.where(np.abs(rough(rng, 4) - 0.5) < 0.007, light - 0.16, light)
        light = np.where(joint, 0.52 + grain * 0.06, light)
    elif name == "leaves":
        tone, near = cells(rng, 26, 1.0)
        light = 0.72 + (tone - 0.5) * 0.5 + grain * 0.1
        light = np.where(near < 0.9, 0.42, light)
    elif name == "bark":
        light = 0.8 + (rough(rng, 24).T * 0.6 + np.repeat(rng.random((1, SIZE)), SIZE, 0) * 0.4 - 0.5) * 0.4 + grain * 0.08
    else:
        ridges = 1 - np.abs(rough(rng, 4, 5) - 0.5) * 2
        light = 0.6 + ridges * 0.3 + (rough(rng, 8) - 0.5) * 0.24 + grain * 0.06
        light = np.where(ridges > 0.985, 0.56, light)
    return picture(np.ones((SIZE, SIZE, 3)), light - 1)


def sheet(name):
    """Keeps the light and dark of every swatch and changes its color."""
    source = Image.open(SHEET).convert("L").resize((128, 64), Image.Resampling.NEAREST)
    result = Image.new("RGB", source.size)
    for index, color_name in enumerate(SWATCHES):
        color = PALETTE[SHEETS[name].get(index, color_name)]
        left, top = index % 8 * 16, index // 8 * 16
        box = (left, top, left + 16, top + 16)
        gray = source.crop(box)
        values = list(gray.tobytes())
        middle = max(sum(values) / len(values), 1.0)
        part = Image.new("RGB", (16, 16))
        # Four steps from dark to light. A little brighter than the palette, since the wall pictures darken it again.
        part.putdata([to_bytes(shade(color, 1.1 * min(max(round(v / middle * 5) / 5, 0.75), 1.3))) for v in values])
        result.paste(part, box)
    return result


pictures = {f"ground_{name}": (ground, name) for name in GROUNDS}
pictures |= {f"wall_{name}": (wall, name) for name in ("blocks", "rock", "leaves", "bark")}
pictures |= {f"dungeon_{name}": (sheet, name) for name in SHEETS}
OUT.mkdir(exist_ok=True)
force = "--force" in sys.argv
for wanted in [name for name in sys.argv[1:] if name != "--force"] or pictures:
    if wanted not in pictures:
        sys.exit(f"There is no picture '{wanted}'. Choose from: {', '.join(pictures)}")
    if (OUT / f"{wanted}.png").exists() and not force:
        print(f"{wanted}.png exists, kept")
        continue
    make, argument = pictures[wanted]
    make(argument).save(OUT / f"{wanted}.png")
    print(f"{wanted}.png")
