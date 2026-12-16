# Project Placeholder (working title)

Turn-based party RPG: HoMM-style overworld, first-person dungeons, grid combat with cards.
See [ROADMAP.md](ROADMAP.md) for the plan, rules and task list.

## Godot version

**Pinned engine version: Godot 4.4 (standard build, not .NET), GDScript.**

> UNVERIFIED: this skeleton was written in a session that could not download or run Godot, so
> `project.godot` has not been opened in the editor yet. `config/features` is set to `4.4`.
> Before merging, confirm the latest stable 4.x, update this line and `config/features` in
> `project.godot` if it differs, and run the checks below.

## Run (Windows)

1. Install the Godot 4 standard build.
2. Project Manager -> Import -> select `project.godot`.
3. Press F5. The main menu shows a "New Game" button (does nothing yet).

## Checks

```
godot --headless --path . --quit    # must exit 0
```

Tests (GUT) arrive in M0-T2.

## Layout

`src/core` pure logic, `src/autoload` singletons, `src/scenes` views, `data` content,
`tests/unit` and `tests/scene` tests, `addons` plugins (GUT later).
