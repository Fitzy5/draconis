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
  - Files: `src/core/battle_state.gd`, `src/core/commander_state.gd`, `src/core/army.gd`, `src/core/game_state.gd` (`army`, `commander`, `begin_battle`, `apply_battle_result`), `src/core/save_system.gd`, `tests/unit/test_battle_state.gd`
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
| Cards | Party deck, 5 cards and 3 energy per round | Commander's deck, played only on the **commander's own turns** on the timeline. Hand of 5 rerolls after every **cycle** (see 4b.4.4). Energy from the commander's Knowledge |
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

**Superseded rules.** (M9-T1: see docs/architecture.md 6.1. v2 is built beside v1, scene tasks switch over, and
M14-T1 deletes the v1 code with its tests, so logic tasks leave old tests untouched. The rest of this paragraph
applies to M14-T1 and to any rule that has to change in place.) Several tasks replace an M1 to M8 rule on purpose (stacks replace single units, the timeline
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
| MOV | Tiles per turn |
| RNG | 1 = melee. Above 1 = ranged, full damage up to RNG tiles |
| SHOTS | Ranged attacks per battle |
| SIZE | 1 (1x1), 2 (2x2) or 3 (3x3) tiles |
| Traits | `flying`, `multi_strike` (hits every adjacent enemy), `no_retaliation`, ... |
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
- The unit with the lowest `next_at` acts. Ties: higher INI, then the player's side, then lower id.
- Changing INI mid-battle rescales the time still to wait: `remaining = remaining * old_INI / new_INI`.
  So a Haste card visibly moves a unit forward on the bar at once.
- "Act now" cards set `next_at = now`. "Delay" cards add one full interval.
- Effect durations count **the affected unit's own turns** (simpler than rounds now that rounds are gone).
- The bar at the top shows the next 12 turns (a fast unit can appear twice). Hovering a card shows the order it
  would produce, with arrows for units that move.

#### 4b.4.4 Cards in battle: cycles and rerolls

- A **cycle** ends when every living player stack on the grid has taken at least one turn since the last reroll.
  Then the hand is discarded, 5 new cards are drawn, and energy is set to the commander's maximum.
- This gives camilo's trade-off: one slow stack makes every cycle longer, so the commander gets fewer rerolls (fewer
  spells) per battle, while enemy stacks keep acting.
- Safety cap [PROPOSAL]: a cycle also ends after 250 time units, so one very slow stack cannot freeze the hand forever.
- The commander is just another unit on the timeline (camilo, 2026-12-18): commander cards are played **only on the
  commander's own turn**, which comes from its INI like any unit's. On that turn the commander may move, play any number
  of cards it has energy for, and then attack, defend or wait (playing a card does not end the turn) [PROPOSAL].
- Energy is per cycle, not per turn: unspent energy carries to the commander's next turn in the same cycle and is
  lost at the reroll. So a fast commander gets more chances to spend the same energy, and Haste on the commander
  matters [PROPOSAL].
- Champions play their own slotted cards on their own turns (4b.4.13).
- Max energy = `3 + floor(Knowledge / 2)`.

#### 4b.4.5 The commander on the grid

- One unit, SIZE 2 (mounted) [PROPOSAL], its own turn on the timeline like any unit: move, play cards (4b.4.4), then a weak attack, defend or wait.
- Stats: HP 250 (+20 per level; more than any single creature, a Dragon has 220), ATK 4, DEF 4, DMG 4 to 8, INI 9, MOV 5, plus **Spell Power (SP)** and **Knowledge (KN)**,
  both starting at 2.
- The commander can be attacked and killed (camilo, 2026-12-18). If the commander goes down, no more commander cards this battle, but the stacks and champions fight on (confirmed by camilo). After a victory the commander is back at 1 HP.
- Defeat = every player stack, champion and the commander are down [PROPOSAL].
- Card range: cards reach anywhere on the grid [PROPOSAL]; see open questions for a "command radius" alternative.

#### 4b.4.6 Card effects (new types)

| Effect | Example | Formula |
|---|---|---|
| modify_stat (kept) | +4 ATK to a stack, 3 turns | flat |
| damage_pct (new) | All allies +20% damage, 2 turns | `pct_mods` in 4b.4.2 |
| modify_initiative (new) | +4 INI to a stack, 3 turns | rescales wait (4b.4.3) |
| act_now / delay (new) | Ally acts next / enemy pushed back | 4b.4.3 |
| damage (changed) | Fire Bolt | `(base + per_sp * SP) * resist`, taken off the stack's total HP (kills creatures) |
| area target (new) | Firestorm in a 3x3 square | every stack touching the square |
| heal (changed) | Mend | `base + per_sp * SP`, revives this battle's losses (4b.4.1) |
| draw (kept) | Quick Draw | |

#### 4b.4.7 Unit abilities (lesser versions of hero spells)

- An ability is the stack's action for its turn, as now, with **uses per battle** (usually 1 or 2).
- Strength scales with the stack: `amount = per_creature * count`, capped at the matching card's value with SP 5.
  Example: 10 Battle Mages cast Ember for `2 * 10 = 20` fire damage.
- Enemy AI uses abilities too.

#### 4b.4.8 Power rating (for auto combat, overworld threat labels and XP)

```
offense         = avg(DMG) * (1 + 0.05 * ATK) * (INI / 10) * ranged_f * trait_f
defense         = HP * (1 + 0.05 * DEF)
creature_power  = round(10 * sqrt(offense * defense) * (1 + 0.1 * number_of_abilities))
stack_power     = creature_power * total_HP / HP          (wounded stacks count less)
hero_bonus      = 0.03 * (SP + KN) + 0.02 * level + 0.05 * (average card tier - 1)
army_power      = (sum(stack_power) + sum(champion_power)) * (1 + hero_bonus) + commander unit power
```
`ranged_f` = 1.4 if ranged, `trait_f` = 1.2 flying, 1.3 multi_strike. Worked examples with the roster below:
Swordsman about 70, Bowman about 61, Cave Bear about 262, Hydra about 845, Dragon about 2,240.
So roughly 32 Swordsmen = 1 Dragon.

Overworld threat label from `enemy_power / player_power`: under 0.5 Weak, under 0.9 Even-ish, under 1.3 Strong, else Deadly.

#### 4b.4.9 Auto combat

```
r       = player_power / enemy_power
p_win   = r^2 / (r^2 + 1)        (equal = 50%, double = 80%, triple = 90%)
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
- `daily stamina = 20 base + 10 horse + 2 * clamp(slowest stack MOV - 4, -2, 2)`; slow heavy armies march less.
- End Day, food and starvation work as now (food: 1 per stack per day [PROPOSAL], since there are no heroes to feed).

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
- The game starts with all 6 [PROPOSAL]. Champions are kept apart from the 7 army stacks; deploying one uses one of
  the deployment slots (5 overworld, 3 dungeon).
- **Champion cards**: each champion has **2 card slots** [PROPOSAL]. Cards are moved from the collection into a slot on
  the army screen; a card in a champion slot is **not** in the commander's deck. On its turn a champion may play one of
  its cards as its action instead of attacking (no energy). Each slotted card can be used once per cycle (4b.4.4) [PROPOSAL].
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

Enemies: Goblin, Skeleton, Wolf and Cultist get the same stat block (tier 1, size 1); Bears, Hydras and Dragons can
also appear as enemies. Huge (size 3) units cannot be deployed in dungeons [PROPOSAL] (they do not fit the crypt).

Starter army [PROPOSAL]: 30 Swordsmen, 20 Bowmen, 10 Acolytes, plus the 6 champions. Starter deck: the 10 current starter cards, adapted.

#### Card pool

| Card | Tier | Cost | Effect |
|---|---|---|---|
| Battle Cry (kept) | 1 | 1 | +4 ATK to a stack for 3 turns. Overworld only |
| Iron Hide | 1 | 1 | +4 DEF to a stack for 3 turns |
| Weaken | 1 | 1 | -4 ATK to an enemy stack for 3 turns |
| Sunder (kept) | 1 | 1 | -4 DEF to an enemy stack for 3 turns |
| Haste | 1 | 1 | +4 INI to a stack for 3 turns |
| Slow | 1 | 1 | -4 INI to an enemy stack for 3 turns |
| Fire Bolt (kept) | 1 | 2 | 10 + 4 x SP fire damage to an enemy stack |
| Mend (kept) | 1 | 1 | Heal 15 + 5 x SP HP on a stack |
| Quick Draw (kept) | 1 | 1 | Draw 2 cards |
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

- [x] **M9-T1: Architecture for commander, stacks, timeline and free overworld**
  - Goal: Update `docs/architecture.md` and `data/README.md` for this phase: `UnitTypeData`, `StackState`, `Army`,
    `CommanderState`, `Timeline`, footprints, `PowerRating`, `AutoCombat`, `HeroProgression`, `Recruiting`,
    `OverworldNav`, save format v2. Stubs allowed only here, marked `# STUB M9-T1 -> <task>`.
  - Files: `docs/architecture.md`, `data/README.md`, new `src/core/*.gd` signatures
  - Acceptance: project loads with no script errors; all existing tests still pass; the doc says which old class each
    new one replaces and which old tests each later task will rewrite.
  - Model: **Opus / high**. Deps: M8-T2.
- [x] **M9-T2: Unit types and stacks**
  - Files: `src/core/unit_type_data.gd`, `src/core/stack_state.gd`, `src/core/army.gd`, `tests/unit/test_stacks.gd`
  - Acceptance: damage removes the top creature first, then whole creatures (hand-checked cases: exact kill, overkill,
    1 HP left); healing never revives above the starting count; army refuses an 8th stack and merges same-type stacks.
  - Model: **Opus / high**. Deps: M9-T1.
- [ ] **M9-T3: Stack damage, retaliation, ranged shots**
  - Files: `src/core/damage.gd`, `tests/unit/test_stack_damage.gd`
  - Acceptance: at least 10 seeded hand-calculated cases (mod clamps at 0.3 and 3.0, long range half, adjacent shooter
    half, crit, % mods, resistance); retaliation happens once per turn cycle and never against `no_retaliation`;
    shots run out and the stack falls back to melee.
  - Model: **Opus / high**. Deps: M9-T2.
- [ ] **M9-T4: Power rating**
  - Files: `src/core/power_rating.gd`, `tests/unit/test_power.gd`
  - Acceptance: creature, stack (wounded counts less), commander and army power match hand-calculated values for 4
    unit types; all weights read from `data/rules/`.
  - Model: **Opus / high**. Deps: M9-T2.
- [ ] **M9-T5: Unit roster data**
  - Files: `data/units/*.tres` (creatures, champions, `commander.tres`), `tests/unit/test_unit_roster.gd`
  - Acceptance: the 10 roster types, the 6 champions (4b.4.13) and the 4 converted enemies load with the section's numbers
    (test checks each); starter army and champions in `default_rules.tres`.
  - Model: Sonnet / medium. Deps: M9-T2.

#### M10: Battlefield rules (pure logic)

- [ ] **M10-T1: Multi-tile footprints**
  - Files: `src/core/grid.gd`, `src/core/pathfinding.gd`, `tests/unit/test_footprints.gd`
  - Acceptance: 2x2 and 3x3 units path only where the whole footprint fits; adjacency and range are measured between
    footprints; flying units ignore walls and units on the way but must land on free tiles; grid sizes from rules (16x13, 10x8).
  - Model: **Opus / high**. Deps: M9-T2.
- [x] **M10-T2: Initiative timeline**
  - Files: `src/core/timeline.gd`, `tests/unit/test_timeline.gd`
  - Acceptance: an INI 12 unit acts 3 times for every 2 of an INI 8 unit over a long test; wait, act now, delay and INI
    changes behave as in 4b.4.3; ties follow the rule; `preview_turns(n)` and preview with a card do not change state.
  - Model: **Opus / high**. Deps: M9-T1.
- [ ] **M10-T3: Combat state v2: stacks, commander, deployment**
  - Files: `src/core/combat_state.gd`, `tests/unit/test_combat_state.gd`
  - Acceptance: setup takes an `Army` + champions + commander and a deployment (which stacks and champions, which tiles in
    the left 3 columns); a champion takes one slot; refuses too many units, tiles outside the zone, overlaps and huge units in dungeons; turns come from the timeline;
    commander down = cards locked; result writes back stack counts and commander HP.
  - Model: **Opus / high**. Deps: M10-T1, M10-T2, M9-T3.
- [ ] **M10-T4: Cards v2: cycles, rerolls, new effects**
  - Files: `src/core/deck.gd`, `src/core/battle_cards.gd`, `src/core/battle_state.gd`, `src/core/effect_data.gd`, `tests/unit/test_cards_v2.gd`
  - Acceptance: hand rerolls exactly when the cycle rule says (test with a slow stack lengthening the cycle, and the
    safety cap); commander cards are refused on any turn but the commander's own; energy carries between the commander's
    turns within a cycle and resets at the reroll; each new effect type has a test with exact numbers; SP scaling; area targeting hits every stack touching the square.
  - Model: **Opus / high**. Deps: M10-T3.
- [ ] **M10-T5: Unit abilities v2**
  - Files: `src/core/battle_cards.gd`, `data/abilities/*.tres`, `tests/unit/test_abilities_v2.gd`
  - Acceptance: uses per battle run out; amount scales with count and respects the cap.
  - Model: **Opus / high**. Deps: M10-T4.
- [ ] **M10-T6: Enemy AI for stacks + battle sim**
  - Files: `src/core/battle_ai.gd`, `tests/unit/test_battle_ai.gd`, `tests/unit/test_battle_sim_v2.gd`
  - Acceptance: AI handles footprints, flying, ranged (shoots when it can, no wasted moves), abilities; never illegal
    over 200 seeds; battle sim of two AI armies with cards ends within 300 turns on 100 seeds, counts never negative.
  - Model: **Opus / high**. Deps: M10-T5.
- [ ] **M10-T7: Auto combat**
  - Files: `src/core/auto_combat.gd`, `tests/unit/test_auto_combat.gd`
  - Acceptance: p_win matches 4b.4.9; over 10,000 seeded runs at r = 2 the player wins 78% to 82%; losses spread as
    specified with whole creatures; works from a fresh army or a battle in progress.
  - Model: **Opus / high**. Deps: M9-T4, M10-T3.
- [ ] **M10-T8: Card pool data**
  - Files: `data/cards/*.tres`, `tests/unit/test_card_pool.gd`
  - Acceptance: the 18 cards in 4b.5 load with tier, cost and effect checked by test.
  - Model: Sonnet / medium. Deps: M10-T4.
- [ ] **M10-T9: Champion card slots**
  - Files: `src/core/card_collection.gd`, `src/core/battle_cards.gd`, `src/core/battle_state.gd`, `src/core/save_system.gd`, `tests/unit/test_champions.gd` (no `ChampionState`: see docs/architecture.md 6.3)
  - Acceptance: slotting a card removes it from the commander's deck (test: never drawn over 30 cycles) and puts it in the
    champion's slots (max 2); a champion plays a slotted card as its action with its own MAG, once per cycle; the commander can
    never play it; a down champion cannot; slots survive save/load.
  - Model: **Opus / high**. Deps: M10-T4.

#### M11: Combat scene v2

- [ ] **M11-T1: Bigger grid, bigger tiles, multi-tile units, stack badges**
  - Acceptance: in the running game, 16x13 grid with tiles 2x the old size; each unit sized to its footprint (about
    60% of it), count badge on every stack; screenshot before/after in the PR. Scene test checks node footprints.
  - Model: Sonnet / medium. Deps: M10-T3.
- [ ] **M11-T2: Deployment screen**
  - Acceptance: before each battle, pick stacks from the army panel and drag them into the zone; Fight starts the
    battle with that layout; illegal drops refused. Scene test deploys 3 stacks and checks `CombatState`.
  - Model: Sonnet / medium. Deps: M11-T1.
- [ ] **M11-T7: Placeholder portraits**
  - Goal: Every unit type, champion, enemy and the commander has a portrait (camilo, 2026-12-18). Placeholder art
    [PROPOSAL]: a square image per unit made by a small tool script from simple shapes (side colour background, a
    silhouette by unit kind, the unit's initial), saved as PNG so real art can replace each file later.
  - Files: `tools/make_portraits.gd` (or `.py`), `art/portraits/*.png`, a `portrait` field on unit, champion and
    commander data, `tests/unit/test_portraits.gd`
  - Acceptance: every unit, champion, enemy and the commander in `data/` points at a portrait file that exists and
    loads (test checks all); a missing portrait falls back to a generic one instead of crashing.
  - Model: Sonnet / medium. Deps: M9-T5.
- [ ] **M11-T3: Timeline bar with card previews**
  - Acceptance: top bar shows the next 12 turns as unit portraits (M11-T7) with a stack count badge and a side-coloured frame; hovering an initiative card shows the new order with arrows; the bar
    animates when a card is played. Scene test plays Haste and checks bar order equals `Timeline` order.
  - Model: Sonnet / medium. Deps: M11-T1, M10-T4, M11-T7.
- [ ] **M11-T4: Card hand v2, commander panel, ranged visuals**
  - Acceptance: hand rerolls with an animation at each cycle; area cards show the 3x3 square; commander panel with HP,
    SP, KN, energy; ranged attacks fire a projectile, cursor shows full/half damage, shots left shown.
  - Model: Sonnet / medium. Deps: M11-T3, M10-T6.
- [ ] **M11-T6: Champion cards in battle and on the army screen**
  - Acceptance: an army screen (overworld) shows the 6 champions with 2 slots each; drag a card from the collection into a
    slot. In battle, a champion's turn shows its slotted cards next to its abilities, used ones greyed until the next cycle.
    Scene test slots Fire Bolt on the Mage and plays it on the Mage's turn.
  - Model: Sonnet / medium. Deps: M10-T9, M11-T4.
- [ ] **M11-T5: Auto combat UI**
  - Acceptance: Auto button on the deployment screen and in the HUD shows the odds, then the result with losses per stack.
  - Model: Sonnet / medium. Deps: M11-T2, M10-T7.

#### M12: Commander progression and recruiting

- [ ] **M12-T1: XP, levels and card offers (logic)**
  - Files: `src/core/hero_progression.gd`, `src/core/game_state.gd`, `src/core/save_system.gd`, `tests/unit/test_progression.gd`
  - Acceptance: XP from killed power; level thresholds; stat gains; offers follow tier and weights (seeded, 3 distinct);
    pending choice survives save/load.
  - Model: **Opus / high**. Deps: M10-T8, M9-T4.
- [ ] **M12-T2: Level-up screen**
  - Acceptance: after a battle that levels up, a screen offers 3 cards; the pick goes into the deck (Cards screen shows it).
  - Model: Sonnet / medium. Deps: M12-T1, M11-T4.
- [ ] **M12-T3: Recruiting (logic)**
  - Files: `src/core/recruiting.gd`, `tests/unit/test_recruiting.gd`
  - Acceptance: buying spends gold and availability, merges stacks, respects the 7-stack cap; weekly growth on day 8, 15...
  - Model: **Opus / high**. Deps: M9-T5.
- [ ] **M12-T4: Base recruit screen**
  - Acceptance: visiting the base opens Recruit; buy creatures; army panel updates. Scene test buys 5 Archers.
  - Model: Sonnet / medium. Deps: M12-T3, M13-T3.

#### M13: Overworld v2

- [ ] **M13-T1: Free movement and stamina (logic) + map format v2**
  - Files: `src/core/overworld_nav.gd`, `src/core/overworld_state.gd`, `src/core/overworld_map_data.gd`, `data/maps/overworld_01.json`, `tests/unit/test_overworld_nav.gd`
  - Acceptance: path in a straight diagonal line on open grass costs its length; costs follow terrain; paths go around
    objects and impassable terrain; stamina formula from 4b.4.10; path cut at the last affordable point; entering an enemy
    zone stops the path; map v2 keeps the terrain rows and gives objects float positions.
  - Model: **Opus / high**. Deps: M9-T1.
- [ ] **M13-T2: Click-to-move in any direction**
  - Acceptance: in the running game, click anywhere: a path line with its cost (green today, red beyond), second
    click moves smoothly; camera follows. Scene test clicks a point and checks position and stamina.
  - Model: Sonnet / medium. Deps: M13-T1.
- [ ] **M13-T3: Commander on a horse and 3D placeholder models**
  - Acceptance: rider on a horse built from primitives (with a walk bob); a model for every object type: base (keep with
    towers), cave entrance, treasure chest, gold, wood and food piles, card pickup (floating card on a pedestal), enemy
    group (its strongest unit's model plus a threat-coloured flag), trees on forest, rocks on mountains, water surface.
    The overworld HUD shows the commander's portrait (M11-T7) with HP, level and stamina. Screenshots in the PR.
  - Model: Sonnet / medium. Deps: M13-T2, M9-T5, M11-T7.

#### M14: Phase wrap-up

- [ ] **M14-T1: Save format v2 audit, old-save handling and v1 code removal**
  - Acceptance: one round-trip test covering army, commander, level, pending offer, recruit availability and float
    position; `SAVE_VERSION` is 2 and a v1 file gives a clear "old save" message instead of a crash; the v1 code, data
    and tests listed in docs/architecture.md 6.4 and 6.7 are deleted, each listed in the PR with its v2 replacement.
  - Model: **Opus / high**. Deps: M12-T4, M13-T3.
- [ ] **M14-T2: End-to-end smoke test v2**
  - Acceptance: new game → recruit at base → walk freely to an enemy → deploy → battle auto-played through the real
    scenes with cards, including a champion card → level up and pick a card → auto-combat a second fight → dungeon battle → save → load → state matches.
  - Model: **Opus / high**. Deps: M14-T1.

30 tasks total: 17 Opus, 13 Sonnet.

---

### 4b.7 Open questions only camilo can answer

| # | Question | What the plan assumes meanwhile |
|---|---|---|
| 1 | Is the 6-hero party fully replaced by one commander + army, with the 6 heroes turned into unit types? | **Answered (revised 2026-12-18):** one commander + army, and the 6 heroes stay as champions with their own cards (4b.4.13) |
| 2 | "2.5 times bigger": 2.5x the **area** (16x13) or 2.5x **each side** (25x20, over 6x the tiles)? | **Answered: area**, 16x13 overworld, 10x8 dungeon |
| 3 | Card rerolls: is the cycle rule in 4b.4.4 what you meant (hand rerolls when every one of your stacks has acted, so slow units mean fewer spells)? | **Answered: once every stack has had a turn.** Only your own stacks count |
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
| 16 | Do champions count against deployment slots, or deploy on top of them? | One slot each |
| 17 | Can a champion die for good, or always come back after a battle? | **Answered:** killed for that battle only, always comes back |
| 18 | How many card slots per champion, and how often can a champion reuse a card? | 2 slots, each card once per cycle |
| 19 | Do champions level up too? | No, only the commander, in this phase |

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
- 2026-12-18: Phase 2 plan (section 4b, M9 to M14, 27 tasks) added with camilo's answers: one commander + army of stacks replaces the 6-hero party, battle grid 2.5x the area (16x13 / 10x8), hand rerolls once every one of the player's own stacks has had a turn. Next: M9-T1.
- 2026-12-18: Phase 2 plan revised with camilo: the 6 heroes stay as champions (strong single units with 2 card slots each, cards not usable by the commander), commander HP 250 and killable. New tasks M10-T9 and M11-T6; stack Archers renamed Bowmen. Next: M9-T1.
- 2026-12-18: Phase 2 plan: the commander plays cards only on its own timeline turn, like any unit (camilo); energy lasts the whole cycle.
- 2026-12-18: Phase 2 plan: placeholder portraits added (new M11-T7) for the timeline bar and the commander on the overworld HUD (camilo).
- 2026-12-18: M9-T1 done: 13 phase 2 classes in `src/core/` with `# STUB M9-T1 -> <task>` stubs, stub methods on Damage/Grid/Pathfinding/Deck/CardCollection, docs/architecture.md section 6 and data/README.md "Phase 2 formats". v2 is built beside v1 (BattleState/BattleCards/BattleAI instead of rewriting CombatState/CardEffects/EnemyAI); M10 file lists and M14-T1 updated. Open: commander HP per level (+20 in 4b.4.5 vs +10 in 4b.4.11; 20 assumed). Next: M9-T2, M10-T2, M13-T1 (parallel).
- 2026-12-18: M9-T2 done: `UnitTypeData` (validate, traits, resistances), `StackState` (total-HP damage and healing capped at start_count, battle copy, stack-stat modifiers) and `Army` (merges same type, cap from new `army_max_stacks` = 7, champions apart); 32 tests in `tests/unit/test_stacks.gd`. `Army.get_stack` renamed `find_stack` (clashes with the built-in GDScript `get_stack()`). Next: M9-T3, M9-T4, M9-T5, M10-T1.
- 2026-12-18: M10-T2 done: `Timeline` implemented in `src/core/timeline.gd` (interval = `timeline_scale` / INI with the new `timeline_scale` 1000 in `RulesConfig` and `default_rules.tres`; first turn at now + one Rng roll in [0, interval]; `next_unit` starts a turn and `end_turn` / `wait` end it, `next_unit` during a turn is an error; `act_now`, `delay`, `set_initiative` rescaling the time left, INI below 1 counts as 1; ties INI > player side > lower id with times within 1e-6 counted as equal; `remove_unit` of the active unit ends its turn; `preview_turns(n)` lists the active unit first and `copy()` is deep). 42 GUT tests in `tests/unit/test_timeline.gd` (INI 12 vs 8 acts exactly 3:2 in each of 400 windows of 250 over 10 seeds, hand-checked wait/act now/delay/Haste/Slow, every tie rule, preview equals the turns that follow over 20 seeds, card previews on copies leave the battle untouched, bad input); 751 tests pass headless on Godot 4.8 (37 scripts, after merging M9-T2). Next: M10-T3 once M10-T1 and M9-T3 are done.
