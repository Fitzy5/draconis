# UI style: simple floating menus

The rules are in ROADMAP.md section 4c.8. This is how to follow them in a scene.

## Make a menu

1. New inherited scene from `src/scenes/ui/floating_panel.tscn`. Set `title` (and `panel_id` if the title
   can change).
2. Add the content under `VBox/Body`.
3. If it has a script, `extends FloatingPanel` and, when overriding `_ready`, call `super._ready()`.
4. Put the panel under a `PanelLayer` (a full-window `Control` with `panel_layer.gd`), placed after the HUD
   pieces so panels draw over them.
5. Call `open_panel()` and `close()`. Do not handle Esc yourself; the layer does.

`scenes/ui/character_screen.tscn` is the example.

| Flag | Use |
|---|---|
| `modal` | A choice that must be made (level-up, pause, deployment, battle result): centred, world dimmed |
| `closable` | X button and Esc. Off for a choice the player cannot skip |

What you get: drag by the title, stays inside the window, remembered place until the game closes, click to
front, Esc closes the front panel (pause menu when none), at most two open (a third closes the oldest), clicks
and wheel on a panel never reach the game.

Menus do not grow with the window (`DisplaySettings.ui_scale`, set by the autoload `Display`). In battle and in the main menu they
are drawn at their own size up to 1440p and at 1.5x in 4K. On the map, in dungeons and in the town they are larger (camilo,
2026-12-28): 1.25x at 1080p, 1.5x at 1440p, 2.5x at 4K. `MAP_FULL_HEIGHT` is the number to change; smaller makes them larger. Tests and small windows still have 1280x720 of room, so everything must fit there.

Keep a panel at most 608 px wide so two fit side by side at 1280x720. The inventory and the army screen are open side by side
(objects are dragged between them): the army screen shows as many columns as there is room for and scrolls. The top right corner
stays free. `PartyPanels` makes them and the character screen, on the map, in a dungeon and in the town.

In a panel, give a wrapped label outside a scroll area a least width; otherwise it stretches the panel on opening.

## Icons before words

Chosen by camilo on 2026-12-26: menus are tight and not everything is in words. So on a screen:

- A stat, a price, a damage type, a target or a duration is an icon and a number, never its name: `Glyph` (`src/core/glyph.gd`) has the
  icons. They are letters of `art/fonts/icons.ttf`, so they work in every text, button, tooltip and `Label3D`. Add one in
  `tools/make_icon_font.py`, with its meaning, and run it.
- `IconLine` (`icon_line.gd`) shows such a text with every icon in its color, and its tooltip explains the icons by itself. What a card
  or an ability does is `Glyph.effect()`; equipment is `UnitSheet.item_icons()`.
- Hit points, stamina and mana are a `StatBar`.
- Buttons that are always on the screen have only an icon. Their tooltip starts with the name and ends with the key.
- Names of units go on their portrait's tooltip where the portrait is enough (army, turn order, inventory).
- What a skill, a trait, an ability or an item does is never on the screen or in the tooltip of a portrait or a row (camilo,
  2026-12-27): its name is underlined, and the text shows only while the mouse is on the name. `TermLabel` is such a name on its own;
  inside a line they are the `terms` of an `IconLine` (`UnitSheet.terms()` makes them). This holds for the level-up choice and the
  stat sheet too. Only a card shown without its name (`CardTile`) has it all in its tooltip, and a lifted card in hand shows its text.
- A unit is shown as its stat card, `UnitCard`, drawn by camilo (2026-12-27): level at the top right, portrait with the count on its
  corner, attack with its damage type, hit points of one creature, Ability Power, "Resist" with the list under the mouse, then the
  names of the skills it can use, and under "Positive" and "Negative" its traits, buffs and debuffs (`UnitSheet.card_traits()`). Where there is room only for a portrait, the card is its tooltip (`UnitFace.chip()`, `CardPanel`).
- In battle the card in the corner is always that of the unit whose turn it is. Holding Alt over any other unit, or its portrait in the
  turn order, brings up its card a little to the right of the pointer. Buffs and debuffs are only on the cards, never over the units.
- An area on the battlefield (reach, range) is a line around it (`HexMesh.outline()`), not painted tiles.
- Every unit in battle has a `HealthBar` over it: the HP left of the whole stack.
- Pointing at a target in battle shows at the cursor exactly what will happen: HP and creatures lost, and what comes back
  (`BattleState.preview_attack()`, the attack fought on copies). A new rule of an attack is in it by itself.
- New cards in hand fly out of the draw pile (`DeckPile`) and come up big, then have a blinking gold frame until the mouse has been on the hand (`BattleHand`).
- Words stay for stories.
- The full text is always one hover away. Nothing may be only an icon without a tooltip.

## The dark look (M27)

Frames and font are in since M27-T6, cards, portraits and icons since M27-T7.

- Letters are not pixel art (camilo, 2026-12-27): Alegreya, a book serif, smooth at every size. The rest is
  pixel art without smear: hard square edges, no rounded corners, no soft shadows, no gradients. Menus are never under the filter.
- Colours are the `menu_` ones of `data/visuals/palette.tres`: `menu_panel` for panels, `menu_raised` for buttons, rows and cards,
  `menu_accent` (gold) as the only accent. `player` and `enemy` mark sides, `menu_good` and `menu_bad` numbers that go up or down.
  Code takes them from `Palette.shared()`; a theme file cannot, so `theme.tres` repeats them and changes together with the palette.
- Frames come from the one picture `art/ui/frames.png`, drawn at 24x24 and enlarged to 48x48, 52 px apart (the gap repeats the edge), with 16 px margins (`StyleBoxTexture`).
- Pictures are drawn with the nearest filter and at whole multiples of their size (1x, 2x, 3x), never in between. So a portrait of
  32x32 is shown at 32 or 64, not at 40. Nearest is the default filter of the project.
- Text sizes are multiples of 8, because the icons in texts are pixel art: 16 for text and titles, 40 and 56 for the big words over the world. Outlines are 8 or more.
- Lines stand closer than the font files say: the three `FontVariation`s at the top of `theme.tres` (text, heading, title) take
  the space away, and have the icons as fallback. The space between letters is the font's own. Use those, never the font files directly.

Sizes and export settings for each picture are in `docs/art_guide.md`.

## The theme (`art/ui/theme.tres`)

Square pixel frames from `art/ui/frames.png` and the font `art/fonts/menu.ttf` (Alegreya, see `art/CREDITS.md`), 16 px text or larger, gold
as the only accent. It is also the theme of the project (`gui/theme/custom`), so every node takes it, `Label3D` included.

| `theme_type_variation` | For |
|---|---|
| `PanelTitle` (Label) | Panel titles: gold, bold, 16 px |
| `SectionTitle` (Label) | A heading inside a panel: gold, bold, 16 px |
| `RegionTitle`, `BattleTitle` (Label) | The big words over the world |
| `MutedLabel` (Label) | Secondary text |
| `AccentLabel` (Label) | A gold line in a HUD piece (the dungeon's loot line) |
| `WarningLabel` (Label) | A warning in a HUD piece: red (few days left for the main objective) |
| `HintLabel` (Label) | A hint written straight on the 3D view: outlined so it reads on any ground |
| `PanelRow` (PanelContainer) | A row inside a panel, without the gold border |
| `BigButton` (Button) | The one thing done most on a screen (End Day on the map): 32 px text and icon |
| `ChosenButton` (Button) | The button of the thing being aimed or chosen: thick gold frame |
| `HandCard` (Button) | A card in the battle hand |
| `CardFace` (PanelContainer), `CardCost` (Label) | A card in a list: `CardTile.create` (`card_tile.gd`), a picture with its cost, number and effect in icons. In a choice: `CardFace.create` (`card_face.gd`), with the texts. Pictures come from `CardArt` (`card_art.gd`) |

A unit is shown with `UnitFace.create`, an army stack with `UnitFace.chip` (`unit_face.gd`).

Ability cards have the color of their kind, from `CardKind` (`card_kind.gd`): red damage, gold buff, purple hex, green healing,
gray for the rest. `CardFace`, `CardTile` and `BattleHand` do it by themselves. The colors of a card are
its strip, edge and ground; the colors of rarity are only on the star.

A trait is marked with a star in the color of its rarity: `TraitStar` (`trait_star.gd`), or `UnitSheet.STAR` inside a text.
Only the stat sheet says "Traits"; every other text just says what the thing does.

No menus inside menus. Do not set colours, fonts or styles on single
nodes; add a variation to the theme. The kinds of cards are the exception.
