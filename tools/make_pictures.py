#!/usr/bin/env python3
"""Makes the placeholder icons in art/ui/icons/ (16x16) and the card signs in art/cards/signs/ (64x40) (M27-T7).
Needs Pillow. Colors come from the palette.

A card shows art/cards/<card id>.png, and the sign of its kind of spell (`CardArt.sign_for`) while there is none.

An existing PNG is left alone, so real art can replace any file. Use --force to redraw everything.
Usage: python3 tools/make_pictures.py [--force]
"""
import argparse

from pixel_art import PALETTE, ROOT, Canvas, mix, write

ICONS_OUT = ROOT / "art" / "ui" / "icons"
SIGNS_OUT = ROOT / "art" / "cards" / "signs"

# 14x14 each, with one free pixel around it in the file. # = gold, + = gold in shadow, . = empty.
ICONS = {
    "army": """
        ############
        #####+++++++
        #####+++++++
        #####+++++++
        #####+++++++
        #####+++++++
        #####+++++++
        #####+++++++
        .####++++++.
        .####++++++.
        ..###+++++..
        ...##++++...
        ....#++.....""",
    "back": """
        .....##.......
        ....###.......
        ...###........
        ..###.........
        .#############
        ##############
        .+++++++++++++
        ..+++.........
        ...+++........
        ....+++.......
        .....++.......""",
    "bag": """
        ...##..##...
        ...######...
        ....####....
        ...++++++...
        ....####....
        ...######...
        ..########..
        .##########.
        .#########+.
        #########+++
        #########+++
        .#######+++.
        ..++++++++..""",
    "banner": """
        ##..........
        #+########..
        #+##########
        #+#######+..
        #+######+...
        #+#######+..
        #+##########
        #+++++++++..
        #+..........
        #+..........
        #+..........
        #+..........
        #+..........""",
    "cards": """
        ....########
        ....#......#
        +++.#..##..#
        +...#.####.#
        +...#.####.#
        +...#..##..#
        +...#......#
        +...#......#
        +...########
        +.........+.
        +.........+.
        +++++++++++.""",
    "day": """
        ......##......
        ......##......
        ..#........#..
        ...#.####.#...
        ....######....
        ...########...
        ##.########.##
        ##.#######+.##
        ...######++...
        ....####++....
        ...#.+++..#...
        ..#........#..
        ......##......
        ......##......""",
    "gear": """
        ..........###
        .........####
        ........####+
        .......####+.
        ......####+..
        .....####+...
        ##..####+....
        .######+.....
        ..####+......
        ..####.......
        .##+.##......
        ##+...##.....
        ##...........""",
    "gold": """
        ....####....
        ..########..
        .###++++###.
        .##+####+##.
        ###+##+####+
        ###+##+####+
        ###+##+####+
        ###+##+####+
        .##+####+#+.
        .###++++##+.
        ..#######+..
        ....++++....""",
    "home": """
        ......##......
        .....####..##.
        ....######.##.
        ...##########.
        ..############
        .#############
        ##############
        ..##########..
        ..####++####..
        ..####..####..
        ..####..####..
        ..####..####..
        ..++++..++++..""",
    "load": """
        .....##.....
        ....####....
        ...######...
        ..########..
        .....##.....
        .....##.....
        .....##.....
        .....##.....
        ............
        ##........##
        ##........##
        ############
        ++++++++++++""",
    "display": """
        ############
        #..........#
        #..........#
        #..........#
        #..........#
        #..........#
        ############
        ++++####++++
        .....##.....
        ..########..
        ..++++++++..""",
    "look": """
        .....####.....
        ...########...
        ..###....###..
        .###..##..###.
        ###..####..###
        ##...####...##
        +##..####..##+
        .+##..##..##+.
        ..+##....##+..
        ...+######+...
        .....++++.....""",
    "menu": """
        ############
        ############
        ++++++++++++
        ............
        ############
        ############
        ++++++++++++
        ............
        ############
        ############
        ++++++++++++""",
    "play": """
        ###.........
        #####.......
        #######.....
        #########...
        ###########.
        ############
        ##########++
        ########++..
        ######++....
        ####++......
        ##++........
        ++..........""",
    "plus": """
        ....####....
        ....####....
        ....####....
        ....####....
        ############
        ############
        ############
        ++++####++++
        ....####....
        ....####....
        ....####....
        ....++++....""",
    "power": """
        .....##.....
        .....##.....
        .##..##..##.
        ###..##..###
        ##...##...##
        ##...##...##
        ##...++...##
        ##........##
        ##........##
        ###......###
        .####..####.
        ..########..
        ....++++....""",
    "relic": """
        ...######...
        ..########..
        .##...#####.
        .#..#######.
        .#.########.
        .#########+.
        .#########+.
        ..#######+..
        ...####++...
        ....++++....
        ...######...
        ..########..
        .++++++++++.""",
    "save": """
        .....##.....
        .....##.....
        .....##.....
        .....##.....
        ..########..
        ...######...
        ....####....
        .....##.....
        ............
        ##........##
        ##........##
        ############
        ++++++++++++""",
    "sneak": """
        ....######....
        ..##......##..
        .#....##....#.
        #....####....#
        #....#++#....+
        .#....++....+.
        ..##......++..
        ....++++++....""",
    "sound": """
        .....##.......
        ....###....##.
        ...####.....##
        ######..##..##
        ######...##.##
        ######...##.##
        ######...##.##
        ######..##..##
        ++####.....##.
        ...+##....##..
        ....+#........
        .....+........""",
    "tactics": """
        ##......##..
        ##......###.
        ........####
        ##......###.
        ##......##..
        ............
        ++......##..
        ++......###.
        ........####
        ++......###.
        ++......##..""",
    "star": """
        ......##......
        ......##......
        .....####.....
        .....####.....
        ##############
        .############.
        ..##########..
        ...########...
        ...########...
        ..##########..
        ..####++####..
        .###++..++###.
        .++........++.""",
}


WHITE = (255, 255, 255)

# White ones that the game tints: the star with the color of a trait's rarity (TraitStar), the others with the color of a
# kind of ability card (CardKind).
WHITE_ICONS = {
    "trait": ICONS["star"],
    "kind_damage": """
        ......##......
        #.....##.....#
        .##...##...##.
        .###.####.###.
        ..##########..
        ...###++###...
        ..###++++###..
        #####++++#####
        ..###++++###..
        ...###++###...
        ..##########..
        .###.####.###.
        .##...##...##.
        #.....##.....#""",
    "kind_buff": """
        .....##.....
        ....####....
        ...######...
        ..########..
        .##########.
        ############
        ....####....
        ....####....
        ....####....
        ....++++....
        ....++++....""",
    "kind_hex": """
        ...######...
        ..########..
        .##########.
        .##########.
        .#..####..#.
        .#...##...#.
        .##..##..##.
        .####..####.
        ..########..
        ...######...
        ...#.##.#...
        ...+.++.+...""",
    "kind_heal": """
        ....####....
        ....####....
        ....####....
        ....####....
        ############
        ############
        ############
        ++++####++++
        ....####....
        ....####....
        ....####....
        ....++++....""",
    "kind_other": """
        .#########..
        .#########..
        .##.....##++
        .##.....##++
        .##.....##++
        .##.....##++
        .##.....##++
        .##.....##++
        .#########++
        .#########++
        ...+++++++++
        ...+++++++++""",
}


def icon(rows, light=PALETTE["menu_accent"]):
    lines = rows.split()
    canvas = Canvas(16, 16)
    left = (16 - len(lines[0])) // 2
    top = (16 - len(lines)) // 2
    colors = {"#": light, "+": mix(light, PALETTE["menu_panel"], 0.45)}
    for y, line in enumerate(lines):
        if len(line) != len(lines[0]):
            raise SystemExit(f"uneven row {line}")
        for x, mark in enumerate(line):
            if mark in colors:
                canvas.dots([(left + x, top + y)], colors[mark])
    return canvas.image


# --- Card signs: one large glowing shape in the middle of 64x40 ---


def fire(c):
    c.poly([(21, 27), (22, 18), (26, 21), (28, 9), (33, 2), (34, 11), (38, 16), (41, 12), (43, 24), (39, 33), (32, 36),
            (25, 33)], "ember")
    c.poly([(25, 27), (28, 20), (32, 9), (34, 18), (37, 21), (39, 26), (36, 33), (32, 35), (27, 32)], "magic_fire")
    c.poly([(29, 30), (32, 21), (35, 29), (32, 34)], "fire_core")


def lightning(c):
    c.poly([(35, 2), (22, 21), (30, 21), (25, 37), (42, 15), (34, 15), (41, 2)], "magic_lightning")
    c.poly([(36, 4), (27, 18), (33, 18), (30, 28), (37, 17), (31, 17)], "fire_core")
    c.line([(16, 8), (12, 14), (17, 16), (13, 23)], "magic_lightning")
    c.line([(49, 14), (46, 21), (51, 23), (48, 31)], "magic_lightning")


def arrows(c):
    for x, y in ((16, 1), (28, 8), (40, 3)):
        c.line([(x, y), (x + 9, y + 21)], "wood", width=2)
        c.line([(x - 1, y), (x + 1, y + 5)], "magic_physical")
        c.line([(x + 2, y - 1), (x + 4, y + 4)], "magic_physical")
        c.poly([(x + 6, y + 21), (x + 13, y + 18), (x + 12, y + 29)], "magic_physical")


def heal(c):
    c.poly([(27, 4), (36, 4), (36, 14), (46, 14), (46, 23), (36, 23), (36, 34), (27, 34), (27, 23), (17, 23), (17, 14),
            (27, 14)], "magic_heal")
    c.box(30, 7, 32, 30, "fire_core")
    c.box(20, 17, 42, 19, "fire_core")
    c.dots([(13, 9), (14, 9), (13, 10), (14, 10), (50, 7), (51, 7), (50, 8), (51, 8), (50, 28), (51, 28), (50, 29),
            (51, 29)], "magic_heal")


def _arrow(c, x, color, up):
    points = [(0, 0), (7, 8), (3, 8), (3, 18), (-3, 18), (-3, 8), (-7, 8)]
    c.poly([(x + dx, 10 + dy if up else 30 - dy) for dx, dy in points], color)


def _blade(c, x, steel):
    c.poly([(x - 3, 8), (x, 3), (x + 3, 8), (x + 3, 26), (x - 3, 26)], steel)
    c.line([(x, 6), (x, 25)], "steel")
    c.box(x - 8, 26, x + 8, 28, "gold")
    c.box(x - 1, 29, x + 1, 35, "leather")


def _shield(c, x, plate):
    c.poly([(x - 11, 6), (x, 3), (x + 11, 6), (x + 11, 20), (x, 36), (x - 11, 20)], plate)
    c.poly([(x, 6), (x + 8, 8), (x + 8, 19), (x, 32)], "steel_dark")
    c.oval(x - 3, 14, x + 3, 20, "gold")


def attack_up(c):
    _blade(c, 23, "magic_physical")
    _arrow(c, 43, "magic_buff", True)


def attack_down(c):
    _blade(c, 23, "steel_dark")
    c.poly([(19, 14), (27, 18), (27, 20), (19, 16)], "menu_back")  # broken
    _arrow(c, 43, "magic_debuff", False)


def defense_up(c):
    _shield(c, 22, "steel")
    _arrow(c, 45, "magic_buff", True)


def defense_down(c):
    _shield(c, 22, "stone_dark")
    c.line([(24, 4), (19, 13), (26, 20), (20, 30)], "menu_back", width=2)  # cracked
    _arrow(c, 45, "magic_debuff", False)


def _hourglass(c, x, sand):
    c.box(x - 9, 4, x + 9, 6, "gold")
    c.box(x - 9, 33, x + 9, 35, "gold")
    c.poly([(x - 7, 7), (x + 7, 7), (x + 1, 19), (x + 7, 32), (x - 7, 32), (x - 1, 19)], "steel_dark")
    c.poly([(x - 4, 12), (x + 4, 12), (x, 19)], sand)
    c.poly([(x, 22), (x + 6, 32), (x - 6, 32)], sand)


def haste(c):
    for x in (15, 28, 41):
        c.poly([(x, 7), (x + 5, 7), (x + 13, 19), (x + 5, 32), (x, 32), (x + 7, 19)], "magic_buff")
    c.box(4, 13, 12, 14, "fire_core")
    c.box(2, 19, 15, 20, "fire_core")
    c.box(6, 25, 12, 26, "fire_core")


def slow(c):
    _hourglass(c, 32, "magic_frost")
    for x in (12, 51):
        c.line([(x, 13), (x, 27)], "magic_frost")
        c.line([(x - 6, 16), (x + 6, 24)], "magic_frost")
        c.line([(x + 6, 16), (x - 6, 24)], "magic_frost")


def draw(c):
    c.poly([(12, 14), (25, 8), (33, 29), (20, 35)], "steel_dark")
    c.poly([(51, 14), (38, 8), (30, 29), (43, 35)], "steel_dark")
    c.box(24, 4, 39, 32, "cloth_pale")
    c.box(26, 6, 37, 30, "cloth_dark")
    c.poly([(32, 11), (36, 18), (32, 25), (31, 25), (27, 18), (31, 11)], "magic_buff")


def spell(c):
    c.poly([(31, 3), (35, 15), (48, 19), (35, 23), (32, 36), (28, 23), (15, 19), (28, 15)], "magic_lightning")
    c.oval(28, 15, 35, 23, "fire_core")


# Name of the sign -> how it is drawn, and the color that runs down behind it.
SIGNS = {
    "fire": (fire, "magic_fire"), "lightning": (lightning, "magic_lightning"), "arrows": (arrows, "magic_physical"),
    "heal": (heal, "magic_heal"), "attack_up": (attack_up, "magic_buff"), "attack_down": (attack_down, "magic_debuff"),
    "defense_up": (defense_up, "magic_buff"), "defense_down": (defense_down, "magic_debuff"),
    "haste": (haste, "magic_buff"), "slow": (slow, "magic_frost"), "draw": (draw, "magic_buff"),
    "spell": (spell, "magic_lightning"),
}


def sign(shape, glow):
    canvas = Canvas(64, 40)
    shape(canvas)
    return canvas.on_ground(glow)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--force", action="store_true", help="redraw files that already exist")
    force = parser.parse_args().force
    written = sum(write(ICONS_OUT / f"{name}.png", icon(rows), force) for name, rows in ICONS.items())
    written += sum(write(ICONS_OUT / f"{name}.png", icon(rows, WHITE), force) for name, rows in WHITE_ICONS.items())
    written += sum(write(SIGNS_OUT / f"{name}.png", sign(*how), force) for name, how in SIGNS.items())
    print(f"Wrote {written} pictures, kept {len(ICONS) + len(WHITE_ICONS) + len(SIGNS) - written}.")


if __name__ == "__main__":
    main()
