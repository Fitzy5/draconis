#!/usr/bin/env python3
"""Makes the placeholder portraits in art/portraits/ (M11-T7). Needs Pillow 10.1 or newer.

One square PNG per file in data/units, data/heroes and data/enemies (files that share an id share a
portrait), plus generic.png, the fallback for a unit without one. Each shows a side colour background
(blue = the player's side, red = enemy), a silhouette for the unit and its initials.

An existing PNG is left alone, so real art can replace any file. Use --force to redraw everything.
Usage: python3 tools/make_portraits.py [--force]
"""
import argparse
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "portraits"
UNIT_DIRS = ["data/units", "data/heroes", "data/enemies"]

SIZE = 256
SCALE = 4  # drawn large, then shrunk, for smooth edges

PLAYER = ((70, 130, 225), (28, 55, 110))  # top, bottom
ENEMY = ((210, 70, 55), (100, 28, 28))
NEUTRAL = ((125, 130, 140), (55, 58, 66))
ENEMY_IDS = {"goblin", "skeleton", "wolf", "cultist"}

INK = (18, 20, 28)
LIGHT = (240, 240, 232)
GOLD = (255, 205, 70)


class Pen:
    """Draws in 256x256 coordinates on the large canvas."""

    def __init__(self, image):
        self.draw = ImageDraw.Draw(image)

    def poly(self, points, fill=INK):
        self.draw.polygon([(x * SCALE, y * SCALE) for x, y in points], fill=fill)

    def oval(self, x0, y0, x1, y1, fill=INK):
        self.draw.ellipse([x0 * SCALE, y0 * SCALE, x1 * SCALE, y1 * SCALE], fill=fill)

    def box(self, x0, y0, x1, y1, fill=INK, radius=0):
        self.draw.rounded_rectangle([x0 * SCALE, y0 * SCALE, x1 * SCALE, y1 * SCALE],
                                    radius * SCALE, fill=fill)

    def line(self, points, width, fill=INK):
        self.draw.line([(x * SCALE, y * SCALE) for x, y in points], fill=fill,
                       width=width * SCALE, joint="curve")

    def arc(self, x0, y0, x1, y1, start, end, width, fill=INK):
        self.draw.arc([x0 * SCALE, y0 * SCALE, x1 * SCALE, y1 * SCALE], start, end,
                      fill=fill, width=width * SCALE)


def body(p, head_y=88):
    p.oval(100, head_y - 30, 156, head_y + 28)
    p.poly([(74, 226), (88, 136), (112, 120), (144, 120), (168, 136), (182, 226)])


def swordsman(p):
    body(p)
    p.line([(196, 214), (196, 56)], 12)
    p.poly([(190, 58), (196, 36), (202, 58)])
    p.line([(178, 172), (214, 172)], 10)
    p.poly([(48, 130), (102, 130), (98, 182), (75, 208), (52, 182)], LIGHT)


def knight(p):
    swordsman(p)
    p.box(98, 52, 158, 114, radius=20)
    p.box(108, 80, 148, 88, LIGHT)
    p.line([(128, 56), (128, 30)], 10)


def bowman(p):
    body(p)
    p.arc(126, 52, 210, 216, -90, 90, 10)
    p.line([(168, 54), (168, 214)], 3, LIGHT)
    p.line([(92, 134), (214, 134)], 6, LIGHT)
    p.poly([(212, 124), (232, 134), (212, 144)], LIGHT)


def archer(p):
    bowman(p)
    p.poly([(94, 88), (128, 36), (162, 88), (148, 70), (108, 70)])


def rogue(p):
    body(p)
    p.poly([(90, 112), (128, 38), (166, 112), (148, 98), (108, 98)])
    p.oval(108, 74, 148, 108, (60, 62, 74))
    for x, tip in ((64, 34), (192, 222)):
        p.poly([(x - 6, 168), (tip, 108), (x + 8, 160)], LIGHT)
        p.line([(x - 10, 172), (x + 12, 160)], 8)


def healer(p):
    body(p)
    p.arc(90, 36, 166, 84, 180, 360, 8, GOLD)
    p.box(116, 146, 140, 206, LIGHT)
    p.box(98, 160, 158, 184, LIGHT)


def cleric(p):
    healer(p)
    p.line([(196, 222), (196, 52)], 10)
    p.line([(178, 74), (214, 74)], 10)


def mage(p):
    body(p)
    p.poly([(80, 72), (176, 72), (176, 62), (154, 62), (132, 18), (102, 62), (80, 62)])
    p.line([(60, 222), (60, 70)], 10)
    p.oval(42, 42, 78, 78, (255, 150, 50))
    p.oval(52, 54, 68, 70, GOLD)


def battle_mage(p):
    mage(p)
    p.poly([(176, 190), (188, 140), (200, 168), (212, 128), (222, 190), (199, 210)], (255, 150, 50))


def shaman(p):
    body(p)
    for x0, x1 in ((104, 62), (152, 194)):
        p.line([(x0, 66), (x1, 52), (x1, 24)], 10)
    p.poly([(206, 70), (178, 140), (200, 140), (184, 204), (232, 122), (208, 122), (226, 70)], GOLD)


def cave_bear(p):
    p.oval(58, 40, 108, 90)
    p.oval(148, 40, 198, 90)
    p.oval(62, 60, 194, 188)
    p.poly([(34, 226), (60, 160), (196, 160), (222, 226)])
    p.oval(100, 124, 156, 176, (120, 95, 75))
    p.oval(115, 128, 141, 148)
    for x in (98, 146):
        p.oval(x, 98, x + 12, 110, LIGHT)


def griffin(p):
    p.poly([(112, 132), (20, 52), (38, 104), (24, 112), (54, 138), (44, 150), (108, 178)])
    p.poly([(144, 132), (236, 52), (218, 104), (232, 112), (202, 138), (212, 150), (148, 178)])
    p.oval(94, 118, 162, 222)
    p.oval(98, 54, 158, 118)
    p.poly([(146, 70), (192, 90), (178, 118), (170, 96), (142, 96)], GOLD)
    p.oval(130, 72, 142, 84, LIGHT)


def hydra(p):
    p.oval(56, 154, 200, 232)
    for neck in ([(92, 178), (58, 134), (62, 76)], [(128, 170), (122, 110), (128, 48)],
                 [(164, 178), (198, 134), (192, 76)]):
        p.line(neck, 22)
        x, y = neck[-1]
        p.poly([(x - 24, y - 8), (x, y - 26), (x + 28, y - 4), (x + 8, y + 2), (x + 24, y + 16),
                (x - 14, y + 18)])
        p.oval(x - 8, y - 10, x + 2, y, GOLD)


def dragon(p):
    p.poly([(118, 140), (16, 34), (30, 120), (58, 112), (64, 150), (92, 142), (104, 180)])
    p.poly([(138, 140), (240, 34), (226, 120), (198, 112), (192, 150), (164, 142), (152, 180)])
    p.line([(128, 196), (128, 110), (146, 84)], 30)
    p.oval(90, 160, 166, 232)
    p.poly([(124, 62), (170, 52), (212, 92), (168, 94), (196, 114), (132, 106)])
    p.line([(136, 68), (108, 36)], 10)
    p.line([(156, 58), (146, 26)], 10)
    p.oval(148, 68, 162, 80, GOLD)


def goblin(p):
    p.poly([(100, 80), (26, 54), (96, 120)])
    p.poly([(156, 80), (230, 54), (160, 120)])
    p.oval(84, 54, 172, 146)
    p.poly([(88, 226), (100, 146), (156, 146), (168, 226)])
    for x in (104, 136):
        p.poly([(x, 90), (x + 18, 100), (x + 2, 106)], GOLD)
    p.poly([(182, 196), (194, 120), (204, 194)], LIGHT)


def skeleton(p):
    p.oval(78, 30, 178, 122, LIGHT)
    p.box(100, 98, 156, 138, LIGHT, 8)
    p.oval(94, 66, 122, 96)
    p.oval(134, 66, 162, 96)
    p.poly([(128, 94), (118, 112), (138, 112)])
    for x in (114, 128, 142):
        p.line([(x, 122), (x, 138)], 3)
    p.line([(128, 140), (128, 222)], 14, LIGHT)
    for y, half in ((156, 52), (180, 46), (204, 36)):
        p.arc(128 - half, y - 6, 128 + half, y + 34, 200, 340, 9, LIGHT)


def wolf(p):
    p.poly([(56, 24), (104, 68), (68, 110)])
    p.poly([(200, 24), (152, 68), (188, 110)])
    p.poly([(128, 52), (190, 84), (212, 140), (168, 154), (144, 208), (112, 208), (88, 154),
            (44, 140), (66, 84)])
    p.poly([(110, 190), (146, 190), (128, 212)], LIGHT)
    for points in ([(84, 112), (114, 124), (90, 130)], [(172, 112), (142, 124), (166, 130)]):
        p.poly(points, GOLD)


def cultist(p):
    p.poly([(128, 22), (176, 94), (198, 228), (58, 228), (80, 94)])
    p.oval(98, 66, 158, 140, (55, 20, 30))
    for x in (110, 136):
        p.oval(x, 94, x + 10, 104, (255, 90, 60))
    p.poly([(176, 184), (188, 144), (198, 164), (210, 136), (218, 188), (198, 204)], (255, 150, 50))


def commander(p):
    # A rider on a horse.
    p.oval(52, 136, 176, 196)
    for x in (66, 92, 140, 162):
        p.line([(x, 178), (x - 4, 230)], 13)
    p.poly([(148, 150), (186, 80), (206, 74), (232, 112), (218, 124), (196, 108), (176, 178)])
    p.poly([(190, 84), (192, 58), (208, 80)])
    p.line([(58, 154), (30, 204)], 14)
    p.poly([(88, 146), (96, 90), (126, 90), (136, 146)], LIGHT)
    p.oval(92, 52, 130, 90)
    p.poly([(94, 58), (94, 34), (104, 48), (111, 30), (118, 48), (128, 34), (128, 58)], GOLD)
    p.line([(130, 120), (150, 20)], 6)
    p.poly([(148, 22), (202, 36), (146, 56)], GOLD)


def generic(p):
    body(p)


SILHOUETTES = {f.__name__: f for f in [
    swordsman, knight, bowman, archer, rogue, healer, cleric, mage, battle_mage, shaman,
    cave_bear, griffin, hydra, dragon, goblin, skeleton, wolf, cultist, commander, generic]}
# Recruitable versions of a champion share a shape with other units of their kind.
ALIASES = {"skirmisher": "rogue", "acolyte": "healer", "storm_shaman": "shaman"}


def read_units():
    """id -> {name, champion} for every unit file; data/units wins over the v1 folders."""
    units = {}
    for folder in UNIT_DIRS:
        for path in sorted((ROOT / folder).glob("*.tres")):
            text = path.read_text(encoding="utf-8")
            unit_id = re.search(r'^id = &"(\w+)"', text, re.M)
            name = re.search(r'^display_name = "([^"]*)"', text, re.M)
            if unit_id is None or name is None:
                raise SystemExit(f"{path}: no id or display_name")
            units.setdefault(unit_id[1], {
                "name": name[1],
                "champion": re.search(r'^kind = &"champion"', text, re.M) is not None})
    return units


def render(unit_id, name, champion):
    if unit_id == "generic":
        top, bottom = NEUTRAL
    else:
        top, bottom = ENEMY if unit_id in ENEMY_IDS else PLAYER
    side = SIZE * SCALE
    ramp = Image.linear_gradient("L").resize((side, side))
    image = Image.composite(Image.new("RGB", (side, side), bottom),
                            Image.new("RGB", (side, side), top), ramp)
    pen = Pen(image)
    shape = ALIASES.get(unit_id, unit_id)
    SILHOUETTES.get(shape, generic)(pen)
    if champion:  # a gold inner border sets champions apart from the stack units
        pen.draw.rectangle([0, 0, side - 1, side - 1], outline=GOLD, width=9 * SCALE)

    initials = "".join(word[0] for word in name.split()).upper() or "?"
    font = ImageFont.load_default(size=46 * SCALE)
    width = pen.draw.textlength(initials, font=font) / SCALE
    pen.box(14, 180, max(72, width + 42), 242, INK, 14)
    center = (14 + max(72, width + 42)) / 2
    pen.draw.text((center * SCALE, 211 * SCALE), initials, font=font, fill=LIGHT, anchor="mm",
                  stroke_width=SCALE, stroke_fill=LIGHT)
    return image.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--force", action="store_true", help="redraw files that already exist")
    force = parser.parse_args().force

    units = read_units()
    units["generic"] = {"name": "?", "champion": False}
    OUT.mkdir(parents=True, exist_ok=True)
    written = 0
    for unit_id, unit in sorted(units.items()):
        path = OUT / f"{unit_id}.png"
        if path.exists() and not force:
            continue
        render(unit_id, unit["name"], unit["champion"]).save(path)
        written += 1
    print(f"Wrote {written} portraits, kept {len(units) - written}.")


if __name__ == "__main__":
    main()
