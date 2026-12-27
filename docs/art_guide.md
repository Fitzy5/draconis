# Art guide: how to put your own art in the game

For each kind of art: where the file goes, how big it is and how to export it. Replacing art needs no code.
The style itself is in ROADMAP.md section 4i. Colors are in `data/visuals/palette.tres`.

## What you can replace today

| Art | File | Works |
|---|---|---|
| Unit model and its clips | `art/models/units/<unit id>.glb` | today, see "Units" |
| Prop, tree, rock, building | same name as the old file in `art/models/` | today |
| Portrait | `art/portraits/<unit id>.png` | today |
| Sound, music | same name as the old file in `audio/` | today |
| Ground texture | `art/textures/ground_<place>.png` | today; battlefields and dungeon floors |
| Walls and rocks of battlefields and dungeons | `art/textures/wall_blocks.png`, `wall_rock.png` | today |
| Leaves and bark of trees | `art/textures/wall_leaves.png`, `wall_bark.png` | today |
| Colors of the dungeon pieces | `art/textures/dungeon_crypt.png`, `dungeon_mine.png`, `dungeon_tower.png` | today |
| Card picture | `art/cards/<card id>.png` | today: add the file, there are none yet |
| Sign of a card without a picture | `art/cards/signs/<kind>.png` | today |
| Icon | `art/ui/icons/<name>.png` | today |
| Menu frames | `art/ui/frames.png` | today |
| Slider handle, tick boxes | `art/ui/slider.png`, `check_on.png`, `check_off.png` | today, 16x16 |
| Font | `art/fonts/menu.ttf`, `menu_bold.ttf` (made by `tools/make_menu_font.py`); `icons.ttf` (icons in texts, made by `tools/make_icon_font.py`) | today |

Unit ids are the file names in `data/units/`, card ids those in `data/cards/`.

**Always:** export over the old file with the same name, then open the Godot editor once so that it imports the file. The
settings Godot keeps beside it (`<file>.import`) stay as they were. Commit both files. Keep your working files (`.blend`,
`.aseprite`) outside the project, or Godot tries to import them. For art you made, add a line with your name to
`art/CREDITS.md` or `audio/CREDITS.md`.

## The style in short

1. **Slim and tall.** People, animals, houses and trees are narrow and much longer than in the packs, with small heads and long legs.
2. **Clear and fine.** The picture is sharp, in very fine pixels (one of them is 1/720 of the screen's height), without smear. In a
   battle a unit is about 45 of those pixels tall, so a strong outline still counts, but details of 2 pixels are seen.
3. **Dark ground, pale or glowing things that matter.** Give every unit one pale or glowing part: eyes, a blade, a staff.
4. **Do not paint in darkness.** The filter darkens and mutes the colors for you. A color darker than `stone_dark` becomes black on screen.
5. **Blue is the player, red is the enemy.** Do not use the colors `player` and `enemy` for anything else.
6. **Look at it both ways.** Press L in the game to switch the filter off and on. It must work with both.

## Colors

The one place is `data/visuals/palette.tres`: open it in Godot and click a color to change it. Colors are the ones before the
filter. Names say what a color is for: `ground_marsh`, `leaf_dead`, `magic_frost`, `menu_accent`.

- **Aseprite:** open `art/palette.gpl` with the palette menu's "Load Palette".
- After changing a color, write that file again: `godot --headless --path . -s tools/export_palette.gd`
- Art that is already painted keeps its old colors. Only what the game colors itself follows the palette, and each part of
  the game starts to do so with its own task (M27-T2 to M27-T9).

For whoever writes code: `Palette.shared().fire`, or `Palette.color(&"ground_marsh")` when the name comes from data. Things
that glow (magic, eyes, flames) are drawn unshaded in their color. Strong emission turns them all white.

## Models (Blender)

Common to all models:

| What | Value |
|---|---|
| Size | 1 Blender metre = 1 tile of a 1x1 unit |
| Origin | on the ground, in the middle: feet at Z = 0 |
| Front | looks towards -Y, so you see its face in Front view (numpad 1) |
| Triangles | about 300 to 4,500 for a unit, 50 to 500 for a prop |
| Material | Principled BSDF, Roughness 1, with a plain Base Color or an Image Texture |
| Texture | 64x64 or 128x128, up to 256x256 for a person; in the Image Texture node change "Linear" to **"Closest"**, so that pixels stay hard |

Before exporting: select all and Object > Apply > All Transforms.

File > Export > glTF 2.0 (.glb/.gltf):

| Setting | Value |
|---|---|
| Format | glTF Binary (.glb) |
| Transform: +Y Up | on |
| Mesh: Apply Modifiers | on |
| Material: Images | Automatic |
| Animation | on for units with "Animation mode: Actions"; off for props |

### Units

One armature, every clip an Action of that armature with a fake user (the shield icon), or Blender throws it away. Model the
weapon as part of the unit. A 1x1 unit is about 1 m tall.

| Use | Needed | About how long |
|---|---|---|
| `idle` | yes, loops | 1 to 2 s |
| `walk` | yes, loops; flying for a flyer | 0.8 s |
| `attack` | yes | 0.8 to 1.2 s |
| `hit` | yes | 0.4 s |
| `death` | yes, ends lying down | 0.8 s |
| `attack_draw`, `attack_melee` | shooters: before the shot, and fighting up close | 0.5 to 1 s |
| `defend`, `cast` | if you like | 0.5 to 1 s |

A clip that is missing is no problem: the game moves the whole figure instead.

Then open `data/visuals/units/<unit id>.tres` in Godot and set:

| Field | Value |
|---|---|
| `model` | your file |
| `scale` | 1 (1.15 for a champion) |
| `tint`, `texture` | white, empty |
| `paint`, `glow`, `glow_points` | empty, or the game colors parts of your model that have the same names |
| `gold_trim` | off |
| `held` | empty, since the weapon is in the model |
| `clip_sources` | empty, since the clips are in the model |
| `build` | empty, or the game stretches your figure like those of the packs |
| `stretch` | 1, 1, 1 |
| `clips` | the use on the left, the name of your Action on the right: `attack` = `Attack` |
| `walk_metres_per_second` | how far the feet carry it in one second of the walk clip |
| `strike_at` | when the blow lands: 0.4 = at 40% of the attack clip |

**Our own people.** Jan (one model per class: `commander`, `commander_wizard` ...), Leo, the six heroes and the six soldiers you can recruit (`art/models/units/`) are made in Blender by
`tools/blender_units/`: `people.py` says what each one wears and holds, `kit.py` has the shapes and paints the texture, `rig.py`
the skeleton and clips. Two ways to change one:

- **By script:** change its function in `people.py` and run `python3 tools/blender_units/make.py <unit id>` (needs `pip install bpy`).
  `--blend <folder>` also saves a `.blend` of each. Colors come from the palette when the script runs.
- **By hand:** open its `.blend`, change it and export over the `.glb` with the settings above. The script would write over it, so take
  that person out of `PEOPLE` in `people.py`.

They hold their weapon and bring their clips, so `build`, `held`, `paint` and `clip_sources` are empty in their look files. Materials
called `glow_<color>` are listed in `glow`, which shows them in full brightness. A clip an encounter asks for (`animation` of a
piece with a `unit`) must be in the model: add it to that person's list in `PEOPLE`. Leo has a look but no unit type; he
stands in the camp on the map (`UnitFigure` in `camp.tscn`) and at the fire of the town (`TownView`). Enemies, animals and villagers still use the packs.

To recolor a unit that uses one of the packs' models, change `paint` in its look file: the name of a part on the left, a palette
color on the right. `glow` is the same for the one part that shines, such as `sword_1handed`; `glow_points` adds glowing balls to a
bone (the head of a staff, a wolf's eyes). An empty color in `paint`
keeps that part as the pack painted it. `held_scale` makes a weapon longer or thinner.

**Slim figures from the packs.** The packs' people are short with big heads. `data/visuals/builds/<name>.tres` (`human`, `goblin`,
`wolf`, `dragon`) says how much wider, longer and deeper the game makes the part around each bone; joints, clips and weapons follow,
and the feet stay on the ground. Change a number there and every unit with that `build` changes. Longer legs need a higher
`walk_metres_per_second` in the look.

### Props

Export over the old file, for example `art/models/nature/tree_oak.glb`. Which pieces there are: `nature`, `buildings`, `castle`,
`dungeon`, `props`, `weapons`. Make it as large as the old one, since the map uses the size as it is (battlefields scale it to fit).
On trees and rocks the game colors the materials by name: call them `leaf`, `bark` or `stone` and each region gives its own color.
Any other name keeps your color.
The houses and castles of the packs were made slim and tall by `tools/make_tall_buildings.py`, and the four trees come from
`tools/make_trees.py`; running it again writes over trees of your own. Pieces that are `.gltf` files can be replaced only with a `.gltf` of the same name: choose
"glTF Separate" and keep the `.bin` and picture beside it.

## Pictures (Aseprite)

Draw at the small size and let the export enlarge it. File > Export, with the Resize below. PNG, RGB color mode.

| Art | Draw at | Resize | File is | See-through |
|---|---|---|---|---|
| Ground texture | 128x128, edges meet on all sides | 100% | 128x128, covers one battle tile | no |
| Card picture | 64x40 | 100% | 64x40, shown at 1x in lists, 2x in battle, 3x at a level-up | no |
| Portrait | 32x32 | 800% | 256x256 (a test checks this) | no |
| Icon | 16x16, 1 pixel free around it | 100% | 16x16 | yes |
| Menu frames | 24x24 each, in one row | 200% | 48x48 each | yes |

- **Ground texture:** close colors in soft patches, with blades, grains and cracks 1 or 2 pixels wide. Places: `green_fields`, `old_forest`, `river_marsh`,
  `ash_mountains`, `red_lands`, `old_crypt`, `ember_mine`, `red_castle`. `old_crypt` and `ember_mine` are also the floors you walk on in
  the crypt and mine looks; `cave`, `tower`, `town_street`, `camp`, `ruin` and `burnt_town` are floors only. Keep the colors of one picture close in brightness, so that units stand out from it. If your picture is much
  lighter or darker than the old one, change `ground_shade` and `field_light` (and `worn_shade` where it is the `worn_ground`) in `src/scenes/combat/arena_<place>.tscn`.
- **Walls, rocks, leaves and bark:** 128x128 in pale gray, edges meet; the game multiplies them with the color of the wall or rock.
- **Colors of the dungeon pieces:** the models take each part's color from one of 8x4 fields of this sheet, so keep the fields where they are.
- **Portrait:** head and shoulders, seen from the front, on a plain dark ground. It is shown as small as 32 pixels.
- **Card picture:** the top left corner is covered by the mana cost in battle (12x12 of your pixels). A card without a picture
  shows the sign of what it does: `fire`, `lightning`, `arrows`, `heal`, `attack_up`, `attack_down`, `defense_up`,
  `defense_down`, `haste`, `slow`, `draw`, or `spell` for any other. Signs have the same size.
- **Icon:** the names are the files in `art/ui/icons/`. Gold (`menu_accent`) with a darker gold for the shadow side.
- The pictures that are there now were drawn by `tools/make_portraits.py`, `tools/make_pictures.py` and `tools/make_ground_textures.py`. The scripts never
  replace a file that exists, unless run with `--force`.
- **Menu frames:** the outer 8 pixels of a frame are its border and corners and keep their size; the middle is stretched, so
  leave it plain. Order from the left: panel, row, card, button, button under the mouse, button pressed, button
  switched off, focus, tooltip, turn of the player, turn of the enemy. The frame of a pressed button is also that of the
  chosen thing, and focus is drawn over a button, so its middle is empty. `tools/make_frames.py` drew the ones in the game.

## Font

`menu.ttf` and `menu_bold.ttf` are Alegreya Medium and Bold, changed by `tools/make_menu_font.py`: digits as tall as capitals,
letters a little larger for the same font size, closer lines, and symbols Alegreya lacks. Any `.ttf` can take their place.

- Needed: A to Z, a to z, 0 to 9, `. , : ; ! ? ' " ( ) + - / % & #`, `é ñ · × − « » → ▲ ▼ ◆ ● ★ ⚔ …`
- In Godot's Import tab: Antialiasing Grayscale, Hinting Light, Subpixel Positioning Auto, Generate Mipmaps on (for the texts in
  the 3D world), then Reimport. A font saved over the old file keeps these settings.
- `icons.ttf` stays pixel art, without antialiasing, and is sharp only at font sizes that are multiples of 8.
- `menu_bold.ttf` is for titles, costs and counts. The whole game takes its font from `art/ui/theme.tres`, also the texts over units.

## Sound

| What | Value |
|---|---|
| Format | OGG Vorbis, 44,100 Hz, quality 5 |
| Sounds | mono, no silence at the start, usually under 1 s |
| Music and background noise | stereo, 1 to 3 minutes |
| Loudness | loudest point at about -3 dB |

Export over the old file, for example `audio/ui/click.ogg`. `click_1`, `click_2` and so on are versions of one sound that the game picks
from. The volume in the game is `volume_db` in `data/audio/<group>/<id>.tres`; there you can also add versions (`takes`), or set
`loops` for a track that repeats without a seam.

## How this was checked

M27-T1 tried each kind once in a copy of the project (Godot 4.8): a unit with five clips and a tree exported from Blender 5.3 with
the settings above, and test files for the ground, card, portrait, icon, frames, font and sound. The kinds marked "after"
were shown in a test scene, since their place in the game is made by the task named there. The pictures were made by a script at the
sizes above, not in Aseprite, and the font not with Pixel Font Converter.
