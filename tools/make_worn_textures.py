#!/usr/bin/env python3
"""Makes the faded textures of the KayKit people (M27-T4). Needs Pillow.

The packs paint every character from a sheet of 8x4 colored swatches. This writes the same sheet with half of its
color, as art/models/characters/worn_<name>.png: belts, straps, trims and hair stay apart, and the palette color a look file
gives each part (`paint` in data/visuals/units) is multiplied with it.

Usage: python3 tools/make_worn_textures.py
"""
from pathlib import Path

from PIL import Image

FOLDER = Path(__file__).resolve().parent.parent / "art" / "models" / "characters"
SOURCES = {
    "mage": "Mage_mage_texture.png",
    "ranger": "Ranger_ranger_texture.png",
    "barbarian": "Barbarian_barbarian_texture.png",
    "knight": "Knight_knight_texture.png",
    "rogue": "Rogue_rogue_texture.png",
    "skeleton": "Skeleton_Warrior_skeleton_texture.png",
}
SIZE = (128, 64)
DARKEST = 0.3  # black in the pack
COLOR = 0.55  # how much of the pack's own color is left


for name, source in SOURCES.items():
    sheet = Image.open(FOLDER / source).convert("RGB").resize(SIZE, Image.Resampling.BOX)
    faded = Image.blend(sheet.convert("L").convert("RGB"), sheet, COLOR)
    worn = faded.point([round(255 * (DARKEST + (1.0 - DARKEST) * v / 255)) for v in range(256)] * 3)
    worn.save(FOLDER / f"worn_{name}.png")
    print(f"worn_{name}.png")
