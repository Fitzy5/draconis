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

`scenes/ui/cards_screen.tscn` is the example.

| Flag | Use |
|---|---|
| `modal` | A choice that must be made (level-up, pause, deployment, battle result): centred, world dimmed |
| `closable` | X button and Esc. Off for a choice the player cannot skip |

What you get: drag by the title, stays inside the window, remembered place until the game closes, click to
front, Esc closes the front panel (pause menu when none), at most two open (a third closes the oldest), clicks
and wheel on a panel never reach the game.

Keep a panel at most 608 px wide so two fit side by side at 1280x720. The inventory screen is the one exception:
its three sections (equipment, inventory, spells) fill the width, because things are dragged between them.

In a panel, give a wrapped label outside a scroll area a least width; otherwise it stretches the panel on opening.

## The theme (`art/ui/theme.tres`)

Dark see-through panels, rounded, thin gold border, Aileron (see `art/CREDITS.md`), 16 px text or larger,
gold as the only accent. FloatingPanel carries the theme, so its children inherit it. HUD pieces outside a
panel set `theme` to the same file.

| `theme_type_variation` | For |
|---|---|
| `PanelTitle` (Label) | Panel titles: gold, bold, 20 px |
| `MutedLabel` (Label) | Secondary text |
| `AccentLabel` (Label) | A gold line in a HUD piece (the dungeon's loot line) |
| `HintLabel` (Label) | A hint written straight on the 3D view: outlined so it reads on any ground |
| `PanelRow` (PanelContainer) | A row inside a panel, without the gold border |
| `CardFace` (PanelContainer), `CardCost` (Label) | A card: use `CardFace.create` (`card_face.gd`) |

A unit is shown with `UnitFace.create`, an army stack with `UnitFace.chip` (`unit_face.gd`).

Buttons show an icon plus a short word. No menus inside menus. Do not set colours, fonts or styles on single
nodes; add a variation to the theme.
