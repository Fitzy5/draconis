# Project Placeholder (working title)

Turn-based party RPG: HoMM-style overworld, first-person dungeons, grid combat with cards.
See [ROADMAP.md](ROADMAP.md) for the plan, rules and task list.

## Godot version

**Pinned engine version: Godot 4.8 stable (4.8.stable.official.6b1d9928d), standard build (not .NET), GDScript.**

Verified with the Linux headless binary: `godot --headless --path . --quit` exits 0 and the main menu scene loads with its "New Game" button. If you use a different Godot version, tell us before changing the pin.

## Run (Windows)

1. Install the Godot 4 standard build.
2. Project Manager -> Import -> select `project.godot`.
3. Press F5. The main menu opens (New Game, Continue, Quit).

### Troubleshooting (Windows)

If Godot says "Error starting the editor" (or "assets must be imported first") when you press Edit,
the project folder is probably not writable for the normal user account (Godot must create a `.godot`
cache folder there). Fix: run Godot as administrator once, or move the project to a folder you own.
Deleting the project's `.godot` folder and trying again is also safe.

If the game fails after a `git pull` with errors like `Could not find type "StackState"` or
`Identifier "UnitTypeData" not declared` (new `class_name` scripts), Godot's local class list in `.godot`
is out of date. Open the project in the editor once so it rescans (or run
`godot --headless --path . --import`), then run again. Deleting `.godot` also works.

The project uses Direct3D 12 on Windows (`rendering_device/driver.windows` in `project.godot`). With Vulkan,
AMD's driver (`amdvlk64.dll`) crashed the editor on an RX 5700 as soon as the project opened, so do not switch it back.

## Checks

```
godot --headless --path . --quit    # must exit 0
```

```
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit    # runs all GUT tests; exit 0 = pass
```

```
tools/run_tests.sh                            # every test, over all CPU cores (used by CI; needs bash)
tools/run_tests.sh tests/unit/test_save.gd    # only the files you name
```

GUT skips a test file that fails to parse and still exits 0, so with the plain command check that the
**Scripts** count in the summary matches the number of `tests/**/test_*.gd` files.

GUT 9.7.1 (Godot 4 build) lives in `addons/gut/`. Verified with Godot 4.8 headless. First run on a fresh
checkout may need `godot --headless --path . --import` once (on Windows, run as administrator if the
`.godot` folder can't be created).

## Layout

`src/core` pure logic, `src/autoload` singletons, `src/scenes` views, `data` content,
`tests/unit` and `tests/scene` tests, `addons` plugins (GUT).
How the code fits together: [docs/architecture.md](docs/architecture.md). Data file formats: [data/README.md](data/README.md).
