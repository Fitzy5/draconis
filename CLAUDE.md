# CLAUDE.md

## Start here, every session

Progress is tracked **outside the repo**, in the project's shared file `/mnt/project-files/roadmap/ROADMAP.md`
(the progress tracker): task checkboxes, work-in-progress notes and the session log. The repo's `ROADMAP.md` is
the plan only (goals, files, acceptance, models) and has no status. **Never add checkboxes, status or session log
lines to the repo's `ROADMAP.md`**: parallel PRs then conflict on it. If the tracker is not reachable, ask; merged
PRs whose titles start with the task id are the fallback record of what is done.

1. Open the progress tracker first. It is the project's memory.
2. Find the **first task not marked done** whose dependencies are all done. Do only that task.
3. Read its **Goal**, **Files** and **Acceptance** in the repo's `ROADMAP.md`. Use the **model and effort** it lists. If a lower model is in use, stop and say so instead of starting.
4. Work on a branch named after the task (for example `m2-t3-attack-resolution`). One task = one branch = one PR.
5. A task is done only when **every acceptance check passes** and the PR is merged. Then tick its box and add one line to the session log, both in the progress tracker.

## Resume procedure (rate limits or interruptions)

- If you hit a rate limit mid-task, commit the work in progress with the message `WIP M2-T3: <what is left>` (use the real task id).
- Write what is left in the progress tracker's session log.
- The next session resumes from that note: check out the task branch, read the note, and continue. Do not start a new task.

## Rules against shortcuts (apply to every task)

- **No fake completion.** No function may return a hard-coded value to make a test pass. No `pass`, `TODO`, or `push_error("not implemented")` may remain in code a task claims to finish. Check with `grep -rn "TODO\|not implemented" src/` and make sure it shows nothing for the task's files.
- **Tests come with the code.** Every rules task adds GUT tests that run headless. Never delete, skip (`pending()`), or weaken an existing test to make it pass. If a test is wrong, explain why in the PR.
- **Logic lives outside scenes.** Game rules are plain GDScript classes (`RefCounted`) under `src/core/` with no Node dependencies, so they can be tested headless. Scenes only display state and send input.
- **Deterministic randomness.** All dice go through `src/core/rng.gd` with a seed, so tests can fix outcomes.
- **Playable checks are real.** When acceptance says "in the running game", the PR description must say exactly what was done in the game and what was seen (a screenshot or short clip is best).
- **Numbers live in data.** Placeholder numbers go in `data/*.tres` or `data/*.json`, never hard-coded in logic.
- **Headless test command** (must pass before any PR is merged):

  ```
  godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
  ```

  Quicker: `tools/run_tests.sh tests/unit/test_save.gd` runs only the files you name, and `tools/run_tests.sh`
  runs every file over all CPU cores without waiting for animations. CI uses the script, which also fails if any
  test script did not parse or load (GUT skips such a file and still exits 0). When running the command above by
  hand, check that the **Scripts** count in the summary equals the number of `tests/**/test_*.gd` files.

## Model and effort guide

| Work type | Model | Effort |
|---|---|---|
| Architecture, core rules (combat, cards, turns, initiative, save format), AI, anything with tricky state | Opus | high |
| Scene wiring, UI, cameras, input, data entry, CI config | Sonnet | medium |
| Renames, typo fixes, number tweaks | Haiku | low |

When unsure, pick the higher row. Never use Haiku for a task that has tests to write.

## Project facts

- Engine: Godot 4 (pinned in M0), GDScript. Platform: PC (Windows first).
- Tests: GUT 9.7.1 in `addons/gut/`, config in `.gutconfig.json`, CI in `.github/workflows/tests.yml`.
- Everything is 3D with placeholder primitives. Names and numbers marked `[PLACEHOLDER]` are temporary.
