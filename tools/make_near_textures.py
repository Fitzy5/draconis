#!/usr/bin/env python3
"""Makes the textures of the places walked in first person, in art/textures/near/ (M32-T4). Needs Pillow and numpy.

Every picture comes as two files, 512x512, whose edges meet on all sides:
- <name>.png: the color, with the roughness in its alpha channel (worn stone and wet rock shine in the light of a torch);
- <name>_normal.png: the relief (OpenGL, green up), made from the same heights.

`ground_*` bring their own colors, from data/visuals/palette.tres. The others are pale gray and are multiplied with the
color of the wall, beam or roof they are laid on (PlaceMaterials.near). A picture that exists is kept, since it may be
painted by hand; --force makes it again.

Usage: python3 tools/make_near_textures.py [--force] [name ...]      for example: --force blocks ground_cave
"""
import re
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "textures" / "near"
SIZE = 512
PALETTE = {
    name: np.array([float(part) for part in value.split(",")[:3]])
    for name, value in re.findall(r"^(\w+) = Color\(([^)]*)\)", (ROOT / "data/visuals/palette.tres").read_text(), re.M)
}
Y, X = np.mgrid[0:SIZE, 0:SIZE].astype(float)


def noise(rng, across, down=None):
    """Smooth noise from 0 to 1 that repeats after the picture, in `across` by `down` waves."""
    down = down or across
    grid = rng.random((down, across))

    def steps(count):
        at = np.arange(SIZE) * count / SIZE
        low = at.astype(int)
        part = at - low
        return low, (low + 1) % count, part * part * (3 - 2 * part)

    left, right, px = steps(across)
    top, bottom, py = steps(down)
    rows = grid[:, left] * (1 - px) + grid[:, right] * px
    return rows[top] * (1 - py[:, None]) + rows[bottom] * py[:, None]


def rough(rng, across, down=None, layers=5, keep=0.5):
    """Noise with ever finer noise on top, 0 to 1."""
    down = down or across
    total = sum(noise(rng, across * 2 ** i, down * 2 ** i) * keep ** i for i in range(layers)
                if max(across, down) * 2 ** i <= SIZE)
    return (total - total.min()) / (total.max() - total.min())


def blur(field, times):
    """A soft copy; repeats over the edges."""
    for reach in (1, 2, 4, 8)[:times]:
        field = sum(np.roll(field, (i * reach, j * reach), (0, 1)) for i in (-1, 0, 1) for j in (-1, 0, 1)) / 9
    return field


def cells(rng, count, jitter=0.9, warp=0.0):
    """Uneven stones on a grid of count x count: [a number per stone, distance to its middle, distance to its joint]."""
    step = SIZE / count
    middles = (np.stack(np.meshgrid(np.arange(count), np.arange(count), indexing="ij"), -1) + 0.5
               + (rng.random((count, count, 2)) - 0.5) * jitter) * step
    tones = rng.random((count, count))
    y = Y + (rough(rng, 8) - 0.5) * warp
    x = X + (rough(rng, 8) - 0.5) * warp
    first = np.full((SIZE, SIZE), 1e9)
    second = first.copy()
    tone = np.zeros((SIZE, SIZE))
    for (row, column), value in np.ndenumerate(tones):
        away = [np.abs(axis - middle) % SIZE for axis, middle in
                ((y, middles[row, column, 0]), (x, middles[row, column, 1]))]
        far = np.hypot(*(np.minimum(d, SIZE - d) for d in away))
        nearest = far < first
        second = np.where(nearest, first, np.minimum(second, far))
        tone = np.where(nearest, value, tone)
        first = np.where(nearest, far, first)
    return tone, first, (second - first) / 2


def bricks(rng, columns, rows, warp=5.0):
    """Rows of cut stones, every other one shifted: [a number per stone, distance to its edge, place in it across, down]."""
    wide, high = SIZE / columns, SIZE / rows
    y = (Y + (rough(rng, 10) - 0.5) * warp) % SIZE
    row = (y // high).astype(int) % rows
    shift = (np.arange(rows) % 2 * 0.5 + (rng.random(rows) - 0.5) * 0.3)[row]
    x = (X + (rough(rng, 10) - 0.5) * warp + shift * wide) % SIZE
    column = (x // wide).astype(int) % columns
    across, down = x % wide, y % high
    edge = np.minimum(np.minimum(across, wide - across), np.minimum(down, high - down))
    return rng.random((rows, columns))[row, column], edge, across / wide, down / high


def cracks(rng, waves, width):
    """Thin wandering lines, 1 in their middle; only in some parts of the picture."""
    line = np.clip(1 - np.abs(rough(rng, waves) - 0.5) / width, 0, 1)
    return line * np.clip((noise(rng, 5) - 0.5) * 6, 0, 1)


def save(name, color, height, roughness, depth=1.0):
    """`color`: 0 to 1, gray or RGB; `height` in pixels. Hollows are darkened, edges lightened."""
    hollow = np.clip((height - blur(height, 4)) * 0.055 * depth, -0.45, 0.22)
    if color.ndim == 2:
        color = np.repeat(color[..., None], 3, 2)
    color = np.clip(color * (1 + hollow[..., None]), 0, 1)
    picture = np.concatenate([color, np.clip(roughness, 0.05, 1)[..., None]], 2)
    Image.fromarray((picture * 255).round().astype(np.uint8), "RGBA").save(OUT / f"{name}.png", optimize=True)
    right = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2 * depth
    down = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2 * depth
    normal = np.stack([-right, down, np.ones_like(height)], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    Image.fromarray(((normal * 0.5 + 0.5) * 255).round().astype(np.uint8), "RGB").save(OUT / f"{name}_normal.png", optimize=True)


def blend(a, b, share):
    return a + (b - a) * np.clip(share, 0, 1)[..., None]


def stone_face(rng, tone, edge, bevel, joint):
    """Height and light of hewn stones: a worn edge, a face that bulges a little, chisel pits and cracks."""
    worn = edge + (rough(rng, 20) - 0.5) * 7
    height = np.clip((worn - joint) / bevel, 0, 1) ** 0.6 * 7
    face = rough(rng, 9)
    pits = np.clip(rough(rng, 40, layers=3) - 0.66, 0, 1) * 10
    split = cracks(rng, 5, 0.016)
    height = height + (face - 0.5) * 4 + (tone - 0.5) * 3 - pits - split * 4 + rng.random((SIZE, SIZE)) * 0.35
    light = 0.78 + (tone - 0.5) * 0.24 + (face - 0.5) * 0.26 - split * 0.22 - pits * 0.03
    in_joint = np.clip((joint + 1.5 - worn) / 2, 0, 1)
    return height, light * (1 - in_joint * 0.5), in_joint


# --- Walls, beams and roofs: pale gray --------------------------------------------------------------------------------

def blocks(rng):
    tone, edge, _, down = bricks(rng, 3, 5)
    height, light, joint = stone_face(rng, tone, edge, 9, 3)
    drips = np.clip(rough(rng, 26, 2) - 0.5, 0, 1) * 0.35 # damp that ran down
    save("blocks", light - drips, height, 0.86 - drips * 1.1 + joint * 0.1)


def small_bricks(rng):
    tone, edge, _, _ = bricks(rng, 5, 11, 4)
    height, light, joint = stone_face(rng, tone, edge, 6, 2.5)
    save("bricks", light + 0.04, height * 0.8, 0.9 + joint * 0.1)


def rock(rng):
    tone, _, edge = cells(rng, 5, 1.0, 90)
    small, _, small_edge = cells(rng, 13, 1.0, 50)
    layers = rough(rng, 3, 14)
    fine = rough(rng, 12, layers=6, keep=0.62)
    height = np.clip(edge / 16, 0, 1) * 7 + np.clip(small_edge / 8, 0, 1) * 3 + tone * 9 + small * 4 + layers * 7 + fine * 9
    light = 0.6 + (layers - 0.5) * 0.24 + (fine - 0.5) * 0.4 + (tone - 0.5) * 0.14 + (small - 0.5) * 0.1
    save("rock", light + 0.08, height, 0.72 + (fine - 0.5) * 0.5)


def wood(rng):
    """Grain that runs up, with knots and splits."""
    bend = (rough(rng, 4, 2) - 0.5) * 40
    column = ((X + bend) % SIZE).astype(int)
    fibers = rough(rng, 64, 2, layers=3, keep=0.7)
    rings = 0.5 + 0.5 * np.sin((X + bend + rough(rng, 6, 2) * 60) * 2 * np.pi / SIZE * 22)
    splits = np.clip(rng.random(SIZE)[column] - 0.93, 0, 1) * 14 * np.clip((noise(rng, 24, 4) - 0.45) * 5, 0, 1)
    height = fibers * 5 + rings * 2 - splits * 5
    save("wood", 0.72 + (fibers - 0.5) * 0.42 + (rings - 0.5) * 0.14 - splits * 0.35, height, 0.82 - (fibers - 0.5) * 0.3)


def plaster(rng):
    lumps = rough(rng, 6, layers=6, keep=0.6)
    split = cracks(rng, 4, 0.012)
    fallen = np.clip((rough(rng, 5) - 0.68) * 30, 0, 1) # where it came off, bricks show
    tone, edge, _, _ = bricks(rng, 5, 11, 4)
    under = np.clip(edge / 6, 0, 1) * 4
    height = (lumps * 7 + 7 - split * 4) * (1 - fallen) + under * fallen
    light = (0.84 + (lumps - 0.5) * 0.24 - split * 0.25) * (1 - fallen) + (0.45 + tone * 0.2) * fallen
    save("plaster", light - np.clip(rough(rng, 20, 2) - 0.55, 0, 1) * 0.3, height, 0.93 + 0 * lumps)


def shingles(rng):
    tone, edge, _, down = bricks(rng, 8, 8, 3)
    fibers = rough(rng, 48, 4, layers=3)
    height = down * 11 + np.clip(edge / 3, 0, 1) * 3 + fibers * 2 + tone * 3
    light = 0.62 + (tone - 0.5) * 0.34 + (fibers - 0.5) * 0.22 + (down - 0.5) * 0.24
    save("shingles", light, height, 0.85 - (tone - 0.5) * 0.2)


def leaves(rng):
    """Ivy and moss: small leaves, each tipped another way."""
    tone, middle, edge = cells(rng, 30, 1.0, 12)
    dome = np.clip(edge / 5, 0, 1) ** 0.7
    height = dome * 7 + tone * 9
    save("leaves", 0.3 + tone * 0.45 + dome * 0.25, height, 0.75 - tone * 0.15)


def cloth(rng):
    """A coarse weave, worn in patches."""
    threads = 64
    across = np.abs(np.sin(X * np.pi * threads / SIZE))
    down = np.abs(np.sin(Y * np.pi * threads / SIZE))
    over = ((X * threads // SIZE + Y * threads // SIZE) % 2).astype(bool)
    weave = np.where(over, across, down)
    worn = rough(rng, 5, layers=6)
    save("cloth", 0.62 + weave * 0.2 + (worn - 0.5) * 0.4, weave * 2.5 + worn * 6, 0.97 + 0 * worn)


# --- Grounds: in the palette's colors ---------------------------------------------------------------------------------

def slab_ground(name, base, other, moss=None, dirt=0.25):
    def make(rng):
        tone, edge, _, _ = bricks(rng, 2, 3, 9)
        height, light, joint = stone_face(rng, tone, edge, 7, 3)
        color = blend(PALETTE[base], PALETTE[other], tone * 0.8) * (light + 0.16)[..., None]
        polish = np.clip(edge / 40, 0, 1) * np.clip(rough(rng, 4) * 1.6 - 0.3, 0, 1) # where many feet went
        roughness = 0.86 - polish * 0.45
        dust = np.clip((rough(rng, 6) - 0.55) * 4, 0, 1) * dirt + joint * dirt
        color = blend(color, PALETTE["dirt"] * 0.6, dust)
        roughness += dust * 0.4
        if moss:
            grown = np.clip((rough(rng, 5, layers=6) - 0.5) * 7 + joint * 0.9, 0, 1)
            tufts = rough(rng, 60, layers=3)
            color = blend(color, PALETTE[moss] * (0.45 + tufts * 0.6)[..., None], grown)
            height = height + grown * (2 + tufts * 5)
            roughness += grown * 0.5
        save(name, color, height, roughness)
    return make


def earth_ground(name, base, other, stones=0.5, stone_color="stone", wet=0.0, ash=0.0):
    def make(rng):
        lumps = rough(rng, 5, layers=7, keep=0.62)
        patches = np.clip((rough(rng, 4) - 0.42) * 3.5, 0, 1)
        height = lumps * 20
        color = blend(PALETTE[base], PALETTE[other], patches * 0.6) * (0.66 + lumps * 0.6)[..., None]
        roughness = 0.97 - patches * 0.06
        for count, size in ((9, 13), (24, 5.5)):
            tone, middle, _ = cells(rng, count, 0.9, 44)
            radius = size * (0.45 + tone * 0.9) * (tone * 7 % 1 < stones)
            dome = np.sqrt(np.clip(1 - (middle / np.maximum(radius, 0.01)) ** 2, 0, 1))
            pebble = np.clip(dome * 3, 0, 1)
            color = blend(color, PALETTE[stone_color] * (0.62 + tone * 0.5)[..., None], pebble)
            height = height + dome * radius * 0.55
            roughness = roughness * (1 - pebble) + 0.72 * pebble
        if wet:
            puddle = np.clip((0.43 - blur(lumps, 3)) * 14, 0, 1)
            color = blend(color * (1 - wet * 0.3), PALETTE["water_deep"] * 0.7, puddle * 0.75)
            height = height * (1 - puddle * 0.9) + 7 * puddle * 0.9
            roughness = (roughness - wet * 0.3) * (1 - puddle) + 0.08 * puddle
        if ash:
            tone, _, edge = cells(rng, 7, 1.0, 40)
            gap = np.clip(1 - edge / 2.5, 0, 1) * np.clip((rough(rng, 4) - 0.4) * 5, 0, 1)
            height = height - gap * 6
            color = color * (1 - gap * 0.5)[..., None]
        save(name, color, height, roughness, 0.8)
    return make


def cobble_ground(name, base, other):
    def make(rng):
        tone, middle, edge = cells(rng, 11, 0.75, 6)
        worn = edge + (rough(rng, 24) - 0.5) * 3
        dome = np.clip((worn - 1.5) / 9, 0, 1) ** 0.5
        face = rough(rng, 20)
        joint = np.clip((3 - worn) / 2, 0, 1)
        height = dome * 10 + tone * 3 + face * 2.5
        color = blend(PALETTE[base], PALETTE[other], tone) * (0.72 + (face - 0.5) * 0.3 + dome * 0.2)[..., None]
        color = blend(color, PALETTE["dirt"] * 0.5, joint * 0.85)
        save(name, color, height, 0.88 - dome * 0.34 + joint * 0.3)
    return make


def plank_ground(name, base, other):
    def make(rng):
        boards = 6
        wide = SIZE / boards
        board = (Y // wide).astype(int)
        down = Y % wide
        ends = rng.random(boards)[board] * SIZE
        gap = np.minimum(np.minimum(down, wide - down), np.abs((X - ends + SIZE / 2) % SIZE - SIZE / 2))
        tone = (rng.random(boards)[board] + (((X - ends) % SIZE) > SIZE / 2) * 0.0)
        fibers = rough(rng, 3, 96, layers=2, keep=0.7)
        rings = 0.5 + 0.5 * np.sin((Y + tone * 300 + rough(rng, 3, 6) * 70) * 2 * np.pi / SIZE * 26)
        flat = np.clip(gap / 4, 0, 1)
        nails = np.zeros((SIZE, SIZE))
        for share in (0.22, 0.78):
            for side in (-12, 12):
                nails += np.hypot((X - ends - side + SIZE / 2) % SIZE - SIZE / 2, down - share * wide) < 3.5
        height = flat * 6 + fibers * 3 + rings * 1.2 + tone * 2 - nails * 2
        color = blend(PALETTE[base], PALETTE[other], tone) * (0.72 + (fibers - 0.5) * 0.4 + (rings - 0.5) * 0.14)[..., None]
        color = color * (0.3 + 0.7 * np.clip(gap / 2.5, 0, 1))[..., None] * (1 - nails * 0.55)[..., None]
        worn = np.clip(rough(rng, 4) * 1.5 - 0.3, 0, 1)
        save(name, color, height, 0.85 - worn * 0.35)
    return make


PICTURES = {
    "blocks": blocks, "bricks": small_bricks, "rock": rock, "wood": wood, "plaster": plaster, "shingles": shingles,
    "leaves": leaves, "cloth": cloth,
    "ground_old_crypt": slab_ground("ground_old_crypt", "ground_crypt", "stone"),
    "ground_ember_mine": earth_ground("ground_ember_mine", "ground_mine", "stone_dark", 0.4, "stone_dark"),
    "ground_cave": earth_ground("ground_cave", "stone", "shore", 0.35, "stone", wet=1.0),
    "ground_tower": plank_ground("ground_tower", "wood", "road"),
    "ground_town_street": cobble_ground("ground_town_street", "stone", "stone_pale"),
    "ground_camp": earth_ground("ground_camp", "leather", "dirt", 0.25, "stone"),
    "ground_ruin": slab_ground("ground_ruin", "stone", "stone_pale", "grass_tuft"),
    "ground_burnt_town": earth_ground("ground_burnt_town", "stone_dark", "cloth_dark", 0.5, "stone_dark", ash=1.0),
}

OUT.mkdir(exist_ok=True)
force = "--force" in sys.argv
for wanted in [name for name in sys.argv[1:] if name != "--force"] or PICTURES:
    if wanted not in PICTURES:
        sys.exit(f"There is no picture '{wanted}'. Choose from: {', '.join(PICTURES)}")
    if (OUT / f"{wanted}.png").exists() and not force:
        print(f"{wanted}.png exists, kept")
        continue
    PICTURES[wanted](np.random.default_rng(zlib.crc32(wanted.encode())))
    print(f"{wanted}.png")
