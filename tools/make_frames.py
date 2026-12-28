#!/usr/bin/env python3
"""Makes the placeholder menu frames, art/ui/frames.png, and the small slider.png, check_on.png and check_off.png (M27-T6). Needs Pillow.

Frames of 24x24 in one row, each with its edge repeated once around it, enlarged to 48x48 (52x52), in the colors of data/visuals/palette.tres. The outer 8 pixels of a frame are
its border; the middle is stretched. Order and sizes: docs/art_guide.md.

An existing picture is left alone, so real art can replace it. Use --force to redraw them all.
Usage: python3 tools/make_frames.py [--force]
"""
import argparse
import re
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "ui"
PALETTE = ROOT / "data" / "visuals" / "palette.tres"

SIZE = 24
SCALE = 2
GAP = 1  # around a frame: menus drawn at 1.25 or 1.5 times would show a line of the frame next to it

# Name, edge outside the line, line, middle, how the corners look.
FRAMES = [
    ("panel", "menu_back", "menu_accent", "menu_panel", "studs"),
    ("row", None, "menu_raised", "menu_raised", "cut"),
    ("card", "menu_back", "menu_line", "menu_raised", "strip"),
    ("button", "menu_back", "menu_line", "menu_raised", "cut"),
    ("button_hover", "menu_back", "menu_accent", "menu_hover", "cut"),
    ("button_pressed", "menu_accent", "menu_accent", "menu_hover", "cut"),
    ("button_disabled", None, "menu_raised", "menu_panel", "cut"),
    ("focus", "menu_accent", None, None, "cut"),
    ("tooltip", "menu_back", "menu_accent", "menu_panel", "plain"),
    ("turn_player", "player", "player", "menu_panel", "plain"),
    ("turn_enemy", "enemy", "enemy", "menu_panel", "plain"),
]


def read_palette():
    found = re.findall(r"^(\w+) = Color\(([^)]+)\)", PALETTE.read_text(), re.M)
    return {name: tuple(round(float(part) * 255) for part in numbers.split(",")) for name, numbers in found}


def ring(image, inset, color):
    """A square outline, one pixel wide."""
    last = SIZE - 1 - inset
    for at in range(inset, last + 1):
        for spot in ((at, inset), (at, last), (inset, at), (last, at)):
            image.putpixel(spot, color)


def draw(colors, edge, line, middle, corners):
    image = Image.new("RGBA", (SIZE, SIZE), colors[middle] if middle else (0, 0, 0, 0))
    ring(image, 0, colors[edge] if edge else colors[line])
    if line:
        ring(image, 1, colors[line])
    last = SIZE - 1
    if corners == "cut":
        for spot in ((0, 0), (last, 0), (0, last), (last, last)):
            image.putpixel(spot, (0, 0, 0, 0))
    elif corners == "studs":
        ring(image, 2, colors["menu_back"])
        for x in (0, last - 3):
            for y in (0, last - 3):
                for dx in range(4):
                    for dy in range(4):
                        inside = dx in (1, 2) and dy in (1, 2)
                        image.putpixel((x + dx, y + dy), colors["menu_back" if inside else "menu_accent"])
    elif corners == "strip":  # a gold strip down the left side
        for y in range(1, last):
            for x in (1, 2):
                image.putpixel((x, y), colors["menu_accent"])
    return image


def draw_control(colors, name):
    """The handle of a slider, or a tick box, 8x8."""
    image = Image.new("RGBA", (8, 8), colors["menu_accent" if name == "slider" else "menu_back"])
    if name == "slider":
        for x in (0, 1, 6, 7):
            for y in range(8):
                image.putpixel((x, y), (0, 0, 0, 0))
        return image
    for at in range(8):
        for spot in ((at, 0), (at, 7), (0, at), (7, at)):
            image.putpixel(spot, colors["menu_text_muted"])
    if name == "check_on":
        for x in range(2, 6):
            for y in range(2, 6):
                image.putpixel((x, y), colors["menu_accent"])
    return image


def save(image, path, force):
    if path.exists() and not force:
        print("kept", path.relative_to(ROOT))
        return
    image.resize((image.width * SCALE, image.height * SCALE), Image.Resampling.NEAREST).save(path)
    print("drew", path.relative_to(ROOT))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--force", action="store_true", help="redraw the pictures that exist")
    force = parser.parse_args().force
    colors = read_palette()
    step = SIZE + 2 * GAP
    sheet = Image.new("RGBA", (step * len(FRAMES), step))
    for index, (_name, *look) in enumerate(FRAMES):
        frame = draw(colors, *look)
        for x in range(step):
            for y in range(step):
                inside = tuple(min(max(at - GAP, 0), SIZE - 1) for at in (x, y))
                sheet.putpixel((index * step + x, y), frame.getpixel(inside))
    save(sheet, OUT / "frames.png", force)
    for name in ("slider", "check_on", "check_off"):
        save(draw_control(colors, name), OUT / f"{name}.png", force)


if __name__ == "__main__":
    main()
