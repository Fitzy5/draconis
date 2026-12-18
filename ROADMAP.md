# ROADMAP: Game skeleton (working title: "Project Placeholder")

> This file is the project's memory. Every work session starts by reading it, and ends by updating the
> checkboxes and the **Session log** at the bottom. Names, lore and numbers marked `[PLACEHOLDER]`
> are temporary and will be redesigned later.

---

## 0. How to use this file (read first, every session)

1. Open this file. Find the **first unchecked task** whose dependencies are all checked.
2. Read that task's **Goal**, **Files** and **Acceptance**. Do only that task.
3. Use the **model and effort** listed for the task. If a lower model is in use, stop and say so instead of starting.
4. Work on a branch named after the task (`m2-t3-attack-resolution`). One task = one branch = one PR.
5. A task is done only when **every acceptance check passes** and the PR is merged. Then tick the box and
   add one line to the Session log.
6. If you hit a rate limit mid-task: commit work in progress with the message `WIP M2-T3: <what is left>`
   and write what is left in the Session log. The next session resumes from that note.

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

| Work type | Model | Effort |
|---|---|---|
| Architecture, core rules (combat, cards, turns, initiative, save format), AI, anything with tricky state | **Opus** | **high** |
| Scene wiring, UI, cameras, input, data entry, CI config | **Sonnet** | **medium** |
| Renames, typo fixes, number tweaks, ticking checkboxes | **Haiku** | low |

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

- [x] **M0-T1: Create Godot project and folder layout**
  - Goal: Empty Godot 4 project that opens and runs a blank main scene; folder layout from section 3.
  - Files: `project.godot`, `src/scenes/main_menu.tscn`, `.gitignore`, `README.md`
  - Acceptance: `godot --headless --path . --quit` exits with code 0; running the project shows the main menu
    placeholder with a "New Game" button (does nothing yet). Godot version written in README.
  - Model: Sonnet / medium. Deps: none.
- [x] **M0-T2: Add GUT and a first passing test**
  - Goal: Headless test runner works.
  - Files: `addons/gut/`, `.gutconfig.json`, `tests/unit/test_sanity.gd`
  - Acceptance: the headless test command in section 0 runs, reports 1 passing test, exits 0. Changing the
    test to fail makes the command exit non-zero (prove it in the PR, then revert).
  - Model: Sonnet / medium. Deps: M0-T1.
- [x] **M0-T3: CI on GitHub Actions**
  - Goal: Tests run on every push and PR.
  - Files: `.github/workflows/tests.yml`
  - Acceptance: a PR shows a green check from this workflow; a deliberately failing commit on a test branch shows red.
  - Model: Sonnet / medium. Deps: M0-T2.
- [x] **M0-T4: CLAUDE.md**
  - Goal: Any future session follows the rules automatically.
  - Files: `CLAUDE.md`
  - Acceptance: it tells the reader to open ROADMAP.md first, repeats the shortcut rules and the test command.
  - Model: Haiku / low. Deps: M0-T1.

### M1: Core rules (pure logic, tested)

- [x] **M1-T1: Architecture skeleton for `src/core`**
  - Goal: Define class names, public methods and data flow for all core classes (stubs are allowed **only in this task**,
    each marked `# STUB M1-T1`), plus data file format for units, cards and enemies.
  - Files: `src/core/*.gd` (signatures), `docs/architecture.md`, `data/README.md`
  - Acceptance: project loads with no script errors (`godot --headless --path . --quit` exits 0);
    `docs/architecture.md` describes each class, who owns what state, and how scenes talk to core.
    Later tasks must remove every `# STUB M1-T1` they touch.
  - Model: **Opus / high**. Deps: M0-T2.
- [x] **M1-T2: Seeded RNG**
  - Files: `src/core/rng.gd`, `tests/unit/test_rng.gd`
  - Acceptance: same seed gives the same sequence of 1000 rolls; `d20()` is always 1..20 and hits every value
    over 10,000 rolls; `chance(0.9)` over 10,000 rolls is within 88%–92%.
  - Model: Sonnet / medium. Deps: M1-T1.
- [x] **M1-T3: Stats, unit state and data loading**
  - Files: `src/core/stats.gd`, `src/core/unit_state.gd`, `data/heroes/*.tres`, `data/enemies/*.tres`, `tests/unit/test_units.gd`
  - Acceptance: the 6 heroes and 4 enemies load from data with the stats in section 2; taking damage
    lowers HP and never below 0; HP 0 sets `is_down`; stat modifiers (from buffs) add on top of base stats and
    are removed cleanly.
  - Model: **Opus / high**. Deps: M1-T2.
- [x] **M1-T4: Damage formula**
  - Files: `src/core/damage.gd`, `tests/unit/test_damage.gd`
  - Acceptance: tests with a fixed seed check exact numbers for: physical hit, fire vs weak (1.5x), ice vs resist (0.5x),
    crit, miss, minimum damage 1, ranged-adjacent half damage. At least 8 distinct cases with hand-calculated
    expected values written in comments.
  - Model: **Opus / high**. Deps: M1-T3.
- [x] **M1-T5: Initiative and round order**
  - Files: `src/core/initiative.gd`, `tests/unit/test_initiative.gd`
  - Acceptance: with fixed rolls, order is correct; each tie-break rule has its own test; downed units are skipped;
    a unit that goes down mid-round loses its remaining turn; a new round re-rolls.
  - Model: **Opus / high**. Deps: M1-T3.
- [x] **M1-T6: Status effects (buffs/debuffs)**
  - Files: `src/core/status_effects.gd`, `tests/unit/test_status_effects.gd`
  - Acceptance: a +5 ATK for 2 rounds buff applies, lasts exactly 2 of the owner's turns, then is gone;
    stacking two buffs of the same kind refreshes duration instead of doubling (placeholder rule);
    Defend expires at the unit's next turn.
  - Model: **Opus / high**. Deps: M1-T3.

### M2: Combat logic (no graphics yet)

- [x] **M2-T1: Grid and pathfinding**
  - Files: `src/core/grid.gd`, `src/core/pathfinding.gd`, `tests/unit/test_grid.gd`
  - Acceptance: grid of any size (10x8 overworld, 6x5 dungeon) with blocked tiles; A* finds shortest path;
    reachable tiles respect MOV and occupied tiles; units cannot end on an occupied tile; range check works for range 1 and 4.
  - Model: **Opus / high**. Deps: M1-T1.
- [x] **M2-T2: Combat state machine**
  - Files: `src/core/combat_state.gd`, `tests/unit/test_combat_state.gd`
  - Acceptance: states `setup → round_start → unit_turn → round_end → … → victory/defeat`;
    actions `move`, `attack`, `defend`, `wait` validated (illegal move/attack returns an error and changes nothing);
    each unit acts once per round; emits signals/events for every change (for the view to animate).
  - Model: **Opus / high**. Deps: M1-T4, M1-T5, M1-T6, M2-T1.
- [x] **M2-T3: Simple enemy AI**
  - Files: `src/core/enemy_ai.gd`, `tests/unit/test_enemy_ai.gd`
  - Acceptance: melee enemy moves toward the nearest hero and attacks if adjacent; ranged enemy attacks from range
    and steps away if adjacent; AI never issues an illegal action (check over 200 random seeded battles).
  - Model: **Opus / high**. Deps: M2-T2.
- [x] **M2-T4: Full simulated battle test**
  - Files: `tests/unit/test_battle_sim.gd`
  - Acceptance: 6 heroes (also driven by AI for the test) vs 6 enemies, 100 seeds; every battle ends in
    victory or defeat within 50 rounds; no unit acts while down; HP never negative; total log is reproducible per seed.
  - Model: **Opus / high**. Deps: M2-T3.

### M3: Cards

- [x] **M3-T1: Card collection, equipped loadout, combat deck, energy**
  - Files: `src/core/card_collection.gd`, `src/core/deck.gd`, `data/cards/*.tres`, `tests/unit/test_deck.gd`
  - Acceptance: adding a looted card puts it in the collection and (for now) in `equipped`; the combat deck is built
    only from `equipped` (test: un-equip a card manually and it never appears in battle); draw 5 per round, 3 energy per round; reshuffle when draw pile empty; card count is conserved
    (draw + hand + discard = deck size, checked after every step in a 30-round test); cannot play a card without enough energy.
  - Model: **Opus / high**. Deps: M1-T1.
- [x] **M3-T2: Card effects and arena restrictions**
  - Files: `src/core/card_effects.gd`, `data/cards/*.tres`, `tests/unit/test_card_effects.gd`
  - Acceptance: each of the 6 starter effects has a test showing the exact change to the target;
    a card with `allowed_arenas = [overworld]` is rejected in a dungeon battle; same for unit abilities.
  - Model: **Opus / high**. Deps: M3-T1, M2-T2.
- [x] **M3-T3: Cards inside the combat loop**
  - Files: `src/core/combat_state.gd`, `tests/unit/test_combat_cards.gd`
  - Acceptance: player can play cards during any hero's turn; energy refills and hand redraws at round start;
    battle sim from M2-T4 runs with a simple "play the first affordable card" policy on 100 seeds without errors.
  - Model: **Opus / high**. Deps: M3-T2.

### M4: Combat scene (3D, playable)

- [x] **M4-T1: Battle arena scene and grid rendering**
  - Files: `src/scenes/combat/combat.tscn`, `combat_view.gd`, `grid_view.gd`
  - Acceptance: scene builds a 3D tile grid from `CombatState`; units appear as coloured capsules (blue heroes, red enemies)
    with name labels; scene test loads it headless with a given state and checks one node per unit and per tile.
  - Model: Sonnet / medium. Deps: M3-T3.
- [x] **M4-T2: Free combat camera**
  - Files: `src/scenes/combat/combat_camera.gd`
  - Acceptance: in the running game, WASD pans, right-drag rotates, mouse wheel zooms with min/max limits,
    camera cannot go below the floor; a key resets the view.
  - Model: Sonnet / medium. Deps: M4-T1.
- [x] **M4-T3: Selecting, moving and attacking with the mouse**
  - Files: `src/scenes/combat/combat_input.gd`, `tests/scene/test_combat_input.gd`
  - Acceptance: active hero's reachable tiles are highlighted; click a tile = move along the path (animated);
    attackable enemies highlighted; click = attack with a floating damage number; illegal clicks do nothing.
    Scene test simulates a click on a reachable tile and checks the unit's grid position changed in `CombatState`.
  - Model: Sonnet / **high** (input bugs are easy to fake). Deps: M4-T1.
- [x] **M4-T4: Combat HUD: turn order, HP bars, card hand**
  - Files: `src/scenes/ui/turn_order_bar.tscn`, `card_hand.tscn`, `unit_panel.tscn`
  - Acceptance: turn order bar matches `initiative` order and updates when a unit goes down; hand shows 5 cards
    with cost; cards the player can't afford or that are blocked by the arena are greyed out; dragging/clicking a card
    onto a valid target applies it. Scene test plays one card and checks energy and the target stat changed.
  - Model: Sonnet / medium. Deps: M4-T3.
- [x] **M4-T5: Enemy turns, victory and defeat screens**
  - Files: `src/scenes/combat/combat_view.gd`, `src/scenes/ui/combat_result.tscn`
  - Acceptance: enemies act on their turns with visible movement; when all enemies are down a victory panel shows
    with XP/gold placeholder; party wipe shows defeat. A test scene `combat_sandbox.tscn` lets you start a battle
    directly from the editor (F6).
  - Model: Sonnet / medium. Deps: M4-T4.

### M5: Overworld

- [x] **M5-T1: Overworld state (logic)**
  - Files: `src/core/overworld_state.gd`, `tests/unit/test_overworld.gd`
  - Acceptance: tile map with terrain costs; party moves along a path and spends stamina; cannot move with
    insufficient stamina (path is cut at the last affordable tile); End Day refills stamina and eats food;
    starvation damage applies; picking up a resource pile adds to resources and removes the pile.
  - Model: **Opus / high**. Deps: M1-T1.
- [x] **M5-T2: 3D overworld map and tilted camera**
  - Files: `src/scenes/overworld/overworld.tscn`, `overworld_view.gd`, `overworld_camera.gd`, `data/maps/overworld_01.*`
  - Acceptance: 40x40 placeholder map renders (coloured tiles by terrain, simple boxes for objects);
    tilted top-down camera pans with WASD/edge scroll and zooms; camera follows the party when it moves.
  - Model: Sonnet / medium. Deps: M5-T1.
- [x] **M5-T3: Party movement and HUD**
  - Files: `src/scenes/overworld/overworld_input.gd`, `src/scenes/ui/overworld_hud.tscn`
  - Acceptance: click a tile = path preview showing cost (green reachable today, red not); second click moves;
    HUD shows stamina, day number, Gold/Food/Wood; End Day button works. Scene test clicks a tile and checks
    party position and stamina in `OverworldState`.
  - Model: Sonnet / medium. Deps: M5-T2.
- [x] **M5-T4: Encounters: overworld to combat and back**
  - Files: `src/autoload/scene_router.gd`, `src/autoload/game_manager.gd`, `src/core/game_state.gd`
  - Acceptance: walking into an enemy group opens combat (arena = overworld, 10x8 grid) with those enemies and the
    current party HP; after victory you return to the same overworld spot, the enemy group is gone, hero HP carries over,
    loot added (gold and 1 to 2 random cards into the collection); defeat goes to the game over screen (reload from save). Test: run the handoff with a forced victory and check `GameState`.
  - Model: **Opus / high** (state handoff is where bugs hide). Deps: M4-T5, M5-T3.

### M6: Dungeons

- [x] **M6-T1: Dungeon state and first-person controller**
  - Files: `src/core/dungeon_state.gd`, `src/scenes/dungeon/dungeon.tscn`, `fp_controller.gd`, `data/dungeons/dungeon_01.*`
  - Acceptance: entering a dungeon entrance on the overworld loads a 3-room placeholder dungeon; WASD + mouse look,
    collision with walls; exit tile returns to the overworld at the entrance.
  - Model: Sonnet / medium. Deps: M5-T4.
- [x] **M6-T2: Dungeon encounters with transition**
  - Files: `src/scenes/dungeon/encounter_trigger.gd`, `src/scenes/ui/transition.tscn`
  - Acceptance: touching an enemy (or entering its zone) plays a short transition effect and opens combat with
    arena = dungeon and a 6x5 grid; after victory you return to the exact dungeon position and that enemy is gone.
  - Model: Sonnet / **high**. Deps: M6-T1.
- [x] **M6-T3: Arena restrictions in play**
  - Files: `data/cards/*.tres`, `data/abilities/*.tres`, `tests/scene/test_dungeon_restrictions.gd`
  - Acceptance: at least 2 cards and 1 ability are overworld-only; in a dungeon battle they are greyed out and
    cannot be played (test tries and confirms state unchanged).
  - Model: Sonnet / medium. Deps: M6-T2, M4-T4.

### M7: Save and load

- [x] **M7-T1: Save format and serializer**
  - Files: `src/core/save_system.gd`, `src/core/game_state.gd`, `tests/unit/test_save.gd`
  - Acceptance: `GameState` (party, HP, card collection and equipped list, resources, stamina, day, overworld objects removed/remaining,
    current location incl. dungeon position, RNG seed/state) saves to `user://saves/slot_N.json` with a `version` field;
    round-trip test: save → load → every field equal; loading a file with a missing field uses defaults; corrupt
    file returns an error instead of crashing.
  - Model: **Opus / high**. Deps: M6-T2.
- [x] **M7-T2: Save/load UI**
  - Files: `src/scenes/ui/save_load_menu.tscn`, `src/scenes/ui/pause_menu.tscn`
  - Acceptance: Esc opens pause menu with Save / Load / Quit; 3 slots showing day and timestamp; save on the overworld,
    move, load → party is back where it was with the same resources. Saving during combat is disabled (placeholder rule).
  - Model: Sonnet / medium. Deps: M7-T1.

### M8: Game loop shell

- [x] **M8-T1: Main menu, new game, game over**
  - Files: `src/scenes/main_menu.tscn`, `src/scenes/ui/game_over.tscn`
  - Acceptance: New Game starts the overworld with the 6-hero starter party and 10 starter cards; Continue loads the newest save
    (hidden if none); Game Over (party wipe) offers Load Last Save and Main Menu. A simple Cards screen lists the collection.
  - Model: Sonnet / medium. Deps: M7-T2.
- [x] **M8-T2: End-to-end smoke test**
  - Files: `tests/scene/test_smoke.gd`
  - Acceptance: one automated test runs: new game → move party → overworld battle (auto-played) → enter dungeon →
    dungeon battle → exit → save → load → state matches. Runs headless in CI.
  - Model: **Opus / high**. Deps: M8-T1.

---

## 5. Later (not in the skeleton)

Real art and animation, sound, town and shop, levelling and XP curve, card rewards and deck building,
real stat/damage design, story and names, hex grid (if chosen), more AI, controller support, settings menu, exports.

---

## 6. Session log

Add one line per session: date, task, result, what is left.

- 2026-12-16: Roadmap written.
- 2026-12-16: Updated with camilo's answers: party of 6, looted/equipped cards (no limit yet), Gold/Food/Wood with daily stamina, wipe = reload save.
- 2026-12-16: Repo `Fitzy5/draconis` created; ROADMAP.md pushed as the first commit. Next: M0-T1.
- 2026-12-16: M0-T1 done in PR #1: Godot 4.8-stable pinned; headless `--quit` exits 0; main menu scene loads with New Game button (checked by script). Box ticks when the PR merges and the in-window menu is confirmed on Windows.
- 2026-12-16: M0-T1 confirmed: camilo opened the project in Godot 4.8 on Windows (needed administrator rights once). Box ticked. Next: M0-T2.
- 2026-12-16: M0-T3 done and merged (PR #4): tests run on every push and PR in GitHub Actions. Its tick missed main, so it is ticked here.
- 2026-12-16: M0-T4 done: `CLAUDE.md` added with the start procedure, resume procedure, shortcut rules and test command. Next: M1-T1.
- 2026-12-16: M1-T1 done: 26 core classes in `src/core` (data formats, `Content`/`DataCatalog` loading, `ActionResult`, `CombatAction` real and tested; rules stubbed as `# STUB M1-T1 -> <task>`), `docs/architecture.md`, `data/README.md`, `data/rules/default_rules.tres`; 26 new GUT tests pass headless. Next: M1-T2 (`grep -rn "STUB M1-T1" src/` lists what each task must replace).
- 2026-12-16: M1-T2 done: `Rng` in `src/core/rng.gd` implemented (seed, state save/restore, roll, d20, chance, range_float, shuffle); 13 new GUT tests in `tests/unit/test_rng.gd`, 39 total pass headless on Godot 4.8. Next: M1-T3.
- 2026-12-16: M1-T3 done: `UnitState` implemented (HP, down, stat modifiers by source, battle copies); 6 heroes in `data/heroes/` and 4 enemies in `data/enemies/` with a new placeholder "Starting stats" table in section 2; 29 new GUT tests in `tests/unit/test_units.gd`, 68 total pass headless on Godot 4.8. `Stats` needed no change. Next: M1-T4.
- 2026-12-16: M1-T4 done: `Damage.roll_attack` and `expected_damage` implemented in `src/core/damage.gd` (all numbers from `data/rules/default_rules.tres`; roll order hit, variance, crit; a miss uses one roll); 25 new GUT tests in `tests/unit/test_damage.gd` with 16 hand-calculated seeded cases (physical, fire weak, ice resist, lightning weak, two crits, melee miss, ranged-only miss, min damage from negative raw and from rounding to 0, ranged adjacent half, melee adjacent not halved, all modifiers together, power scaling, buffs and Defend count), 93 total pass headless on Godot 4.8. Next: M1-T5.
- 2026-12-16: M1-T5 done: `Initiative` implemented in `src/core/initiative.gd` (`start_round` rolls die from rules + SPD with modifiers for living units in unit id order, `sort_order` with total > SPD > hero > lower id, `next_unit` skips units that are down or gone, `remaining`, new `is_round_over`); 33 new GUT tests in `tests/unit/test_initiative.gd` (fixed-roll sorts, one test per tie-break, seeded rounds with rolls in comments, down at round start, down mid-round, re-roll each round, bad input), 126 total pass headless on Godot 4.8. Next: M1-T6.
- 2026-12-17: M1-T6 done: `StatusEffects` implemented in `src/core/status_effects.gd` (`apply` for N of the owner's turns, same kind refreshes with the new values and the longer duration instead of stacking [PLACEHOLDER], `apply_defend` with `defend_multiplier` on DEF and RES until the owner's next turn, `on_owner_turn_start` removes expired effects then counts the turn and returns the kinds removed, `remove`, `clear`, `get_turns_left`, owner check); an effect for N turns covers the owner's next N turns, so +5 ATK for 2 is on for turns 1 and 2 and gone at turn 3; 37 new GUT tests in `tests/unit/test_status_effects.gd` (acceptance cases, seeded initiative battle, refresh rules, debuffs, Defend vs damage, clear, bad input), 163 total pass headless on Godot 4.8. M1 is complete. Next: M2-T1.
- 2026-12-17: M2-T1 done: `Grid` (bounds, walls, tile costs, 4-side neighbours, Manhattan distance, new `is_in_range` for attack range, `tiles_in_range`) and `Pathfinding` (A* `find_path` with deterministic tie-breaks and an optional `no_stop` so no path ends on an ally, `path_cost`, Dijkstra `reachable_tiles` where allies can be passed but not ended on and enemies block) implemented; one grid class for both arenas (10x8 overworld, 6x5 dungeon from rules data). 50 new GUT tests in `tests/unit/test_grid.gd` (hand-drawn maps, weighted detours, real MOV/RNG from hero data, A* and reachable costs checked against a slow relaxation search on 70 seeded random maps, bad input), 213 total pass headless on Godot 4.8. Note: GUT skips a test file that fails to parse and still exits 0, so check the script count. Next: M2-T2 (needs M1-T4, M1-T5, M1-T6, M2-T1: all done).
- 2026-12-17: M3-T1 done: `CardCollection` (instance ids never reused, `add_card` auto-equips [PLACEHOLDER], `equip`/`unequip`/`remove_card`, `get_equipped_ids`) and `Deck` (`build` from equipped only, seeded shuffle, `start_round` draws `hand_size` 5 and sets `energy_per_round` 3 with no carry-over, reshuffle on empty draw pile even mid-draw, `spend` refuses not-in-hand and not-enough-energy without changes) implemented; six starter cards in `data/cards/` with a new "Starter cards" table in section 2; 34 new GUT tests in `tests/unit/test_deck.gd` (un-equipped card never drawn over 30 rounds, conservation after every step of a 30-round battle on 3 seeds), 247 total pass headless on Godot 4.8 after merging M2-T1. Next: M2-T2.
- 2026-12-17: M5-T1 done: `OverworldState` implemented in `src/core/overworld_state.gd` (map from terrain with costs from `default_rules.tres`, `place_party`, `add_object`, `preview_path`, `move_party` cut at the last affordable tile with step events, resource piles collected on arrival, `pick_up`, `end_day` refilling stamina to 20, eating 1 food per living hero and applying 10% max HP starvation, `add_resource`); paths through M2-T1's `Grid` and `Pathfinding` with map objects as impassable unless they are the target; 58 new GUT tests in `tests/unit/test_overworld.gd` (hand-calculated path costs, cuts, objects, piles, food and starvation for the 6-hero party, numbers from data), 221 total pass headless on Godot 4.8. Next for the overworld: M5-T2.
- 2026-12-17: M5-T2 done: `data/maps/overworld_01.json` (40x40, letter rows + object list, all 5 terrains and object types, every object reachable from the party start), `OverworldMapData` (`src/core/overworld_map_data.gd`: reads the file, rejects bad files with `errors`, fills an `OverworldState`), `overworld.tscn` + `OverworldView` (terrain as coloured MultiMesh blocks per terrain, boxes for objects and the party, party marker walks `party_step` events) and `OverworldCamera` (tilted 55 degrees, WASD/arrows/edge-scroll pan, Q/E and middle-drag rotate, wheel zoom, bounds, follows the party marker, manual pan stops following). Click-to-move in the view is TEMPORARY for trying the follow camera; M5-T3 replaces it. 20 new GUT tests in `tests/unit/test_overworld_map.gd`, 323 total pass headless on Godot 4.8 via `tools/run_tests.sh` (12 scripts); scene loads headless and was rendered once under xvfb. Overworld already used M2-T1 `Grid`/`Pathfinding` (PR 14), so no duplicate pathfinding was left to remove. Next: M5-T3.
- 2026-12-17: M5-T3 done: `OverworldInput` (`src/scenes/overworld/overworld_input.gd`) replaces the temporary click-to-move: first click previews the path (green steps paid by today's stamina, red beyond, `Cost N` label), second click on the same tile moves, another tile moves the preview, right click/Esc cancels. `OverworldHud` (`src/scenes/ui/overworld_hud.tscn/.gd`) shows day, stamina, Gold/Food/Wood, a feedback line and the End Day button (food, next day, stamina refill via `OverworldState.end_day`). `OverworldView` gained `party`, `state_changed`, `end_day()` and `show_preview()`; the try-out map got an optional `start_resources` (read by `OverworldMapData`, food 18) so End Day does not starve the party at once. 10 new tests (scene: `tests/scene/test_overworld_input.gd`, plus one in `test_overworld_map.gd`; the old follow-camera test now uses two clicks), 333 total pass headless on Godot 4.8 via `tools/run_tests.sh` (13 scripts); rendered once under xvfb with a preview on screen. Next: M5-T4 (Opus/high).
- 2026-12-17: M2-T2 done: `CombatState` implemented (setup builds the grid from the arena, copies heroes, places both sides; phases SETUP → ROUND_START → UNIT_TURN → ROUND_END → … → VICTORY/DEFEAT with the phase set before its event; move/attack/defend/wait validated with no change, no event and no roll on an illegal request; one turn per living unit per round through `Initiative`; statuses counted at turn start and cleared at the end; every change logged, signalled and returned). `setup` now returns bool and `start` an `ActionResult`. 41 new GUT tests in `tests/unit/test_combat_state.gd` (phase sequence, hand-calculated damage/defend numbers, every illegal move/attack checked against a full state snapshot, 20 seeds of random illegal requests, 10 seeded whole battles with one turn per unit per round), 374 total pass headless on Godot 4.8 after merging main (M5-T2, M5-T3). Next: M2-T3 (enemy AI) and M3-T2 (card effects) both unblocked.
- 2026-12-17: M2-T3 done: `EnemyAI.choose_actions` implemented (stateless, no dice; optional MOVE from `get_reachable_tiles`, then ATTACK by the `get_attack_targets` range rule from the new tile, else DEFEND). Melee attacks in place when adjacent, else moves toward the nearest hero by walking distance (backward Dijkstra around walls and foes, allies passable). Ranged shoots from range in place, steps away when adjacent (cheapest safe tile it can shoot from, else any safe tile), stays adjacent only when boxed in; prefers non-adjacent targets, then lowest HP. `resolve_profile` lets heroes be AI-driven (for M2-T4). 23 new GUT tests in `tests/unit/test_enemy_ai.gd` (hand-worked moves/targets/damage, walls, allies, modifiers, error cases, and 200 random seeded battles on both arenas with walls and MOV/RNG modifiers: 7529 AI actions, none rejected, every plan checked against CombatState's queries and its profile), 397 total pass headless on Godot 4.8. Next: M2-T4 (full simulated battle test).
- 2026-12-17: M3-T2 done: `CardEffects` implemented (`is_allowed_in_arena`, `valid_targets`, `can_play`/`apply` for cards on a hero's turn, `can_use_ability`/`use_ability`, `effect_damage` = X * resistance, at least `min_damage`, nothing rolled); new `EffectData` base class shared by `CardData` and new `AbilityData` (`UnitData.abilities`, new `CombatAction.ABILITY` that ends the turn); arena checked before target and rejected with `arena_blocked`, changing nothing. Settled the M1-T6 placeholder: card and ability effects now last N rounds counting the current one (`StatusEffects.apply_for_rounds`/`on_round_end`, removed by `CombatState` when a round ends), so Rally no longer carries into the player's next turn. `CombatState.deck` added (null until M3-T3). 41 new GUT tests in `tests/unit/test_card_effects.gd` (exact change for each of the 6 starter cards, overworld-only card and ability rejected in a dungeon battle) and 6 round-rule tests in `test_status_effects.gd`, 444 total pass headless on Godot 4.8 via `tools/run_tests.sh` (16 scripts) after rebasing on main (M2-T3). Note for M3-T3: a card that downs the last enemy does not end the battle by itself (victory is checked when a turn ends), so `play_card` should check it. Next: M3-T3.
- 2026-12-17: M2-T4 done: `tests/unit/test_battle_sim.gd` plays 6 heroes vs 6 enemies, every unit driven by `EnemyAI` with its own profile, real rules, 100 seeds on the overworld and 100 more in the dungeon; the seed picks hero order, enemy mix and up to 4 walls. A `BattleWatcher` on `event_added` checks every event live (no unit acts or is hit after going down, HP 0..max and down exactly at 0, one turn per living unit per round, moves within MOV, no shared tiles, battle_ended once and last with the right side standing); before every turn a downed unit tries WAIT/ATTACK/MOVE and must get `unit_down` with no event and no roll. Each seed is played twice and the logs must match event for event; all 100 logs differ. Every battle ends within 50 rounds (overworld avg 4.9, max 8; dungeon avg 4.2, max 7). No engine bugs found; 8 watcher self-tests prove each check fires, and 3 deliberate code breakages (downed units keep turns, negative HP, a global `randi()` in initiative) each made it fail. Balance note: heroes won all 200 battles (party HP 172 vs at most 144 for 6 enemies) [PLACEHOLDER numbers]. 455 tests pass headless on Godot 4.8 (after merging M3-T2). Next: M3-T3 (cards inside the combat loop).
- 2026-12-17: M3-T3 done: `CombatState.Setup` takes the party's `collection` and the card catalog (`cards`); `setup()` builds `deck` from the equipped cards (shuffled with the battle Rng; no collection = no deck, so older battles are unchanged). Each round start, right after `round_started`, the hand is discarded, 5 new cards drawn and energy set to 3 (new `hand_drawn` event). New `play_card(instance_id, target_id)` works on any hero's turn, any number of times while energy lasts, before or after moving; it uses neither the move nor the action and does not end the turn. Logs `card_played` then the effect events; a card that downs the last enemy ends the turn and wins at once. Refusals change nothing (no event, no roll), in this order: battle_over, invalid_action (no deck / not a hero's turn), not_in_hand, arena_blocked, invalid_target, not_enough_energy. Also `check_card()` and `get_playable_cards()` (for greying out cards in M4-T4). 23 tests in `tests/unit/test_combat_cards.gd`, including the M2-T4 sim (its BattleWatcher reused) on 100 seeds per arena with a "first affordable card, first valid target, one card per hero turn" policy and a CardWatcher that rebuilds hand and energy from the log at every event: overworld 945 cards played, 10 battles won by a card; dungeon 863 played, the overworld-only test card never played; every log reproducible. 478 tests pass headless on Godot 4.8 (18 scripts). The buff-duration question did not come up (M3-T2's round rule already covers it). Next: M4-T1.
- 2026-12-17: M4-T1 done: `src/scenes/combat/combat.tscn` + `CombatView` (`combat_view.gd`) + `GridView` (`grid_view.gd`). GridView builds one node per tile (`Tiles/Tile_x_y`, checkerboard floor with its top at y = 0, blocked tiles as raised grey blocks) and one per unit (`Units/Unit_<id>`: blue capsule for heroes, red for enemies, billboard name label); down or off-grid units keep their node but are hidden. CombatView shows a given `CombatState`, re-syncs unit nodes on `moved`/`went_down` events, frames a fixed tilted camera on the grid (M4-T2 replaces it), and, opened alone (F6), sets up a [PLACEHOLDER] demo battle (4 default heroes vs goblin, wolf, skeleton, cultist, 4 obstacles). 7 scene tests in `tests/scene/test_combat_view.gd`; 485 tests pass headless on Godot 4.8 (19 scripts). Rendered under xvfb: `docs/screenshots/m4-t1-combat.png`. Next: M4-T2 and M4-T3.
- 2026-12-17: M4-T2 done: `CombatCamera` (`src/scenes/combat/combat_camera.gd`) extends `OverworldCamera`, so WASD/arrows pan, Q/E rotate and the wheel zooms the same way (combat limits 4 to 25 [PLACEHOLDER], edge scroll off); adds right-drag rotate (horizontal) and tilt (vertical), tilt kept between 15 and 85 degrees and raised when close so the camera never goes lower than `min_height` (1.0) above the floor, and R / Home resets to the home view framed on the grid. `combat.tscn` now uses it instead of the fixed camera. 13 scene tests in `tests/scene/test_combat_camera.gd`; 498 tests pass headless on Godot 4.8 (20 scripts). Driven under xvfb with real input events (D/W held, right-drag, wheel, R): `docs/screenshots/m4-t2-camera.png`. Next: M4-T3.
- 2026-12-17: M4-T3 done: `CombatInput` (`src/scenes/combat/combat_input.gd`) drives the active hero: yellow tile under it, blue tiles it can reach (hover draws the path, from the new `CombatState.get_move_path`), red tiles under enemies in range; left click on a blue tile walks there (state moves at once, `GridView.animate_move` walks the Body/NameLabel along the path), left click on an attackable enemy's capsule or tile attacks it with a floating damage number ("Miss", "12!" on a crit, "+n" heals); Space waits, F defends; every other click, and any click during an enemy turn, a walk or after the battle, does nothing. `CombatView` now plays enemy turns with `EnemyAI` (pause, then each action, waiting for walks; [M4-T5 owns the real version and result screens]), picks units before tiles under the mouse, shows a hint line, and the F6 demo battle starts so it can be played. 9 scene tests in `tests/scene/test_combat_input.gd` (real mouse events pushed into a 1280x720 SubViewport) + 1 unit test; 508 tests pass headless on Godot 4.8 (21 scripts). Demo battle played to victory under xvfb with real input events: `docs/screenshots/m4-t3-mouse.png`. Next: M4-T4.
- 2026-12-17: M4-T4 done: `CombatHud` (`src/scenes/ui/combat_hud.gd`, on combat.tscn's Hud layer) with `TurnOrderBar` (`turn_order_bar.tscn`: "Round n" and one chip per living unit in `initiative.order` with its roll; active = yellow border, already acted = dimmed, a unit that goes down leaves the bar), `UnitPanel` (`unit_panel.tscn`: name, HP bar, "HP x / y", buffs; heroes left, enemies right; down = grey) and `CardHand` (`card_hand.tscn`: energy "n / 3" and one card per card in hand with cost, name and text; greyed out with a tooltip reason when unaffordable, blocked in the arena, without a target or outside a hero's turn). `CombatInput` plays cards: a click on a card with no target plays it, otherwise the card is selected, purple tiles (`GridView.show_card_targets`) and panel borders mark its targets, and a click on a target's capsule, tile or panel plays it; clicking the card again or Esc cancels; dragging a card onto a unit panel also plays it. The F6 demo battle now has a deck (2 copies of each card [PLACEHOLDER]). 13 scene tests in `tests/scene/test_combat_hud.gd` (real clicks and a real drag in a 1280x720 SubViewport); 521 tests pass headless on Godot 4.8 (22 scripts). Fire Bolt played on the Goblin under xvfb with real input: `docs/screenshots/m4-t4-hud.png`, `m4-t4-hud-targeting.png`. Next: M4-T5.
- 2026-12-17: M4-T5 done: when a battle ends (after the last walk and a short pause) `combat.tscn` shows the new result screen (`src/scenes/ui/combat_result.tscn` / `CombatResultPanel`): victory with enemies defeated, gold and XP, heroes standing and rounds; defeat with "Your party has fallen." and no rewards. A dimmed backdrop stops clicks reaching the battlefield; Continue emits `CombatView.result_closed(rewards)` and the optional "Fight again" emits `retry_requested`, for M5-T4 to hook. New `BattleRewards` (`src/core/battle_rewards.gd`, sums `gold_reward` and the new [PLACEHOLDER] `EnemyData.xp_reward`: Goblin 10, Skeleton 12, Wolf 8, Cultist 15, new XP column in section 2) and `QuickBattle` (`src/core/quick_battle.gd`, builds a battle from ids; now used by the F6 demo). `src/scenes/combat/combat_sandbox.tscn` starts a battle from Inspector settings (arena, heroes, enemies, walls, seed, card copies, starting HP %) with F6; Continue = next seed, Fight again = same battle. Enemy turns (already played by the view since M4-T3) are tested with a real animated walk. 19 new tests (`tests/unit/test_battle_rewards.gd`, `tests/scene/test_combat_result.gd`); 540 tests pass headless on Godot 4.8 (24 scripts). Sandbox played to victory and to defeat under xvfb: `docs/screenshots/m4-t5-victory.png`, `m4-t5-defeat.png`, `m4-t5-enemy-walk.png`. Next: M5-T4 (Opus/high).
- 2026-12-17: M5-T4 done: `GameState` implemented (`new_game` from hero ids, starter cards, seed and the default map; `begin_encounter` checks the enemy group and returns a `CombatState.Setup` with arena from `location`, the party at its current HP, the party's cards and the game's own Rng, recording `pending_encounter`; `apply_combat_result` writes every hero's HP back (0 HP = down, and a hero down after a won battle stays down [PLACEHOLDER]), and on a victory adds gold (sum of `gold_reward`) and 1 to 2 random cards (`loot_cards_min..max`, picked from the card catalog with the game Rng, equipped) and removes the group; defeat changes HP only; returns a `GameState.Loot`; `cancel_encounter`, `is_party_wiped`, [PLACEHOLDER] `default_hero_ids`/`default_starter_cards` until M8-T1). New autoloads `GameManager` (`src/autoload/game_manager.gd`: holds the game and content, `start_overworld_battle`, `finish_battle`, `attach_overworld`) and `SceneRouter` (`scene_router.gd`: swaps overworld / combat / game over / main menu; tests put scenes under a `host` node). The overworld scene opened alone now starts a game through GameManager; stopping on an enemy group (after the walk) opens combat; Continue on the result screen returns to the same tile with the group gone and a "Victory: +n gold, new cards: ..." line; a wipe opens the new minimal `src/scenes/ui/game_over.tscn` (Load Last Save disabled until M7, Main Menu). The overworld HUD lists each hero's HP. XP is shown on the result screen but not stored (nothing uses it yet). 18 new tests (`tests/unit/test_game_state.gd` with forced victory/defeat through real CombatStates via `tests/fixtures/force_battle.gd`, `tests/scene/test_encounter_flow.gd` for the whole scene handoff); 558 tests pass headless on Godot 4.8 (26 scripts). Played in a window under xvfb (real clicks into the wolves, battle forced, real click on Continue): `docs/screenshots/m5-t4-*.png`. Next: M6-T1.
- 2026-12-17: M6-T1 done: `DungeonState` implemented (`enter`, `set_player_pose`, `mark_encounter_defeated`, `is_encounter_defeated`; [PLACEHOLDER] dropped on leaving, so a second visit starts fresh). New `DungeonData` (`src/core/dungeon_data.gd`) reads `data/dungeons/<id>.json` (`#` wall, `.` floor, `S` start, `X` exit, named `rooms`, `cell_size`, `wall_height`, `start_facing`; bad files fill `errors`; border must be wall, every floor reachable, start and exits inside rooms; format in `data/README.md`). `data/dungeons/dungeon_01.json` = "Old Crypt" [PLACEHOLDER]: Entry Hall (start facing east, exit behind it), corridor to the Pillar Room (2 pillars), corridor north to the Inner Vault. `GameState.enter_dungeon(object_id, layout)` / `leave_dungeon()` / `get_dungeon_entrance`. Scenes: `src/scenes/dungeon/dungeon.tscn` + `DungeonView` (floor, wall cells as StaticBody3D boxes, ceiling, a light per room, green exit slabs, HUD with dungeon and room name; writes the player pose into `DungeonState` every physics frame; emits `exit_reached` once on stepping onto an exit) and `FpController` (`fp_controller.gd`, CharacterBody3D: WASD/arrows walk, mouse look with pitch limit while the mouse is captured, Esc frees the mouse, click captures it again). `OverworldView.dungeon_entrance_reached`, `GameManager.enter_dungeon` / `leave_dungeon` / `attach_dungeon` (dungeon.tscn opened alone with F6 starts a game and enters the first dungeon), `SceneRouter.go_to_dungeon`. 30 new tests (`tests/unit/test_dungeon.gd`, `tests/scene/test_dungeon_flow.gd` with real physics frames and a real W key event); 588 tests pass headless on Godot 4.8 (28 scripts). Played in a window under xvfb (real clicks onto the entrance, real W key and mouse motion through all three rooms, into walls, and back onto the exit): `docs/screenshots/m6-t1-*.png`. Next: M6-T2.
- 2026-12-17: M6-T2 done: dungeon layouts now list `encounters` (`id`, `cell`, `enemies`, `radius`; checked on load: unique ids, floor cell that is not the start or an exit, at least one enemy, radius below 1.5 cells, zone 1 m clear of the start; `data/README.md`). `dungeon_01` [PLACEHOLDER]: 2 Skeletons in the Pillar Room, Cultist + Skeleton + Cultist in the Inner Vault. `GameState.begin_dungeon_encounter(encounter_id, layout, content)` (arena dungeon; a defeated encounter is refused, also by `begin_encounter`). Scenes: `EncounterTrigger` (`src/scenes/dungeon/encounter_trigger.gd`, Area3D cylinder of the radius, red capsules and names, fires once for the FpController) built by `DungeonView` for every encounter not defeated; touching one records the exact pose, freezes the player (`FpController.frozen`) and plays `src/scenes/ui/transition.tscn` (`BattleTransition`: white flash, black bars close, "Battle!", about 0.7 s), then `encounter_started` -> `GameManager.start_dungeon_battle` opens combat on the 6x5 grid. `finish_battle` returns to the dungeon at that pose without the beaten enemies and shows the loot line in the new dungeon HUD message (wipe = game over). 18 new tests (`tests/unit/test_dungeon_encounters.gd`, `tests/scene/test_dungeon_encounters.gd` with real physics walks into the zone); 606 tests pass headless on Godot 4.8 (30 scripts). Played in a window under xvfb (real W key down the corridor into the skeletons, battle forced, real click on Continue, real W key through their old spot): `docs/screenshots/m6-t2-*.png`; this found a bug the tests missed (loot line set before the scene was ready), now fixed and tested. Next: M6-T3.
- 2026-12-17: M6-T3 done: Battle Cry and Rally are overworld-only (`allowed_arenas` in `data/cards/`). New `data/abilities/` [PLACEHOLDER]: Shield Wall (Knight, both arenas), Volley (Archer, overworld only), Prayer (Cleric, both), Call Lightning (Shaman, overworld only), listed in the hero files. Abilities had rules (M3-T2) but no way to use them in the game, so the combat HUD got an `AbilityBar` (`src/scenes/ui/ability_bar.tscn/.gd`, bottom left): the active hero's abilities, greyed out with the reason in the tooltip when blocked in this arena or without a target; a click uses one with no target (ends the turn) or selects one with a target, picked like a card (purple tiles and panels, Esc cancels). `CombatInput` gained `select_ability`/`use_ability`/`ability_targets`/`ability_block_reason`, `CombatState.check_action()` (read-only), and blocked cards now say "blocked in this arena: only usable on the overworld". 7 scene tests in `tests/scene/test_dungeon_restrictions.gd` (real dungeon and overworld battles opened through GameManager: blocked cards and abilities greyed out; a real click, the input calls and the state's own `play_card`/`apply_action` on every target all refused with `arena_blocked` and the full state unchanged; the same cards and abilities work on the overworld). `test_combat_cards.gd`'s dungeon sim asserted that every starter card gets played in a dungeon, which M3-T2 noted only held until M6-T3: it now asserts overworld-only ones are never played there and the rest are. 613 tests pass headless on Godot 4.8 (31 scripts). Played under xvfb (dungeon battle opened by walking into the Pillar Room skeletons, real clicks on greyed Rally, Volley and Call Lightning changed nothing): `docs/screenshots/m6-t3-*.png`. Next: M7-T1 (Opus/high).
- 2026-12-17: M7-T1 done: `SaveSystem` implemented (format v1 documented at the top of `src/core/save_system.gd`): `to_dict`/`to_json` and `from_dict`/`from_json` -> `LoadResult` (`ok`, `error`, `state`, `saved_at`), `save_to_slot` / `load_from_slot` at `user://saves/slot_N.json` (written to a `.tmp` file and moved over the slot; top-level `version`, plus `saved_at` for M7-T2's slot list). Saved: party (hero id, unit id, HP; down = 0 HP), cards (instance ids, card ids, equipped list in equip order, next instance id), overworld (map id, party tile, stamina, day, resources, the map objects still there with their ids), location, dungeon (id, entrance tile, exact position and yaw, defeated encounters), Rng seed and state as strings (64-bit; JSON numbers would lose digits). Terrain is rebuilt from `data/maps/<id>.json` (`OverworldState.map_id`, set by `OverworldMapData.apply_to`; `OverworldMapData.path_for`). A missing field gets its new-game value; a corrupt file (bad or cut JSON, wrong type, unknown id, newer version, tile or position off the map) returns an error and never pushes one. Saving with a battle pending returns `ERR_BUSY` (`SaveSystem.can_save`, `GameState.is_battle_pending`). Added `CardCollection.restore`/`get_next_instance_id`, `OverworldState.restore_object`, `OverworldMapData.read_object` (shared by maps and saves). The last M1-T1 stubs are gone, so the stub check in `test_core_architecture.gd` now passes explicitly when none are left. 31 new tests (`tests/unit/test_save.gd`: field-by-field round trips on the overworld, in a dungeon, through a slot file and the real `user://saves` path, with a 64-bit seed and yaw = PI; missing fields one at a time; 40+ corrupt cases); 637 tests pass headless on Godot 4.8 (31 scripts). Next: M7-T2.
- 2026-12-17: M7-T2 done: new autoload `PauseMenu` (`src/scenes/ui/pause_menu.tscn/.gd`): Esc on the overworld, in a dungeon or in a battle pauses the game and shows Resume / Save / Load / Quit to Main Menu; Esc goes back from the slot list, then closes. `SaveLoadMenu` (`src/scenes/ui/save_load_menu.tscn/.gd`): `save_slot_count` slots (new rule, 3 [PLACEHOLDER]) showing "Day N" and the save time in local time, "(dungeon)" for a dungeon save, Empty or Damaged save; overwriting a slot needs a second click; empty and damaged slots cannot be loaded. Saving during a battle is disabled (Save greyed out with a note, slots disabled, `GameManager.save_game` returns `ERR_BUSY`). `GameManager`: `can_save`, `save_game`, `read_slot`, `slot_exists`, `load_game` (drops any battle, opens the overworld or the dungeon at the saved pose, "Loaded slot N" message), `save_dir` for tests. Overworld Esc only cancels a path preview when there is one, so the next Esc opens the menu. 14 new tests (`tests/scene/test_save_load_menu.gd`: real Esc key events, save -> move -> end day -> load restores tile, resources, stamina, day, HP and cards; battle save disabled; load during a battle; dungeon pose round trip; damaged slot; overwrite confirm; quit); 651 tests pass headless on Godot 4.8 (32 scripts). Played in a window under xvfb (Esc, save to slot 1, moved 8 stamina and added 50 gold, load slot 1 put the party back at (5, 34) with 0 gold and 20 stamina; Esc in battle shows Save disabled). Next: M8-T1.
- 2026-12-18: M8-T1 done (built on M7-T2's commit while its PR 34 waits): main menu (`main_menu.tscn`) with Continue (newest good save by `saved_at`, lower slot on a tie, hidden when none; shows slot, day and time), New Game (`GameManager.start_new_game`: party and 10 cards from the new `starter_party`/`starter_cards` rules data, replacing the old id-order placeholders) and Quit. Game over: Load Last Save loads the newest save (disabled with "No saved game yet." when none), Main Menu. New Cards screen (`src/scenes/ui/cards_screen.tscn`, Cards button or C on the overworld HUD; Esc/C/Close closes it; backdrop blocks map clicks) lists each kind of card with copies, cost, text and equipped count. `GameManager.newest_save_slot`/`load_newest_save`/`describe_save`. 16 new tests (`tests/scene/test_main_menu.gd`, a rules check in `test_data_format.gd`; `test_game_state.gd`'s id-order starter test now checks the rules data), 674 pass headless on Godot 4.8 (34 scripts). Played in a window under xvfb with real clicks and keys: `docs/screenshots/m8-t1-*.png`. Next: M8-T2.
- 2026-12-18: M8-T2 done: `tests/scene/test_smoke.gd` plays one seeded run through the real scenes with nothing forced: main menu New Game (new `new_game_seed` on the menu for tests) -> two clicks move the party -> it walks to the nearest enemy group (End Day on the HUD when stamina runs out) -> the battle is auto-played (each hero turn: one playable card on the first target the input offers, then EnemyAI's plan for that hero sent as CombatInput clicks/keys; enemy turns by the view) and won -> Continue -> walk onto the dungeon entrance -> real physics walk down the corridor into the Pillar Room skeletons -> dungeon battle auto-played and won -> walk back onto the exit -> Esc, Save slot 1 -> move and End Day -> Esc, Load slot 1 -> every block of `SaveSystem.to_dict` equals the save, plus hero HP, Rng state and the party marker on screen. Run: 31 hero actions, 8 cards played, day 4; same numbers on every run. Breaking the day field in loading on purpose makes it fail. About 21 s; 675 tests pass headless on Godot 4.8 (35 scripts). M8 (the skeleton) is complete.
