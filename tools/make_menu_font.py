#!/usr/bin/env python3
"""Makes art/fonts/menu.ttf and menu_bold.ttf, the letters of the whole game, from Alegreya Medium and Bold.
Changed: only the letters the game needs, digits as tall as capitals, a little larger for the same font size (so that text and
the icons of icons.ttf are both right at 16), closer lines, and a few symbols Alegreya does not have.
Needs fonttools, and the package https://www.npmjs.com/package/@expo-google-fonts/alegreya unpacked somewhere.
Usage: python3 tools/make_menu_font.py <folder of the package>
"""
import math
import sys
from pathlib import Path

from fontTools import subset
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

FONTS = Path(__file__).resolve().parent.parent / "art" / "fonts"
SIZE = 1.125 # letters at font size 16 are as large as Alegreya's at 18
ASCENT, DESCENT = 1.0, 0.25 # of the font size, the same as icons.ttf
MIDDLE = 320 # height of the middle of a symbol: half a capital
LETTERS = [*range(0x20, 0x7F), *range(0xA0, 0x180), *map(ord, "–—‘’“”•…←↑→↓−■▲▶▼◀◆●★☆♥⚔")]


def star(radius):
    points = []
    for corner in range(10):
        far = radius if corner % 2 == 0 else radius * 0.42
        angle = math.pi / 2 - corner * math.pi / 5
        points.append((far * math.cos(angle), far * math.sin(angle)))
    return points


def sword(side):
    """A sword that points up to the right (side 1) or to the left (-1)."""
    outlines = [
        [(-150, 45), (330, 45), (400, 0), (330, -45), (-150, -45)],
        [(-215, 150), (-150, 150), (-150, -150), (-215, -150)],
        [(-370, 35), (-215, 35), (-215, -35), (-370, -35)],
    ]
    turn = math.sqrt(0.5)
    turned = [[(side * (x - y) * turn, (x + y) * turn) for x, y in outline] for outline in outlines]
    return turned if side == 1 else [outline[::-1] for outline in turned]


def circle(radius):
    return [(radius * math.cos(-step * math.pi / 16), radius * math.sin(-step * math.pi / 16)) for step in range(32)]


# letter: (name, width, outlines around the middle, clockwise)
SYMBOLS = {
    "★": ("star", 700, [star(340)]),
    "☆": ("star_empty", 700, [star(340), star(220)[::-1]]),
    "●": ("disc", 560, [circle(210)]),
    "⚔": ("swords", 760, sword(1) + sword(-1)),
}


def add_symbols(font):
    cmap = font.getBestCmap()
    for letter, (name, width, outlines) in SYMBOLS.items():
        if ord(letter) in cmap:
            continue
        pen = TTGlyphPen(None)
        for outline in outlines:
            points = [(round(x + width / 2), round(y + MIDDLE)) for x, y in outline]
            pen.moveTo(points[0])
            for point in points[1:]:
                pen.lineTo(point)
            pen.closePath()
        glyph = pen.glyph()
        glyph.recalcBounds(font["glyf"])
        font.setGlyphOrder([*font.getGlyphOrder(), name])
        font["glyf"][name] = glyph
        font["hmtx"][name] = (width, glyph.xMin)
        for table in font["cmap"].tables:
            if table.isUnicode():
                table.cmap[ord(letter)] = name


def use_tall_digits(font):
    """Alegreya's own digits hang and rise like small letters, which is hard to read in a table of numbers."""
    gsub = font["GSUB"].table
    swaps = {}
    for record in gsub.FeatureList.FeatureRecord:
        if record.FeatureTag == "lnum":
            for index in record.Feature.LookupListIndex:
                for part in gsub.LookupList.Lookup[index].SubTable:
                    swaps.update(getattr(part, "ExtSubTable", part).mapping)
    for table in font["cmap"].tables:
        for code in range(ord("0"), ord("9") + 1):
            if code in table.cmap:
                table.cmap[code] = swaps.get(table.cmap[code], table.cmap[code]) # two tables can be one and the same


def make_font(source, target, style):
    font = TTFont(source)
    use_tall_digits(font)
    options = subset.Options(layout_features=["kern", "mark", "mkmk", "ccmp", "locl"], hinting=False, name_IDs=[0, 1, 2, 3, 4, 5, 6, 13, 14])
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=LETTERS)
    subsetter.subset(font)
    add_symbols(font)
    units = round(font["head"].unitsPerEm / SIZE)
    font["head"].unitsPerEm = units
    heights = font["hhea"], font["OS/2"]
    heights[0].ascent = heights[1].sTypoAscender = heights[1].usWinAscent = round(units * ASCENT)
    heights[0].descent = heights[1].sTypoDescender = -round(units * DESCENT)
    heights[1].usWinDescent = round(units * DESCENT)
    font["post"].underlinePosition, font["post"].underlineThickness = -round(units * 2 / 16), round(units / 16) # 1 px thick at 16
    heights[0].lineGap = heights[1].sTypoLineGap = 0
    for name_id, text in {1: "Draconis Menu", 2: style, 3: f"Draconis Menu {style}", 4: f"Draconis Menu {style}",
            6: f"DraconisMenu-{style}"}.items():
        font["name"].setName(text, name_id, 3, 1, 0x409)
    font.save(target)
    have = font.getBestCmap()
    print(target.name, len(have), "letters, not in it:", "".join(chr(code) for code in LETTERS if code not in have) or "none")


if __name__ == "__main__":
    package = Path(sys.argv[1])
    make_font(next(package.rglob("Alegreya_500Medium.ttf")), FONTS / "menu.ttf", "Regular")
    make_font(next(package.rglob("Alegreya_700Bold.ttf")), FONTS / "menu_bold.ttf", "Bold")
