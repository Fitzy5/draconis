#!/usr/bin/env python3
"""Makes the ground and wall textures of the battlefields and dungeons in art/textures/ (M27-T8). Needs Pillow.

- ground_<place>.png: 32x32, one battle tile, two or three close colors in large patches. Edges meet on all sides.
- wall_blocks.png, wall_rock.png: 32x32, pale gray, multiplied with the color of walls and rocks.
- dungeon_<crypt|mine|tower>.png: the color sheet of the KayKit dungeon pieces (8x4 swatches) in the palette's colors.

Colors are read from data/visuals/palette.tres. A picture that exists is kept, since it may be painted by hand; --force makes it
again, for example after changing a color.

Usage: python3 tools/make_ground_textures.py [--force] [name ...]      for example: --force ground_old_crypt wall_blocks
"""
import random
import re
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "textures"
SHEET = ROOT / "art" / "models" / "dungeon" / "dungeon_texture.png"
SIZE = 32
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


def blotches(rng, cells):
    """Smooth noise from 0 to 1 that repeats after SIZE pixels."""
    grid = [[rng.random() for _ in range(cells)] for _ in range(cells)]

    def at(x, y):
        gx, gy = x * cells / SIZE, y * cells / SIZE
        ix, iy = int(gx), int(gy)
        fx, fy = (t * t * (3 - 2 * t) for t in (gx - ix, gy - iy))
        a, b = (grid[(iy + j) % cells][ix % cells] * (1 - fx) + grid[(iy + j) % cells][(ix + 1) % cells] * fx for j in (0, 1))
        return a * (1 - fy) + b * fy

    return at


def stones(rng, columns, rows, joint):
    """Rows of stones, every other one shifted by half: a pixel's stone as a number from 0 to 1, or None in a joint."""
    tones = [[rng.random() for _ in range(columns)] for _ in range(rows)]
    wide, high = SIZE // columns, SIZE // rows

    def at(x, y):
        row = y // high
        x = (x + (wide // 2 if row % 2 else 0)) % SIZE
        if x % wide < joint or y % high < joint:
            return None
        return tones[row][x // wide]

    return at


def draw(paint):
    image = Image.new("RGB", (SIZE, SIZE))
    image.putdata([to_bytes(paint(x, y)) for y in range(SIZE) for x in range(SIZE)])
    return image


def ground(name):
    kind, base_name, patch_name, amount = GROUNDS[name]
    rng = random.Random(name)
    base = PALETTE[base_name]
    pale = mix(base, PALETTE[patch_name], amount)
    dark = shade(base, 0.86)
    noise = blotches(rng, 5)
    if kind == "slabs" or kind == "cobbles":
        stone = stones(rng, 2, 2, 2) if kind == "slabs" else stones(rng, 4, 4, 1)

        def paint(x, y):
            tone = stone(x, y)
            return shade(base, 0.72) if tone is None else mix(base, pale, round(tone * 2) / 2)
    elif kind == "planks":
        plank = stones(rng, 1, 4, 0)

        def paint(x, y):
            return shade(base, 0.66) if y % 8 == 0 else mix(base, pale, round(plank(x, y) * 2) / 2)
    elif kind == "cracks":
        def paint(x, y):
            value = noise(x, y)
            return shade(base, 0.78) if abs(value - 0.5) < 0.035 else pale if value > 0.6 else base
    else:
        def paint(x, y):
            value = noise(x, y)
            return pale if value > 0.6 else dark if value < 0.32 else base
    return draw(paint)


def wall(name):
    rng = random.Random(name)
    if name == "blocks":
        stone = stones(rng, 2, 4, 1)
        return draw(lambda x, y: (0.6,) * 3 if stone(x, y) is None else (0.84 + 0.08 * round(stone(x, y) * 2),) * 3)
    noise = blotches(rng, 6)
    return draw(lambda x, y: (0.72 + 0.14 * min(int(noise(x, y) * 3.2), 2),) * 3)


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
pictures |= {f"wall_{name}": (wall, name) for name in ("blocks", "rock")}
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
