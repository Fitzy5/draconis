#!/usr/bin/env python3
"""Makes the placeholder portraits in art/portraits/ (M11-T7, pixel pictures since M27-T7). Needs Pillow.

One square PNG per file in data/units, plus generic.png, the fallback for a unit without one. Each is drawn at 32x32 in
the palette's colors, with the head or hat and the one glowing part of the unit's model, and enlarged to 256x256.
Champions and commanders have gold corners.

An existing PNG is left alone, so real art can replace any file. Use --force to redraw everything.
Usage: python3 tools/make_portraits.py [--force]
"""
import argparse
import re

from PIL import Image

from pixel_art import PALETTE, ROOT, Canvas, write

OUT = ROOT / "art" / "portraits"
UNIT_DIR = ROOT / "data" / "units"
DRAWN = 32
SIZE = 256


# --- Parts of people ---


def shoulders(c, color, trim=None):
    c.poly([(4, 31), (6, 25), (11, 22), (20, 22), (25, 25), (27, 31)], color)
    if trim:
        c.both(c.line, [(11, 22), (15, 27)], trim)


def face(c, skin="skin", eyes="menu_back"):
    c.box(13, 19, 18, 23, "leather")  # neck, in shadow
    c.box(11, 10, 20, 19, skin)
    c.box(12, 20, 19, 20, skin)
    c.both(c.dots, [(13, 14), (13, 15)], eyes)


def hood(c, color, inside="menu_back", eyes=None):
    c.poly([(15, 3), (16, 3), (23, 10), (24, 24), (7, 24), (8, 10)], color)
    c.poly([(14, 8), (17, 8), (20, 12), (20, 20), (17, 22), (14, 22), (11, 20), (11, 12)], inside)
    if eyes:
        c.both(c.dots, [(12, 15), (13, 15)], eyes)


def wide_hat(c, color, band):
    c.poly([(9, 9), (13, 2), (18, 0), (22, 3), (19, 4), (22, 9)], color)
    c.box(9, 8, 22, 9, band)
    c.poly([(3, 12), (8, 10), (23, 10), (28, 12), (22, 13), (9, 13)], color)


def helm(c, color, slit=None):
    c.poly([(11, 6), (14, 4), (17, 4), (20, 6), (22, 10), (22, 21), (18, 24), (13, 24), (9, 21), (9, 10)], color)
    if slit:
        c.box(11, 13, 20, 15, "menu_back")
        c.both(c.dots, [(12, 14), (13, 14)], slit)
        c.line([(15, 16), (15, 23)], "menu_back")


def orb_staff(c, x, glow):
    c.line([(x, 12), (x, 31)], "wood", width=2)
    c.oval(x - 3, 5, x + 3, 11, glow)
    c.dots([(x - 1, 7), (x, 7), (x - 1, 8)], "fire_core")


def sword(c, x, blade="magic_physical"):
    c.box(x - 1, 5, x + 1, 24, blade)
    c.dots([(x, 4)], blade)
    c.box(x - 3, 25, x + 3, 25, "gold")
    c.box(x, 26, x, 31, "leather")


def daggers(c, blade="magic_physical"):
    c.both(c.poly, [(1, 14), (5, 25), (7, 24)], blade)
    c.both(c.line, [(4, 27), (8, 24)], "gold")


def bow(c, color, string="menu_text_muted"):
    c.line([(23, 3), (27, 8), (28, 16), (27, 24), (23, 30)], color, width=2)
    c.line([(23, 3), (23, 30)], string)


# --- Units ---


def swordsman(c):
    shoulders(c, "steel_dark")
    face(c)
    c.poly([(9, 13), (10, 6), (14, 4), (17, 4), (21, 6), (22, 13)], "steel_dark")
    c.box(9, 11, 22, 12, "steel")
    c.box(15, 12, 16, 16, "steel")
    sword(c, 27)
    c.poly([(0, 21), (8, 21), (8, 28), (4, 31), (0, 31)], "leather")
    c.dots([(3, 25), (4, 25), (3, 26), (4, 26)], "steel")


def knight(c):
    shoulders(c, "steel", "gold")
    helm(c, "steel", "glow_eyes")
    c.box(15, 1, 16, 5, "gold")
    sword(c, 27, "glow_eyes")


def commander(c):  # Jan, a sergeant: a plain iron hat, no crown
    shoulders(c, "steel_dark", "leather")
    c.both(c.poly, [(4, 31), (3, 24), (10, 22), (9, 31)], "cloth_pale")  # the fur of a cloak
    face(c)
    c.poly([(11, 17), (20, 17), (19, 22), (16, 24), (12, 22)], "bark")
    c.box(14, 18, 17, 18, "skin")
    c.both(c.line, [(10, 11), (10, 14)], "bark")
    c.poly([(9, 9), (10, 5), (13, 3), (18, 3), (21, 5), (22, 9)], "steel_dark")
    c.box(6, 9, 25, 10, "steel")


def jan(c, coat, trim):
    """Jan's face and beard, for the classes without the iron hat."""
    shoulders(c, coat, trim)
    face(c)
    c.poly([(11, 17), (20, 17), (19, 22), (16, 24), (12, 22)], "bark")
    c.box(14, 18, 17, 18, "skin")


def jan_hood(c, color):
    c.poly([(15, 2), (16, 2), (23, 8), (25, 24), (21, 25), (21, 12), (18, 8), (13, 8), (10, 12), (10, 25), (6, 24), (8, 8)], color)


def commander_wizard(c):
    jan(c, "water", "gold")
    wide_hat(c, "water", "gold")
    orb_staff(c, 28, "magic_lightning")


def commander_cleric(c):
    jan(c, "cloth_pale", "gold")
    jan_hood(c, "cloth_pale")
    orb_staff(c, 28, "magic_heal")


def commander_rogue(c):
    jan(c, "cloth_dark", "leather")
    jan_hood(c, "steel_dark")
    daggers(c)


def commander_ranger(c):
    bow(c, "wood")
    jan(c, "leather", "gold")
    jan_hood(c, "leaf_forest")
    c.both(c.line, [(3, 14), (5, 22)], "magic_physical")


def bowman(c):
    bow(c, "wood")
    shoulders(c, "leather")
    face(c)
    c.box(11, 7, 20, 9, "skin")
    c.box(10, 8, 21, 9, "leather")
    c.both(c.line, [(10, 10), (10, 15)], "bark")
    c.both(c.line, [(3, 14), (5, 22)], "magic_physical")


def archer(c):
    bow(c, "glow_eyes")
    shoulders(c, "hide", "gold")
    face(c)
    c.poly([(9, 21), (8, 9), (12, 4), (19, 4), (23, 9), (22, 21), (21, 21), (20, 11), (16, 9), (11, 12), (11, 21)], "straw")
    c.both(c.line, [(3, 14), (5, 22)], "magic_physical")


def skirmisher(c):
    shoulders(c, "leather")
    hood(c, "fur", "skin")
    c.both(c.dots, [(13, 14), (13, 15)], "menu_back")
    c.box(11, 17, 20, 22, "leather")
    daggers(c)


def rogue(c):
    shoulders(c, "cloth_dark", "gold")
    hood(c, "steel_dark", eyes="glow_eyes")
    c.box(12, 18, 19, 22, "cloth_dark")
    daggers(c, "glow_eyes")


def mage_shape(c, cloth, hat, band, glow, trim=None):
    shoulders(c, cloth, trim)
    face(c)
    wide_hat(c, hat, band)
    orb_staff(c, 27, glow)


def battle_mage(c):
    mage_shape(c, "cloth_dark", "stone_dark", "leather", "magic_fire")


def mage(c):
    mage_shape(c, "water", "water", "gold", "magic_fire", "gold")


def acolyte(c):
    mage_shape(c, "stone_dark", "stone", "stone_dark", "magic_heal")


def cleric(c):
    mage_shape(c, "cloth_pale", "cloth_pale", "gold", "magic_heal", "gold")


def shaman_shape(c, fur, cloth, trim=None):
    shoulders(c, cloth, trim)
    c.oval(6, 3, 12, 9, fur)
    c.oval(19, 3, 25, 9, fur)
    c.poly([(7, 25), (7, 10), (11, 5), (20, 5), (24, 10), (24, 25)], fur)
    face(c)
    c.both(c.line, [(12, 18), (14, 18)], "magic_lightning")  # war paint
    c.both(c.poly, [(11, 10), (13, 10), (12, 12)], "bone")  # teeth of the pelt
    orb_staff(c, 28, "magic_lightning")


def storm_shaman(c):
    shaman_shape(c, "steel_dark", "leather")


def shaman(c):
    shaman_shape(c, "fur", "leather", "gold")


def castle_lord(c):
    shoulders(c, "stone_dark", "ember")
    c.both(c.line, [(9, 9), (4, 6), (3, 1)], "bone", width=2)
    helm(c, "stone_red", "fire")
    c.poly([(10, 7), (10, 3), (13, 5), (15, 2), (16, 2), (18, 5), (21, 3), (21, 7)], "gold")
    c.both(c.poly, [(4, 25), (6, 19), (10, 25)], "stone_red")


def goblin_chief(c):
    goblin(c)
    c.poly([(8, 9), (7, 3), (11, 6), (15, 2), (16, 2), (20, 6), (24, 3), (23, 9)], "gold")
    c.both(c.line, [(5, 24), (10, 22)], "leaf_red")


def bone_caller(c):
    shoulders(c, "cloth_dark", "gold")
    hood(c, "bone", eyes="fire")
    orb_staff(c, 28, "magic_fire")


def red_captain(c):
    shoulders(c, "stone_red", "gold")
    helm(c, "steel_dark", "fire")
    c.box(15, 0, 16, 5, "leaf_red")
    sword(c, 27)


def storm_caller(c):
    shaman_shape(c, "stone_dark", "steel_dark", "gold")


def red_magister(c):
    mage_shape(c, "stone_red", "stone_red", "gold", "magic_fire", "gold")


def griffin_marshal(c):
    shoulders(c, "stone_red", "gold")
    helm(c, "steel", "glow_eyes")
    c.both(c.poly, [(9, 10), (2, 8), (3, 1), (9, 6)], "straw")  # wings on the helmet
    sword(c, 27, "glow_eyes")


def captain_harl(c):
    shoulders(c, "leather", "gold")
    face(c)
    c.poly([(11, 17), (20, 17), (19, 22), (16, 23), (12, 22)], "steel")  # a grey beard
    c.box(14, 18, 17, 18, "skin")
    c.poly([(9, 13), (9, 8), (22, 8), (22, 13), (20, 10), (11, 10)], "steel")
    daggers(c, "fire_core")


def general_varga(c):
    shoulders(c, "steel", "leaf_red")
    helm(c, "steel", "fire")
    c.poly([(9, 7), (13, 0), (18, 0), (22, 7)], "leaf_red")
    sword(c, 27, "fire_core")


def chancellor_merrin(c):
    mage_shape(c, "cloth_dark", "cloth_dark", "cloth_pale", "magic_fire", "gold")


def cultist(c):
    shoulders(c, "cloth_dark")
    hood(c, "leaf_red", eyes="fire")
    c.poly([(23, 26), (24, 20), (26, 22), (27, 16), (30, 22), (30, 27), (27, 29)], "magic_fire")
    c.poly([(26, 26), (27, 22), (28, 26)], "fire_core")


def goblin(c):
    shoulders(c, "bark")
    c.both(c.poly, [(9, 11), (0, 6), (3, 13), (9, 17)], "goblin_skin")
    c.both(c.line, [(3, 9), (8, 13)], "leather")
    c.poly([(9, 9), (13, 6), (18, 6), (22, 9), (23, 15), (18, 24), (13, 24), (8, 15)], "goblin_skin")
    c.both(c.poly, [(10, 12), (14, 14), (11, 15)], "glow_eyes")
    c.box(15, 15, 16, 18, "hide")
    c.box(12, 20, 19, 20, "menu_back")
    c.both(c.dots, [(13, 19), (13, 20)], "bone")


def skeleton(c):
    shoulders(c, "steel_dark")
    c.box(14, 21, 17, 26, "bone")
    c.poly([(8, 8), (12, 4), (19, 4), (23, 8), (23, 15), (20, 18), (20, 23), (11, 23), (11, 18), (8, 15)], "bone")
    c.box(10, 11, 13, 15, "menu_back")
    c.box(18, 11, 21, 15, "menu_back")
    c.both(c.dots, [(12, 13)], "magic_frost")
    c.box(15, 16, 16, 18, "menu_back")
    c.dots([(13, 21), (13, 22), (15, 21), (15, 22), (17, 21), (17, 22)], "menu_back")
    c.poly([(7, 8), (11, 3), (20, 3), (24, 8), (24, 9), (7, 9)], "steel_dark")
    c.box(15, 0, 16, 4, "steel")


def wolf(c):
    c.poly([(3, 31), (8, 20), (23, 20), (28, 31)], "steel_dark")
    c.both(c.poly, [(4, 1), (13, 8), (6, 15)], "steel_dark")
    c.both(c.poly, [(6, 5), (10, 9), (7, 12)], "cloth_dark")
    c.poly([(9, 8), (22, 8), (27, 18), (20, 21), (18, 28), (13, 28), (11, 21), (4, 18)], "steel_dark")
    c.poly([(14, 10), (17, 10), (19, 21), (17, 26), (14, 26), (12, 21)], "steel")
    c.both(c.poly, [(7, 14), (12, 16), (9, 17)], "glow_eyes")
    c.box(14, 25, 17, 27, "menu_back")


def cave_bear(c):
    c.poly([(1, 31), (6, 20), (25, 20), (30, 31)], "fur")
    c.oval(3, 3, 11, 11, "fur")
    c.oval(20, 3, 28, 11, "fur")
    c.both(c.dots, [(6, 6), (7, 6), (8, 6), (6, 7), (7, 7), (8, 7)], "bark")
    c.oval(5, 5, 26, 26, "fur")
    c.oval(10, 15, 21, 26, "wood")
    c.box(13, 16, 18, 18, "menu_back")
    c.box(13, 22, 18, 23, "menu_back")
    c.both(c.dots, [(13, 22), (13, 23)], "bone")
    c.both(c.dots, [(9, 12), (10, 12), (9, 13), (10, 13)], "glow_eyes")


def griffin(c):
    c.both(c.poly, [(6, 31), (0, 22), (1, 6), (5, 14), (7, 8), (10, 20)], "straw")
    c.poly([(8, 31), (9, 18), (22, 18), (24, 31)], "wood")
    c.poly([(8, 9), (12, 4), (18, 4), (22, 8), (22, 20), (9, 22)], "bone")
    c.both(c.poly, [(9, 8), (8, 1), (13, 5)], "bone")
    c.poly([(16, 11), (23, 11), (27, 15), (27, 20), (24, 17), (17, 17)], "gold")
    c.box(14, 10, 16, 12, "glow_eyes")
    c.dots([(15, 11)], "menu_back")


def hydra_head(c, x, y, way):
    c.poly([(x - 3 * way, y - 2), (x, y - 4), (x + 6 * way, y - 1), (x + 6 * way, y + 1), (x + way, y + 1),
            (x + 5 * way, y + 4), (x - 3 * way, y + 3)], "hide")
    c.box(min(x, x + way), y - 2, max(x, x + way), y - 1, "glow_eyes")


def hydra(c):
    c.oval(5, 23, 26, 36, "hide")
    c.line([(10, 27), (5, 20), (8, 12)], "hide", width=4)
    c.line([(21, 27), (26, 20), (23, 12)], "hide", width=4)
    c.line([(15, 28), (15, 6)], "hide", width=5)
    c.line([(15, 28), (15, 11)], "leaf_marsh", width=2)
    hydra_head(c, 7, 12, -1)
    hydra_head(c, 24, 12, 1)
    hydra_head(c, 15, 5, 1)


def dragon(c):
    c.both(c.poly, [(9, 28), (0, 26), (1, 8), (5, 13), (8, 16)], "stone_red")
    c.poly([(7, 31), (10, 18), (21, 18), (24, 31)], "steel_dark")
    c.both(c.poly, [(8, 0), (13, 8), (9, 11)], "bone")
    c.poly([(10, 7), (21, 7), (24, 13), (20, 17), (19, 25), (12, 25), (11, 17), (7, 13)], "steel_dark")
    c.both(c.poly, [(9, 12), (13, 14), (10, 15)], "glow_eyes")
    c.both(c.dots, [(14, 20)], "menu_back")
    c.box(13, 23, 18, 24, "magic_fire")
    c.dots([(15, 23), (16, 23)], "fire_core")
    c.poly([(15, 6), (16, 6), (16, 14), (15, 14)], "stone_dark")


def generic(c):
    shoulders(c, "stone_dark")
    c.box(13, 19, 18, 23, "stone_dark")
    c.oval(10, 6, 21, 20, "stone")


# id -> how it is drawn, and the color that runs down behind it.
PICTURES = {
    "swordsman": (swordsman, "magic_physical"), "knight": (knight, "glow_eyes"), "commander": (commander, "gold"),
    "commander_wizard": (commander_wizard, "magic_lightning"), "commander_cleric": (commander_cleric, "magic_heal"),
    "commander_rogue": (commander_rogue, "steel"), "commander_ranger": (commander_ranger, "leaf_fields"),
    "bowman": (bowman, "magic_physical"), "archer": (archer, "leaf_fields"), "skirmisher": (skirmisher, "leather"),
    "rogue": (rogue, "steel"), "battle_mage": (battle_mage, "magic_fire"), "mage": (mage, "magic_fire"),
    "acolyte": (acolyte, "magic_heal"), "cleric": (cleric, "magic_heal"),
    "storm_shaman": (storm_shaman, "magic_lightning"), "shaman": (shaman, "magic_lightning"),
    "castle_lord": (castle_lord, "ember"), "cultist": (cultist, "ember"), "goblin": (goblin, "goblin_skin"),
    "skeleton": (skeleton, "magic_frost"), "wolf": (wolf, "steel"), "cave_bear": (cave_bear, "wood"),
    "griffin": (griffin, "straw"), "hydra": (hydra, "hide"), "dragon": (dragon, "ember"),
    "goblin_chief": (goblin_chief, "gold"), "bone_caller": (bone_caller, "ember"), "red_captain": (red_captain, "ember"),
    "captain_harl": (captain_harl, "ember"), "general_varga": (general_varga, "ember"),
    "chancellor_merrin": (chancellor_merrin, "magic_fire"),
    "storm_caller": (storm_caller, "magic_lightning"), "red_magister": (red_magister, "magic_fire"),
    "griffin_marshal": (griffin_marshal, "straw"), "generic": (generic, "stone"),
}


def read_units():
    """id -> whether it is a champion or a commander, for every unit file."""
    units = {}
    for path in sorted(UNIT_DIR.glob("*.tres")):
        text = path.read_text(encoding="utf-8")
        unit_id = re.search(r'^id = &"(\w+)"', text, re.M)
        if unit_id is None:
            raise SystemExit(f"{path}: no id")
        units[unit_id[1]] = re.search(r'^kind = &"(champion|commander|enemy_commander)"', text, re.M) is not None
    return units


def render(unit_id, champion):
    shape, glow = PICTURES.get(unit_id, PICTURES["generic"])
    canvas = Canvas(DRAWN, DRAWN)
    shape(canvas)
    image = canvas.on_ground(glow, shade_from=DRAWN // 2 + 1)
    if champion:  # gold corners set champions apart from the stack units
        last = DRAWN - 1
        for x, y in ((0, 0), (1, 0), (2, 0), (3, 0), (0, 1), (0, 2), (0, 3)):
            for point in ((x, y), (last - x, y), (x, last - y), (last - x, last - y)):
                image.putpixel(point, PALETTE["gold"])
    return image.resize((SIZE, SIZE), Image.Resampling.NEAREST)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--force", action="store_true", help="redraw files that already exist")
    force = parser.parse_args().force
    units = read_units()
    units["generic"] = False
    written = sum(write(OUT / f"{unit_id}.png", render(unit_id, champion), force)
                  for unit_id, champion in sorted(units.items()))
    print(f"Wrote {written} portraits, kept {len(units) - written}.")


if __name__ == "__main__":
    main()
