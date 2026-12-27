#!/usr/bin/env python3
"""Makes art/fonts/icons.ttf: the small one-color icons that stand in texts instead of words (hit points, attack, mana, damage
types, targets...). The theme's fonts fall back to it, so every Label, Button, tooltip and Label3D can use them.
Needs fonttools and Pillow.

A dot is as big as a dot of art/fonts/menu.ttf (2 px at 16 px). Row 7 stands on the line of the text, row 8 hangs under it.
The letters are the ones of src/core/glyph.gd: this tool writes that file's constants too, so add an icon only here.
Usage: python3 tools/make_icon_font.py [--sheet out.png]
"""
import argparse
import re
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
DOT = 100
FIRST = 0xE000

# name: (what it means, eight rows)
ICONS = {
    "HP": ("Hit points", """
        .##.##..
        #######.
        #######.
        #######.
        .#####..
        ..###...
        ...#....
        ........"""),
    "ATK": ("Attack", """
        .....###
        ....###.
        ...###..
        #.###...
        ####....
        .##.....
        #.##....
        ........"""),
    "RESIST": ("Physical resistance", """
        #######.
        ###...#.
        ###...#.
        ###...#.
        #.#####.
        .#.###..
        ..###...
        ...#...."""),
    "INI": ("Initiative: how often it acts", """
        ..###...
        .#...#..
        #..#..#.
        #..##.#.
        #.....#.
        .#...#..
        ..###...
        ........"""),
    "SPEED": ("Speed", """
        ..####..
        ..####..
        ..###...
        ..####..
        .#######
        ########
        #.#.#.#.
        ........"""),
    "POWER": ("Ability Power", """
        ...#....
        ...#....
        ..###...
        #######.
        ..###...
        ...#....
        ...#....
        ........"""),
    "MANA": ("Mana", """
        ...#....
        ...#....
        ..###...
        .#####..
        .#.###..
        .#..##..
        ..###...
        ........"""),
    "RANGE": ("Range", """
        .###....
        ...##...
        ....##..
        #######.
        ....##..
        ...##...
        .###....
        ........"""),
    "SHOTS": ("Shots left", """
        #..#..#.
        #..#..#.
        #..#..#.
        #..#..#.
        #..#..#.
        ##.##.##
        ##.##.##
        ........"""),
    "BOOK": ("Knowledge: mana for a battle", """
        ###.###.
        #..#..#.
        #..#..#.
        #..#..#.
        #..#..#.
        ###.###.
        ...#....
        ........"""),
    "GOLD": ("Gold", """
        ..###...
        .#...#..
        #..#..#.
        #.##..#.
        #..#..#.
        .#...#..
        ..###...
        ........"""),
    "STAMINA": ("Stamina: how far the party can still walk today", """
        .##.....
        .##..##.
        .##..##.
        .....##.
        .#......
        .....#..
        ........
        ........"""),
    "STEALTH": ("Stealth", """
        #.......
        .#####..
        #.#...#.
        #..##.#.
        #..##.#.
        .####...
        .....##.
        ........"""),
    "EYE": ("Sight", """
        ........
        ..###...
        .#...#..
        #..#..#.
        .#...#..
        ..###...
        ........
        ........"""),
    "DAYS": ("Days left", """
        ######..
        .#..#...
        .####...
        ..##....
        .#..#...
        .####...
        ######..
        ........"""),
    "GOAL": ("Goal", """
        ##......
        #####...
        #######.
        #####...
        ##......
        #.......
        #.......
        ........"""),
    "THREAT": ("Threat", """
        ..####..
        .######.
        .#.##.#.
        .######.
        ..####..
        ..#.##..
        ..#.##..
        ........"""),
    "HERO": ("Heroes", """
        ...##...
        ..####..
        .######.
        .#....#.
        .##..##.
        .##..##.
        ..#..#..
        ........"""),
    "STACK": ("Soldiers", """
        .#...#..
        ###.###.
        .#...#..
        ###.###.
        ###.###.
        ###.###.
        .#...#..
        ........"""),
    "ONE": ("One unit", """
        ..##....
        ..##....
        ........
        .####...
        .####...
        .####...
        ..##....
        ........"""),
    "ALL": ("All of them", """
        #..##..#
        #..##..#
        ........
        #.####.#
        #.####.#
        #.####.#
        #..##..#
        ........"""),
    "AREA": ("An area, friends too", """
        ...#....
        .##.##..
        #.....#.
        #..#..#.
        #.....#.
        .##.##..
        ...#....
        ........"""),
    "CHAIN": ("Jumps to the nearest others", """
        ###.....
        #.#.....
        ####....
        ..####..
        ....####
        .....#.#
        .....###
        ........"""),
    "CARDS": ("Ability cards", """
        ..#####.
        ..#...#.
        ###...#.
        #.#...#.
        #.#...#.
        #.#####.
        #...#...
        #####..."""),
    "SOONER": ("Acts next", """
        #...#...
        ##..##..
        ###.###.
        #######.
        ###.###.
        ##..##..
        #...#...
        ........"""),
    "LATER": ("Loses a turn", """
        ...#...#
        ..##..##
        .###.###
        .#######
        .###.###
        ..##..##
        ...#...#
        ........"""),
    "DAMAGE": ("Damage", """
        #..#..#.
        ##.#.##.
        .#####..
        ###.###.
        .#####..
        ##.#.##.
        #..#..#.
        ........"""),
    "PIERCING": ("Piercing", """
        ...#....
        ..###...
        ..###...
        .#####..
        .#.#.#..
        ...#....
        ...#....
        ........"""),
    "SLASH": ("Slash", """
        ..#..#.#
        ..#..#.#
        .##.##.#
        .#..#.##
        .#..#.#.
        ##.##.#.
        #..#.##.
        ........"""),
    "BLUNT": ("Blunt", """
        #######.
        #######.
        #######.
        ...#....
        ...#....
        ...#....
        ...#....
        ........"""),
    "COLD": ("Cold", """
        ...#....
        .#.#.#..
        ..###...
        ###.###.
        ..###...
        .#.#.#..
        ...#....
        ........"""),
    "EARTH": ("Earth", """
        ........
        ...#....
        ..##....
        ..###.#.
        .######.
        .#######
        ########
        ........"""),
    "FIRE": ("Fire", """
        ...#....
        ..##....
        ..###.#.
        .######.
        .##.###.
        .#...##.
        ..###...
        ........"""),
    "ENERGY": ("Energy", """
        ....##..
        ...##...
        ..##....
        .#####..
        ...##...
        ..##....
        .##.....
        ........"""),
    "MAP": ("Only on the map", """
        ...#....
        .#...#..
        ..###...
        #.###.#.
        ..###...
        .#...#..
        ...#....
        ........"""),
    "DUNGEON": ("In dungeons", """
        ..###...
        .#####..
        ##...##.
        ##...##.
        ##...##.
        ##...##.
        ##...##.
        ........"""),
    "LOCK": ("Locked", """
        ..###...
        .#...#..
        .#...#..
        #######.
        ###.###.
        ###.###.
        #######.
        ........"""),
    "HOME": ("Home", """
        ...#....
        ..###...
        .#####..
        #######.
        .#####..
        .##.##..
        .##.##..
        ........"""),
    "BAG": ("In stock", """
        ..###...
        ..#.#...
        .#####..
        #######.
        #######.
        #######.
        .#####..
        ........"""),
    "RETALIATE": ("Strikes back", """
        ..#.....
        .##.....
        ######..
        .##...#.
        ..#...#.
        ......#.
        ..####..
        ........"""),
    "WIN": ("Chance to win", """
        #######.
        #.###.#.
        #.###.#.
        .#####..
        ...#....
        ..###...
        .#####..
        ........"""),
    "OK": ("Take it", """
        ........
        ......#.
        .....##.
        #...##..
        ##.##...
        .###....
        ..#.....
        ........"""),
    "TURN": ("Ends the turn", """
        #....##.
        ##...##.
        ###..##.
        ####.##.
        ###..##.
        ##...##.
        #....##.
        ........"""),
    "LOST": ("Creatures lost", """
        .#####..
        #######.
        #..#..#.
        #..#..#.
        ###.###.
        .#####..
        .#.#.#..
        ........"""),
}


def rows_of(drawing):
    rows = [line.strip() for line in drawing.strip().splitlines()]
    assert len(rows) == 8 and all(len(row) == 8 for row in rows), rows
    return rows


def outline(rows):
    pen = TTGlyphPen(None)
    for index, row in enumerate(rows):
        top = 700 - index * DOT
        for run in re.finditer("#+", row):
            left, right = run.start() * DOT, run.end() * DOT
            pen.moveTo((left, top - DOT))
            pen.lineTo((left, top))
            pen.lineTo((right, top))
            pen.lineTo((right, top - DOT))
            pen.closePath()
    return pen.glyph()


def width_of(rows):
    return (max(row.rfind("#") for row in rows) + 2) * DOT


def make_font(path):
    names = [".notdef"] + [name.lower() for name in ICONS]
    empty = TTGlyphPen(None).glyph()
    glyphs, metrics = {".notdef": empty}, {".notdef": (400, 0)}
    for name, (_, drawing) in ICONS.items():
        rows = rows_of(drawing)
        glyphs[name.lower()] = outline(rows)
        metrics[name.lower()] = (width_of(rows), 0)
    font = FontBuilder(800, isTTF=True)
    font.setupGlyphOrder(names)
    font.setupCharacterMap({FIRST + i: name.lower() for i, name in enumerate(ICONS)})
    font.setupGlyf(glyphs)
    glyf = font.font["glyf"]
    font.setupHorizontalMetrics({name: (metrics[name][0], getattr(glyf[name], "xMin", 0)) for name in names})
    font.setupHorizontalHeader(ascent=800, descent=-200)
    font.setupNameTable({"familyName": "Draconis Icons", "styleName": "Regular"})
    font.setupOS2(sTypoAscender=800, sTypoDescender=-200, usWinAscent=800, usWinDescent=200)
    font.setupPost()
    font.font["head"].created = font.font["head"].modified = 3800000000  # the same file every time
    font.font.recalcTimestamp = False
    font.save(path)


def write_constants(path):
    lines = ["\t%s: \"%s\"," % (name, meaning) for name, (meaning, _) in ICONS.items()]
    by_name = ["\t\"%s\": %s," % (name, name) for name in ICONS]
    consts = ["const %s := \"\\u%04x\"" % (name, FIRST + i) for i, name in enumerate(ICONS)]
    block = "\n".join(consts + ["## What each one means, for tooltips.", "const MEANINGS: Dictionary[String, String] = {"] + lines + ["}", "const BY_NAME: Dictionary[String, String] = {"] + by_name + ["}"])
    text = path.read_text(encoding="utf-8")
    text = re.sub(r"(# --- made by tools/make_icon_font.py ---\n).*?(# --- end ---)",
                  lambda match: match.group(1) + block + "\n" + match.group(2), text, flags=re.S)
    path.write_text(text, encoding="utf-8")


def make_sheet(path):
    scale, columns = 8, 11
    sheet = Image.new("RGB", (columns * 10 * scale, -(-len(ICONS) // columns) * 10 * scale), (18, 18, 26))
    for index, (_, drawing) in enumerate(ICONS.values()):
        for y, row in enumerate(rows_of(drawing)):
            for x, dot in enumerate(row):
                if dot == "#":
                    at = ((index % columns * 10 + 1 + x) * scale, (index // columns * 10 + 1 + y) * scale)
                    sheet.paste((235, 232, 220), (*at, at[0] + scale, at[1] + scale))
    sheet.save(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--sheet", help="also draw all icons on one picture")
    options = parser.parse_args()
    make_font(ROOT / "art" / "fonts" / "icons.ttf")
    write_constants(ROOT / "src" / "core" / "glyph.gd")
    if options.sheet:
        make_sheet(options.sheet)
