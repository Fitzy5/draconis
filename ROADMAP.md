# ROADMAP: Game skeleton (working title: "Project Placeholder")

> This file is the project's **plan**: what each task must do, its files, acceptance checks and model.
> It holds no progress. Which tasks are done, work-in-progress notes and the session log live outside the repo,
> in the project's shared file `/mnt/project-files/roadmap/ROADMAP.md`, so parallel PRs never conflict here.
> Names, lore and numbers marked `[PLACEHOLDER]`
> are temporary and will be redesigned later.

---

## 0. How to use this file (read first, every session)

1. Open the progress tracker (`/mnt/project-files/roadmap/ROADMAP.md`). Find the **first task not marked done**
   whose dependencies are all done. Its plan is here in this file.
2. Read that task's **Goal**, **Files** and **Acceptance**. Do only that task.
3. Use the **model and effort** listed for the task. If a lower model is in use, stop and say so instead of starting.
4. Work on a branch named after the task (`m2-t3-attack-resolution`). One task = one branch = one PR.
5. A task is done only when **every acceptance check passes** and the PR is merged. Then tick its box and
   add one line to the session log **in the progress tracker**, never in this file.
6. If you hit a rate limit mid-task: commit work in progress with the message `WIP M2-T3: <what is left>`
   and write what is left in the progress tracker's session log. The next session resumes from that note.

### Rules against shortcuts (apply to every task)

- **No fake completion.** No function may return a hard-coded value to make a test pass, and no
  `pass`, `TODO`, or `push_error("not implemented")` may remain in code a task claims to finish.
  Check with: `grep -rn "TODO\|not implemented" src/` (must show nothing for the task's files).
- **Tests come with the code.** Every rules task adds GUT tests that run headless. Never delete,
  skip (`pending()`), or weaken an existing test to make it pass. If a test is wrong, explain why in the PR.
- **Logic lives outside scenes.** Game rules are plain GDScript classes (`RefCounted`) under `src/core/`
  with no Node dependencies, so they can be tested headless. Scenes only display state and send input.
- **Deterministic randomness.** All dice go through `src/core/rng.gd` with a seed, so tests can fix outcomes.
- **Playable checks are real.** When acceptance says "in the running game", the PR description must say
  exactly what was done in the game and what was seen (a screenshot or short clip is best).
- **Headless test command** (must pass before any PR is merged):
  `godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`
  CI runs it through `tools/run_tests.sh`, which also fails if any test script did not parse or load
  (GUT skips such a file and still exits 0). When running the command by hand, check that the **Scripts**
  count in the summary equals the number of `tests/**/test_*.gd` files.

### Model and effort guide

Updated 2026-12-23 to the current Claude models.

| Work type | Model | Model ID | Effort |
|---|---|---|---|
| Architecture, core rules (combat, cards, turns, initiative, save format), AI, anything with tricky state | **Opus 5.6** | `claude-opus-5-6` | **high** |
| Scene wiring, UI, cameras, input, data entry, CI config | **Sonnet 5.6** | `claude-sonnet-5-6` | **medium** |
| Renames, typo fixes, number tweaks, ticking checkboxes | **Haiku 5.5** | `claude-haiku-5-5` | low |
| Escalation only: a task Opus 5.6 at high effort tried and could not finish | **Fable 5.2** | `claude-fable-5-2` | high |

Set the effort explicitly: Opus 5.6, Sonnet 5.6 and Haiku 5.5 default to medium. Fable 5.2 costs twice as much
as Opus 5.6 per token, so no task starts on it. Finished tasks keep the model names they were planned with.

When unsure, pick the higher row. Never use Haiku for a task that has tests to write.

---

## 1. Decisions so far

| Topic | Decision |
|---|---|
| Engine | Godot 4 (latest stable, pinned in M0), GDScript |
| Platform | PC (Windows first, Linux/Mac exports later) |
| Visuals | Everything 3D. Placeholder primitives (capsules, boxes) until art exists |
| Overworld | 3D map on a tile grid, tilted top-down camera, HoMM-style party movement |
| Combat | Turn-based on a grid, HoMM-style, free-moving camera, same system everywhere |
| Dungeons | Free first-person exploration. An encounter switches to the combat grid (like Pokémon). Dungeon grid is smaller and some abilities are blocked |
| Save/load | In the skeleton (M7) |
| Tests | GUT (Godot Unit Test), headless, run in GitHub Actions CI |
| Repo | GitHub `Fitzy5/draconis` (private). This file lives at the repo root |
| Party | Up to 6 heroes. No front/back rows `[PLACEHOLDER]`: grid position matters instead |
| Cards | Looted (from battles and map pickups) and equipped for combat. For now every card found is equipped |
| Resources | Gold, Food, Wood. Stamina resets each day |
| Party wipe | Reload from a save |

### Open questions (placeholders used meanwhile)

| Question | Placeholder in use |
|---|---|
| Equip limit: how to limit which/how many card types can be equipped? | No limit. Every looted card is in the combat deck. Code keeps a separate `equipped` list so a limit can be added later |
| Hex grid (like HoMM) or square grid? | Square grid (simpler); grid code isolated so hex can replace it |

When an answer arrives, update this table and any task it affects.

---

## 2. Placeholder rules `[PLACEHOLDER]`

> **Replaced for battles, saves and overworld movement (M14-T1).** These are the rules of the first skeleton (M1 to M8).
> The six-hero battle, its d20 rounds and hit chances, tile movement, food per hero, starvation and save format 1 were
> deleted in M14-T1. The rules in force are 4b.4 and 4c; the code map is `docs/architecture.md`.

All numbers live in data files (`data/*.tres` or `data/*.json`), never hard-coded in logic.

### Stats

| Stat | Meaning |
|---|---|
| HP | Hit points. 0 = down |
| ATK | Physical attack |
| DEF | Physical defense |
| MAG | Magic attack |
| RES | Magic defense |
| SPD | Initiative bonus and tie-breaker |
| MOV | Grid tiles moved per turn |
| RNG | Attack range in tiles (1 = melee) |

### Damage

- Damage types: `physical`, `fire`, `ice`, `lightning`. Each unit has a resistance multiplier per type
  (0.5 resist, 1.0 normal, 1.5 weak).
- Physical: `raw = attacker.ATK * power / 100 - target.DEF / 2`
- Elemental: `raw = attacker.MAG * power / 100 - target.RES / 2`
- `damage = max(1, round(raw * resist_mult * variance * crit))`
  - `variance` = random 0.9 to 1.1
  - `crit` = 1.5 on a 5% roll, else 1.0
- Hit chance: 90% for melee, 80% for ranged. Miss = 0 damage.
- Ranged attack against an adjacent enemy: half damage.

### Initiative and turns

- Start of each **round**: every living unit rolls `d20 + SPD`. Highest acts first.
- Ties: higher SPD wins, then heroes before enemies, then lower unit id.
- On its turn a unit may **move** (up to MOV tiles) and take **one action** (attack, ability, or wait/defend).
  Defend = +50% DEF and RES until its next turn.
- Cards are played by the **player** at any point during a hero's turn (they belong to the party, not a unit).
- Combat ends when one side has no living units. Fleeing: `[PLACEHOLDER]` allowed on the overworld only, costs 2 stamina.
- Added in M2-T2 `[PLACEHOLDER]`: a turn is at most one move, then exactly one of attack, defend or wait, which ends
  the turn (no moving after acting). Heroes start in the left columns of the battle grid and enemies in the right
  columns, each column filled from the middle row outward. A hero already down at the start of a battle stays off the
  grid and never acts. Buffs and Defend end with the battle.

### Cards

- Cards are **looted**: battle victories drop 1 to 2 random cards, and some map objects give a card.
  The party keeps a **collection**; the **equipped** cards form the combat deck. For now equipping is automatic
  and unlimited (every card found is equipped). New game starts with 10 cards.
- Combat use `[PLACEHOLDER]`: each battle, the equipped cards are shuffled into a draw pile. Each round: draw 5, gain 3 energy. Unplayed cards are discarded at round end.
  Empty draw pile = shuffle discard into draw pile.
- Card effects (starter set): `+X ATK to an ally for N rounds`, `-X DEF to an enemy for N rounds`,
  `heal ally X`, `deal X fire damage to enemy`, `+1 MOV to all allies this round`, `draw 2 cards`.
- Starter cards `[PLACEHOLDER]` (added in M3-T1; one file each in `data/cards/`, and `tests/unit/test_deck.gd` checks they match).
  Battle Cry and Rally are overworld-only (M6-T3: no room to rally or shout in a cramped crypt); the rest work in both arenas. A draw card is never free, so it cannot be replayed forever in one round.

  | Card | Cost | Effect |
  |---|---|---|
  | Battle Cry (`battle_cry`) | 1 | +3 ATK to an ally for 2 rounds. Overworld only |
  | Sunder (`sunder`) | 1 | -3 DEF to an enemy for 2 rounds |
  | Mend (`mend`) | 1 | Heal an ally 10 HP |
  | Fire Bolt (`fire_bolt`) | 2 | Deal 8 fire damage to an enemy |
  | Rally (`rally`) | 2 | +1 MOV to all allies this round. Overworld only |
  | Quick Draw (`quick_draw`) | 1 | Draw 2 cards |
- New game `[PLACEHOLDER]` (M8-T1; `starter_party` and `starter_cards` in `data/rules/default_rules.tres`): party
  Knight, Archer, Cleric, Mage, Rogue, Shaman (unit ids 1 to 6 in that order); 10 cards, all equipped: 2 Fire Bolt,
  2 Mend, 2 Sunder, 2 Battle Cry, 1 Quick Draw, 1 Rally.
- Every card and ability has `allowed_arenas`: `overworld`, `dungeon`, or both. Blocked cards show greyed out
  and cannot be played.
- Added in M3-T2 `[PLACEHOLDER]` (code: `src/core/card_effects.gd`, tests: `tests/unit/test_card_effects.gd`):
  - **Round rule** (settles the M1-T6 note that a buff cast on a hero's own turn carried into its next turn): card and
    ability buffs/debuffs last **N rounds counting the round they are played in**, whoever's turn it is, and end when
    the last of those rounds ends. "+1 MOV to all allies this round" ends when this round ends, also for the hero who
    played it (so play Rally before moving); "for 2 rounds" = this round and the next. Defend still ends at the unit's
    next turn.
  - Cards are played by the heroes' side during any hero's turn. "Ally"/"enemy" = one living unit the player picks;
    "all allies"/"all enemies" = every living unit of that side. A down hero cannot be healed or buffed.
  - Card damage always lands: `X * the target's resistance`, rounded, at least 1. No hit roll, crit, variance, DEF,
    RES or Defend.
  - Playing the same buff again refreshes it (new values, longer end) instead of stacking.
  - **Unit abilities**: an ability is a unit's action for its turn (like an attack, it ends the turn). It uses the
    same effects and `allowed_arenas` as cards, costs nothing, reaches any unit on the grid, and cannot draw cards.
    Enemies can have abilities too.
  - Hero abilities, added in M6-T3 `[PLACEHOLDER]` (`data/abilities/`, listed in `data/heroes/*.tres`; enemies have none yet
    because `EnemyAI` does not use abilities). In combat the active hero's abilities show bottom left; one that cannot be used
    now is greyed out with the reason in its tooltip.

    | Hero | Ability | Effect | Arenas |
    |---|---|---|---|
    | Knight | Shield Wall (`shield_wall`) | +3 DEF to all allies for 2 rounds | both |
    | Archer | Volley (`volley`) | 5 physical damage to all enemies | overworld only |
    | Cleric | Prayer (`prayer`) | Heal an ally 8 HP | both |
    | Shaman | Call Lightning (`call_lightning`) | 10 lightning damage to an enemy | overworld only |

### Overworld

- Party has `stamina` (movement points). Default 20 per day. Moving 1 tile costs terrain cost
  (grass 1, forest 2, swamp 3, water/mountain impassable).
- **End day** button: stamina refills, each hero eats 1 Food. No food = each hero loses 10% max HP.
  Added in M5-T1 `[PLACEHOLDER]`: stamina is set to the daily amount (unused stamina is lost); heroes eat in party
  order while food lasts; down heroes neither eat nor starve; starvation (rounded, at least 1 HP) can down a hero.
- Paths take the cheapest total stamina, 4 directions. Paths go around map objects, so walking into an object
  always stops on it; walking onto a resource pile collects it.
- Map objects: resource piles (pick up once), enemy groups (walk into = combat), dungeon entrances,
  one town (rest and buy cards, later).

### Saves

- Added in M7-T2 `[PLACEHOLDER]`: 3 save slots (`save_slot_count` in `default_rules.tres`). Saving is allowed on the
  overworld and in dungeons, never during a battle. Loading is allowed anywhere, also in a battle (the battle is dropped).

### Placeholder content

- Heroes (party of 6): Knight (melee tank), Archer (ranged), Mage (fire/ice), Cleric (heals), Rogue (fast melee), Shaman (lightning, debuffs).
- Enemies: Goblin, Skeleton, Wolf, Cultist.

Starting stats `[PLACEHOLDER]` (added in M1-T3; the data files in `data/heroes/` and `data/enemies/` hold these
numbers and `tests/unit/test_units.gd` checks they match). Attack = basic attack damage type and power.
Resist/weak = damage multiplier per type (types not listed are 1.0).

| Unit | HP | ATK | DEF | MAG | RES | SPD | MOV | RNG | Attack | Resist / weak | AI | Gold | XP |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Knight | 40 | 12 | 10 | 2 | 4 | 3 | 3 | 1 | physical 100 | lightning 1.5 | | | |
| Archer | 28 | 11 | 5 | 3 | 5 | 6 | 3 | 4 | physical 100 | ice 1.5 | | | |
| Mage | 22 | 3 | 3 | 14 | 9 | 4 | 3 | 3 | fire 100 | fire 0.5, ice 0.5, physical 1.5 | | | |
| Cleric | 30 | 6 | 7 | 10 | 11 | 3 | 3 | 1 | physical 100 | lightning 0.5 | | | |
| Rogue | 26 | 10 | 5 | 2 | 4 | 9 | 5 | 1 | physical 100 | fire 1.5 | | | |
| Shaman | 26 | 4 | 5 | 12 | 10 | 5 | 3 | 3 | lightning 100 | lightning 0.5, fire 1.5 | | | |
| Goblin | 18 | 8 | 4 | 0 | 2 | 5 | 4 | 1 | physical 100 | fire 1.5 | melee | 5 | 10 |
| Skeleton | 24 | 9 | 7 | 0 | 3 | 2 | 3 | 1 | physical 100 | fire 1.5, ice 0.5 | melee | 6 | 12 |
| Wolf | 20 | 9 | 3 | 0 | 2 | 8 | 5 | 1 | physical 100 | ice 0.5, fire 1.5 | melee | 4 | 8 |
| Cultist | 18 | 3 | 3 | 10 | 8 | 4 | 3 | 4 | fire 100 | fire 0.5, lightning 1.5 | ranged | 8 | 15 |
- Map: one hand-made 40x40 tile overworld, one dungeon with 3 rooms.

---

## 3. Architecture (target layout)

```
project.godot
addons/gut/                     # test framework
data/                           # stats, cards, enemies, maps (resources or JSON)
src/core/                       # pure logic, no Nodes, fully tested
  rng.gd                        # seeded dice
  stats.gd, unit_state.gd       # unit data at runtime
  damage.gd                     # damage formula
  initiative.gd                 # round order
  grid.gd, pathfinding.gd       # combat grid + A*
  combat_state.gd               # whole battle state machine
  status_effects.gd             # buffs/debuffs with duration
  deck.gd, card_effects.gd      # cards (effect_data.gd, card_data.gd, ability_data.gd: definitions)
  enemy_ai.gd                   # simple AI
  overworld_state.gd            # map, party position, stamina, day, resources
  game_state.gd                 # everything the save file needs
  save_system.gd                # serialize/deserialize + version
src/autoload/                   # singletons: GameManager, SceneRouter
src/scenes/                     # views: combat, overworld, dungeon, ui
tests/unit/                     # GUT tests for src/core
tests/scene/                    # GUT tests that load scenes and simulate input
.github/workflows/tests.yml     # headless tests on every push
CLAUDE.md                       # points at this roadmap + the rules above
```

Flow: `MainMenu → Overworld ⇄ Combat(arena=overworld)`, `Overworld → Dungeon ⇄ Combat(arena=dungeon) → Overworld`.
`GameManager` holds one `GameState`. Scenes read from it and write to it; `SceneRouter` swaps scenes.

---

## 4. Milestones and tasks

Legend: **Model** = recommended model / effort. **Deps** = tasks that must be done first.

### M0: Project foundation

- **M0-T1: Create Godot project and folder layout**
  - Goal: Empty Godot 4 project that opens and runs a blank main scene; folder layout from section 3.
  - Files: `project.godot`, `src/scenes/main_menu.tscn`, `.gitignore`, `README.md`
  - Acceptance: `godot --headless --path . --quit` exits with code 0; running the project shows the main menu
    placeholder with a "New Game" button (does nothing yet). Godot version written in README.
  - Model: Sonnet / medium. Deps: none.
- **M0-T2: Add GUT and a first passing test**
  - Goal: Headless test runner works.
  - Files: `addons/gut/`, `.gutconfig.json`, `tests/unit/test_sanity.gd`
  - Acceptance: the headless test command in section 0 runs, reports 1 passing test, exits 0. Changing the
    test to fail makes the command exit non-zero (prove it in the PR, then revert).
  - Model: Sonnet / medium. Deps: M0-T1.
- **M0-T3: CI on GitHub Actions**
  - Goal: Tests run on every push and PR.
  - Files: `.github/workflows/tests.yml`
  - Acceptance: a PR shows a green check from this workflow; a deliberately failing commit on a test branch shows red.
  - Model: Sonnet / medium. Deps: M0-T2.
- **M0-T4: CLAUDE.md**
  - Goal: Any future session follows the rules automatically.
  - Files: `CLAUDE.md`
  - Acceptance: it tells the reader to open ROADMAP.md first, repeats the shortcut rules and the test command.
  - Model: Haiku / low. Deps: M0-T1.

### M1: Core rules (pure logic, tested)

- **M1-T1: Architecture skeleton for `src/core`**
  - Goal: Define class names, public methods and data flow for all core classes (stubs are allowed **only in this task**,
    each marked `# STUB M1-T1`), plus data file format for units, cards and enemies.
  - Files: `src/core/*.gd` (signatures), `docs/architecture.md`, `data/README.md`
  - Acceptance: project loads with no script errors (`godot --headless --path . --quit` exits 0);
    `docs/architecture.md` describes each class, who owns what state, and how scenes talk to core.
    Later tasks must remove every `# STUB M1-T1` they touch.
  - Model: **Opus / high**. Deps: M0-T2.
- **M1-T2: Seeded RNG**
  - Files: `src/core/rng.gd`, `tests/unit/test_rng.gd`
  - Acceptance: same seed gives the same sequence of 1000 rolls; `d20()` is always 1..20 and hits every value
    over 10,000 rolls; `chance(0.9)` over 10,000 rolls is within 88%–92%.
  - Model: Sonnet / medium. Deps: M1-T1.
- **M1-T3: Stats, unit state and data loading**
  - Files: `src/core/stats.gd`, `src/core/unit_state.gd`, `data/heroes/*.tres`, `data/enemies/*.tres`, `tests/unit/test_units.gd`
  - Acceptance: the 6 heroes and 4 enemies load from data with the stats in section 2; taking damage
    lowers HP and never below 0; HP 0 sets `is_down`; stat modifiers (from buffs) add on top of base stats and
    are removed cleanly.
  - Model: **Opus / high**. Deps: M1-T2.
- **M1-T4: Damage formula**
  - Files: `src/core/damage.gd`, `tests/unit/test_damage.gd`
  - Acceptance: tests with a fixed seed check exact numbers for: physical hit, fire vs weak (1.5x), ice vs resist (0.5x),
    crit, miss, minimum damage 1, ranged-adjacent half damage. At least 8 distinct cases with hand-calculated
    expected values written in comments.
  - Model: **Opus / high**. Deps: M1-T3.
- **M1-T5: Initiative and round order**
  - Files: `src/core/initiative.gd`, `tests/unit/test_initiative.gd`
  - Acceptance: with fixed rolls, order is correct; each tie-break rule has its own test; downed units are skipped;
    a unit that goes down mid-round loses its remaining turn; a new round re-rolls.
  - Model: **Opus / high**. Deps: M1-T3.
- **M1-T6: Status effects (buffs/debuffs)**
  - Files: `src/core/status_effects.gd`, `tests/unit/test_status_effects.gd`
  - Acceptance: a +5 ATK for 2 rounds buff applies, lasts exactly 2 of the owner's turns, then is gone;
    stacking two buffs of the same kind refreshes duration instead of doubling (placeholder rule);
    Defend expires at the unit's next turn.
  - Model: **Opus / high**. Deps: M1-T3.

### M2: Combat logic (no graphics yet)

- **M2-T1: Grid and pathfinding**
  - Files: `src/core/grid.gd`, `src/core/pathfinding.gd`, `tests/unit/test_grid.gd`
  - Acceptance: grid of any size (10x8 overworld, 6x5 dungeon) with blocked tiles; A* finds shortest path;
    reachable tiles respect MOV and occupied tiles; units cannot end on an occupied tile; range check works for range 1 and 4.
  - Model: **Opus / high**. Deps: M1-T1.
- **M2-T2: Combat state machine**
  - Files: `src/core/battle_state.gd`, `src/core/commander_state.gd`, `src/core/army.gd`, `src/core/game_state.gd` (`army`, `commander`, `begin_battle`, `apply_battle_result`), `src/core/save_system.gd`, `tests/unit/test_battle_state.gd`
  - Acceptance: states `setup → round_start → unit_turn → round_end → … → victory/defeat`;
    actions `move`, `attack`, `defend`, `wait` validated (illegal move/attack returns an error and changes nothing);
    each unit acts once per round; emits signals/events for every change (for the view to animate).
  - Model: **Opus / high**. Deps: M1-T4, M1-T5, M1-T6, M2-T1.
- **M2-T3: Simple enemy AI**
  - Files: `src/core/enemy_ai.gd`, `tests/unit/test_enemy_ai.gd`
  - Acceptance: melee enemy moves toward the nearest hero and attacks if adjacent; ranged enemy attacks from range
    and steps away if adjacent; AI never issues an illegal action (check over 200 random seeded battles).
  - Model: **Opus / high**. Deps: M2-T2.
- **M2-T4: Full simulated battle test**
  - Files: `tests/unit/test_battle_sim.gd`
  - Acceptance: 6 heroes (also driven by AI for the test) vs 6 enemies, 100 seeds; every battle ends in
    victory or defeat within 50 rounds; no unit acts while down; HP never negative; total log is reproducible per seed.
  - Model: **Opus / high**. Deps: M2-T3.

### M3: Cards

- **M3-T1: Card collection, equipped loadout, combat deck, energy**
  - Files: `src/core/card_collection.gd`, `src/core/deck.gd`, `data/cards/*.tres`, `tests/unit/test_deck.gd`
  - Acceptance: adding a looted card puts it in the collection and (for now) in `equipped`; the combat deck is built
    only from `equipped` (test: un-equip a card manually and it never appears in battle); draw 5 per round, 3 energy per round; reshuffle when draw pile empty; card count is conserved
    (draw + hand + discard = deck size, checked after every step in a 30-round test); cannot play a card without enough energy.
  - Model: **Opus / high**. Deps: M1-T1.
- **M3-T2: Card effects and arena restrictions**
  - Files: `src/core/card_effects.gd`, `data/cards/*.tres`, `tests/unit/test_card_effects.gd`
  - Acceptance: each of the 6 starter effects has a test showing the exact change to the target;
    a card with `allowed_arenas = [overworld]` is rejected in a dungeon battle; same for unit abilities.
  - Model: **Opus / high**. Deps: M3-T1, M2-T2.
- **M3-T3: Cards inside the combat loop**
  - Files: `src/core/combat_state.gd`, `tests/unit/test_combat_cards.gd`
  - Acceptance: player can play cards during any hero's turn; energy refills and hand redraws at round start;
    battle sim from M2-T4 runs with a simple "play the first affordable card" policy on 100 seeds without errors.
  - Model: **Opus / high**. Deps: M3-T2.

### M4: Combat scene (3D, playable)

- **M4-T1: Battle arena scene and grid rendering**
  - Files: `src/scenes/combat/combat.tscn`, `combat_view.gd`, `grid_view.gd`
  - Acceptance: scene builds a 3D tile grid from `CombatState`; units appear as coloured capsules (blue heroes, red enemies)
    with name labels; scene test loads it headless with a given state and checks one node per unit and per tile.
  - Model: Sonnet / medium. Deps: M3-T3.
- **M4-T2: Free combat camera**
  - Files: `src/scenes/combat/combat_camera.gd`
  - Acceptance: in the running game, WASD pans, right-drag rotates, mouse wheel zooms with min/max limits,
    camera cannot go below the floor; a key resets the view.
  - Model: Sonnet / medium. Deps: M4-T1.
- **M4-T3: Selecting, moving and attacking with the mouse**
  - Files: `src/scenes/combat/combat_input.gd`, `tests/scene/test_combat_input.gd`
  - Acceptance: active hero's reachable tiles are highlighted; click a tile = move along the path (animated);
    attackable enemies highlighted; click = attack with a floating damage number; illegal clicks do nothing.
    Scene test simulates a click on a reachable tile and checks the unit's grid position changed in `CombatState`.
  - Model: Sonnet / **high** (input bugs are easy to fake). Deps: M4-T1.
- **M4-T4: Combat HUD: turn order, HP bars, card hand**
  - Files: `src/scenes/ui/turn_order_bar.tscn`, `card_hand.tscn`, `unit_panel.tscn`
  - Acceptance: turn order bar matches `initiative` order and updates when a unit goes down; hand shows 5 cards
    with cost; cards the player can't afford or that are blocked by the arena are greyed out; dragging/clicking a card
    onto a valid target applies it. Scene test plays one card and checks energy and the target stat changed.
  - Model: Sonnet / medium. Deps: M4-T3.
- **M4-T5: Enemy turns, victory and defeat screens**
  - Files: `src/scenes/combat/combat_view.gd`, `src/scenes/ui/combat_result.tscn`
  - Acceptance: enemies act on their turns with visible movement; when all enemies are down a victory panel shows
    with XP/gold placeholder; party wipe shows defeat. A test scene `combat_sandbox.tscn` lets you start a battle
    directly from the editor (F6).
  - Model: Sonnet / medium. Deps: M4-T4.

### M5: Overworld

- **M5-T1: Overworld state (logic)**
  - Files: `src/core/overworld_state.gd`, `tests/unit/test_overworld.gd`
  - Acceptance: tile map with terrain costs; party moves along a path and spends stamina; cannot move with
    insufficient stamina (path is cut at the last affordable tile); End Day refills stamina and eats food;
    starvation damage applies; picking up a resource pile adds to resources and removes the pile.
  - Model: **Opus / high**. Deps: M1-T1.
- **M5-T2: 3D overworld map and tilted camera**
  - Files: `src/scenes/overworld/overworld.tscn`, `overworld_view.gd`, `overworld_camera.gd`, `data/maps/overworld_01.*`
  - Acceptance: 40x40 placeholder map renders (coloured tiles by terrain, simple boxes for objects);
    tilted top-down camera pans with WASD/edge scroll and zooms; camera follows the party when it moves.
  - Model: Sonnet / medium. Deps: M5-T1.
- **M5-T3: Party movement and HUD**
  - Files: `src/scenes/overworld/overworld_input.gd`, `src/scenes/ui/overworld_hud.tscn`
  - Acceptance: click a tile = path preview showing cost (green reachable today, red not); second click moves;
    HUD shows stamina, day number, Gold/Food/Wood; End Day button works. Scene test clicks a tile and checks
    party position and stamina in `OverworldState`.
  - Model: Sonnet / medium. Deps: M5-T2.
- **M5-T4: Encounters: overworld to combat and back**
  - Files: `src/autoload/scene_router.gd`, `src/autoload/game_manager.gd`, `src/core/game_state.gd`
  - Acceptance: walking into an enemy group opens combat (arena = overworld, 10x8 grid) with those enemies and the
    current party HP; after victory you return to the same overworld spot, the enemy group is gone, hero HP carries over,
    loot added (gold and 1 to 2 random cards into the collection); defeat goes to the game over screen (reload from save). Test: run the handoff with a forced victory and check `GameState`.
  - Model: **Opus / high** (state handoff is where bugs hide). Deps: M4-T5, M5-T3.

### M6: Dungeons

- **M6-T1: Dungeon state and first-person controller**
  - Files: `src/core/dungeon_state.gd`, `src/scenes/dungeon/dungeon.tscn`, `fp_controller.gd`, `data/dungeons/dungeon_01.*`
  - Acceptance: entering a dungeon entrance on the overworld loads a 3-room placeholder dungeon; WASD + mouse look,
    collision with walls; exit tile returns to the overworld at the entrance.
  - Model: Sonnet / medium. Deps: M5-T4.
- **M6-T2: Dungeon encounters with transition**
  - Files: `src/scenes/dungeon/encounter_trigger.gd`, `src/scenes/ui/transition.tscn`
  - Acceptance: touching an enemy (or entering its zone) plays a short transition effect and opens combat with
    arena = dungeon and a 6x5 grid; after victory you return to the exact dungeon position and that enemy is gone.
  - Model: Sonnet / **high**. Deps: M6-T1.
- **M6-T3: Arena restrictions in play**
  - Files: `data/cards/*.tres`, `data/abilities/*.tres`, `tests/scene/test_dungeon_restrictions.gd`
  - Acceptance: at least 2 cards and 1 ability are overworld-only; in a dungeon battle they are greyed out and
    cannot be played (test tries and confirms state unchanged).
  - Model: Sonnet / medium. Deps: M6-T2, M4-T4.

### M7: Save and load

- **M7-T1: Save format and serializer**
  - Files: `src/core/save_system.gd`, `src/core/game_state.gd`, `tests/unit/test_save.gd`
  - Acceptance: `GameState` (party, HP, card collection and equipped list, resources, stamina, day, overworld objects removed/remaining,
    current location incl. dungeon position, RNG seed/state) saves to `user://saves/slot_N.json` with a `version` field;
    round-trip test: save → load → every field equal; loading a file with a missing field uses defaults; corrupt
    file returns an error instead of crashing.
  - Model: **Opus / high**. Deps: M6-T2.
- **M7-T2: Save/load UI**
  - Files: `src/scenes/ui/save_load_menu.tscn`, `src/scenes/ui/pause_menu.tscn`
  - Acceptance: Esc opens pause menu with Save / Load / Quit; 3 slots showing day and timestamp; save on the overworld,
    move, load → party is back where it was with the same resources. Saving during combat is disabled (placeholder rule).
  - Model: Sonnet / medium. Deps: M7-T1.

### M8: Game loop shell

- **M8-T1: Main menu, new game, game over**
  - Files: `src/scenes/main_menu.tscn`, `src/scenes/ui/game_over.tscn`
  - Acceptance: New Game starts the overworld with the 6-hero starter party and 10 starter cards; Continue loads the newest save
    (hidden if none); Game Over (party wipe) offers Load Last Save and Main Menu. A simple Cards screen lists the collection.
  - Model: Sonnet / medium. Deps: M7-T2.
- **M8-T2: End-to-end smoke test**
  - Files: `tests/scene/test_smoke.gd`
  - Acceptance: one automated test runs: new game → move party → overworld battle (auto-played) → enter dungeon →
    dungeon battle → exit → save → load → state matches. Runs headless in CI.
  - Model: **Opus / high**. Deps: M8-T1.

---

## 4b. Phase 2: Commander, armies and cards (M9 to M14)

> Agreed with camilo on 2026-12-18. Where this section and sections 1 to 4 differ, **this section wins** for M9 onward;
> each task that replaces an older rule updates sections 1 and 2 as it lands. Items marked **[PROPOSAL]** are
> defaults until camilo answers the open questions at the end of this section. All numbers are `[PLACEHOLDER]`.

### 4b.1 What changes, in one paragraph

Today the player controls a party of 6 heroes (Knight, Archer, Mage, Cleric, Rogue, Shaman) and the cards belong to
the party. In the next phase the player is **one commander hero, riding a horse**, who leads an **army of unit
stacks** (a stack = one unit type plus a count, e.g. "24 Swordsmen"). The commander stands on the battle grid and
casts the **cards**, which are their kit of spells, tactics and leadership. Cards are half the battle; positioning the
stacks is the other half. Turn order becomes a live **initiative timeline** that cards can bend. The battle grid gets
bigger, big creatures take several tiles, and an **auto-combat** option settles fights from army power. The overworld
moves from tiles to **free movement in any direction**, with real 3D placeholder models. Each **level up** lets the
player pick a new card for the deck.

The 6 current heroes stay as **champions**: special, strong single units (never stacked) that can be deployed like a
stack. Each champion carries a few cards of its own that only it can use. Their weaker cousins become recruitable
stack units (Knight → Swordsmen, Archer → Bowmen, and so on). The commander is on the battlefield too, can be
killed, and has far more HP than any other unit.

---

### 4b.2 Decisions this phase adds or changes

| Topic | Old decision | New decision [PROPOSAL where marked] |
|---|---|---|
| Player | Party of up to 6 heroes | One commander hero on the grid (killable, much more HP than any unit), plus an army of up to **7 stacks** [PROPOSAL] |
| Heroes | The 6 party heroes | The 6 heroes become **champions**: strong single units, deployable like a stack, each with its own equipped cards that the commander cannot use (4b.4.13) |
| Units | One unit per hero/enemy | Stacks: a unit type and a count. The top creature can be wounded |
| Cards | Party deck, 5 cards and 3 energy per round | Commander's deck, played only on the **commander's own turns** on the timeline. A new hand every commander turn, one card played per turn, hand of 5 (see 4b.4.4). Energy from the commander's Knowledge |
| Turn order | d20 + SPD each round | Initiative timeline: fast units act more often; cards can move units on it |
| Grid | Overworld 10x8, dungeon 6x5, 1 tile per unit | About 2.5x the area: overworld **16x13**, dungeon **10x8**; units take 1x1, 2x2 or 3x3 tiles |
| Battle start | Everyone fights | Deployment: choose which stacks and champions fight (up to 5 on the overworld, 3 in dungeons; a champion takes one slot) and place them [PROPOSAL]. The commander always fights |
| Auto combat | none | Button before and during a battle; result from army power |
| Overworld | Tile grid, 4 directions | Free movement any direction; stamina spent by distance x terrain |
| Progression | XP shown, unused | Commander XP and levels; each level = pick 1 of 3 cards |
| Recruiting | none | Recruit stacks at the base with gold; weekly growth [PROPOSAL] (needed, or armies never grow) |
| Saves | Format v1 | Format v2. Old v1 saves stop loading [PROPOSAL] (prototype stage) |

---

### 4b.3 Rule added for this phase

**Superseded rules.** (v2 was built beside v1, scene tasks switched over, and M14-T1 deleted the v1 code with its
tests: see docs/architecture.md section 6. The rest of this paragraph applies to any rule that has to change in place.)
Several tasks replace an M1 to M8 rule on purpose (stacks replace single units, the timeline
replaces round rolls, and so on). Such a task rewrites the old rule's tests to the new rule in the same PR, lists every
changed or removed test in the PR description with the reason, and updates section 2. This is not
"weakening a test": the rule itself changed. Tests of rules that did not change stay untouched.

**Saved state.** Every task that adds state to `GameState` also saves and loads it and extends the save round-trip
test in the same PR, so the game never has unsaved state between tasks.

---

### 4b.4 Placeholder rules and formulas [PROPOSAL]

#### 4b.4.1 Unit types and stacks

New stat block per unit type (`data/units/*.tres`, replacing `data/heroes` and `data/enemies` for creatures):

| Field | Meaning |
|---|---|
| HP | Hit points of **one** creature |
| ATK / DEF | Attack and defense skill (compared against each other) |
| DMG_MIN / DMG_MAX | Damage of one creature's attack |
| INI | Initiative: how often it acts on the timeline |
| MOV | Tiles per move (one action, 4b.4.3) |
| RNG | 1 = melee. Above 1 = ranged, full damage up to RNG tiles |
| SHOTS | Ranged attacks per battle |
| SIZE | 1 (1x1), 2 (2x2) or 3 (3x3) tiles |
| Traits | `flying`, `multi_strike` (hits every adjacent enemy), `no_retaliation`, `split` (Wolf, 4b.5), ... |
| Tier, gold cost, weekly growth | For recruiting and level-up offers |
| Resistances, abilities | As now |

A stack has `count` and `top_hp` (HP of the top creature). Total HP = `(count - 1) * HP + top_hp`.
Damage comes off the total: `count = ceil(total / HP)`, `top_hp = total - (count - 1) * HP`. Count 0 = stack dead.
Healing restores `top_hp` first, then brings back creatures lost **in this battle** only (never above the count it started with).

#### 4b.4.2 Stack damage (replaces the M1-T4 formula for stacks)

The old formula subtracts DEF from ATK, which breaks when a stack is 1 or 50 creatures. Stacks use a ratio instead:

```
roll   = random in [DMG_MIN, DMG_MAX]              (one roll per attack, through Rng)
base   = count * roll
mod    = clamp(1 + 0.05 * (ATK - target DEF), 0.3, 3.0)
damage = max(1, round(base * mod * resist * ranged_mult * pct_mods * crit))
```
- `ranged_mult`: 1.0 within RNG tiles, 0.5 beyond it (a ranged stack can shoot anywhere), 0.5 if an enemy is adjacent to the shooter.
- `pct_mods`: product of active "+/- % damage" effects (cards like Battle Hymn).
- `crit`: 1.5 on a 5% roll (kept). **No miss rolls** for stacks [PROPOSAL]: the damage range already gives variety.
- **Retaliation**: a stack hit by a melee attack strikes back once (after taking the damage, with the creatures it
  has left), and then not again until its own next turn. `no_retaliation` attackers are never struck back.
- Ranged: each shot spends 1 of SHOTS; with 0 shots left the stack can only fight in melee. Shots refill after battle.

Ranged attacks already exist in the rules (Archer range 4, Cultist range 4), but on a 10x8 grid with no projectile
they look like melee. This phase adds long range, shots, a projectile and a range cursor.

#### 4b.4.3 Initiative timeline (replaces d20 + SPD rounds)

```
interval      = 1000 / INI                     (INI 8 -> 125, INI 12 -> 83)
first turn at = random in [0, interval]        (the opening roll is kept as a random start offset)
after a turn  : next_at += interval
wait          : next_at += interval / 2        (act again later, not skip)
```

**Actions of a turn** (camilo, 2026-12-24; counts and details [PLACEHOLDER], `actions_per_turn` in the rules file):

- A creature stack has **1 action**; hero units (champions and the commander) have **2**, on either side.
- Moving, shooting, an ability and a card cost 1 action each. **A melee attack on an enemy in reach is free.** So melee
  units can walk and strike, or strike and walk; a stack of shooters moves or shoots.
- Any order. Move, attack, ability and card at most once a turn each, so nobody walks or strikes twice.
- Defend costs an action and ends the turn. Wait needs an action left and puts the rest of the turn off: what was already
  done still counts. A player can also end the turn early. It ends by itself when nothing is left to do.
- **Melee reaches the 8 tiles around a unit**, corners too, also for bigger units, retaliation, sweeps and "an enemy is
  adjacent to the shooter". Walking still goes in 4 directions, and shooting range is counted as before.

- The unit with the lowest `next_at` acts. Ties: higher INI, then the player's side, then lower id.
- Changing INI mid-battle rescales the time still to wait: `remaining = remaining * old_INI / new_INI`.
  So a Haste card visibly moves a unit forward on the bar at once.
- "Act now" cards set `next_at = now`. "Delay" cards add one full interval, and a unit
  cannot be delayed again until it has taken a turn [PLACEHOLDER].
- Effect durations count **the affected unit's own turns** (simpler than rounds now that rounds are gone).
- The bar at the top shows the next 12 turns (a fast unit can appear twice). Hovering a card shows the order it
  would produce, with arrows for units that move.

#### 4b.4.4 Cards in battle: one spell per commander turn

Changed by camilo on 2026-12-24. Before, the hand (5 cards) and energy came back once per cycle, and any number of cards
could be played in a turn.

- The commander is just another unit on the timeline (camilo, 2026-12-18): commander cards are played **only on the
  commander's own turn**, which comes from its INI like any unit's.
- **Every commander turn starts with a new hand, and one card of it may be played** (camilo, 2026-12-24). What is left is
  discarded when the turn ends. The card costs one of the commander's 2 actions (4b.4.3), so it may also move, and a melee
  attack is free. So more commander turns (Haste) mean more spells.
- **Hand size: 5** at every level (camilo, 2026-12-24, 4f).
- Waiting only puts the turn off: the commander keeps its hand, and a card already played still counts [PLACEHOLDER].
- A draw card makes the commander's **next** hand bigger by its number [PLACEHOLDER]: with one card a turn, cards drawn
  into the current hand could not be played.
- **Energy builds up** (camilo, 2026-12-24): a battle starts with `floor(Knowledge / 2)`, each commander turn adds 2, up to
  `5 + floor(Knowledge / 2)`, and what is not spent stays [PLACEHOLDER]. So the first turn has 3 and the most is 6 at
  Knowledge 2. Cards cost 1 to 5 by how strong they are, so a strong one has to be saved up for. Waiting adds nothing.
- Champions play their own slotted cards on their own turns (4b.4.13).
- A **cycle** now only counts for champion cards: it ends when every living player stack and champion on the grid has
  taken at least one turn since the last cycle ended, or after 250 time units [PROPOSAL].

#### 4b.4.5 The commander on the grid

- One unit, SIZE 2 (mounted) [PROPOSAL], its own turn on the timeline like any unit: 2 actions (4b.4.3) to move, play one card (4b.4.4) or defend, and a weak free melee attack.
- Stats: HP 250 (+20 per level; more than any single creature, a Dragon has 220), ATK 4, DEF 4, DMG 4 to 8, INI 9, MOV 5, plus **Spell Power (SP)** and **Knowledge (KN)**,
  both starting at 2.
- The commander can be attacked and killed (camilo, 2026-12-18). If the commander goes down, no more commander cards this battle, but the stacks and champions fight on (confirmed by camilo). After a victory the commander is back at 1 HP.
- Defeat = every player stack, champion and the commander are down [PROPOSAL].
- Card range: cards reach anywhere on the grid [PROPOSAL]; see open questions for a "command radius" alternative.

#### 4b.4.6 Card effects (new types)

| Effect | Example | Formula |
|---|---|---|
| modify_stat (changed by camilo, 2026-12-24) | +40% ATK to a stack, 3 turns | `is_percent`: (base stat + gear) x (1 + X / 100). A raise and a lowering multiply each other; a second raise of the same stat replaces the first. Flat (+X) only for switched-off cards |
| damage_pct (new) | All allies +20% damage, 2 turns | `pct_mods` in 4b.4.2 |
| modify_initiative (new) | +4 INI to a stack, 3 turns | rescales wait (4b.4.3) |
| act_now / delay (new) | Ally acts next / enemy pushed back | 4b.4.3 |
| damage (changed) | Fire Bolt | `(base + per_sp * SP) * resist`, taken off the stack's total HP (kills creatures) |
| area target (new) | Firestorm in a 3x3 square | every stack touching the square |
| heal (changed) | Mend | `base + per_sp * SP`, revives this battle's losses (4b.4.1) |
| draw (changed) | Quick Draw | the commander's next hand has X more cards |

#### 4b.4.7 Unit abilities (lesser versions of hero spells)

- An ability costs one action (4b.4.3), with **uses per battle** (usually 1 or 2).
- Strength scales with the stack: `amount = per_creature * count`, capped at the matching card's value with SP 5.
  Example: 10 Battle Mages cast Ember for `2 * 10 = 20` fire damage.
- Shield Wall is a percentage too: the Knight's gives all allies +40% DEF, the Swordsmen's 4% per creature up to 40%
  [PLACEHOLDER].
- Enemy AI uses abilities too.

#### 4b.4.8 Power rating (for auto combat, overworld threat labels and XP)

```
offense         = avg(DMG) * (1 + 0.05 * ATK) * (INI / 10) * ranged_f * trait_f
defense         = HP * (1 + 0.05 * DEF)
creature_power  = round(10 * sqrt(offense * defense) * (1 + 0.1 * number_of_abilities) * power_factor)
stack_power     = creature_power * total_HP / HP          (wounded stacks count less)
hero_bonus      = 0.02 * (SP + KN) + 0.12 * learned abilities + 0.5 * (average card tier - 1)
combine(p...)   = (p1^1.15 + p2^1.15 + ...)^(1 / 1.15)    (one big stack beats the same power in many small ones)
army_power      = combine(stack_power, champion_power) * (1 + hero_bonus) + commander unit power
group_power     = combine(stack_power)                    (an enemy group)
```
`ranged_f` = 1.4 if ranged, `trait_f` = 1.2 flying, 1.3 multi_strike, 1.2 split. `power_factor` is per unit (`data/units/`):
what it proved to be worth in simulated battles beyond its stats. The numbers are fitted to about 24,000 of them; fit them again
after a change of the battle rules (docs/balance.md, "The strength rating, fitted again"). Examples: Swordsman 65, Bowman 76, Cave Bear 262,
Hydra 1,479, Dragon 3,357.

Overworld threat label from `enemy_power / player_power`: under 0.6 Weak, under 0.95 Even-ish, under 1.25 Strong, else Deadly.

#### 4b.4.9 Auto combat

```
r       = player_power / enemy_power
p_win   = r^8 / (r^8 + 1)        (equal = 50%, a tenth stronger = 68%, a quarter = 86%, half = 96%)
winner  = roll Rng.chance(p_win)
winner loses   clamp(0.5 * (loser_power / winner_power)^1.5, 0.02, 0.9) of its total HP,
               spread over its stacks in proportion to their power, whole creatures removed;
               the commander loses the same share of HP (at least 1 HP left after a win)
loser          loses everything (a player loss = game over, reload a save)
```
The odds are shown before the player confirms. Available at the deployment screen and during a battle (resolves the rest from current state).

#### 4b.4.10 Overworld free movement and stamina

- Positions are floats in world units (1 unit = one old tile). Terrain stays a grid underneath as a **cost field**.
- `move cost = sum over the path of (segment length * terrain cost)`: grass 1, forest 2, swamp 3, road 0.5 (new terrain),
  water and mountain impassable.
- Paths: any-angle search (straight lines in any direction) on a nav grid 2 cells per unit, then smoothed. Objects
  are circles (radius 0.6) the path goes around, except the one clicked.
- Enemy groups have a 1.5 unit zone: a path that enters it stops there and starts the battle.
- `daily stamina = 15 + 3 * (the commander's Speed - 5)`, with gear and passives; the army does not slow it. Speed is the
  stat called MOV in this file and `mov` in the data: tiles per move in battle.
- End Day: each creature stack eats 1 food per day [PROPOSAL]; running out costs nothing (4c.5.3).

#### 4b.4.11 Levels

- XP from a victory = total power of the enemy creatures killed / 10 (no separate XP numbers to maintain).
- XP to reach the next level from level L = `100 * L * (L + 1) / 2` (100, 300, 600, 1000, ...).
- Each level: +10 commander HP, +1 SP on odd levels, +1 KN on even levels, and **pick 1 of 3 cards** offered.
- Offer: 3 different cards from the pool with `tier <= 1 + floor(level / 3)`, weighted common 60 / uncommon 30 /
  rare 10, rolled with the game Rng. The pending choice is saved, so quitting cannot reroll it.

#### 4b.4.12 Recruiting at the base

- The `town` object becomes the player's **base**. Visiting it opens Recruit: each unit type has creatures available,
  bought with gold. Every 7 days, available creatures grow by the type's weekly growth.
- Army cap: 7 stacks; buying a type you already have adds to that stack.

---
#### 4b.4.13 Champions (the 6 heroes)

- Knight, Archer, Mage, Cleric, Rogue and Shaman are **champions**: one unit each (count is always 1, never merged
  or recruited), SIZE 1, much stronger than one creature but weaker than the commander. They keep their current
  abilities (Shield Wall, Volley, Prayer, Call Lightning) as innate abilities.
- **The game starts with one: the Cleric**, with empty slots (4f) (camilo, 2026-12-24: one hero besides the
  player). The other five stay in the data for later encounters to give out. Champions are kept apart from the 7 army stacks; deploying one uses one of
  the deployment slots (5 overworld, 3 dungeon).
- **Champion cards**: each champion has **2 card slots** [PROPOSAL]. Cards are moved from the collection into a slot on
  the army screen; a card in a champion slot is **not** in the commander's deck. On its turn a champion may play one of
  its cards for one of its 2 actions (no energy), one card a turn. A slotted card that costs N is back after N cycles
  (4b.4.4) [PLACEHOLDER], so a strong spell is not free every cycle.
  The champion's own MAG replaces SP in the card formula.
- A champion at 0 HP is down for the rest of the battle. Champions never die for good: a fallen champion is out for that
  battle only and comes back afterwards (camilo, 2026-12-18), with 1 HP [PROPOSAL]; it heals by resting a day at the base.
- Power: champions use the creature formula with count 1, times `1 + 0.1 * slotted cards`.

| Champion | HP | ATK | DEF | DMG | INI | MOV | RNG / shots | MAG | Innate ability |
|---|---|---|---|---|---|---|---|---|---|
| Knight | 110 | 12 | 14 | 10-14 | 8 | 4 | melee | 1 | Shield Wall |
| Archer | 70 | 13 | 7 | 8-12 | 10 | 4 | 10 / 16 | 1 | Volley |
| Mage | 60 | 8 | 6 | 10-14 fire | 9 | 4 | 7 / 12 | 4 | |
| Cleric | 90 | 8 | 11 | 6-10 | 8 | 4 | melee | 3 | Prayer |
| Rogue | 70 | 14 | 8 | 9-13 | 14 | 6 | melee | 1 | |
| Shaman | 75 | 9 | 8 | 8-12 lightning | 10 | 4 | 7 / 12 | 3 | Call Lightning |

### 4b.5 Proposed content [PLACEHOLDER]

#### Unit roster

| Unit (from) | Tier | Size | HP | ATK | DEF | DMG | INI | MOV | RNG / shots | Traits, ability | Cost |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Swordsman (Knight) | 1 | 1 | 12 | 5 | 7 | 2-4 | 8 | 4 | melee | Shield Wall (lesser) | 40 |
| Bowman (Archer) | 1 | 1 | 8 | 6 | 3 | 2-3 | 9 | 4 | 8 / 10 | | 50 |
| Skirmisher (Rogue) | 1 | 1 | 9 | 6 | 4 | 2-4 | 13 | 6 | melee | | 45 |
| Acolyte (Cleric) | 2 | 1 | 14 | 4 | 6 | 2-4 | 8 | 4 | melee | Prayer (lesser Mend) | 70 |
| Battle Mage (Mage) | 2 | 1 | 10 | 7 | 3 | 4-6 fire | 9 | 4 | 6 / 8 | Ember (lesser Fire Bolt) | 90 |
| Storm Shaman (Shaman) | 2 | 1 | 12 | 5 | 4 | 3-5 lightning | 10 | 4 | 6 / 8 | Static (lesser Slow) | 85 |
| Cave Bear | 3 | 2 | 45 | 10 | 9 | 8-12 | 7 | 4 | melee | | 250 |
| Griffin | 3 | 2 | 35 | 11 | 8 | 6-10 | 12 | 7 | melee | flying | 300 |
| Hydra | 4 | 3 | 140 | 15 | 14 | 18-26 | 6 | 3 | melee | multi_strike, no_retaliation | 1200 |
| Dragon | 5 | 3 | 220 | 20 | 18 | 30-45 fire | 11 | 8 | melee | flying, Fire Breath (lesser Firestorm) | 2500 |

Enemies: Goblin, Skeleton, Wolf and Cultist get the same stat block (tier 1, size 1). The Wolf has the passive trait
`split`: the first time a stack is hit and survives it becomes two, each with 66% of its creatures (camilo). Bears, Hydras and Dragons can
also appear as enemies. Huge (size 3) units cannot be deployed in dungeons [PROPOSAL] (they do not fit the crypt).

Starter army (camilo, 2026-12-24: one hero, one melee and one ranged unit): the Cleric (4b.4.13), 10 Swordsmen
and 6 Bowmen [PLACEHOLDER counts]. Acolytes are recruited at the base. The starting spells are in 4f.

#### Card pool

A new game starts with the four basic spells of 4f. All 28 cards below are found by random chance (camilo, 2026-12-24).
Heals and spells that raise or lower attack and defense, by a percentage of the unit's stat [PLACEHOLDER numbers]:

| Effect | Weak (tier 1, common) | Strong (tier 2, uncommon) | Whole side (tier 3, rare) |
|---|---|---|---|
| Heal | Mend, cost 1: 15 + 5 x SP | Greater Mend, cost 3: 40 + 15 x SP | Healing Rain, cost 5: 20 + 8 x SP each |
| Raise ATK | Battle Cry, cost 1: +40%. Overworld only | War Fury, cost 3: +100% | War Song, cost 4: +80% |
| Raise DEF | Iron Hide, cost 1: +40% | Stone Skin, cost 3: +100% | Shield Chant, cost 5: +80% |
| Lower ATK | Weaken, cost 1: -40% | Cripple, cost 3: -75% | Terror, cost 4: -50% |
| Lower DEF | Sunder, cost 1: -40% | Shatter, cost 2: -75% | Ruin, cost 3: -60% |

One-unit spells last 3 turns of the unit, whole-side ones 2. Costs come from an estimate of the HP each spell saves or takes
against typical groups, about 25 HP per energy.

The other 13 cards (`is_obtainable = false` in a card's file keeps it from being found; `Content.obtainable_cards()` lists
what can be):

| Card | Tier | Cost | Effect |
|---|---|---|---|
| Haste | 1 | 1 | +4 INI to a stack for 3 turns |
| Slow | 1 | 1 | -4 INI to an enemy stack for 3 turns |
| Fire Bolt (kept) | 1 | 2 | 10 + 4 x SP fire damage to an enemy stack |
| Quick Draw (kept) | 1 | 1 | The next hand has 2 more cards |
| Rally (kept) | 1 | 2 | +1 MOV to all allies for 2 turns. Overworld only |
| Battle Hymn | 2 | 2 | All allies +20% damage for 2 turns |
| Dread | 2 | 2 | All enemies -20% damage for 2 turns |
| Forced March | 2 | 2 | All allies +3 INI for 2 turns |
| Ambush Orders | 2 | 1 | A stack acts next |
| Rain of Arrows | 2 | 3 | 5 + 2 x SP physical damage to all enemies |
| Stall | 3 | 2 | Push an enemy stack back one full turn |
| Chain Lightning | 3 | 3 | 12 + 4 x SP lightning to an enemy, then half to the 2 nearest others |
| Firestorm | 3 | 3 | 8 + 3 x SP fire to every stack in a 3x3 square (friends too) |

---

### 4b.6 Milestones and tasks

Numbering continues from M8. Same rules as before: one task = one branch = one PR, acceptance checks are real,
logic in `src/core/` with GUT tests. M13 (overworld) only needs M9-T1, so it can run in parallel with M10 to M12.

#### M9: Army model (pure logic)

- **M9-T1: Architecture for commander, stacks, timeline and free overworld**
  - Goal: Update `docs/architecture.md` and `data/README.md` for this phase: `UnitTypeData`, `StackState`, `Army`,
    `CommanderState`, `Timeline`, footprints, `PowerRating`, `AutoCombat`, `HeroProgression`, `Recruiting`,
    `OverworldNav`, save format v2. Stubs allowed only here, marked `# STUB M9-T1 -> <task>`.
  - Files: `docs/architecture.md`, `data/README.md`, new `src/core/*.gd` signatures
  - Acceptance: project loads with no script errors; all existing tests still pass; the doc says which old class each
    new one replaces and which old tests each later task will rewrite.
  - Model: **Opus / high**. Deps: M8-T2.
- **M9-T2: Unit types and stacks**
  - Files: `src/core/unit_type_data.gd`, `src/core/stack_state.gd`, `src/core/army.gd`, `tests/unit/test_stacks.gd`
  - Acceptance: damage removes the top creature first, then whole creatures (hand-checked cases: exact kill, overkill,
    1 HP left); healing never revives above the starting count; army refuses an 8th stack and merges same-type stacks.
  - Model: **Opus / high**. Deps: M9-T1.
- **M9-T3: Stack damage, retaliation, ranged shots**
  - Files: `src/core/damage.gd`, `tests/unit/test_stack_damage.gd`
  - Acceptance: at least 10 seeded hand-calculated cases (mod clamps at 0.3 and 3.0, long range half, adjacent shooter
    half, crit, % mods, resistance); retaliation happens once per turn cycle and never against `no_retaliation`;
    shots run out and the stack falls back to melee.
  - Model: **Opus / high**. Deps: M9-T2.
- **M9-T4: Power rating**
  - Files: `src/core/power_rating.gd`, `tests/unit/test_power.gd`
  - Acceptance: creature, stack (wounded counts less), commander and army power match hand-calculated values for 4
    unit types; all weights read from `data/rules/`.
  - Model: **Opus / high**. Deps: M9-T2.
- **M9-T5: Unit roster data**
  - Files: `data/units/*.tres` (creatures, champions, `commander.tres`), `tests/unit/test_unit_roster.gd`
  - Acceptance: the 10 roster types, the 6 champions (4b.4.13) and the 4 converted enemies load with the section's numbers
    (test checks each); starter army and champions in `default_rules.tres`.
  - Model: Sonnet / medium. Deps: M9-T2.

#### M10: Battlefield rules (pure logic)

- **M10-T1: Multi-tile footprints**
  - Files: `src/core/grid.gd`, `src/core/pathfinding.gd`, `tests/unit/test_footprints.gd`
  - Acceptance: 2x2 and 3x3 units path only where the whole footprint fits; adjacency and range are measured between
    footprints; flying units ignore walls and units on the way but must land on free tiles; grid sizes from rules (16x13, 10x8).
  - Model: **Opus / high**. Deps: M9-T2.
- **M10-T2: Initiative timeline**
  - Files: `src/core/timeline.gd`, `tests/unit/test_timeline.gd`
  - Acceptance: an INI 12 unit acts 3 times for every 2 of an INI 8 unit over a long test; wait, act now, delay and INI
    changes behave as in 4b.4.3; ties follow the rule; `preview_turns(n)` and preview with a card do not change state.
  - Model: **Opus / high**. Deps: M9-T1.
- **M10-T3: Combat state v2: stacks, commander, deployment**
  - Files: `src/core/combat_state.gd`, `tests/unit/test_combat_state.gd`
  - Acceptance: setup takes an `Army` + champions + commander and a deployment (which stacks and champions, which tiles in
    the left 3 columns); a champion takes one slot; refuses too many units, tiles outside the zone, overlaps and huge units in dungeons; turns come from the timeline;
    commander down = cards locked; result writes back stack counts and commander HP.
  - Model: **Opus 5.6 / high**. Deps: M10-T1, M10-T2, M9-T3.
- **M10-T4: Cards v2: cycles, rerolls, new effects**
  - Files: `src/core/deck.gd`, `src/core/battle_cards.gd`, `src/core/battle_state.gd`, `src/core/effect_data.gd`, `tests/unit/test_cards_v2.gd`
  - Acceptance: hand rerolls exactly when the cycle rule says (test with a slow stack lengthening the cycle, and the
    safety cap); commander cards are refused on any turn but the commander's own; energy carries between the commander's
    turns within a cycle and resets at the reroll; each new effect type has a test with exact numbers; SP scaling; area targeting hits every stack touching the square.
  - Model: **Opus 5.6 / high**. Deps: M10-T3.
- **M10-T5: Unit abilities v2**
  - Files: `src/core/battle_cards.gd`, `data/abilities/*.tres`, `tests/unit/test_abilities_v2.gd`
  - Acceptance: uses per battle run out; amount scales with count and respects the cap.
  - Model: **Opus 5.6 / high**. Deps: M10-T4.
- **M10-T6: Enemy AI for stacks + battle sim**
  - Files: `src/core/battle_ai.gd`, `tests/unit/test_battle_ai.gd`, `tests/unit/test_battle_sim_v2.gd`
  - Acceptance: AI handles footprints, flying, ranged (shoots when it can, no wasted moves), abilities; never illegal
    over 200 seeds; battle sim of two AI armies with cards ends within 300 turns on 100 seeds, counts never negative.
  - Model: **Opus 5.6 / high**. Deps: M10-T5.
- **M10-T7: Auto combat**
  - Files: `src/core/auto_combat.gd`, `tests/unit/test_auto_combat.gd`
  - Acceptance: p_win matches 4b.4.9; over 10,000 seeded runs at r = 2 the player wins 78% to 82%; losses spread as
    specified with whole creatures; works from a fresh army or a battle in progress.
  - Model: **Opus 5.6 / high**. Deps: M9-T4, M10-T3.
- **M10-T8: Card pool data**
  - Files: `data/cards/*.tres`, `tests/unit/test_card_pool.gd`
  - Acceptance: the 18 cards in 4b.5 load with tier, cost and effect checked by test.
  - Model: Sonnet 5.6 / medium. Deps: M10-T4.
- **M10-T9: Champion card slots**
  - Files: `src/core/card_collection.gd`, `src/core/battle_cards.gd`, `src/core/battle_state.gd`, `src/core/save_system.gd`, `tests/unit/test_champions.gd` (no `ChampionState`: see docs/architecture.md 6.3)
  - Acceptance: slotting a card removes it from the commander's deck (test: never drawn over 30 cycles) and puts it in the
    champion's slots (max 2); a champion plays a slotted card as its action with its own MAG, once per cycle; the commander can
    never play it; a down champion cannot; slots survive save/load.
  - Model: **Opus 5.6 / high**. Deps: M10-T4.

#### M11: Combat scene v2

- **M11-T1: Bigger grid, bigger tiles, multi-tile units, stack badges**
  - Acceptance: in the running game, 16x13 grid with tiles 2x the old size; each unit sized to its footprint (about
    60% of it), count badge on every stack; screenshot before/after in the PR. Scene test checks node footprints.
  - Model: Sonnet 5.6 / medium. Deps: M10-T3.
- **M11-T2: Deployment screen**
  - Acceptance: before each battle, pick stacks from the army panel and drag them into the zone; Fight starts the
    battle with that layout; illegal drops refused. Scene test deploys 3 stacks and checks `CombatState`.
  - Model: Sonnet 5.6 / medium. Deps: M11-T1, M20-T1 (build its UI with the floating panel).
- **M11-T7: Placeholder portraits**
  - Goal: Every unit type, champion, enemy and the commander has a portrait (camilo, 2026-12-18). Placeholder art
    [PROPOSAL]: a square image per unit made by a small tool script from simple shapes (side colour background, a
    silhouette by unit kind, the unit's initial), saved as PNG so real art can replace each file later.
  - Files: `tools/make_portraits.gd` (or `.py`), `art/portraits/*.png`, a `portrait` field on unit, champion and
    commander data, `tests/unit/test_portraits.gd`
  - Acceptance: every unit, champion, enemy and the commander in `data/` points at a portrait file that exists and
    loads (test checks all); a missing portrait falls back to a generic one instead of crashing.
  - Model: Sonnet 5.6 / medium. Deps: M9-T5.
- **M11-T3: Timeline bar with card previews**
  - Acceptance: top bar shows the next 12 turns as unit portraits (M11-T7) with a stack count badge and a side-coloured frame; hovering an initiative card shows the new order with arrows; the bar
    animates when a card is played. Scene test plays Haste and checks bar order equals `Timeline` order.
  - Model: Sonnet 5.6 / medium. Deps: M11-T1, M10-T4, M11-T7, M20-T1 (build its UI with the floating panel).
- **M11-T4: Card hand v2, commander panel, ranged visuals**
  - Acceptance: hand rerolls with an animation at each cycle; area cards show the 3x3 square; commander panel with HP,
    SP, KN, energy; ranged attacks fire a projectile, cursor shows full/half damage, shots left shown.
  - Model: Sonnet 5.6 / medium. Deps: M11-T3, M10-T6, M20-T1 (build its UI with the floating panel).
- **M11-T6: Champion cards in battle and on the army screen**
  - Acceptance: an army screen (overworld) shows the 6 champions with 2 slots each; drag a card from the collection into a
    slot. In battle, a champion's turn shows its slotted cards next to its abilities, used ones greyed until the next cycle.
    Scene test slots Fire Bolt on the Mage and plays it on the Mage's turn.
  - Model: Sonnet 5.6 / medium. Deps: M10-T9, M11-T4, M20-T1 (build its UI with the floating panel).
- **M11-T5: Auto combat UI**
  - Acceptance: Auto button on the deployment screen and in the HUD shows the odds, then the result with losses per stack.
  - Model: Sonnet 5.6 / medium. Deps: M11-T2, M10-T7, M20-T1 (build its UI with the floating panel).

#### M12: Commander progression and recruiting

- **M12-T1: XP, levels and card offers (logic)**
  - Files: `src/core/hero_progression.gd`, `src/core/game_state.gd`, `src/core/save_system.gd`, `tests/unit/test_progression.gd`
  - Acceptance: XP from killed power; level thresholds; stat gains; offers follow tier and weights (seeded, 3 distinct);
    pending choice survives save/load.
  - Model: **Opus 5.6 / high**. Deps: M10-T8, M9-T4.
- **M12-T2: Level-up screen**
  - Acceptance: after a battle that levels up, a screen offers 3 cards; the pick goes into the deck (Cards screen shows it).
  - Model: Sonnet 5.6 / medium. Deps: M12-T1, M11-T4, M20-T1 (build its UI with the floating panel).
- **M12-T3: Recruiting (logic)**
  - Files: `src/core/recruiting.gd`, `tests/unit/test_recruiting.gd`
  - Acceptance: buying spends gold and availability, merges stacks, respects the 7-stack cap; weekly growth on day 8, 15...
  - Model: **Opus 5.6 / high**. Deps: M9-T5.
- **M12-T4: Base recruit screen**
  - Acceptance: visiting the base opens Recruit; buy creatures; army panel updates. Scene test buys 5 Archers.
  - Model: Sonnet 5.6 / medium. Deps: M12-T3, M13-T3, M20-T1 (build its UI with the floating panel).

#### M13: Overworld v2

- **M13-T1: Free movement and stamina (logic) + map format v2**
  - Files: `src/core/overworld_nav.gd`, `src/core/overworld_state.gd`, `src/core/overworld_map_data.gd`, `data/maps/overworld_01.json`, `tests/unit/test_overworld_nav.gd`
  - Acceptance: path in a straight diagonal line on open grass costs its length; costs follow terrain; paths go around
    objects and impassable terrain; stamina formula from 4b.4.10; path cut at the last affordable point; entering an enemy
    zone stops the path; map v2 keeps the terrain rows and gives objects float positions.
  - Model: **Opus / high**. Deps: M9-T1.
- **M13-T2: Click-to-move in any direction**
  - Acceptance: in the running game, click anywhere: a path line with its cost (green today, red beyond), second
    click moves smoothly; camera follows. Scene test clicks a point and checks position and stamina.
  - Model: Sonnet 5.6 / medium. Deps: M13-T1.
- **M13-T3: Commander on a horse and 3D placeholder models**
  - Acceptance: rider on a horse built from primitives (with a walk bob); a model for every object type: base (keep with
    towers), cave entrance, treasure chest, gold, wood and food piles, card pickup (floating card on a pedestal), enemy
    group (its strongest unit's model plus a threat-coloured flag), trees on forest, rocks on mountains, water surface.
    The overworld HUD shows the commander's portrait (M11-T7) with HP, level and stamina. Screenshots in the PR.
  - Model: Sonnet 5.6 / medium. Deps: M13-T2, M9-T5, M11-T7, M20-T1 (build its UI with the floating panel).

#### M14: Phase wrap-up

- **M14-T1: Save format v2 audit, old-save handling and v1 code removal**
  - Acceptance: one round-trip test covering army, commander, level, pending offer, recruit availability and float
    position; `SAVE_VERSION` is 2 and a v1 file gives a clear "old save" message instead of a crash; the v1 code, data
    and tests listed in docs/architecture.md 6.4 and 6.7 are deleted, each listed in the PR with its v2 replacement.
  - Model: **Opus 5.6 / high**. Deps: M12-T4, M13-T3.
- **M14-T2: End-to-end smoke test v2**
  - Acceptance: new game → recruit at base → walk freely to an enemy → deploy → battle auto-played through the real
    scenes with cards, including a champion card → level up and pick a card → auto-combat a second fight → dungeon battle → save → load → state matches.
  - Model: **Opus 5.6 / high**. Deps: M14-T1.

30 tasks total: 17 Opus, 13 Sonnet.

---

### 4b.7 Open questions only camilo can answer

| # | Question | What the plan assumes meanwhile |
|---|---|---|
| 1 | Is the 6-hero party fully replaced by one commander + army, with the 6 heroes turned into unit types? | **Answered (revised 2026-12-18):** one commander + army, and the 6 heroes stay as champions with their own cards (4b.4.13) |
| 2 | "2.5 times bigger": 2.5x the **area** (16x13) or 2.5x **each side** (25x20, over 6x the tiles)? | **Answered: area**, 16x13 overworld, 10x8 dungeon |
| 3 | Card rerolls: is the cycle rule in 4b.4.4 what you meant (hand rerolls when every one of your stacks has acted, so slow units mean fewer spells)? | **Answered (revised 2026-12-24):** no. A new hand every commander turn, one card played per turn. The cycle only gives champion cards back |
| 4 | Can the commander be attacked, and what happens when they fall? | **Answered:** can be killed; then commander cards are locked and the army fights on |
| 5 | Can cards be cast anywhere, or only within a "command radius" around the commander? A radius ties cards to positioning. | Anywhere |
| 6 | How many stacks in the army, and how many can be deployed per battle? | 7 in army; deploy 5 overworld, 3 dungeon |
| 7 | Auto combat: random winner weighted by power (4b.4.9), or the stronger army always wins? | Weighted random with odds shown |
| 8 | Keep retaliation (melee stacks strike back once)? | Yes |
| 9 | Remove miss chances for stacks? | Yes |
| 10 | Deck size limit now that level-ups add cards? | No limit (as now) |
| 11 | Recruiting at the base with weekly growth, or do units come from somewhere else? | Base + weekly growth |
| 12 | Do the dungeon first-person parts stay as they are? | Yes; huge units cannot enter |
| 13 | Morale/luck as a system, or only as card themes? | Card themes only |
| 14 | Is it fine that old saves stop loading? | Yes |
| 15 | Map size: with a horse the party moves ~30 units a day on a 40x40 map. Make the map bigger? | Keep 40x40, numbers in data |
| 16 | Do champions count against deployment slots, or deploy on top of them? | One slot each. **Changed (camilo, 2026-12-24):** heroes have their own few places from M22-T3 on (4d.6) |
| 17 | Can a champion die for good, or always come back after a battle? | **Answered:** killed for that battle only, always comes back |
| 18 | How many card slots per champion, and how often can a champion reuse a card? | 2 slots; a card that costs N is back after N cycles |
| 19 | Do champions level up too? | No, only the commander, in this phase |
| 20 | With one spell per turn every card is affordable (costs are 1 to 3, energy at least 3). Drop energy, or make it carry over or refill slowly so dear cards need saving up? | **Answered (2026-12-24):** costs follow how strong a spell is, and energy builds up over turns (4b.4.4) |

---

## 4c. Phase 3: The road to the red castle (M15 to M21)

> Asked for by camilo on 2026-12-23: a graphics overhaul, the missing gameplay, and an overworld that is a path from
> the start to a final red castle, with encounters and a couple of dungeons on the way. Keep it simple.
> This phase starts after M14, except M20-T1 and M20-T2 (UI), which can start now. Where it differs from sections 1 to 4b, **this section wins** from M15 onward.
> Section 4d (M22) gives the road a story and replaces the chests, piles, food and the fights beside the road.
> Graphics choices are Claude's to make (camilo). camilo answered the main gameplay questions (4c.6);
> details marked **[PROPOSAL]** are defaults that camilo can change. All names and numbers are `[PLACEHOLDER]` and live in `data/`.

### 4c.1 What changes, in one paragraph

The game gets a goal and an ending. The player starts at their base on the west edge of a long map and follows a road
east to a **red castle**, visible from far away. The road splits into two routes, a forest and a marsh, and rejoins.
Fights guard the road and two optional dungeons on the shared part hold the best loot. The last stretch is a run of
fights, each harder than the one before, and the castle itself is the final battle. Winning it wins the game. Boxes
and capsules are replaced by free low-poly models with animations, proper light, scenery that changes by region, spell
effects and one consistent UI style.

### 4c.2 Decisions this phase adds or changes

| Topic | Before | Now |
|---|---|---|
| Overworld map | Open 40x40 field, objects scattered | A long map with a road from the base to the red castle, 5 regions |
| Road layout | none | The road splits into two routes and rejoins (camilo, 2026-12-23) |
| Goal | none | Win the battle at the red castle, a normal fight (camilo, 2026-12-23) |
| Last stretch | none | A series of fights of increasing difficulty right before the castle (camilo, 2026-12-23) |
| Castle access | none | Nothing to unlock: win the last stretch and the castle can be fought. Dungeons are optional (camilo, 2026-12-23) |
| New troops | Only at the base | Unchanged: only at the home base (camilo, 2026-12-23) |
| Time pressure | none | Still none: the player can take as many days as they like (camilo, 2026-12-23) |
| New thing to collect | none | Gear for the commander (camilo, 2026-12-23) |
| Losing a battle | Reload a save | Unchanged |
| Models | Primitives | Free CC0 low-poly packs; the M13-T3 primitive models stay as the fallback |
| Menus | Full screens and fixed bars | Simple floating panels over the 3D view (camilo, 2026-12-23), see 4c.8 |
| Sound and music | none | Free placeholder sounds and music everywhere (camilo, 2026-12-24): M21, rules in 4c.10 |

### 4c.3 Art direction

> **Replaced by the dark look of 4i** (camilo, 2026-12-25). The packs and the model for each unit below still hold.

**Style:** dark, smeared and pixelated, over chunky low-poly models with few, large parts. Dark ground; what matters is pale or
glows. The rules are in 4i, every colour is in `data/visuals/palette.tres`, and `docs/art_guide.md` says how camilo's own art goes
in. One style everywhere matters more than detail.

| Piece | Choice |
|---|---|
| Characters | [KayKit Adventurers](https://kaylousberg.itch.io/kaykit-adventurers) (5 free characters, CC0) and [KayKit Skeletons](https://kaylousberg.itch.io/kaykit-skeletons) (4 free, CC0), glTF. Attack, hit and death clips come from [KayKit Character Animations](https://kaylousberg.itch.io/kaykit-character-animations) (free, CC0), because the free characters only include basic movement |
| Dungeons | [KayKit Dungeon Remastered](https://kaylousberg.itch.io/kaykit-dungeon-remastered) (200 free pieces, CC0) |
| Castle, base | [Kenney Castle Kit](https://www.kenney.nl/assets/castle-kit) (75 files, CC0), tinted red for the final castle; base buildings from [KayKit Medieval Hexagon](https://kaylousberg.itch.io/kaykit-medieval-hexagon) (free tier), without its hex tiles |
| Trees, rocks | [Kenney Nature Kit](https://kenney.nl/assets/nature-kit) |
| Dragon | [Quaternius Animated Monsters](https://quaternius.itch.io/lowpoly-animated-monsters) (CC0, FBX): flying, attack, hit and death clips. No idle or walk, so it hovers with the flying clip |
| Wolf, horse | [Quaternius Ultimate Animated Animals](https://quaternius.com/packs/ultimateanimatedanimals.html) (CC0, glTF, 12 animals; confirm both are in it when importing) |
| Bear, griffin, hydra | An improved model built from simple parts in the same colours. Public domain only (camilo, 2026-12-23): no CC-BY models. Possible CC0 starting points are in the asset list named in M15-T2 |
| Light | A low, cold sun with long shadows under a heavy sky, thick fog that hides the map edge, strong warm light around fires; dungeons are dark with bright pools around the torches (M27-T2) |
| Side colours | Player blue, enemy red, on a base ring and a flag, never by painting the whole unit |
| UI | Floating panels with one Godot theme: dark pixel art without smear, hard square edges, gold as the one accent, a pixel font that is easy to read (M27-T6). How panels behave: 4c.8 |

Model for each unit [PLACEHOLDER]; the stack unit is plain, its champion is 15% bigger with gold trim:

| Model | Units |
|---|---|
| Knight | Swordsman, Knight, Commander (on the horse) |
| Ranger | Bowman, Archer |
| Rogue | Skirmisher, Rogue, Goblin (hooded, green, 70% size) |
| Mage | Battle Mage, Mage; Acolyte and Cleric in white |
| Barbarian | Storm Shaman, Shaman (with a staff) |
| Skeletons | Skeleton (warrior), Cultist (mage) |

Asset rules: check the licence on the pack's own page before importing and record pack, author, link and licence in
`art/CREDITS.md`. Only CC0. Commit only the files the game uses, at most 60 MB in total.

### 4c.4 The map

```
 WEST                                                                                         EAST

                                 2 OLD FOREST (north route)
                              +--F--chest--F--chest--F--G2-----+
 1 GREEN FIELDS               |                                |   4 ASH MOUNTAINS        5 RED LANDS
 [Base]--F--chest--G1--Dungeon 1                           Dungeon 2--F--chest--F--L1--L2--L3--L4--[RED CASTLE]
                       Old Crypt                           Ember Mine                               final battle
                              |                                |
                              +--gold--F--gold--card--G3-------+
                                 3 RIVER MARSH (south route)

 F = fight beside the road (can be walked around)    G = guard in a narrow pass (must be beaten)
 L = the last stretch: four guards in a row, each stronger than the one before (must be beaten)
```

- **The two routes** are a real choice: the forest has more fights and better loot, the marsh has fewer fights, slower
  ground and more gold. Walking back to take the other route too is allowed, but costs days.
- Both dungeons and the last stretch are on the shared road, so no route misses them.
- Size 120x40 tiles, same v2 map format. Mountains, water and cliffs form the edges, so there is no visible void.
- **Guards** stand in passes narrower than their 1.5 unit zone, so the road cannot be crossed without fighting them.
- **Pace:** troops come only from the home base, so walking home has to stay possible: the straight walk to the castle
  takes 8 to 10 days on either route (camilo halved the stamina). A normal run was 14 to 18 days before that. Stamina and terrain numbers are retuned in `data/rules/` to hit this.
- **Difficulty** rises along the road. Guard army power against the player's expected power there: G1 0.5, G2 0.7, G3
  0.6, then the last stretch 0.75, 0.8, 0.85, 0.9, and 1.0 for the castle.
- Troop losses carry over between the last stretch's fights. The player may walk back to the base to recruit, at the
  cost of days.

### 4c.5 Gameplay rules [PROPOSAL]

#### 4c.5.1 Dungeons, final battle and winning

- The last fight of each dungeon is a **boss**. Beating it gives a rare card (no gear since 2026-12-24, see 4d.5), and marks the
  dungeon cleared for good (today a second visit starts it fresh; a cleared one stays empty).
- **Changed by 4j.4** (2026-12-25): the spell is in a treasure room, and solved puzzles are kept.
- Dungeons are optional: their loot makes the end easier, but the castle needs no key.
- Once the last guard (L4) is beaten, visiting the castle starts the final battle.
- The final battle is a **normal battle** with the normal overworld rules, no walls or special siege rules (camilo,
  2026-12-23), against the castle garrison and its lord, a size 2 boss.
- Winning shows a victory screen (days taken, battles won, army left) and returns to the main menu. The save is kept,
  marked as won.

#### 4c.5.2 Troops

- Troops are recruited only at the home base, with the 4b.4.12 rules. There are no camps on the road, so losing troops
  far from home is a real cost.
- Visiting the base heals the commander to full.

#### 4c.5.3 No time pressure

- Enemies never grow. **Since 2026-12-26 (camilo) there are deadlines:** each main objective has a last day (`main_objectives` in
  the rules file), and missing it loses the game at once. Days to spare are for side dungeons, events and waiting for troops.
- Running out of food never costs troops [PROPOSAL], so food cannot become a hidden deadline.

#### 4c.5.4 Gear

- The commander has 4 slots: weapon, armor, banner, relic. One item each; spare items stay in the bag.
- An item adds flat bonuses. Weapon, armor and relic change the commander (HP, ATK, DEF, INI, SP, KN). The banner
  changes one stat of every stack in the army.
- 12 items, 3 per slot, tiers 1 to 3. Found in chests along both routes and from dungeon bosses. No random stats, no
  selling.
- Gear changes only outside battle, and counts in the power rating through the stats it changes.

| Slot | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|
| Weapon | Iron Sword: +2 ATK | Rune Blade: +3 ATK, +1 SP | Dragon Lance: +6 ATK, +2 INI |
| Armor | Chain Mail: +40 HP | Plate Armor: +60 HP, +3 DEF | Red Aegis: +100 HP, +5 DEF |
| Banner | Banner of Haste: army +1 INI | Banner of Iron: army +2 DEF | Banner of War: army +3 ATK |
| Relic | Old Tome: +1 SP [PLACEHOLDER] | Fire Orb: +2 SP | Crown of Stars: +4 SP [PLACEHOLDER] |

Old Tome was +1 KN and Crown of Stars +2 SP, +2 KN. M17-T3 turned each point of KN into SP because energy limited nothing
then. Since 2026-12-24 energy limits again (4b.4.4) and SP only helps heals while the damage spells are switched off, so
these two items should get their Knowledge back when gear is next changed. The power rating counts both the same.

### 4c.6 Questions answered by camilo

| # | Question | Answer |
|---|---|---|
| 1 | How is the road laid out: one road with side trips, one road only, or a road that splits and rejoins? | **Answered (2026-12-23):** it splits and rejoins, and the last part before the castle is a series of fights of increasing difficulty |
| 2 | What is needed to start the final battle: a key from each dungeon, nothing, or do cleared dungeons weaken it? | **Answered (2026-12-23):** nothing, just win the fights. The castle is a normal fight |
| 3 | Where do new troops come from: camps on the road, wins, or only the base? | **Answered (2026-12-23):** only the home base |
| 4 | What stops waiting forever: enemies grow weekly, food runs out, or nothing? | **Answered (2026-12-23):** nothing, no pressure |
| 5 | What is the main new thing to collect: gear, card upgrades with a shop, or story events? | **Answered (2026-12-23):** gear for the commander |

### 4c.7 Milestones and tasks

Same rules as before: one task = one branch = one PR, logic in `src/core/` with GUT tests, and every task that adds
state to `GameState` saves it and extends the save round-trip test. Every graphics task puts before and after
screenshots from the running game in its PR, and keeps 60 fps at 1280x720 on a normal PC as the goal: at most 1,500
draw calls in the busiest view, read from Godot's `Performance` monitor and written in the PR.

#### M15: Foundations

- **M15-T1: Architecture for phase 3**
  - Goal: Add a phase 3 section to `docs/architecture.md` and `data/README.md`: win state, dungeon cleared state, base
    healing, `GearData` and `GearState`, map regions, and the visuals data that links ids to models. Stubs allowed
    only here, marked `# STUB M15-T1 -> <task>`.
  - Files: `docs/architecture.md`, `data/README.md`, new `src/core/*.gd` signatures
  - Acceptance: project loads with no script errors; all existing tests pass; every new piece of state has one owner,
    a save block and the task that fills it in.
  - Model: **Opus 5.6 / high**. Deps: M14-T2.
- **M15-T2: Model packs and model library**
  - Goal: Import the packs from 4c.3 and give every unit and map object a model through one lookup.
  - Files: `art/models/`, `art/CREDITS.md`, `data/visuals/*.tres`, `src/scenes/common/model_library.gd`,
    `tests/scene/test_model_library.gd`
  - Acceptance: every id in `data/units/` and every map object type returns a model that loads (test checks all); each
    model has idle, walk, attack, hit and death, from the pack or a simple code tween; a missing file falls back to
    the M13-T3 primitive model; `CREDITS.md` lists every pack; a line-up screenshot of all units is in the PR.
  - Note: all packs are downloaded and checked (CC0). File locations, clip names and import notes are in "Checked files"
    in `/mnt/project-files/asset-packs/asset-picks.md`.
  - Model: Sonnet 5.6 / medium. Deps: M15-T1.
- **M15-T3: Light, sky and mood**
  - Files: `src/scenes/common/environment_*.tres`, the overworld, combat and dungeon scenes
  - Acceptance: overworld, battle and dungeon share one light setup with a day look and a dungeon look; no grey
    background is visible anywhere at any camera angle the player can reach.
  - Model: Sonnet 5.6 / medium. Deps: M15-T1.
#### M16: The road map

- **M16-T1: Road map, regions and guards**
  - Files: `data/maps/overworld_02.json`, `src/core/overworld_map_data.gd`, `src/core/overworld_state.gd`,
    `data/rules/default_rules.tres`, `tests/unit/test_road_map.gd`
  - Acceptance: the map in 4c.4 loads and a new game starts on it. Tests check that the castle is reachable once the
    guards are gone; that no path reaches it past any living guard; that each last-stretch army is stronger than the
    one before; that both routes reach the second dungeon on their own; that every chest and dungeon is reachable;
    that the straight walk costs 8 to 10 days of stamina on each route; and that every tile belongs to one of the 5
    regions.
  - Model: **Opus 5.6 / high**. Deps: M15-T1.
- **M16-T2: Terrain that looks like land**
  - Files: `src/scenes/overworld/terrain_view.gd`, `src/scenes/overworld/overworld_view.gd`,
    `tests/scene/test_terrain_view.gd`
  - Acceptance: in the running game, smooth ground instead of tile blocks, a visible road, moving water, trees and
    rocks drawn in batches, and a different ground colour and scenery in each region. Movement and costs are unchanged
    (existing overworld tests pass).
  - Model: Sonnet 5.6 / medium. Deps: M16-T1, M15-T2, M15-T3.
- **M16-T3: Landmarks, objects and camera**
  - Files: `src/scenes/overworld/overworld_view.gd`, `src/scenes/overworld/overworld_camera.gd`,
    `src/scenes/ui/overworld_hud.*`
  - Acceptance: in the running game, base, dungeon entrances, chests and enemy groups use their models; the red castle
    stands on a hill and can be seen from region 4; the camera follows the commander and stays inside the map;
    entering a region shows its name; the HUD shows the current goal ("Reach the red castle", then "Last stretch 2 /
    4").
  - Model: Sonnet 5.6 / medium. Deps: M16-T2, M17-T1.

#### M17: Missing gameplay

- **M17-T1: Castle, dungeon rewards and winning (logic)**
  - Files: `src/core/game_state.gd`, `src/core/dungeon_state.gd`, `src/core/save_system.gd`,
    `tests/unit/test_win_condition.gd`
  - Acceptance: a boss win gives its rewards once; visiting the base heals the commander; a cleared dungeon stays
    cleared after leaving and after save and load; the final battle starts only after all four last guards are beaten,
    with or without the dungeons cleared; winning sets the won state and it survives save and load; losing does not
    set it.
  - Model: **Opus 5.6 / high**. Deps: M16-T1.
- **M17-T2: Second dungeon and dungeon bosses**
  - Files: `data/dungeons/dungeon_01.json`, `data/dungeons/dungeon_02.json`, `data/units/*.tres`,
    `tests/unit/test_dungeon_content.gd`
  - Acceptance: Ember Mine has 4 to 6 rooms, 3 fights and a boss, and a different layout from the Old Crypt; the Old
    Crypt gets a boss; the castle lord has a unit file; both dungeons can be walked from start to boss (test); one
    full run of each is described in the PR.
  - Model: Sonnet 5.6 / medium. Deps: M17-T1.
- **M17-T3: Gear (logic and data)**
  - Files: `src/core/gear_data.gd`, `src/core/gear_state.gd`, `src/core/commander_state.gd`, `data/gear/*.tres`,
    `tests/unit/test_gear.gd`
  - Acceptance: the 12 items load with the 4c.5.4 values; equipping, swapping and removing change stats exactly and
    never leave a bonus behind; removing HP gear never kills the commander; banner bonuses reach every stack in battle
    and the power rating; gear survives save and load.
  - Model: **Opus 5.6 / high**. Deps: M15-T1.
- **M17-T4: Gear screen and chests**
  - Files: `src/scenes/ui/gear_screen.*`, `src/scenes/overworld/overworld_view.gd`,
    `src/scenes/dungeon/dungeon_view.gd`, `tests/scene/test_gear_screen.gd`
  - Acceptance: in the running game, opening a chest shows the item found; the gear screen shows 4 slots, the bag and
    the stat change before equipping. Scene test opens a chest, equips the item and checks the commander's stats.
  - Model: Sonnet 5.6 / medium. Deps: M17-T3, M16-T1, M20-T1.
- **M17-T5: Final battle and victory screen**
  - Files: `src/scenes/ui/victory.*`, `src/autoload/game_manager.gd`, `src/scenes/main_menu.gd`,
    `tests/scene/test_victory_flow.gd`
  - Acceptance: in the running game, reaching the castle starts the final battle; winning shows the victory screen
    with days, battles and army left, then the main menu; a won save is marked in the load list.
  - Model: Sonnet 5.6 / medium. Deps: M17-T2, M20-T1.

#### M18: Battle and dungeon graphics

- **M18-T5: Battle playback queue**
  - Goal: The rules finish an order at once, so today the walk, the shot, the damage number and the death all start
    together. Add a queue that plays the battle's events one after another, following 4c.9.
  - Files: `src/scenes/combat/battle_playback.gd`, `src/scenes/combat/battle_view.gd`,
    `src/scenes/combat/battle_grid_view.gd`, `data/visuals/battle_timing.tres`, `tests/scene/test_battle_playback.gd`
  - Acceptance: a scene test gives one melee order and finds the steps in this order: walk, strike, hit with its damage
    number, retaliation, death. Stack counts and HP on the field change at the hit, not before. Player input and the
    next enemy order wait for the queue. Every step has a time limit, so a missing animation never stops a battle
    (tested). With `animate` off everything still snaps, and a seeded battle ends in the same state with it on or off.
    Auto combat, leaving the battle and closing the scene in the middle of a step leave no nodes and no errors. All
    times are in `data/visuals/`. Works with the capsules, before the models are in.
  - Model: **Opus 5.6 / high**. Deps: M14-T1.
- **M18-T1: Animated units and army movement**
  - Files: `src/scenes/combat/battle_grid_view.gd`, `src/scenes/combat/unit_visual.gd`, `data/visuals/*.tres`,
    `tests/scene/test_unit_animation.gd`
  - Acceptance: in the running game, every unit idles, walks or flies, gets hit and dies as in 4c.9. A walking unit
    follows its path tile by tile, turns into each bend, and its steps match its speed (no sliding). Flying units lift
    off, cross over obstacles and land. Units face their target, then turn back to the enemy side. The stack count
    stays readable during a move; name labels show only on hover. A test plays every id in `data/units/`, and one unit
    with its animations missing.
  - Model: Sonnet 5.6 / medium. Deps: M18-T5, M15-T2, M15-T3.
- **M18-T6: Physical attacks and projectiles**
  - Files: `src/scenes/combat/effects/projectile.*`, `src/scenes/combat/effects/hit_*.tscn`,
    `src/scenes/combat/unit_visual.gd`, `data/visuals/*.tres`, `tests/scene/test_physical_attacks.gd`
  - Acceptance: every unit in `data/units/` attacks as in the 4c.9 table; the damage number appears when the weapon or
    projectile lands, not when the swing starts. The yellow ball of M11-T4 is gone: Bowman and Archer shoot an arrow
    that points along its curve. A shooter with an enemy next to it, or out of shots, uses the same rules as now and
    shows the matching attack. Retaliation, a critical hit and a Hydra hitting several units each look different from a
    normal hit. The projectile is one reusable scene set up from data, so M18-T3 only adds looks.
  - Model: Sonnet 5.6 / medium. Deps: M18-T1.
- **M18-T2: Battlefields that match the place**
  - Files: `src/scenes/combat/arena_*.tscn`, `src/scenes/combat/combat_view.gd`, `tests/scene/test_arenas.gd`
  - Acceptance: 5 region looks, 2 dungeon looks and the red castle's courtyard, chosen by where the battle starts;
    scenery stays off the grid and never hides a unit at the default camera; the grid is a thin overlay, not coloured
    blocks.
  - Model: Sonnet 5.6 / medium. Deps: M18-T1, M16-T2.
- **M18-T3: Magic projectiles and spell effects**
  - Files: `src/scenes/combat/effects/`, `src/scenes/combat/battle_view.gd`, `data/visuals/*.tres`,
    `tests/scene/test_battle_effects.gd`
  - Acceptance: every card and ability has its look from the 4c.9 table, linked by id in `data/visuals/`; a test fails
    if a card or ability in `data/` has none. The caster (commander, champion or stack) plays a cast animation and the
    spell leaves from it. The magic shots of Battle Mage, Mage, Cultist, Storm Shaman and Shaman use fire or lightning
    projectiles, by the unit's damage type. Damage, healing and creatures lost or brought back float over the target.
    Every effect cleans itself up (test plays all cards and abilities and finds no leftover nodes).
  - Model: Sonnet 5.6 / medium. Deps: M18-T6.
- **M18-T7: Buffs and debuffs you can see**
  - Files: `src/scenes/combat/effects/status_*.tscn`, `src/scenes/combat/unit_visual.gd`, `data/visuals/*.tres`,
    `tests/scene/test_status_visuals.gd`
  - Acceptance: a buff or debuff plays once when it lands and then stays visible on the unit, as in 4c.9, until the
    rules remove it. Scene tests: each status appears on `status_added` and goes on `status_removed`, on death and at the
    end of the battle; playing the same card again does not double it; Stall's marker goes when the unit takes its turn.
    Hovering a unit lists its effects with the turns left. A unit with four effects still shows its count clearly. Buffs
    and debuffs differ by shape and direction, not only by colour.
  - Model: Sonnet 5.6 / medium. Deps: M18-T3.
- **M18-T8: Battle pace and full animation check**
  - Files: `src/scenes/combat/battle_playback.gd`, `src/scenes/ui/combat_hud.gd`, `data/visuals/battle_timing.tres`,
    `tests/scene/test_battle_pace.gd`
  - Acceptance: a 1x / 2x button in the battle HUD speeds up all animations, and a click on the field skips the rest of
    the current one [PROPOSAL]. At 1x a melee order without the walk takes at most 1.5 s, a spell at most 2 s and an
    enemy turn at most 4 s. A test plays a whole seeded battle at 1x, 2x and skipped, with the same final state. In the
    running game, the biggest battle meets the 4c.7 frame and draw call goal with every effect active. The PR has a
    short clip or screenshots of each unit's attack, each card and each status.
  - Model: Sonnet 5.6 / medium. Deps: M18-T7, M20-T4.
- **M18-T4: Dungeons that look like dungeons**
  - Files: `src/scenes/dungeon/dungeon_view.gd`, `src/scenes/dungeon/encounter_trigger.gd`,
    `tests/scene/test_dungeon_look.gd`
  - Acceptance: in the running game, both dungeons use stone pieces for walls, floor and pillars, with torches and
    props, each with its own look; enemies stand visible in their room before the fight; the exit is a real door.
    Existing dungeon walking tests pass unchanged.
  - Model: Sonnet 5.6 / medium. Deps: M15-T2, M15-T3, M17-T2.

#### M19: Finish

M19 comes after M22 (4d), which changes the map, the rewards and the starting army.

- **M19-T1: Balance the whole road**
  - Files: `tools/simulate_run.gd`, `data/maps/overworld_02.json`, `data/rules/default_rules.tres`, `docs/balance.md`
  - Acceptance: a headless simulated player walks the road, takes a random route, walks home to recruit when its army
    is weak, levels up, takes encounters,
    equips the commander and the army, and fights with the real rules. Over 200 seeds it reaches the castle in 14 to 18
    days and wins the final battle in 40% to 70% of runs; neither route wins more than 15 points more often than the
    other, and runs that skip both dungeons still win sometimes, but less often. Results go in `docs/balance.md`; only
    numbers in `data/` change.
  - Model: **Opus 5.6 / high**. Deps: M17-T4, M17-T5, M22-T9.
- **M19-T2: Full playthrough test**
  - Acceptance: one seeded run through the real scenes: new game → guard 1 → dungeon 1 and its boss → forest route:
    an encounter that brings a champion, an army item equipped → walk home and recruit →
    dungeon 2 and its boss → last stretch → save and load → the battle for Veyra with a friendly faction → victory screen → main menu. The PR has a screenshot of each step.
  - Model: **Opus 5.6 / high**. Deps: M19-T1, M16-T3, M18-T2, M18-T4, M18-T8, M20-T6, M22-T9.

#### M20: UI overhaul (floating menus)

M20-T1 comes first of everything: the UI tasks still open in M11, M12 and M13-T3 depend on it, so their screens are
built once, in the new style. The rest of M20 restyles what already exists and ends with one check of every screen.

- **M20-T1: UI style and the floating panel**
  - Files: `art/ui/theme.tres`, `art/fonts/`, `src/scenes/ui/floating_panel.tscn`, `src/scenes/ui/floating_panel.gd`,
    `src/scenes/ui/panel_layer.gd`, `docs/ui_style.md`, `tests/scene/test_floating_panel.gd`
  - Acceptance: one theme and one reusable panel that follows every rule in 4c.8. Scene tests cover: drag, staying
    inside the window, the X, Esc closing only the top panel, click bringing a panel to the front, and clicks on a
    panel never reaching the game behind it. The existing Cards screen is moved to the panel as proof, with a
    screenshot.
  - Model: Sonnet 5.6 / medium. Deps: M11-T7.
- **M20-T2: Main menu, pause, saves and game over**
  - Files: `src/scenes/main_menu.*`, `src/scenes/ui/pause_menu.*`, `src/scenes/ui/save_load_menu.*`,
    `src/scenes/ui/game_over.*`
  - Acceptance: in the running game, each is a small panel over a 3D view (the main menu shows a slow camera over the
    map); no full-screen menu is left; the existing menu and save tests pass.
  - Model: Sonnet 5.6 / medium. Deps: M20-T1.
- **M20-T3: Overworld HUD**
  - Files: `src/scenes/ui/overworld_hud.*`, `tests/scene/test_overworld_hud.gd`
  - Acceptance: the layout in 4c.8; the top bar and the hero list are gone; hovering an object shows a small tooltip
    panel (name, threat, what it gives); each button opens and closes its panel, also by its key.
  - Model: Sonnet 5.6 / medium. Deps: M20-T1, M13-T3.
- **M20-T4: Battle HUD**
  - Files: `src/scenes/ui/combat_hud.gd`, `src/scenes/ui/card_hand.*`, `src/scenes/ui/unit_panel.*`,
    `src/scenes/ui/turn_order_bar.*`, `tests/scene/test_combat_hud.gd`
  - Acceptance: the layout in 4c.8; the two columns of unit panels are replaced by one panel for the hovered or active
    unit; the hand is a slim fan that lifts a card on hover; at the default camera no HUD piece covers a grid tile.
  - Model: Sonnet 5.6 / medium. Deps: M20-T1, M11-T4, M11-T5, M11-T6.
- **M20-T5: Cards, army and recruiting panels**
  - Files: `src/scenes/ui/cards_screen.*`, the M11-T6 army screen, the M12-T4 recruit screen
  - Acceptance: the three share one look for a card and one for a unit; the army and cards panels can be open side by
    side, and a card can be dragged from one onto a champion in the other (scene test).
  - Model: Sonnet 5.6 / medium. Deps: M20-T1, M11-T6, M12-T4.
- **M20-T6: Check every screen**
  - Files: `src/scenes/ui/`, `tests/scene/test_ui_all_screens.gd`
  - Acceptance: a test opens every UI scene at 1280x720, 1920x1080 and 2560x1440 and finds the shared theme, no text
    cut off and no panel outside the window; gear, victory, level-up, deployment and result panels match the rest; one
    screenshot of every screen is in the PR.
  - Model: Sonnet 5.6 / medium. Deps: M20-T2, M20-T3, M20-T4, M20-T5, M17-T4, M17-T5.

#### M21: Sound and music

camilo asked for a sound overhaul with music on 2026-12-24, with free placeholder sounds. The files are already
downloaded, named by game moment and levelled: `/mnt/project-files/sound-packs/ready/`, listed with source and licence in
`/mnt/project-files/sound-packs/sound-picks.md`. The rules are in 4c.10. T2 to T4 and T6 can run in parallel after T1.
Sound tasks need no new tests beyond the one in T1.

- **M21-T1: Sound foundation**
  - Goal: One place that plays every sound by its name, and the placeholder files in the game.
  - Files: `audio/`, `audio/CREDITS.md`, `src/autoload/audio.gd`, `src/scenes/common/sound_look.gd`, `data/audio/*.tres`,
    `default_bus_layout.tres`, `project.godot`, `tests/unit/test_audio.gd`, `docs/architecture.md`, `data/README.md`
  - Acceptance: the 4c.10 buses exist; `Audio.play(id)` picks one of the takes at random with a small pitch change, and
    `Audio.play_music(id)` and `Audio.play_ambience(id)` crossfade and keep playing when the scene changes. Every id has a
    data file with its takes, volume and bus; no path or volume is in code. The random pick does not use the game's seeded
    dice, so sound never changes a result. One test: every id in `data/audio/` loads, and an unknown id or a missing file
    stays silent with one warning instead of an error. `audio/CREDITS.md` lists every source. All existing tests pass.
  - Model: **Opus 5.6 / high**. Deps: M18-T5.
- **M21-T2: Volume settings**
  - Files: `src/scenes/ui/sound_panel.*`, `src/scenes/ui/pause_menu.*`, `src/scenes/main_menu.*`, `src/autoload/audio.gd`
  - Acceptance: a Sound button in the pause menu and the main menu opens a floating panel with sliders for Master, Music,
    Effects and Background, and a mute box. Changes are heard at once. They are kept in `user://settings.cfg`, not in the
    save slots, and are back after a restart. One screenshot in the PR.
  - Model: Sonnet 5.6 / medium. Deps: M21-T1, M20-T2.
- **M21-T3: Music and background noise**
  - Files: `src/autoload/scene_router.gd`, `src/scenes/overworld/overworld_view.gd`, `src/scenes/dungeon/dungeon_view.gd`,
    `src/scenes/combat/deployment_view.gd`, `src/scenes/combat/battle_view.gd`, `src/scenes/ui/recruit_screen.gd`,
    `data/audio/`
  - Acceptance: every row of the music table in 4c.10 plays in its place. Walking into another region crossfades music and
    background noise; walking back and forth over a border does not restart them. After a battle the region's or dungeon's
    music goes on from where it stopped. A track that does not loop by itself crossfades into its own start.
  - Model: Sonnet 5.6 / medium. Deps: M21-T1, M17-T5.
- **M21-T4: Battle sounds: movement, attacks and hits**
  - Files: `src/scenes/combat/battle_grid_view.gd`, `src/scenes/combat/battle_playback.gd`,
    `src/scenes/common/visuals/unit_look.gd`, `src/scenes/common/visuals/projectile_look.gd`, `data/visuals/units/`,
    `data/visuals/projectiles/`
  - Acceptance: every unit has sounds for step, attack, hurt and death, set in its look; each `ProjectileLook` has launch
    and landing sounds. The hit is heard when `HitEffect` appears, not when the swing starts. Critical hit, retaliation, the
    Hydra's sweep, Defend and the wolf split each sound different from a normal hit. Auto combat and skipped animations
    play no pile of sounds at once.
  - Model: Sonnet 5.6 / medium. Deps: M21-T1, M18-T6.
- **M21-T5: Battle sounds: spells, buffs and debuffs**
  - Files: `src/scenes/common/visuals/spell_look.gd`, `data/visuals/spells/`, `src/scenes/combat/battle_grid_view.gd`,
    `src/scenes/combat/battle_playback.gd`
  - Acceptance: every card and ability has a sound in its `SpellLook`: the cast, then what lands. A spell on several units
    sounds once; Chain Lightning sounds at every jump. A buff or debuff plays its own sound when it lands and a soft one
    when it ends. The defaults are `buff_generic` and `debuff_generic`.
  - Model: Sonnet 5.6 / medium. Deps: M21-T4, M18-T3, M18-T7.
- **M21-T6: Menu, card, overworld and dungeon sounds**
  - Files: `src/scenes/ui/floating_panel.gd`, `src/scenes/ui/battle_hand.gd`, `src/scenes/ui/cards_screen.gd`,
    `src/scenes/ui/gear_screen.gd`, `src/scenes/ui/recruit_screen.gd`, `src/scenes/ui/level_up_screen.gd`,
    `src/scenes/overworld/`, `src/scenes/dungeon/`
  - Acceptance: buttons and panels get hover, click, open and close sounds in one shared place, not per screen. Drawing,
    hovering and playing a card, a refused action, steps by ground type, pickups, chests, gear, recruiting, end of day, no
    stamina, entering a fight or a dungeon, dungeon steps, torches and doors all have their sound. Level-up, battle won,
    battle lost, gear found and dungeon cleared play their jingle while the music gets quieter.
  - Model: Sonnet 5.6 / medium. Deps: M21-T1, M20-T5.
- **M21-T7: Mix and full sound check**
  - Files: `data/audio/`, `audio/`, `/mnt/project-files/sound-packs/sound-picks.md`
  - Acceptance: a list of every game moment in 4c.10 with its sound, and no moment without one. At 2x speed and in the
    biggest battle no sound is cut off harshly and the total stays below clipping, measured on the Master bus. camilo
    gets a recording of one overworld walk, one battle and one dungeon room, and the sounds camilo rejects are swapped from
    `sound-packs/packs/` or from new CC0 files.
  - Model: Sonnet 5.6 / medium. Deps: M21-T2, M21-T3, M21-T5, M21-T6, M18-T8.

34 tasks: 8 Opus, 26 Sonnet (M18-T5 to T8 and M21 were added on 2026-12-24). After M15-T1 the graphics tasks and the gameplay tasks can run in parallel.

### 4c.8 UI rules: simple floating menus

camilo asked for a simple UI with floating menus (2026-12-23). The details are Claude's choice.

- **Floating:** menus are panels over the 3D view. The world stays visible behind them. No full-screen menus.
- **One panel type:** title, X button, content. Drag it by the title; it stays inside the window. It remembers its
  place until the game closes. Esc closes the top panel, and opens the pause menu when none is open.
- **Few at once:** at most two panels open side by side; opening a third closes the oldest. Choices that must be made
  (level-up, pause, deployment, battle result) dim the world and stay in the centre.
- **Small HUD:** always-visible pieces sit in the corners and show only what is needed now. Everything else is one
  click, one key or a hover away.
- **Simple:** icons and numbers before words (the words are in the tooltip, see `docs/ui_style.md`), one accent colour (gold), text at least 16 px at 1280x720, no nested menus.

```
 OVERWORLD                                      BATTLE
 +-----------------------------------------+    +-----------------------------------------+
 | [Portrait HP Lv]            [Goal]      |    |          [ turn order timeline ]        |
 | [Stamina]           [Gold Food Wood]    |    |                                         |
 |                                         |    |                                         |
 |            3D map, clear view           |    |        3D battlefield, clear view       |
 |                        +-- Army ---X-+  |    |                                         |
 |                        | floating    |  |    | [Hovered or                      [Auto] |
 |                        | panel       |  |    |  active unit]                    [Wait] |
 | [Cards][Army][Gear]    +-------------+  |    | [Energy]     [ card hand ]     [Defend] |
 | [Menu]                 [Day 3: End Day] |    |                                         |
 +-----------------------------------------+    +-----------------------------------------+
```

### 4c.9 Battle animation rules

camilo asked for an overhaul on 2026-12-24: animations and projectiles for physical and magic attacks, visible debuff
effects, and army movement. The looks below are Claude's choice `[PLACEHOLDER]`. Built in this order: M18-T5, T1, T6, T3,
T7, T8.

- **Only a show:** the rules decide everything first; animations never change a result.
- **One thing at a time:** walk, then attack, then hit and number, then retaliation, then death. A spell on several
  units hits them all together; Chain Lightning jumps from one to the next.
- **One model per stack**, as now; the badge shows how many creatures it stands for.
- **Clips** come from the free KayKit pack (names below) and the animals and dragon packs. Bear, griffin and hydra have
  no clips, so they move by code: lean, hop, lunge, fall over. Projectiles and effects are simple shapes and Godot
  particles, so no new asset packs are needed.

**Movement**

| Units | How they move |
|---|---|
| People and skeletons | `Walking_A`; `Running_A` for Rogue and Skirmisher; `Skeletons_Walking` for Skeleton |
| Commander | On the horse, with the horse's walk clip |
| Wolf | Its own walk clip |
| Cave Bear, Hydra | Heavy steps by code: a sway and a small bounce |
| Griffin, Dragon | Lift off, fly in an arc over obstacles, land; the dragon hovers with its flying clip |

**Attacks**

| Units | Animation | What reaches the target |
|---|---|---|
| Swordsman, Knight | `Melee_1H_Attack_Slice_Diagonal` | Sword slash arc, sparks |
| Skirmisher, Rogue | `Melee_Dualwield_Attack_Stab` | Two quick slashes |
| Goblin, Skeleton, Acolyte, Cleric | `Melee_1H_Attack_Chop` | Slash or thud, small dust |
| Commander | The horse lunges, the rider swings | Sword slash arc |
| Bowman, Archer | `Ranged_Bow_Draw`, then `Ranged_Bow_Release` | Arrow on a curve |
| Battle Mage, Mage, Cultist | `Ranged_Magic_Shoot` | Fire ball with a trail, small burst |
| Storm Shaman, Shaman | `Ranged_Magic_Shoot` | Lightning bolt, sparks |
| Wolf, Dragon | Their own attack clip | Bite marks; a fire burst for the dragon |
| Cave Bear, Griffin, Hydra | A lunge by code | Claw marks; the hydra strikes every adjacent enemy |
| A shooter in melee | `Melee_1H_Attack_Chop` | Small thud |

Everyone with KayKit clips: hit `Hit_A`, death `Death_A` (`Skeletons_Death` for Skeleton), Defend `Melee_Blocking`,
casting `Ranged_Magic_Spellcasting`.

**Cards and abilities**

| Card or ability | Look |
|---|---|
| Fire Bolt, Ember | Fire ball from the caster, burst on the target |
| Firestorm | Fire rain over the 3x3 square |
| Fire Breath | Cone of fire from the dragon to the 3x3 square |
| Chain Lightning | Bolt from the caster that jumps to the next targets |
| Call Lightning | Bolt from the sky |
| Rain of Arrows, Volley | Arrows falling on every enemy |
| Mend, Prayer (both sizes) | Green light rising; creatures brought back pop into the count |
| Quick Draw | A flash on the caster and the hand |
| Ambush Orders | Gold streak around the unit |

**Buffs and debuffs**: buffs rise and are warm or bright; debuffs sink and are dark or cold.

| Effect | Stays on the unit while active |
|---|---|
| Battle Cry (ATK up) | Red-gold glow on the weapon side, rising sparks |
| Iron Hide, Shield Wall (both sizes), Defend | Shield shapes circling; one shield in front for Defend |
| Haste, Forced March (INI up) | Yellow wind lines, a faster idle |
| Rally (MOV up) | Green wind at the feet |
| Battle Hymn (damage up) | Gold ring on the ground |
| Weaken (ATK down) | Purple smoke sinking, drooping blade icon |
| Sunder (DEF down) | Cracked shield icon, falling chips |
| Slow (INI down) | Blue frost at the feet, a slower idle |
| Static (INI down) | Small sparks crawling over the unit |
| Dread (damage down) | Dark ring on the ground |
| Stall (pushed back a turn) | Hourglass over the unit until its next turn |


### 4c.10 Sound rules

camilo asked for sound and music on 2026-12-24, with free placeholders. The choices below are Claude's `[PLACEHOLDER]`;
camilo can swap any of them.

- **Public domain (CC0) only**, as for the models. Every file is listed in `audio/CREDITS.md`. At most 45 MB in the repo.
- **Only a show:** sound never changes or delays a result. A missing file is silent, never an error.
- **Battle sounds follow the picture:** they start with the step that `BattlePlayback` shows (M18-T5, 4c.9), at the moment
  the blow or projectile lands. Nothing is played straight from `BattleState.event_added`.
- **No noise wall:** the same sound at most 3 times at once, at most 24 effects in total, and 2 to 4 takes for sounds that
  repeat often, with a small random pitch change.
- **Five buses:** Master, and under it Music, Effects, Interface and Background. The Effects slider also moves Interface.
  Music gets quieter under a jingle and while the pause menu is open.

| Where | Music (`music/`) | Background noise (`ambience/`) |
|---|---|---|
| Main menu | `main_menu` | none |
| Green Fields, Old Forest, River Marsh, Ash Mountains, Red Lands | one each, named by the region id | one each, named by the region id |
| Recruit screen at the base | `base` | the region's |
| Old Crypt, Ember Mine | `old_crypt`, `ember_mine` | `old_crypt`, `ember_mine` |
| Placing the army | `deployment` | the place's |
| Normal battle | `battle_1` and `battle_2` in turns | the place's, quieter |
| Dungeon boss, last stretch (`l1` to `l4`) | `battle_boss` | the place's, quieter |
| The red castle | `battle_castle` | Red Lands, quieter |
| Victory, game over | `victory`, `game_over` | none |

| Moment | Sounds (folders in `sound-packs/ready/`) |
|---|---|
| Walking in battle | `battle/walk`; `walk_heavy` for Cave Bear and Hydra; `wing_flap` for Griffin and Dragon |
| Melee | `swing_sword`, `swing_light` or `swing_heavy`, then the `hit_*` with the name of the unit's `HitEffect` |
| Shots | `bow_draw`, `bow_release`, `arrow_hit`; `fireball_launch`, `hit_fire`; `lightning_launch`, `hit_sparks` |
| Hurt and death | `voices/`: human, beast, skeleton and dragon; animals and monsters also have an attack voice |
| Cards and abilities | `battle/cast_player` or `cast_enemy`, then `spells/` |
| Buffs and debuffs | `status/`, one per effect in 4c.9; `status_ends` when it runs out |
| Cards and menus | `cards/`, `ui/` |
| Overworld and dungeons | `overworld/`, `dungeon/` |
| Short jingles | `jingles/`: battle won, battle lost, level up, gear found, dungeon cleared |

---

## 4d. Phase 4: The story of act 1, encounters, passives and army equipment (M22)

> Asked for by camilo on 2026-12-24. Where it differs from sections 1 to 4c, **this section wins**. M22 comes **before
> M19** (balance and full playthrough). camilo left the details to Claude: details marked **[PROPOSAL]** are defaults
> camilo can change, and all names, stories and numbers are `[PLACEHOLDER]` and live in `data/`.
> **The story and all its game texts are in `/mnt/project-files/story/act-1.md`** (from camilo's draft in the same folder).
> Planned elsewhere, not here: actions per turn with diagonal attacks, and the starting spells, their costs and multipliers.

### 4d.1 What changes, in one paragraph

The road gets a story (order changed by camilo on 2026-12-25). A rival house takes Veyra from the Draconis family in one night. Leo Draconis and
his sister escape and hide, and he takes a job as a soldier in a private army, the Lantern Company. The player is Jan, one of its lesser leaders
(camilo, 2026-12-25), and Leo serves in his squad. When the Company's leader sells Leo, the soldiers choose Jan as their captain. He frees three
settlements whose people become friends, learns what the two houses did to each other, and retakes the city: the red castle of the old plan. Nothing lies around on the map any more: no gold, food or wood piles, no
chests, no card pedestals. In their place stand **encounters**, small scenes with a few lines of story, such as wolves
harassing a peasant. Winning one gives a random card, piece of equipment or permanent passive, and some bring a champion or
a faction. The army's own equipment is bought at the base (4g).

**The rule for every text (camilo):** Leo's real thoughts and goals stay hidden and ambiguous, from Jan too. Texts say what Leo does and says,
never what he thinks or wants. Section 2 of the story file has the details. Its "for writers only" note never goes into the
game, its data files or their comments.

### 4d.2 Decisions this phase adds or changes

| Topic | Before | Now |
|---|---|---|
| Story | none | Act 1, told in 16 short story moments and 15 encounters. A placeholder to play and balance with (camilo, 2026-12-25) |
| Player | "Commander" | Jan, a sergeant and then captain of the Lantern Company (camilo). Leo Draconis travels with him in the story and has no unit |
| Final battle | The red castle | The city of Veyra. Still a normal battle, but the friendly factions fight on the player's side (4d.3) |
| Finds on the map | 20 resource piles, 7 gear chests, 2 card pedestals | None (camilo). 15 encounters instead |
| Fights beside the road | 8 groups with no story | Replaced by the encounters. The 7 guards and 2 dungeons stay, as part of the story |
| Rewards | Chests hold a fixed item; every win gives 1 to 2 random cards | Random: a card, equipment or a passive (camilo), by the tier of the fight (4d.5) |
| Starting party | 30 Swordsmen, 20 Bowmen, 10 Acolytes and 6 champions | 10 Swordsmen, 6 Bowmen and the Cleric (camilo, 2026-12-24) |
| Champions | All 6 from the start | 1 from the start (camilo): the Cleric, Odell. The other 5 are met in encounters [PROPOSAL] |
| Deployment | Up to 5 units on the overworld and 3 in dungeons; a champion takes one of these places | Those places are for stacks only. Heroes (champions) have their own **hero places**: 1 at the start, growing to 3, at most 2 in dungeons (camilo asked for few, growing over the game; the numbers are [PROPOSAL]). The commander always fights and takes none |
| Permanent passives | none | 12, found by chance or by beating tough fights (camilo), see 4d.6 |
| Equipment | 4 slots on the commander | The same. Soldiers get paid upgrades at the base instead of items (camilo), see 4g |
| Gold | Piles and wins | Wins and a daily income that needs victories to go on (camilo; limit in 4g). `battle_gold_fraction` 0.15 -> 0.20, and 400 gold at the start |
| Food and wood | Piles; food is eaten, wood does nothing | Both removed from the game [PROPOSAL]: nothing gives them any more, and running out never cost anything |
| Older saves | Version 2 | Version 3. Older saves show the "old save" message [PROPOSAL], as in 4b.7 #14 |

**The armies, gold and prices in the game are the ones of M19-T1 (`docs/balance.md`);** the numbers in 4d and 4g are what it started from.

**Gold check:** on one route the old map paid about 12,700 to 13,100 gold, 3,200 to 4,500 of it from piles. With the armies
below and 0.20, the new one pays about 13,300 to 13,700, the starting gold included. The smaller armies of 2026-12-24 pay less than that; M19-T1 has the last word.

### 4d.3 The map, region by region

The 120x40 ground of M16-T1 stays: one road, a fork in the middle, passes that cannot be walked around. It already has the
shape of the story, and its walking times and passes are tested. What changes is everything that stands on it.

```
 1 GREEN FIELDS            2 OLD FOREST: the uncle, the Oakwardens        4 ASH MOUNTAINS          5 RED LANDS
 [Company camp]          +-------------- G2 ---------------------+        the two roads meet        the way home
   |                     |                                       |        again; the Deep Guild
   +--- G1 --- Old Crypt + (the road splits: uncle or sister?)   +--- Ember Mine ------------ L1 - L2 - L3 - L4 [VEYRA]
        ^                |                                       |                                          gate
        Jan leads the    +-------------- G3 ---------------------+
        Company          3 RIVER MARSH: the sister, the Reed Clans
```

| Region | What the story does there | Guards (power) | New to look at |
|---|---|---|---|
| Green Fields | Leo soldiers in Jan's squad under a false name; people remember a better Company. After G1 Captain Harl has sold Leo, and the Company chooses Jan | G1: 23 Skeletons, 15 Goblins, 7 Wolves (2,638) | The base is the Company's camp: tents, fire, lantern banners. A village, a chapel, farms |
| Old Forest | The search for Bastian, Leo's uncle | G2, red banner patrol: 16 Swordsmen, 11 Bowmen, 4 Cave Bears (2,951) | The great oak, watch platforms of the Oakwardens |
| River Marsh | The search for Iria, Leo's sister | G3, red banner patrol: 17 Swordsmen, 8 Storm Shamans, 14 Cultists (2,973) | Jetties, canoes, houses on stilts, the stone circle |
| Ash Mountains | Cinder Row digs iron for House Corvane; Captain Harl can be caught | none | A mining village, refugees from Veyra on the road |
| Red Lands | Occupied land: four battles up to the city gate | L1 outpost: 26 Swordsmen, 26 Bowmen (3,588). L2 griffin riders: 6 Griffins, 14 Skirmishers, 10 Storm Shamans (3,912). L3 the beasts of House Corvane: 2 Hydras, 20 Swordsmen, 10 Battle Mages (4,320). L4 the gate: 4 Griffins, 26 Swordsmen, 14 Battle Mages (4,712) | Burnt farms, red banners along the road |
| Veyra | The city on its hill. L4 stands in the pass before it, which becomes the city gate | Castle Lord (Lord Corvane), Dragon, Hydra, 11 Swordsmen, 10 Battle Mages (6,774) | Walls, gate, houses and the castle, seen from region 4 |

- **Uncle or sister:** the fork is a story choice. Whoever was not found is in the prison wagon in the Red Lands, so nobody is lost
  for good and a run on one route still ends with 5 of the 6 champions.
- **Guards** and encounters are weaker than before, because a game starts with a much smaller party (4d.2): about half as strong
  in the Green Fields, two thirds in the forest and the marsh, little less in the Red Lands. M19-T1 tunes them.
- **Landmarks** (village, jetties, burnt farms and so on) are map objects without a function: paths go around them, and
  hovering shows their name and one line of text.
- **Friendly factions [PROPOSAL]:** each faction helped on the road sends one stack to the battle for Veyra: Oakwardens 30 Bowmen,
  Reed Clans 16 Storm Shamans, Deep Guild 24 Swordsmen. The player places and leads them. They take no deployment slot, count
  in the odds, and go home afterwards. Without any friend the battle can still be fought with the Company alone.
- **Settlements:** Highbough (`great_oak`), Lowwater (`stone_circle`) and Cinder Row (`buried_miners`) stand under red banners
  until that encounter is won, and under the Company's lantern afterwards.
- **HUD goal:** "Earn your pay: follow the road east" until G1 falls, then "Take back Veyra" with the number of villages still held, then "The road to Veyra 2 / 4".
- **Story moments** are shown once each: three for a new game (the night at the castle, the hiding, the job), two after G1, one on
  entering each other region, L4 beaten, and Veyra taken (on the victory screen). The five big dungeons each tell a piece of what the houses
  Draconis and Corvane did to each other: Old Crypt, hollow tower, sunken town, Ember Mine, burnt town.

### 4d.4 Encounters

How one plays:

1. The scene is visible on the map: who needs help, the strongest enemy, and the threat-coloured flag of enemy groups.
2. An encounter has no zone. Nothing happens until the player walks onto it, so it never blocks the road.
3. A panel shows the title, the story, the enemies with their threat, and 1 to 3 stars for the reward. Buttons: **Step in** and
   **Walk on**. "Walk on" leaves the encounter where it is, for later.
4. Step in opens the normal deployment screen. Auto combat works too. Losing is game over, as in any fight.
5. After the win a panel shows the closing text and the reward, with an **Equip** button for equipment. The scene leaves
   the map.

Places are fixed and reuse spots of today's piles, chests and groups, all already reachable; only the rewards are random
[PROPOSAL]. The texts are in section 6 of the story file. Power uses the 4b.4.8 formula of 2026-12-24; for scale, a new
game (4d.2) has about 2,250, and about 4,400 after the first recruits.

| Id | Region, place | Stars | Enemies (power) | What it is | Brings |
|---|---|---|---|---|---|
| `wolves_at_the_farm` | Green Fields 14.6, 24.4 | 1 | 12 Wolves (1,080) | Wolves harass a peasant (camilo's example) | |
| `goblin_toll` | Green Fields 19.4, 33.5 | 1 | 20 Goblins (960) | A toll on the lane, with a permit from the Company | |
| `chapel_bell` | Green Fields 8.4, 11.6 | 2 | 20 Skeletons (1,120) | A thief in a bell tower, surrounded by the dead | Rogue (Pim) |
| `meadow_bear` | Green Fields 14.5, 9.6 | 3 | 4 Cave Bears, 6 Wolves (1,588) | Bears the Company was paid to drive out | |
| `uncles_stand` | Old Forest 41.4, 9.4 | 2 | 13 Swordsmen, 14 Bowmen (1,855) | Red banners have caught the uncle | Knight (Bastian) |
| `great_oak` | Old Forest 50.4, 17.0 | 2 | 20 Cultists, 10 Skeletons (1,680) | Cultists want to burn the oldest tree | Archer (Wren), Oakwardens |
| `griffin_nest` | Old Forest 44.6, 3.4 | 3 | 18 Skirmishers, 22 Bowmen (2,674) | Poachers at a griffin's nest | |
| `sisters_ferry` | River Marsh 51.6, 22.5 | 2 | 16 Skirmishers, 13 Cultists (1,912) | Hired blades have caught the sister's ferry | Mage (Iria) |
| `stone_circle` | River Marsh 55.5, 25.5 | 2 | 23 Cultists, 12 Skeletons (1,960) | A shaman alone between old stones | Shaman (Oru), Reed Clans |
| `thing_in_the_reeds` | River Marsh 42.4, 36.4 | 3 | 2 Hydras, 24 Goblins (2,842) | Goblins feed a hydra family | |
| `buried_miners` | Ash Mountains 74.5, 6.5 | 2 | 50 Goblins, 12 Storm Shamans (3,720) | Miners behind a rockslide | Deep Guild |
| `old_captain` | Ash Mountains 84.6, 5.6 | 2 | 28 Swordsmen, 16 Battle Mages (3,900) | Captain Harl and the men who took red gold | |
| `dragons_doorstep` | Ash Mountains 86.5, 34.4 | 3 | 2 Dragons, 15 Goblins (5,196) | Refugees camp before the wrong cave | |
| `prison_wagon` | Red Lands 97.5, 21.5 | 2 | 30 Swordsmen, 30 Bowmen (4,140) | Prisoners on the way to Veyra | Knight or Mage, whoever is missing |
| `deserters` | Red Lands 103.5, 18.5 | 3 | 2 Hydras, 40 Skeletons, 14 Battle Mages (5,456) | City guards who would not kneel | |

- 15 encounters: 2 with one star, 8 with two, 5 with three (the **tough** ones). A run on one route meets 12.
- A champion joins at full HP, on top of the random reward. An encounter lists its champions in order and the first one not
  in the army joins; when all are there already, it gives only the reward and its own closing text.

### 4d.5 Rewards [PROPOSAL]

Every victory still gives gold and XP. The 1 to 2 random cards per win are replaced by one roll on this table, by the
**reward tier** of the fight:

| Tier | Card | Equipment | Passive | Equipment tier 1 / 2 / 3 | Fights |
|---|---|---|---|---|---|
| 1 | 45% | 45% | 10% | 80 / 20 / 0 | One-star encounters, guard G1 |
| 2 | 35% | 45% | 20% | 25 / 60 / 15 | Two-star encounters, guards G2, G3, L1 to L4 |
| 3, tough | 50% | 50% | always one, on top | 0 / 40 / 60 | Three-star encounters |

- **Dungeons give spells (camilo, 2026-12-24)** and nothing else, so they have no tier: one rolled card per fight, and the boss its
  fixed card. camilo will design the dungeons later, as bigger challenges with puzzles.
- **Passives** from a tough fight come from the rare ones first, while any are left; the very first one is always War Band. By chance, only common ones are found.
- **Equipment** is one of the commander's 12 items, without what the player owns. Army items are not found: soldiers'
  equipment is paid for at the base (camilo, 2026-12-24). Crown of Stars and Dragon Lance are now normal finds [PROPOSAL]. Nothing left in a tier: the next lower one, then the higher ones.
- Nothing left of the rolled kind: equipment instead of a passive, a card instead of equipment.
- **Cards** are rolled by rarity (the level-up weights) from the cards that are in play at this stage of the game. Only
  `Content.obtainable_cards()` count, so a basic spell (4f) never drops.
- All rolls use the game's saved `Rng`. The castle gives no roll: it ends the game.

### 4d.6 Permanent passives [PROPOSAL]

A passive counts from the moment it is found, for the whole game. It cannot be taken off and needs no slot. "Heroes" are
the commander and the champions; "army" is every stack and champion.

| Passive | Kind | Effect |
|---|---|---|
| Veteran Drill | common | Army +1 ATK |
| Thick Skin | common | Army +1 DEF |
| Long March | common | +3 stamina a day |
| Quick Learner | common | +15% XP |
| Spoils of War | common | +15% gold from victories |
| Field Medic | common | After a win each stack gets back 10% of the creatures it lost there, rounded down |
| Healing Hands | common | Healing spells and abilities heal 20% more |
| War Band (found up to 2 times) | rare | **Hero size:** +1 hero place in battle each time |
| Wide Front | rare | One more stack can be deployed, on the overworld and in dungeons |
| Quick Mind | rare | +1 card in the commander's hand |
| Deep Focus | rare | +1 energy at the start of a battle |
| Swift Heroes | rare | Heroes +1 MOV and +1 INI |

**Hero size (camilo, 2026-12-24)** is how many heroes of the party can be deployed. It stays well below the army and grows
over the game:

- All champions met so far travel with the army, but only as many as there are hero places can be put on the field. The
  player picks which ones on the deployment screen.
- 1 place at the start, +1 for each War Band, so 3 at most. Dungeons allow 2 at most. All three numbers are in the rules data.
- **The first tough fight won always gives the first War Band.** The second comes from the rare passives as usual [PROPOSAL].
- A hero place cannot be used for a stack, nor a stack place for a hero. The friendly factions at Veyra take neither.

### 4d.7 Base stats, and the army items that were dropped

- **Dropped (camilo, 2026-12-24):** the 12 army items found on the road. Soldiers' equipment is paid for at the base instead: two
  upgrade paths per unit, section 4g. The commander keeps weapon, armor, banner and relic (4c.5.4).
- **What still holds:** spells multiply the raised value:
  `base = unit type + upgrades + banner + passives`, `final = (base + flat effects) * spell multipliers`.

### 4d.8 Open questions only camilo can answer

| # | Question | What the plan assumes meanwhile |
|---|---|---|
| 1 | With no resources on the map, does gold for recruiting come from winning fights? | **Answered (2026-12-24):** one resource, from every turn and every battle (4g) |
| 2 | What does "hero size" mean: bigger, stronger heroes, more heroes, or a bigger hand? | **Answered (2026-12-24):** how many heroes can be deployed. Much fewer than the army, growing over the game (4d.6) |
| 3 | Do the names and invented parts of the story fit? (list in section 7 of the story file) | **Answered (2026-12-24):** the names will do for now. They stay in data, so changing one is quick |

### 4d.9 Milestone and tasks

Same rules and test budget as before. "The combat notes" are the two changes being built on 2026-12-24: actions per turn, and
the starting spells with one champion.

| When | Tasks |
|---|---|
| **Right away** | M22-T1 and M22-T6, side by side |
| After T1 | M22-T5. Also M22-T2 (needs the starting spells merged) and M22-T3 (needs both combat notes merged) |
| After T2 | M22-T4 and M22-T7 |
| After T3 | M22-T8 |
| Last | M22-T9, which changes the map. Until then the game stays playable as it is |

#### M22: Story, encounters, passives and army equipment

- **M22-T1: Data and saved state for the story, encounters, passives and army items**
  - Goal: The formats, the data files and the saved fields, so that the other tasks can run in parallel. Nothing changes in
    play yet.
  - Files: `src/core/encounter_data.gd`, `src/core/story_beat_data.gd`, `src/core/passive_data.gd`,
    `src/core/passive_state.gd`, `src/core/gear_data.gd`, `src/core/gear_state.gd`, `src/core/commander_state.gd`,
    `src/core/road_progress.gd`, `src/core/content.gd`, `src/core/ids.gd`, `src/core/overworld_state.gd` (field check only),
    `src/core/save_system.gd`, `data/encounters/*.tres`, `data/story/*.tres`, `data/passives/*.tres`, `data/gear/*.tres`,
    `tests/unit/test_encounter_data.gd`, `tests/unit/test_save.gd`, `docs/architecture.md`, `data/README.md`
  - Acceptance: `Content` loads the 15 encounters, 9 story moments, 12 passives and 12 army items with the values of 4d.4,
    4d.6 and 4d.7 and the texts of the story file, and refuses unknown units, champions, factions, stats and tiers. An encounter
    has a closing text per champion where the story file gives one. The map object types `encounter` (`encounter_id`) and
    `landmark` (`landmark_id`, name, text) are legal. New saved fields: `commander.passives` (passive id -> times found),
    `commander.gear.army` (unit type id -> owned item id), `progress.factions` and `progress.seen_beats`. All are optional in the
    file, so today's saves still load. The gear screen does not offer army items to the commander. `test_road_map.gd` lists the
    object types it expects by name, because the new ones are not on the map yet. The architecture document names the task that
    fills in each part. Tests (at most 5): the real data loads, bad data is refused, the new fields survive a save round trip.
  - Model: **Opus 5.6 / high**. Deps: M17-T3. Merge main often: the combat notes also touch `save_system.gd` and `ids.gd`.
- **M22-T2: Encounter fights and rewards (logic)**
  - Files: `src/core/encounter_rewards.gd`, `src/core/game_state.gd` (battle start and victory), `src/core/rules_config.gd`,
    `data/rules/default_rules.tres`, `data/dungeons/*.json` and `src/core/dungeon_data.gd` (reward tier per fight),
    `tests/unit/test_encounters.gd`
  - Acceptance: standing on an encounter, its fight can be begun and applied like an enemy group's, by hand or by auto combat;
    a win removes it from the map, a refusal changes nothing. Every victory gives exactly what 4d.5 says for its tier, with all
    weights in the rules data, and `Loot` names each thing found, the champion and the faction included. The champion rule of
    4d.4 holds, also for the prison wagon with one, both or neither relative in the army. The first tough win gives War Band. Guards have a `reward_tier` with a
    default of 1. The 1 to 2 random cards are gone, and the loot tests of that old rule are rewritten to the new one (4b.3).
    Tests (at most 5): one seeded win per tier, empty pools fall back as written, the prison wagon, and a save made before a
    fight gives the same reward after loading.
  - Model: **Opus 5.6 / high**. Deps: M22-T1, and the starting spells change merged (`Content.obtainable_cards()`, the Cleric
    as the only starting champion).
- **M22-T3: Army items and passives in the rules (logic)**
  - Files: `src/core/base_stats.gd`, `src/core/gear_state.gd`, `src/core/commander_state.gd`, `src/core/battle_state.gd`
    (setup only), `src/core/power_rating.gd`, `src/core/deployment.gd`, `src/core/hero_progression.gd`,
    `src/core/overworld_nav.gd` (daily stamina), `src/core/game_state.gd` (champion HP, base healing, gold, Field Medic),
    `src/core/rules_config.gd`, `data/rules/default_rules.tres`, `src/scenes/combat/deployment_view.gd`,
    `tests/unit/test_army_items.gd`
  - Acceptance: one place, `BaseStats`, turns a unit type into its raised base (item, banner, passives), and battle, auto
    combat, power rating, threat labels and stat sheets all read it. Spells multiply the raised base. Every line of 4d.6 and
    4d.7 has its effect, exactly. Deployment has separate stack and hero places, as in 4d.6: the rules refuse too many of either,
    the deployment screen shows both counts, and army power (threat labels, odds) counts only the strongest champions that fit
    the hero places. Tests of the old rule "a champion takes a slot" are rewritten to the new one (4b.3). Equipping, swapping and removing never leave a bonus behind; the item of a wiped-out stack is
    back in the bag; Long Bows are refused on a melee unit; a champion's current HP follows the commander's rule. Enemies get
    nothing. Tests (at most 5): an item on a stack through a real battle, items plus banner plus passive plus a spell
    multiplier, champion HP, the item of a lost stack, and the passives that change counts (deployment, hand, stamina).
  - Model: **Opus 5.6 / high**. Deps: M22-T1, and both combat notes merged (they change `battle_state.gd`, stats and energy).
- **M22-T4: Friendly factions at Veyra, and when story moments show (logic)**
  - Files: `src/core/faction_allies.gd`, `src/core/story_beats.gd`, `src/core/deployment.gd`, `src/core/battle_state.gd` (setup and
    result only), `src/core/game_state.gd`, `src/core/road_progress.gd`, `data/rules/default_rules.tres`,
    `src/scenes/combat/deployment_view.gd`, `tests/unit/test_story.gd`
  - Acceptance: in the battle for Veyra, and only there, each friendly faction's stack can be placed without using a stack or hero place, is led
    by the player, counts in the odds and the threat label, and never changes the army afterwards, also when the player has a
    stack of the same type. Each story moment of 4d.3 becomes due once, at its trigger, and stays seen after saving and
    loading; two due at once come in order. `get_goal` gives the new HUD goals. Tests (at most 5): the battle with none, one
    and all three factions, same-type stacks, and the story moments over a save.
  - Model: **Opus 5.6 / high**. Deps: M22-T2, and the actions per turn change merged.
- **M22-T5: Encounter scenes and landmarks (3D)**
  - Files: `src/scenes/common/visuals/encounter_look.gd`, `data/visuals/encounters/*.tres`, `data/visuals/landmarks/*.tres`,
    `src/scenes/common/model_library.gd`, `src/scenes/overworld/overworld_view.gd`, `art/models/`, `art/CREDITS.md`
  - Acceptance: each of the 15 encounters has its own small scene, set up from data: who needs help (a KayKit character or the
    champion's model), one or two props that tell the story, and the strongest enemy with the red ring and threat flag. A scene
    is at most 2 units wide and easy to tell from a guard. The landmarks of the 4d.3 table have models too. Props come from the
    packs already in `/mnt/project-files/`: Kenney Nature Kit (campfire, canoe, logs, fences, bridges), KayKit Medieval
    Hexagon (tent, wheelbarrow, sacks, crates, homes, church, mine, `building_destroyed`, lily pads) and KayKit Dungeon. A
    missing look falls back to the enemy and its flag. No tests; one picture with all scenes in the PR. The map does not change
    yet.
  - Model: Sonnet 5.6 / medium. Deps: M22-T1.
- **M22-T6: The city of Veyra and the Company's camp (3D)**
  - Files: `src/scenes/overworld/overworld_view.gd` (castle and base only), `src/scenes/overworld/terrain_view.gd` (hill only),
    `data/visuals/objects/town.tres`, `data/visuals/objects/red_castle.tres`, `src/scenes/combat/arena_red_castle.tscn`,
    `src/scenes/ui/overworld_hud.gd` (names only), `art/models/`, `art/CREDITS.md`
  - Acceptance: the red castle is a small walled city on its hill, with gate, houses, towers and red banners, still seen from
    region 4; the base is a camp with tents, a fire and blue banners with a lantern. The tooltips say "Veyra" and "Lantern Company
    camp". The final battlefield looks like a city square. The ids `red_castle` and `town` and all rules stay. No tests; one
    screenshot of each.
  - Model: Sonnet 5.6 / medium. Deps: M16-T3, M18-T2.
- **M22-T7: Story and reward panels**
  - Files: `src/scenes/ui/encounter_panel.*`, `src/scenes/ui/story_panel.*`, `src/scenes/ui/reward_panel.*`,
    `src/autoload/game_manager.gd`, `src/scenes/overworld/overworld_view.gd` (arrival only), `src/scenes/ui/overworld_hud.gd`,
    `src/scenes/ui/victory.*`
  - Acceptance: 4d.4 steps 3 to 5 work with an encounter placed for the check: story, enemies, threat, stars, Step in and Walk on;
    then the closing text with each reward shown as itself (card face, item with its bonus and an Equip button, passive with
    its effect, champion portrait, faction with what it will send). Guards and dungeon fights show their reward in the same
    panel. The story panel shows a due story moment; the victory screen shows the last one. After one fight the order is
    reward, level-up choice, story moment. The tooltip shows title, threat and stars. The panels follow 4c.8 and use the
    existing sounds (`encounter_start`, `gear_found`, `card_gained`, `chest_open`). No tests; one quick look and one screenshot.
  - Model: Sonnet 5.6 / medium. Deps: M22-T2. The story panel also needs M22-T4: until it is merged, open it with one moment by
    hand to check it, and connect it afterwards in the same PR.
- **M22-T8: Passives and hero places on the screens**
  - Changed on 2026-12-24: camilo wants soldiers' equipment paid for at the base (an offensive and a defensive path, 5 levels
    each, for every unit). So there are no item slots for army units or heroes on the screens. The upgrades and the base
    screen are their own task.
  - Files: `src/scenes/ui/inventory_screen.*`, `src/scenes/ui/army_screen.*`
  - Acceptance: the Inventory screen lists the passives found with their effects, under Equipment, whoever is picked. The Army
    screen says how many heroes can fight ("2 of 4 heroes can fight"). Stat sheets show raised stats with the base value
    beside them. The Inventory screen cannot be used during a battle. No tests; one quick look and one screenshot.
  - Model: Sonnet 5.6 / medium. Deps: M22-T3.
- **M22-T9: Put the story on the map and remove the piles and chests**
  - Files: `data/maps/overworld_02.json`, `data/dungeons/*.json`, `data/rules/default_rules.tres`, `data/units/` (names only),
    `src/core/overworld_state.gd`, `src/core/overworld_map_data.gd`, `src/core/game_state.gd`, `src/core/save_system.gd`,
    `src/core/ids.gd`, `src/scenes/ui/overworld_hud.*`, `src/autoload/game_manager.gd`, `data/visuals/objects/`,
    `data/README.md`, `docs/architecture.md`, the tests named below
  - Acceptance: the map holds the camp, 2 dungeons, 7 guards, Veyra, the 15 encounters and the landmarks of 4d.3, and nothing else.
    Guards have the armies of 4d.3 and the reward tiers of 4d.5; dungeon armies stay as they are (cut to 50% and 75% on 2026-12-24). Champions and the commander
    show their story names. Gold: 400 at the start and `battle_gold_fraction` 0.20, on top of the daily gold of 4g (it stays). Food and wood are gone from rules, HUD and
    End Day. The object types `resource_pile`, `gear_chest` and `card_pickup`, `overworld_01`, and their code and looks are
    deleted. `SAVE_VERSION` is 3 and a version 2 file gives the "old save" message. The route checks of `test_road_map.gd`
    (guards, 4 to 5 days, everything reachable, last stretch stronger each time) pass unchanged. Tests of the removed rules are
    deleted or moved to encounters, each listed in the PR with its reason (4b.3): `test_overworld.gd`,
    `test_overworld_map.gd`, `test_overworld_nav.gd`, `test_road_map.gd` (object types), `test_save.gd`, `test_recruiting.gd`,
    `test_gear.gd`, `test_game_state.gd` and the scene tests that fetch a pile, the smoke test among them, which now plays one
    encounter. No text in the game says what Leo thinks or wants (read them all once). In the running game: one encounter from
    walking up to the reward, with one screenshot.
  - Model: **Opus 5.6 / high**. Deps: M22-T2 to M22-T8.

9 tasks: 5 Opus, 4 Sonnet.

---

## 4f. The spell pool and the spells of the heroes (M24)

> Asked for by camilo on 2026-12-24: a new game starts with 5 basic buff spells (the same spell repeated), 5 damage spells, 5
> heals for one unit and 5 hexes; the hand is always 5 cards; heroes can equip spells, on a screen that shows the pool the
> player draws from and the spells assigned to the heroes; every spell of before is found by random chance.
> Names and numbers are `[PLACEHOLDER]`. This replaces the starting cards of 4b.4.13 and 4b.5 and the hand size of 4b.4.4.

- **The pool** is every card the player owns that no hero holds. A new game has 20 cards: five copies each of four basic
  spells. The heroes start with empty slots.

| Basic spell | Cost | Effect |
|---|---|---|
| Embolden | 1 | An ally's ATK +25% for 3 of its turns |
| Spark | 1 | 6 + 3 x SP fire damage to an enemy |
| Soothe | 1 | Heal an ally 10 + 4 x SP |
| Jinx | 1 | An enemy's ATK -25% for 3 of its turns |

- **Hand:** 5 cards on every commander turn, at every level. Still one card played per turn (4b.4.4). Only a draw card or a found
  passive adds to it.
- **Found by chance:** all 28 spells of 4b.5, damage spells included, from level-ups, fights, pedestals and bosses. The four
  basic spells are never found (`is_obtainable = false`).
- **Heroes:** a spell equipped on a hero leaves the pool, so the player no longer draws it. The hero casts it on its own turn,
  without energy (4b.4.13).
- **Spells screen** (Spells button or C): the pool on the left, every hero with its 2 slots on the right. Spells move with a
  button or by dragging.

#### M24: Spell pool

- **M24-T1: Starting pool, hand of 5 and the Spells screen**
  - Files: `data/cards/`, `data/visuals/spells/`, `data/rules/default_rules.tres`, `src/core/commander_state.gd`,
    `src/core/rules_config.gd`, `src/core/content.gd`, `src/scenes/ui/cards_screen.*`, `src/scenes/ui/overworld_hud.*`
  - Acceptance: a new game has exactly the pool above; the hand is 5 at every level; rewards and level-ups give any of the 28
    spells of 4b.5 and never a basic one; a spell equipped on a hero on the Spells screen leaves the pool, and taking it back
    returns it; older saves still load with the cards they had. One screenshot of the screen.
  - Model: **Opus 5.6 / high**. Deps: M23-T1.

---

## 4g. The base screen and the army upgrades (M25)

> Asked for by camilo on 2026-12-24: soldiers' equipment is made at the base with one single resource, earned every turn and
> from every battle. Every unit has two upgrade paths, an offensive one (like swords) and a defensive one (armor), with 5
> levels each. They are paid on the base screen from anywhere and count at once. Opening it zooms the camera in on the base,
> with the panel on the left. This **replaces the army items of 4d.7**. The rest is **[PROPOSAL]**; numbers are
> `[PLACEHOLDER]` and live in `data/upgrades/` and the rules file.

- **One resource: gold.** It pays for upgrades and for recruiting.
- **Every day:** gold at End Day, by the level of the town. The old limit (only 3 days after a victory) is gone since 2026-12-26: the
  deadlines of the main objectives (4c.5.3) are what makes waiting dear.
- **Every battle:** gold as before (`battle_gold_fraction`).
- **Upgrades** belong to a unit type the base sells, not to one stack: every stack of that type has them wherever it is, also
  one bought later. They never get lost. Heroes and the commander have none: they have spells and gear.
- They raise base stats, together with banner and passives; spells multiply the raised value (4d.7).

| Level | Weapons (in total) | Armor (in total) | Price for a tier 1 unit |
|---|---|---|---|
| 1 | +2 ATK | +1 DEF, +6% HP | 60 |
| 2 | +4 ATK | +2 DEF, +12% HP | 150 |
| 3 | +6 ATK | +3 DEF, +18% HP | 350 |
| 4 | +8 ATK | +4 DEF, +24% HP | 800 |
| 5 | +10 ATK | +5 DEF, +30% HP | 1800 |

Price factor by the unit's tier: 1, 1.5, 2, 3, 4.

- **Base screen** (Base button or B, on the overworld): the camera glides to the base and back when it closes; the panel stands
  on the left with two tabs, Upgrades and Recruit. Upgrades work from anywhere. Recruiting and healing still need the party at
  the base (4c.5.2); walking there opens the screen on Recruit.

#### M25: Base and upgrades

- **M25-T1: Army upgrades, daily gold and the base screen**
  - Files: `src/core/upgrade_path_data.gd`, `src/core/upgrade_state.gd`, `src/core/base_stats.gd`, `src/core/game_state.gd`,
    `src/core/road_progress.gd`, `src/core/save_system.gd`, `src/core/rules_config.gd`, `src/core/gear_data.gd`,
    `src/core/gear_state.gd`, `data/upgrades/*.tres`, `data/gear/` (army items deleted), `src/scenes/ui/base_screen.*` (was
    `recruit_screen.*`), `src/scenes/ui/overworld_hud.*`, `src/scenes/overworld/overworld_camera.gd`, `tests/unit/test_upgrades.gd`
  - Acceptance: everything above, exactly. The army items are gone from code and data, and older saves that hold some still
    load without them. Tests (at most 5): prices and refusals, upgrades in a real battle with banner, passive and spell, the
    daily gold and its limit, a save round trip. One screenshot.
  - Model: **Opus 5.6 / high**. Deps: M22-T3.

---

## 4h. Special traits (M26)

> Asked for by camilo on 2026-12-24: every unit has a special trait, for example a passive like a defense aura for the units
> right next to a footman, or wolves that multiply every few turns. The traits below are **[PROPOSAL]**; names and numbers are
> `[PLACEHOLDER]` in `data/traits/`.

- Every unit type has one, for both sides: army units, enemies, champions and the commander.
- It comes on top of what a unit already had (flying, the Hydra's sweep, the Wolf's split, abilities).
- "Friends" are the living units on the same side, the unit itself not counted. "Right next to" includes corners.
- The same aura from two units counts once. A unit's own attack sets off its trait; striking back does not, but damage bonuses
  and armor count then too.
- New wolves only last for the battle: no XP, gold or creatures afterwards. The two halves of a split pack each keep growing.
- Auto combat and threat labels go by power, which does not count the special traits yet (M19-T1).

| Unit | Trait | What it does |
|---|---|---|
| Commander | Rallying Presence | Friends within 3 tiles get +2 ATK. |
| Knight | Heavy Plate | Melee hits do 20% less damage to them. |
| Archer | Eagle Eye | Shots do full damage at any distance. |
| Mage | Melting Fire | Attacks melt armor: -2 DEF for 2 turns. |
| Cleric | Guiding Light | At the start of the Cleric's turn the most hurt friend within 3 tiles heals 18 HP. |
| Rogue | Backstab | +25% damage for each friend next to the target, up to +50%. |
| Shaman | Numbing Shock | Attacks numb the target: -2 INI for 1 turn. |
| Swordsman | Shield Line | Friends right next to it get +2 DEF. |
| Bowman | Pinning Shot | Its attacks slow the target: -1 MOV for 1 turn. |
| Skirmisher | Running Start | +5% damage for every tile it walked this turn. |
| Acolyte | Kind Hands | At the start of its turn it heals the most hurt friend right next to it: 1 HP per Acolyte. |
| Battle Mage | Spreading Fire | Enemies right next to its target take 25% of the damage too. |
| Storm Shaman | Storm Skin | Whoever hits it in melee takes 20% of that damage back. |
| Cave Bear | Wounded Rage | The more HP it has lost, the harder it hits: up to +20% damage. |
| Griffin | Ever Watchful | Strikes back every time it is hit in melee, not just once a turn. |
| Hydra | Growing Heads | Heals 10% of its full HP at the start of its turn. |
| Dragon | Dragon Fear | Enemies within 2 tiles have -3 ATK. |
| Goblin | Gang Up | +5% damage for each friend next to its target, up to +15%. |
| Skeleton | Hollow Bones | Shots do 10% less damage to it. |
| Wolf | Growing Pack | Once every 3 turns the pack grows by 10%, up to +30% in one battle. |
| Cultist | Blood Price | Heals itself for 10% of the damage it does. |
| Castle Lord | Red Command | Friends within 3 tiles get +2 ATK. |

#### M26: Special traits

- **M26-T1: A special trait for every unit**
  - Files: `src/core/trait_data.gd`, `src/core/trait_rules.gd`, `src/core/battle_state.gd`, `src/core/damage.gd`,
    `src/core/stack_state.gd`, `src/core/battle_ai.gd`, `src/core/unit_sheet.gd`, `data/traits/*.tres`, `data/units/*.tres`,
    battle panels and tooltips, `tests/unit/test_special_traits.gd`
  - Acceptance: every unit in `data/units` has the trait of the table and it works for both sides; the player can read it in the
    battle panel, the stat sheet and the tooltips of the army, base and deployment screens; the first three fights are still
    won by a new game's army.
  - Model: **Opus 5.6 / high**. Deps: M22-T3.

---

## 4i. The dark look (M27)

> **Changed by camilo on 2026-12-26:** the picture is clear again, without smear, in very fine pixels; colors are muted and darker than
> normal; buildings and figures are much slimmer and taller. Where the text below says smeared or "few big pixels", this wins. How it
> is made: `docs/art_guide.md` ("The style in short").

> Asked for by camilo on 2026-12-25: "a very smeared pixelated dark style" and "make the style change a bigger overhaul". It
> **replaces the bright style of 4c.3**; the packs, models and rules for units stay. camilo makes the final models, animations,
> textures, UI and sounds later, so this phase restyles what exists and prepares the places for that art. No new detailed
> models. Everything below is **[PROPOSAL]**.

**The filter** (PR #133, done outside the tasks): the `WorldFilter` autoload smears, pixelates, darkens and limits the colors of
the 3D view; four ready-made looks in `data/visuals/screen_looks/` and sliders on the Look panel. camilo picks the numbers.

Rules of the style:

- **Shapes before detail.** The filter eats anything smaller than a few big pixels: strong outlines, few parts, large patches.
- **Dark ground, pale or glowing things that matter.** Units, lights, magic and places to visit stand out by brightness, not by
  color alone. Player blue and enemy red stay.
- **What the player must read is never smeared:** texts, numbers, grid, reach, targets and paths are drawn over the filter.
- **Menus are pixel art without smear:** hard edges, no rounded corners, a pixel font that is easy to read, dark with one accent.
- **Colors come from one place,** `data/visuals/palette.tres`, never from a scene or script.
- **Every piece of art can be replaced by dropping in a file,** without code. `docs/art_guide.md` says where, how big and how.
- The game must stay playable with the filter off.

#### M27: The dark look

- **M27-T1: Palette, rules and art guide**
  - Files: `src/scenes/common/visuals/palette.gd`, `data/visuals/palette.tres`, `src/autoload/world_filter.gd`, `docs/art_guide.md`,
    `docs/ui_style.md`, `ROADMAP.md` 4c.3
  - Acceptance: one palette with named colors for ground, stone, plants, water, sky, fog, fire, magic by kind, both sides, and
    menus. The filter is on in a new install, with the numbers camilo chose ("Wet ink" until then). The guide tells camilo for
    each kind of art (unit model and clips, prop, ground texture, card picture, portrait, icon, menu frame, font, sound) the
    path, size, format and Blender or Aseprite export settings; each was tried once with a test file. No scene is restyled yet.
  - Model: **Opus 5.6 / high**. Deps: PR #133.
- **M27-T2: Light, fog and sky**
  - Files: `src/scenes/common/world_light.gd`, `world_light.tscn`, `environment_day.tres`, `environment_dungeon.tres`
  - Acceptance: a low, cold sun with long shadows under a heavy sky, thick fog that hides the edge of the land, and strong warm
    light around fires; dungeons are dark with bright pools around the torches, and the way forward can always be seen.
  - Model: **Sonnet 5.6 / medium**. Deps: M27-T1.
- **M27-T3: A battlefield you can read**
  - Files: `src/autoload/world_filter.gd`, `src/scenes/combat/battle_grid_view.gd`, `src/scenes/combat/deployment_view.gd`,
    `src/scenes/overworld/overworld_view.gd` (path preview only)
  - Acceptance: grid, reach, targets, base rings and the path preview are drawn over the filter without covering the units; every
    unit has an outline in its side's color that shows with all four ready-made looks. The unit whose turn it is stands out.
  - Model: **Opus 5.6 / high**. Deps: PR #133.
- **M27-T4: Units**
  - Files: `data/visuals/units/`, `src/scenes/common/primitive_models.gd`, `built_beasts.gd`, `model_library.gd`,
    `src/scenes/combat/unit_visual.gd`
  - Acceptance: all units have dark, worn colors with one pale or glowing part each (eyes, blade, staff), told apart at battle
    distance with "Wet ink". Set by the look files, so a model of camilo's replaces one by changing its path.
  - Model: **Sonnet 5.6 / medium**. Deps: M27-T1.
- **M27-T5: Spells, hits and status effects**
  - Files: `src/scenes/combat/effects/`, `data/visuals/spells/`, `data/visuals/projectiles/`
  - Acceptance: few large glowing square particles in the palette's magic colors, with trails the filter can smear; each kind
    (fire, frost, healing, buff, debuff) is recognised at a glance. Timing and rules stay the same.
  - Model: **Sonnet 5.6 / medium**. Deps: M27-T1.
- **M27-T6: Menus and font**
  - Files: `art/ui/theme.tres`, `art/fonts/`, `src/scenes/ui/floating_panel.*`, `src/scenes/ui/transition.*`, other
    `src/scenes/ui/` files only for colors that are not in the theme
  - Acceptance: every menu and HUD uses the pixel font (CC0 or OFL, with é, ñ and the symbols in use) and square pixel frames
    from one picture file; texts fit at 1280x720 and are sharp at 1920x1080. The change of scene smears to black.
  - Model: **Sonnet 5.6 / medium**. Deps: M27-T1.
- **M27-T7: Cards, portraits and icons**
  - Files: `src/scenes/ui/card_face.gd`, `src/scenes/ui/unit_face.gd`, `tools/make_portraits.py`, `art/portraits/`, `art/ui/icons/`,
    `art/cards/`
  - Acceptance: cards have a place for a pixel picture (`art/cards/<card id>.png`, a plain sign by kind of spell when missing);
    portraits and icons are redrawn as simple pixel pictures in the palette. One file replaces one picture.
  - Model: **Sonnet 5.6 / medium**. Deps: M27-T1.
- **M27-T8: Battlefields and dungeons**
  - Files: `src/scenes/combat/arena.gd`, `arena_*.tscn`, `src/scenes/dungeon/`
  - Acceptance: grounds, walls and props take the palette and coarse pixel textures from `art/textures/`; every battlefield and
    both dungeons are still told apart, and the field in the middle is calm so units stand out.
  - Model: **Sonnet 5.6 / medium**. Deps: M27-T1.
- **M27-T9: The map**
  - Files: `src/scenes/overworld/terrain_view.gd`, `terrain_dressing.gd`, `water.gdshader`, `src/scenes/overworld/places/`,
    `data/visuals/objects/`, `data/visuals/landmarks/`, `data/visuals/encounters/`
  - Acceptance: every region has its own dark colors, the pale mountains and the empty land around them included; the road and the
    places to visit are the brightest things on the map and can be found with "Wet ink".
  - Model: **Sonnet 5.6 / medium**. Deps: M27-T1, M22-T9 (it changes the map now).
- **M27-T10: The whole game in one style**
  - Acceptance: every screen looked at once with the chosen look and with the filter off; what sticks out is fixed. Frame rate
    measured on camilo's computer. One contact sheet.
  - Model: **Opus 5.6 / high**. Deps: M27-T2 to M27-T9.

Side by side: T1 and T3 can start right away. After T1: T2, T4, T5, T6, T7 and T8 at the same time, since they share no files.

---

## 4j. A living overworld (M28)

> Asked for by camilo on 2026-12-25: enemies that chase and go home again, with movement points shown when pointing at them; a map
> twice the size, more populated, with less open field and enemies at the crossroads; 5 dungeons with big spells and 10 with
> lesser ones, which can also be towns or other places; simple placeholder puzzles; a meter that fills near enemies, sneaking,
> and striking before the battle, on the map and in first person. How it works in detail below is **[PROPOSAL]**; numbers are
> `[PLACEHOLDER]` and live in `data/rules/`, `data/units/` and the map and dungeon files.

### 4j.1 The meter, sneaking and striking first

- **Every enemy group has its own meter,** 0 to full, drawn over it. It fills while the party is within its **notice range** and falls
  again outside. Full means it has seen you: **the battle starts at once.** At half full the group starts to **chase**. A chasing
  group that touches the party starts the battle too, whatever the meter says. While the party walks away from a chasing group on
  the map its meter fills at a fifth of the speed, so that it has to catch the party and the party can get away.
- **Closeness:** the meter fills at half speed at the edge of the range and at one and a half times the speed right next to the group.
- **On the map time only passes while the party walks,** so standing still is always safe. In first person it runs in real time.
- **Stealth, 0 to 100,** is one stat of the whole army, shown on the army screen and the HUD:

```
average    = sum(unit stealth * count) / sum(count)      (commander and each champion count as 5)
stealth    = average * size / (size + creatures and heroes)      size: 40 on the map, 400 in a dungeon
meter fill = base * closeness * (1 - stealth / 100) * (sneaking factor, if sneaking)
```

- So the same army hides far worse on the map than in a dungeon, where only a few go ahead. Worked examples:

| Army | Average | On the map | In a dungeon |
|---|---|---|---|
| New game: 10 Swordsmen, 6 Bowmen, Cleric, commander | 34 | 24 | 33 |
| 120 Swordsmen, 60 Skirmishers, Cleric, commander | 43 | 8 | 29 |

- Unit stealth: Rogue 90, Skirmisher 70, Archer, Bowman and Griffin 45, Cleric, Mage, Shaman and Acolyte 35, Swordsman, commander,
  Battle Mage and Storm Shaman 30, Knight 15, Cave Bear 20, Hydra and Dragon 5. Enemy-only units have it too, for later.
- **Sneaking:** a Sneak button (or hold Ctrl in first person). On the map walking costs 1.5 times the stamina and the meter fills at
  0.6; in a dungeon the player walks at half speed and it fills at 0.4.
- **Striking first** kills enemies before the battle. Its strength is a share of the army's power (4b.4.8), taken off the group
  as whole creatures, weakest first:

| | On the map | In first person |
|---|---|---|
| How | Click a group and reach it before its meter is full | Left click with the sword within 2.5 m, as often as you manage before the meter is full |
| Strength | 8% of the army's power, once | 3% of the army's power per hit, one hit every 0.7 s; each hit fills the meter by 0.12 |
| Afterwards | The battle starts with those who are left | The fight goes on in first person until the meter is full, then the battle starts with those who are left |

- Nobody left: no battle, and the full gold, XP and reward of a victory. Creatures killed first count for gold and XP either way.
- **Guards of passes, bosses and the castle** cannot be struck below half of their army. The castle and encounters have no meter.
- **First person:** enemies only see what is in front of them and not behind walls. They stand or walk a short round, look where they walk
  (today they always stare at the player), chase at half meter and go back when they lose the player.

| Number | On the map | In a dungeon |
|---|---|---|
| Notice range | 5 units | 9 m |
| Base fill | 0.40 per unit walked | 0.35 per second |
| Falls outside the range | 0.15 per unit walked | 0.15 per second |

### 4j.2 Enemies that move on the map

- A group has **movement points per day:** `8 + 2 * clamp(slowest MOV - 4, -2, 2)`, so 6 for Skeletons and 12 for Skirmishers. Terrain
  costs them the same as the party. Pointing at a group shows points left and full, its home, its meter and its threat.
- It moves **together with the party:** for each stamina point the party spends, a chasing group spends up to
  `slowest MOV of the group / slowest MOV of the army`. Wolves catch heavy armies, Skeletons do not.
- It **gives up** when the party is 8 units away, when it is 12 units from home, or when its points are used up. Then it walks home,
  and its meter empties.
- **End Day:** groups that are chasing first use the points they have left, then every group gets its full points. A group walking home arrives.
- **Guards** of passes do not leave their pass, and the 1.5 unit zone stays: nobody sneaks past a guard, but it can be struck first.
- Enemies still never grow (4c.5.3).
- Where a group is, its points, its meter and its losses are saved.

### 4j.3 The bigger map

- **Size:** 168 x 56 tiles, twice the land of today's 120 x 40, as `overworld_03`. Chosen by camilo on
  2026-12-25 (not 240 x 80).
- The story, the five regions, the fork, the guards and the castle stay (4d.3). Saves made on `overworld_02` keep playing on it.
- **Crossroads:** the road is no longer one line. Each region gets side roads and at least 3 crossroads, 15 or more in all. **An enemy
  group stands at each,** except at those next to the base.
- **Less open field without more walls** (camilo asked for less blocked land the same day): the fields fill with things to walk between.
  Villages, farms with hedges, ruins, camps, small woods, ponds, bridges. At least 70% of the map can be walked on, no point of it
  is more than 8 units from a place, group or landmark, and no bare grass is more than 8 tiles wide.
- **What stands on it, at least:**

| Kind | Today | New map |
|---|---|---|
| Dungeons and places to enter | 2 | 15 (3 per region) |
| Encounters | 15 | 15 |
| Guards of passes and the castle | 8 | 8 |
| Groups at crossroads | 0 | 13 |
| Roaming groups near roads and places | 0 | 15 |
| Landmarks (villages, farms, ruins) | 17 | 40 |

- **Trip:** the straight walk to the castle takes 10 to 12 days. Daily stamina stays at the 15 camilo asked for; it is not raised for the bigger map.

### 4j.4 Dungeons, towns and other places

- **15 places entered in first person:** in each region one **big** one with a big spell and two **small** ones with a lesser spell.
  The Old Crypt and the Ember Mine become two of the big ones.
- **Not only dungeons.** A place has a look: crypt, mine, cave, town street, tower, camp, ruin or burnt town. Outdoor looks have sky instead
  of a ceiling and house fronts, fences or rocks instead of walls. The rules inside are the same.
- **The placeholder puzzle,** in every place: **three switches** hidden in three rooms open the **treasure room**. The treasure is the
  chest with the spell. Behind it a door opens **a shortcut to the entrance**, from the inside only.
- **Small:** about 21 x 13 cells, 4 rooms, 1 or 2 fights. **Big:** about 41 x 31 cells, 8 to 10 rooms, 4 or 5 fights, the boss in front
  of the treasure room. In a big one one switch is behind a fight, one behind a locked side door that the second opens.
- **Kept for good:** switches, opened doors, the shortcut and the emptied chest. Beaten enemies come back when the party leaves
  before taking the treasure, and stay away afterwards. This replaces "entered again, a dungeon starts fresh" (4c.5.1).
- **Rewards:** the chest gives the fixed spell. Fights still give one rolled spell each (4d.5); the boss itself no longer gives the fixed one.

| Region | Big place (big spell) | Small places (lesser spells) |
|---|---|---|
| Green Fields | Old Crypt, crypt: War Song | Millbrook mill cellar, cave: Greater Mend. Bandit camp, camp: Quick Draw |
| Old Forest | The hollow tower, tower: Chain Lightning | Oakwarden ruin, ruin: Stone Skin. Wolf cave, cave: Haste |
| River Marsh | The sunken town, town street: Ruin | Stilt village, town street: Slow. Drowned chapel, crypt: Cripple |
| Ash Mountains | Ember Mine, mine: Healing Rain | Miners' camp, camp: Shatter. Watchtower, tower: Rally |
| Red Lands | The burnt town, burnt town: Firestorm | Red outpost, camp: War Fury. Broken abbey, ruin: Battle Hymn |

Names are `[PLACEHOLDER]`. Big spells are rare ones, lesser spells uncommon ones.

#### M28: A living overworld

- **M28-T1: Stealth, the meter and the first strike (rules only)**
  - Files: `src/core/notice_meter.gd` and `src/core/first_strike.gd` (new), `src/core/unit_type_data.gd`, `src/core/army.gd`,
    `src/core/rules_config.gd`, `data/rules/default_rules.tres`, `data/units/*.tres`, `tests/unit/test_stealth.gd`
  - Acceptance: everything in 4j.1 that needs no map or room, for both the map and dungeons: army stealth with the two worked examples,
    how the meter fills and falls, and what a strike leaves of an enemy army (guards and bosses keep half). No scene and no save
    changes; the next tasks call it. Tests (at most 5).
  - Model: **Opus 5.6 / high**. Deps: none.
- **M28-T2: Groups that chase and go home (rules and save)**
  - Files: `src/core/enemy_march.gd` (new), `src/core/overworld_state.gd`, `src/core/overworld_nav.gd`, `src/core/game_state.gd`,
    `src/core/save_system.gd`, `src/core/rules_config.gd`, `tests/unit/test_enemy_march.gd`
  - Acceptance: 4j.2 and the map half of 4j.1, on today's map: groups notice, chase, give up and go home while the party walks and on
    End Day; a full meter or a touch starts the battle; a strike comes before it; killing all of them wins without one. Everything
    comes out as events for the view. Guards still cannot be passed. Older saves load, with every group at home. Tests (at most 5).
  - Model: **Opus 5.6 / high**. Deps: M28-T1.
- **M28-T3: The chase on the map (what the player sees)**
  - Files: `src/scenes/overworld/overworld_view.gd`, `overworld_input.gd`, `src/scenes/overworld/notice_marker.gd` (new),
    `src/scenes/ui/overworld_hud.*`, `src/scenes/ui/army_screen.*`, `src/autoload/game_manager.gd`
  - Acceptance: groups walk while the party walks; the meter is over each group that has noticed something and is drawn over the
    filter; pointing at a group shows its movement points, home, threat and notice range; the path preview shows where a range is
    entered; Sneak button and the army's stealth; a short strike animation that says how many fell. One screenshot.
  - Model: **Sonnet 5.6 / medium**. Deps: M28-T2.
- **M28-T4: Switches, treasure room and shortcut, with one small and one big placeholder**
  - Files: `src/core/dungeon_data.gd`, `src/core/dungeon_state.gd`, `src/core/road_progress.gd`, `src/core/game_state.gd`,
    `src/core/save_system.gd`, `src/scenes/dungeon/dungeon_view.gd`, `src/scenes/dungeon/switch.gd`, `door.gd` and
    `treasure_chest.gd` (new), `data/dungeons/place_small.json`, `place_big.json` (new), `data/README.md`,
    `tests/unit/test_dungeon_puzzle.gd`
  - Acceptance: 4j.4 without the looks: new parts of the layout file (`switches`, `doors` and what opens them, `chest`, `shortcut`,
    `look`, `size`), a check on load that every place can be solved, use with E, an "x of 3 switches" text on the HUD, and what
    is kept for good in the save. Both placeholders can be played from entrance to treasure and back by the shortcut; the Old Crypt and the
    Ember Mine work as before until M28-T8. Tests (at most 5). One screenshot.
  - Model: **Opus 5.6 / high**. Deps: none.
- **M28-T5: Sneaking and striking in first person**
  - Files: `src/scenes/dungeon/encounter_trigger.gd`, `fp_controller.gd`, `dungeon_view.gd`, `src/scenes/dungeon/enemy_watch.gd` and
    `sword.gd` (new), `src/core/dungeon_state.gd`, `src/core/game_state.gd`, `src/core/save_system.gd`,
    `tests/unit/test_dungeon_strike.gd`
  - Acceptance: the first-person half of 4j.1: enemies look, walk their round, chase and go back; the meter runs in real time and stops at walls;
    Ctrl sneaks; a left click strikes and figures fall as their share of the group dies; the battle starts with those left, or not at
    all; losses are saved. The left click still captures a freed mouse first. Tests (at most 5). One screenshot.
  - Model: **Opus 5.6 / high**. Deps: M28-T1, M28-T4.
- **M28-T6: The land of the bigger map**
  - Files: `data/maps/overworld_03.json` (new), `tools/make_overworld.py` (new), `src/core/overworld_nav.gd` (speed only),
    `src/core/game_state.gd` (`DEFAULT_MAP_PATH`), `data/rules/default_rules.tres` (stamina), `src/scenes/overworld/terrain_view.gd`,
    `terrain_dressing.gd`, `overworld_camera.gd`, `data/README.md`, tests that name `overworld_02`
  - Acceptance: size, regions, roads, crossroads, walkable share and trip length of 4j.3, with today's places, guards and encounters moved
    to where the story needs them. The passes still cannot be walked around. The path preview follows the mouse without
    stutter (under 10 ms per path) and the map opens in under 3 seconds more than today. Old saves load on their old map. The tests of
    the road map check the new one. One picture of the whole map for camilo.
  - Model: **Opus 5.6 / high**. Deps: none. The size is settled: 168 x 56.
- **M28-T7: Looks for towns, towers, camps and caves**
  - Files: `src/scenes/dungeon/dungeon_look.gd`, `dungeon_view.gd` (ceiling and light only), `data/visuals/landmarks/`,
    `data/visuals/objects/` (entrances), `src/scenes/overworld/places/`
  - Acceptance: the 8 looks of 4j.4, chosen by `look` in the layout file and tried on both placeholders, each told apart at a glance with
    "Wet ink"; outdoor looks have sky and daylight. An entrance on the map for each look. Simple models and existing packs only, colors
    from the palette. One contact sheet.
  - Model: **Sonnet 5.6 / medium**. Deps: M28-T4.
- **M28-T8: The 5 big places**
  - Files: `data/dungeons/` (5 files, the Old Crypt and the Ember Mine among them), `tests/unit/test_dungeon_content.gd`
  - Acceptance: the big column of 4j.4, each with its own layout and enemies that fit its region, solvable, with its spell in the chest.
    Each was walked through once from entrance to treasure.
  - Model: **Sonnet 5.6 / medium**. Deps: M28-T4, M28-T7.
- **M28-T9: The 10 small places**
  - Files: `data/dungeons/` (10 new files)
  - Acceptance: the small column of 4j.4, as in M28-T8. At least four different room plans, so they do not feel like one place ten times.
  - Model: **Sonnet 5.6 / medium**. Deps: M28-T4, M28-T7.
- **M28-T10: Fill the map**
  - Files: `data/maps/overworld_03.json`, `tools/make_overworld.py`, `data/visuals/landmarks/`, `tests/unit/test_road_map.gd`
  - Acceptance: everything in the table of 4j.3 stands on the map: 15 entrances, a group at each crossroads, roaming groups, landmarks with a
    name and a line of text each. The rules for open field hold, checked by the tool. No roaming group reaches the base or a guard's
    pass. One picture of each region.
  - Model: **Opus 5.6 / high**. Deps: M28-T2, M28-T6, M28-T8, M28-T9.
- **M28-T11: Balance the bigger world**
  - Files: `tools/simulate_run.gd`, `data/rules/`, `data/maps/overworld_03.json`, `data/dungeons/`, `docs/balance.md`
  - Acceptance: the simulated player also meets chasing groups, strikes first and visits a mix of places. 40% to 70% of 200 runs win,
    neither route more than 15 points ahead; visiting all 15 places helps but is not needed; a new game's army beats or
    escapes every group of the Green Fields. New target for the day of reaching Veyra written down.
  - Model: **Opus 5.6 / high**. Deps: M28-T3, M28-T5, M28-T10.
- **M28-T12: Play it all once**
  - Acceptance: one game from the start to Veyra through the real scenes with real input, with a chase escaped, a group sneaked past,
    a group killed by strikes on the map and in first person, a big and a small place solved, and a save loaded in the middle of a chase. What breaks is fixed.
  - Model: **Opus 5.6 / high**. Deps: M28-T11.

Side by side: **T1, T4 and T6 start right away.** After T1: T2. After T4: T5 and T7 (T7 only touches ceiling and light in
`dungeon_view.gd`; the second to merge resolves). After T2: T3. After T7: T8 and T9 together. Then T10, T11 and T12 one after another.
T2 and T4 both change `game_state.gd` and `save_system.gd`: keep the changes in separate functions and merge `main` before the PR.

---

## 4k. Enemy commanders (M29)

Asked for by camilo on 2026-12-25: "I want enemy commanders with a limited amount of spells and passives that are visible on inspect."

- An enemy commander is a unit of its own kind (`enemy_commander`): one person, on the field with its army, two actions a turn.
- **Spells:** at most 3, each with a fixed number of casts per battle, one cast a turn, no energy. They are abilities whose size comes from
  the commander's MAG. **Passives:** at most 3, counting its special trait; most of them reach the whole army.
- A commander stays behind its army: it only attacks when it gains more than it loses, and advances when it is alone.
  When it falls, its passives and spells are gone; the rest of its army fights on.
- **Inspecting:** in battle, pointing at it shows its passives and spells with the casts left, and the stat sheet (Alt + right click)
  has their full text and numbers. On the map, pointing at the group shows who leads it and what they know.
- Who has one: the seven guards of the passes, the bosses of the big places and Veyra (Lord Corvane). Names are titles, so one type can lead
  more than one army. Saved games keep the armies they were made with.
- Not part of this: hiding a commander's spells behind an intel resource (see `IDEAS.md`).

#### M29: Enemy commanders

- **M29-T1: Enemy commanders with spells and passives**
  - Files: `src/core/` (`ids`, `unit_type_data`, `trait_rules`, `battle_state`, `battle_cards`, `battle_ai`, `unit_sheet`), `data/units/`, `data/abilities/`,
    `data/traits/`, `data/maps/overworld_03.json` through `tools/make_overworld.py`, `data/dungeons/`, stat sheet, unit panel, map tooltip
  - Acceptance: the armies above have a commander that casts its spells, never more often than it may; its passives work and end when it
    falls; both can be read in battle and on the map. Win rate of simulated runs stays near what it was. At most 5 new tests, one screenshot.
  - Model: **Opus 5.6 / high**. Deps: hex battles (PR #163), power rating (PR #164).

---

## 4l. Hero classes and minibosses (M30)

Asked for by camilo on 2026-12-25: five classes of heroes with ranks "like wizard, high wizard, arch wizard, high arch wizard, draconic
wizard", draconic names for the other strongest powers, and three minibosses made like the heroes but multiclass. Numbers are [PLACEHOLDER].

- **Classes:** Knight, Wizard, Cleric, Ranger, Rogue. Each has five ranks: the plain name, High, Arch, High Arch, Draconic. A hero keeps their own name
  and has one class: Bastian Knight, Iria and Oru Wizard, Odell Cleric, Wren Ranger, Pim Rogue.
- **Ranks** come with the hero's own XP (0, 600, 3,000, 9,000, 20,000). Heroes who fight get the whole XP of a victory, the others half. Every rank raises
  stats; Arch brings the power of the class, Draconic its ultimate, both with the whole MAG:

  | Class | Power (Arch) | Ultimate (Draconic) |
  |---|---|---|
  | Knight | Battle Oath | Draconic Bulwark |
  | Wizard | Arcane Bolt | Draconic Fire |
  | Cleric | Lasting Light | Draconic Blessing |
  | Ranger | Splitting Arrow | Draconic Volley |
  | Rogue | Poisoned Blade | Draconic Ambush |

- **Names:** the rare tier 3 spells and the two last abilities of the hidden skill tree are called Draconic too. Only their names changed, not their ids.
- **Minibosses:** enemy commanders (4k) with two classes at fixed ranks, so their stats and spells come from the same files as the heroes'.

  | Miniboss | Classes | Where |
  |---|---|---|
  | Captain Harl, the old leader of the Company | Arch Knight and Arch Rogue | encounter `old_captain` |
  | General Varga, sent to end the rebellion | High Arch Knight and High Arch Ranger | L3 |
  | Chancellor Merrin, outside the castle | Draconic Wizard and Arch Cleric | L4 |

- The commander (Jan) has no class: Jan grows by level-ups.

---

## 5. Later (not in the skeleton)

Final (custom) sound and music, custom art, town and shop, card rewards and deck building,
real stat/damage design, story and names, hex grid (if chosen), more AI, controller support, settings menu (beyond the
volume sliders of M21-T2), exports.

---

## 6. Session log

Moved out of the repo on 2026-12-18 (camilo). The progress tracker `/mnt/project-files/roadmap/ROADMAP.md`
holds the session log and which tasks are done.
