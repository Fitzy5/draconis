#!/usr/bin/env python3
"""Makes the gray textures of the KayKit people (M27-T4). Needs Pillow.

The packs paint every character from a sheet of 8x4 colored swatches. This writes the same sheet without its colors, as
art/models/characters/worn_<name>.png: light and dark stay apart, so belts, hair and faces still show, and the palette
color a look file gives each part (`paint` in data/visuals/units) is multiplied with it.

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
DARKEST = 0.6  # black in the pack; darker than this the filter makes one black patch of it


for name, source in SOURCES.items():
    gray = Image.open(FOLDER / source).convert("L").resize(SIZE, Image.Resampling.BOX)
    worn = gray.point([round(255 * (DARKEST + (1.0 - DARKEST) * v / 255)) for v in range(256)])
    worn.convert("RGB").save(FOLDER / f"worn_{name}.png")
    print(f"worn_{name}.png")
