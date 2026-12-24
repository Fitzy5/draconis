# Architecture

This is the map of the game's code. It says what each core class does, who owns which state, and
how scenes talk to the core. Written in M1-T1; later tasks keep it current when they change a
public method or move state. Sections 1 to 5 describe the game as it runs today (v1). **Section 6** is the
phase 2 plan (ROADMAP 4b, M9 to M14: commander, stacks, timeline, free overworld), written in M9-T1.

Rules behind it (from `CLAUDE.md`): game rules are plain GDScript classes in `src/core/` with no Node
dependencies; all randomness goes through `Rng`; numbers live in `data/`.

## 1. Layers

```
data/ (.tres files)          read-only definitions and rule numbers
   │  loaded once by Content
   ▼
src/core/ (RefCounted)       all game rules and all game state; tested headless with GUT
   ▲  actions in │ events and queries out
   │             ▼
src/autoload/ (Nodes)        GameManager holds the one GameState and the Content; SceneRouter swaps scenes
src/scenes/ (Nodes)          draw state, play animations, turn input into actions
```

- **Core never references a Node, a scene or an autoload.** It can be created and driven from a test with no scene tree.
  `tests/unit/test_core_architecture.gd` fails if any script in `src/core/` extends Node.
- **Scenes never change core state directly.** They call a core method that validates the request
  (`CombatState.apply_action`, `OverworldState.move_party`, ...) and then redraw from state or animate the returned events.
- **Data is read-only at runtime.** `UnitData`, `EnemyData`, `CardData` and `RulesConfig` are never modified
  during play. Anything that changes lives in a state class (`UnitState`, `CardCollection`, ...).

## 2. Who owns what

| State | Owner | Saved? | Notes |
|---|---|---|---|
| Rule numbers, unit/enemy/card definitions | `Content` (held by `GameManager`) | No | Loaded from `data/` at startup. Passed into methods as a parameter. |
| The whole game | `GameState` (one, held by `GameManager`) | Yes | Everything a save file needs, nothing else. |
| Party heroes between battles | `GameState.party` (`Array[UnitState]`) | Yes | Unit ids 1..6 in party order. |
| Owned cards and the equipped list | `GameState.collection` (`CardCollection`) | Yes | Cards are instances (instance id → card id). |
| Map, party tile, stamina, day, Gold/Food/Wood, map objects | `GameState.overworld` (`OverworldState`) | Yes | |
| Current dungeon, first-person position, defeated encounters | `GameState.dungeon` (`DungeonState`) | Yes | `null` while on the overworld. |
| Randomness | `GameState.rng` (`Rng`) | Yes (seed + state) | The only `Rng` in the game. Battles use the same object. |
| A battle in progress | `CombatState` (owned by the combat scene for the battle's length) | No | Saving in combat is disabled (placeholder rule, M7-T2). |
| Units inside a battle | `CombatState.units` | No | **Copies** of the party heroes, plus enemies created from `EnemyData`. |
| Turn order | `CombatState.initiative` (`Initiative`) | No | Stores unit ids only. |
| Buffs/debuffs | `UnitState.statuses` (`StatusEffects`) | No | Cleared at the end of a battle. |
| Combat deck, hand, energy | `CombatState.deck` (`Deck`, added in M3-T3) | No | Built from `collection.equipped` at battle start. |

Two rules keep this simple:

1. **One owner per piece of state.** Other classes get it as a method parameter for the length of a call and do not keep a reference.
   For example `StatusEffects` is passed its owner `UnitState` instead of storing it (that would also be a reference cycle).
2. **Battles work on copies.** `CombatState` copies the heroes (`UnitState.copy_for_battle`) and at the end returns a
   `CombatState.Result`. `GameState.apply_combat_result` is the single place that writes a battle back into the game
   (hero HP, gold, loot cards, removed enemy group). Buffs and battle positions can never leak into the overworld.

## 3. Classes

"Done in" is the roadmap task that replaces the class's `# STUB M1-T1` markers with real code.
Classes marked **real** were finished in M1-T1 and have tests.

### Shared definitions and data format

| Class | File | Done in | What it is |
|---|---|---|---|
| `Ids` | `ids.gd` | real | Every string id that may appear in data or travel between classes: sides, stats, damage types, arenas, AI profiles, card effects and targets, resources, terrain, map object types. A value is legal in data only if it is listed here. |
| `RulesConfig` | `rules_config.gd` | real | Every rule number from ROADMAP section 2 (hit chances, crit, variance, grid sizes, hand size, energy, stamina, food, terrain costs...). Loaded from `data/rules/default_rules.tres`. `validate()` lists problems. |
| `Stats` | `stats.gd` | real (M1-T3 may extend) | Base stats of a unit: `max_hp, atk, def, mag, res, spd, mov, attack_range`. `get_stat(id)`. |
| `UnitData` | `unit_data.gd` | real | Definition of a hero (and base of `EnemyData`): id, name, `Stats`, basic attack type and power, resistances. `get_resistance()`, `is_ranged()`, `validate()`. |
| `EnemyData` | `enemy_data.gd` | real | `UnitData` plus `ai_profile` and `gold_reward`. |
| `EffectData` | `effect_data.gd` | M3-T2 (real) | What a card or ability does: one effect, target, amount, stat/duration (rounds) or damage type, `allowed_arenas`; `is_allowed_in(arena)`, `needs_target_choice()`, `validate()`. Base of `CardData` and `AbilityData`. |
| `CardData` | `card_data.gd` | real | `EffectData` plus the energy `cost`. |
| `AbilityData` | `ability_data.gd` | M3-T2 (real) | `EffectData` for a unit ability (no cost; draw not allowed). Units list theirs in `UnitData.abilities`. |
| `DataCatalog` | `data_catalog.gd` | real | Loads every `.tres` in a folder, checks the type and `validate()`, indexes by id, reports bad files in `errors` instead of crashing. |
| `Content` | `content.gd` | real | Rules + hero, enemy and card catalogs. `Content.load_default()` reads `res://data`. Never saved. |
| `ActionResult` | `action_result.gd` | real | Return value of every state-changing call: `ok`, `error` (an `ERR_` id) and `events`. A failed action changes nothing. |
| `CombatAction` | `combat_action.gd` | real | A request for `CombatState.apply_action`: `move`, `attack`, `ability` (M3-T2: `ability_id` + `target_id`), `defend` or `wait`. |

The data file formats are documented in [`data/README.md`](../data/README.md).

### Rules

| Class | File | Done in | Owns | Main methods |
|---|---|---|---|---|
| `Rng` | `rng.gd` | M1-T2 | A private `RandomNumberGenerator` | `set_seed`, `get_state`/`set_state` (for saves), `roll(min,max)`, `d20()`, `chance(p)`, `range_float`, `shuffle(array)` |
| `UnitState` | `unit_state.gd` | M1-T3 (real) | HP, `is_down`, grid position, stat modifiers by source, its `StatusEffects` | `from_data`, `copy_for_battle`, `get_stat` ((base + adds) * mults, rounded, min 0), `get_base_stat`, `get_max_hp` (min 1), `take_damage` (stops at 0, sets `is_down`), `heal` (not when down), `set_modifier` (same source and stat replaces, never stacks)/`remove_modifier`, `get_modifier_sources` |
| `Damage` | `damage.gd` | M1-T4 (real) | Nothing (stateless) | `roll_attack(...) -> Damage.Result` (hit, crit, amount), `expected_damage` for previews (no rolls, never below `min_damage`), `hit_chance`, `raw_damage`, `distance_multiplier`. Fixed roll order: hit, variance, crit; a miss uses only the hit roll. Stats are read with `UnitState.get_stat`, so buffs and Defend count. Ranged = base RNG above 1; adjacent = distance 1 or less. |
| `Initiative` | `initiative.gd` | M1-T5 (real) | This round's order (unit ids) and rolls | `start_round` (living units roll `initiative_die` + SPD with modifiers, in ascending unit id order so a seed fixes every roll; replaces any turns left), `sort_order` (pure, for tests with fixed rolls: total, then SPD, then heroes, then lower id), `next_unit` (skips units that are down or gone, so a unit downed mid-round loses its turn; -1 when the round is over), `remaining`, `is_round_over` |
| `StatusEffects` | `status_effects.gd` | M1-T6 (real) | Active effects of one unit (kind, stats, add, mult, turns left), each also a modifier on the owner with source = kind | `apply` (N of the owner's turns, N at least 1; same kind refreshes with the new values and the longer duration, never stacks), `apply_defend` (DEF and RES times `defend_multiplier`, 0 turns), `on_owner_turn_start` (removes effects with no turns left, then counts this turn; returns the kinds removed for `EVENT_STATUS_REMOVED`), `apply_for_rounds` (M3-T2, cards and abilities: active from now to the end of round current + N - 1, not counted by turns), `on_round_end` (removes round effects whose last round ended; returns the kinds), `get_until_round`, `remove`, `clear` (end of battle; other modifier sources stay), `has_effect`, `get_turns_left`, `get_effects` (copies). An effect for N turns covers the owner's next N turns and ends when the one after starts; Defend ends at the owner's next turn start. The owner is checked to be the unit that holds this `StatusEffects`. |
| `Grid` | `grid.gd` | M2-T1 (real) | Size, blocked tiles, tile costs (at least 1; default 1) | `in_bounds`, `set_blocked`/`is_blocked` (off-grid counts as blocked), `set_cost`/`get_cost`, `neighbors` (4 sides, blocked included), `distance` (Manhattan, ignores walls), `is_in_range` (1..N steps: range 1 = melee, never the own tile), `tiles_in_range`. Same class for every arena; battle size from `RulesConfig.get_combat_grid_size` (10x8 overworld, 6x5 dungeon). Only `neighbors` and `distance` know the grid is square, so a hex grid can replace it. |
| `Pathfinding` | `pathfinding.gd` | M2-T1 (real) | Nothing (stateless) | `find_path` (A* with `distance` as estimate, cheapest path, same tie-breaks every time; empty if the goal is blocked, `impassable` or `no_stop`), `path_cost` (first tile free; -1 and an error for a broken path), `reachable_tiles` (Dijkstra up to `max_cost`: may cross `no_stop` (allies) but never ends there, never enters `impassable` (enemies) or walls) |
| `CombatState` | `combat_state.gd` | M2-T2 (real; abilities and round-end expiry: M3-T2; cards: M3-T3) | The whole battle: grid, units (copies), `Initiative`, phase, round, active unit, `event_log`, `deck` (null until M3-T3) | `setup(Setup) -> bool` (grid from `RulesConfig.get_combat_grid_size`; heroes copied with their party ids, enemies get ids above them; heroes fill the left columns and enemies the right, each column from the middle row outward [PLACEHOLDER]; a hero already down stays off the grid; bad input is a `push_error` and `false`), `start() -> ActionResult` (battle_started, round 1, first turn), `apply_action` (validates without changing anything or rolling: `ERR_BATTLE_OVER`, `ERR_UNKNOWN_UNIT`, `ERR_UNIT_DOWN`, `ERR_NOT_ACTIVE_UNIT`, `ERR_ALREADY_MOVED`, `ERR_TILE_UNREACHABLE`, `ERR_INVALID_TARGET`, `ERR_OUT_OF_RANGE`, `ERR_INVALID_ACTION`), queries (`get_active_unit`, `get_units_on_side`, `get_unit_at`, `get_reachable_tiles` (allies passable, enemies block; empty once the active unit moved), `get_attack_targets` (RNG with modifiers, ignores walls)), `get_result` (only once over). Phase is set before its event is emitted. Victory/defeat is checked when a turn ends; at the end every status is cleared (with `status_removed`). `ability` (M3-T2) is a turn-ending action checked and applied through `CardEffects` (`ability_used`, then the effect's events); when a round ends, round effects whose last round it was are removed (`status_removed` right after `round_ended`). |
| `EnemyAI` | `enemy_ai.gd` | M2-T3 (real) | Nothing (stateless, read-only, no dice) | `choose_actions(state, unit_id, profile)` → optional MOVE then ATTACK, else DEFEND; never illegal (moves come from `get_reachable_tiles`, attacks use the `get_attack_targets` range rule from the tile after the move); `[]` once the battle is over, `[]` and an error for a unit that is not active or an unknown profile; after a move it returns only the action. `resolve_profile` (override, else `EnemyData.ai_profile`, else ranged when base RNG is above 1 — so heroes can be AI-driven). Melee: attack from the cheapest tile it can attack from (in place when adjacent), else walk toward the nearest foe by walking distance (walls and units counted, allies passable). Ranged: prefer tiles no foe is adjacent to: shoot from one (in place if already there, else the cheapest step away), else close in toward a safe shooting tile; stays adjacent only when boxed in. Targets: ranged prefer non-adjacent; then lowest HP, then lower id. Ties: walk, cost, row, column. |
| `CardCollection` | `card_collection.gd` | M3-T1 (real) | Owned card instances (instance id → card id), `equipped` list | `add_card` (new instance id, never reused; auto-equips for now [PLACEHOLDER]), `remove_card` (also un-equips), `equip`/`unequip` (true only when they change something; `equip` is where an equip limit goes later), `is_equipped`, `owns`, `get_card_id`, `get_instance_ids`, `get_equipped_ids` (owned, no repeats, ascending: what `Deck.build` reads), `count_of`; M7-T1: `get_next_instance_id`, `restore(cards, equipped, next_instance_id)` (load) |
| `Deck` | `deck.gd` | M3-T1 (real) | Draw pile (top = index 0), hand, discard, energy for one battle | `build` (equipped only, ascending instance id then shuffled with the Rng; cards missing from the catalog are left out with an error), `start_round` (discard hand, draw `hand_size`, energy = `energy_per_round`, no carry-over), `discard_hand`, `draw` (reshuffles the discard pile when the draw pile is empty; returns how many were drawn), `can_afford`, `spend` (`ERR_NOT_IN_HAND` / `ERR_NOT_ENOUGH_ENERGY` change nothing; success emits `card_spent`), `size` = `total_cards` always |
| `CardEffects` | `card_effects.gd` | M3-T2 (real) | Nothing (stateless) | `is_allowed_in_arena`, `valid_targets(definition, state, side)` (living units of that side for `ally`, of the other for `enemy`; empty when no choice is needed), `can_play` / `apply` for cards (only on a hero's turn; errors `ERR_BATTLE_OVER`, `ERR_INVALID_ACTION`, `ERR_ARENA_BLOCKED`, `ERR_INVALID_TARGET`; arena checked before target; energy is `Deck`'s), `can_use_ability` / `use_ability` (the active unit must know it; same arena and target checks), `effect_damage` (round(X * resistance), at least `min_damage`, nothing rolled), `status_kind` (`<stat>_up` / `<stat>_down`). Returns events and never writes `event_log`; whoever drives the play logs them. A rejected use changes nothing. |
| `OverworldState` | `overworld_state.gd` | M5-T1 (real) | Terrain and per-tile costs, objects, party tile, stamina, day, Gold/Food/Wood | `setup_map` (every tile needs a known terrain; costs from `terrain_costs`, unlisted terrain impassable), `place_party`, `add_object` (checks type fields), `restore_object` (M7-T1: same checks, keeps a saved id), `map_id` (set by `OverworldMapData.apply_to`; saves store the map by it), `preview_path` (path, cost, affordable steps), `move_party` (cheapest path by stamina, 4 directions; paths go around objects so an object is only ever the last tile; cut at the last affordable tile; a resource pile walked onto is collected; events `party_step`, `move_cut`, `object_reached`, `resource_collected`), `end_day` (living heroes eat in party order while food lasts, hungry ones lose `starvation_hp_fraction` of max HP and can go down, then day + 1 and stamina set to `stamina_per_day`), `pick_up` (party must stand on the pile), `get_object_at`, `remove_object`, `get_resource`/`add_resource` (never below 0). Paths come from `Pathfinding.find_path` on its `Grid`, with object tiles passed as `impassable` unless they are the target. |
| `DungeonState` | `dungeon_state.gd` | M6-T1 (real) | Dungeon id, entrance, player position/yaw, defeated encounters | `enter` (sets every field, clears defeated), `set_player_pose` (written every physics frame by the dungeon scene), `mark_encounter_defeated` (once), `is_encounter_defeated`. [PLACEHOLDER] dropped on leaving, so a dungeon entered again starts fresh. |
| `DungeonData` | `dungeon_data.gd` | M6-T1 (real) | Read-only layout from `data/dungeons/<id>.json` (never saved): walls, start cell and facing, exits, named rooms, cell size, wall height | `load_file`/`parse` (bad files fill `errors`, never crash), `path_for`, `is_wall` (outside = wall), `is_exit`, `cell_to_world`/`world_to_cell`, `start_position`, `room_at`, `reachable_cells`; M6-T2: `encounters` (id, cell, enemy ids, zone radius), `get_encounter`, `encounter_position` |
| `GameState` | `game_state.gd` | M5-T4 (M6, M7 extend) | Everything saved (table in section 2) | `new_game`, `begin_encounter` → `CombatState.Setup`, `apply_combat_result`, `is_party_wiped`, `get_dungeon_entrance`, `enter_dungeon(object_id, layout)` (party on the entrance, on the overworld, no battle pending; location = DUNGEON), `leave_dungeon` (party back on the entrance tile, no stamina spent), `begin_dungeon_encounter(encounter_id, layout, content)` (M6-T2: enemies from the layout, arena dungeon; a defeated encounter is refused, also by `begin_encounter`) |
| `SaveSystem` | `save_system.gd` | M7-T1 (real) | Nothing (stateless); the only code that knows the save format (documented at the top of the file) | `to_dict`/`to_json`, `from_dict`/`from_json` → `LoadResult` (`ok`, `error`, `state`, `saved_at`), `can_save` (no battle pending), `save_to_slot` (written to a `.tmp` file, then moved over the slot), `load_from_slot` (`user://saves/slot_N.json`, `version` field; both take an optional folder for tests) |

Autoloads (Nodes, added in M5-T4, not in `src/core`):

- `GameManager` (`src/autoload/game_manager.gd`): holds `content: Content` and `state: GameState`; starts new games, loads/saves through `SaveSystem` (M7-T2: `can_save`, `save_game(slot)`, `read_slot`, `load_game(slot)` which drops any battle and opens the overworld or dungeon; `save_dir` lets tests use their own folder; M8-T1: `start_new_game` opens the overworld on a new game, `newest_save_slot`/`load_newest_save` back Continue on the main menu and Load Last Save on game over).
- `SceneRouter` (`src/autoload/scene_router.gd`): swaps scenes (`MainMenu → Overworld ⇄ Combat`, `Overworld → Dungeon ⇄ Combat → Overworld`) and plays transitions.
- `PauseMenu` (`src/scenes/ui/pause_menu.tscn`, M7-T2): Esc on the overworld, in a dungeon or in a battle pauses the tree and shows Resume / Save / Load / Quit to Main Menu. Save and Load open `save_load_menu.tscn` (`SaveLoadMenu`: `save_slot_count` slots from the rules, each showing day and save time, Empty or Damaged save; overwriting needs a second click). Save is disabled during battles. Scenes see Esc first, so an Esc that cancels a path preview or a selected card does not open it.

## 4. How scenes talk to core

Every scene follows the same loop:

```
input ──► build a request (CombatAction, target tile, card instance id)
      ──► call the core method ──► ActionResult
              ok == false → show nothing / a "can't do that" hint; state is unchanged
              ok == true  → animate result.events in order, then redraw from state
```

- Scenes **read** state through public fields and query methods (`get_reachable_tiles`, `preview_path`, ...),
  for example to highlight tiles or grey out a card.
- `CombatState` also emits `event_added(event)` for every event and keeps them all in `event_log`. A view may
  listen to the signal or animate `result.events`; both carry the same dictionaries. The log is what makes a
  battle reproducible per seed (M2-T4).
- Event dictionaries are `{"type": <EVENT_ id>, ...}`; the fields of each type are listed next to the constants in
  `combat_state.gd`. Views must ignore event types they don't know.

### A battle, start to end

```
Overworld scene: party walks into an enemy group
  └─ OverworldState.move_party stops on the object tile
GameManager / SceneRouter:
  setup := state.begin_encounter(object_id, enemy_ids, content)   # arena = overworld or dungeon by location
  combat := CombatState.new(); combat.setup(setup); combat.start()   # start() returns the first events
  SceneRouter opens the combat scene with `combat`
Combat scene loop:
  active unit is a hero  → player input → combat.apply_action(...)  (and, from M3-T3, play_card)
  active unit is an enemy → for a in EnemyAI.choose_actions(combat, id): combat.apply_action(a)
  until combat.is_over()
Back in GameManager:
  state.apply_combat_result(combat.get_result(), content)   # HP, gold, loot, remove enemy group
  victory → SceneRouter returns to the same overworld tile / dungeon position
  defeat  → game over screen (reload from save)
```

Inside `CombatState` a turn is: `Initiative.next_unit` → `StatusEffects.on_owner_turn_start` (Defend and buffs count
down) → at most one `move` → one of `attack` / `ability` / `defend` / `wait`, which ends the turn. When the round
ends, `StatusEffects.on_round_end` removes card and ability effects whose last round it was. `attack` calls
`Damage.roll_attack` with the shared `Rng` and applies `amount` with `UnitState.take_damage`.

### Saving

`SaveSystem.to_dict(GameState)` writes ids for definitions (hero id, card id, enemy id, map id, dungeon id) and
plain values for everything else, plus `rng` seed and state (as strings: they are 64-bit). Terrain is not saved: the
map is rebuilt from `data/maps/<map id>.json` and then the saved objects replace the map's. Loading rebuilds the
objects through `Content`, so a renamed data file never breaks a save; a changed id does. A missing field gets
its new-game value; a corrupt file (bad JSON, wrong type, unknown id, newer version, a tile or position that does not
fit the map) returns `LoadResult.ok = false` with a message and never calls `push_error`. A pending battle is never
saved (`save_to_slot` returns `ERR_BUSY`). The pause menu (M7-T2) is the only place the player saves and loads.

## 5. Conventions

- **Ids** are `StringName` (`&"fire"`) and must come from `Ids`. Unit ids and card instance ids are `int`.
- **Errors in requests** (illegal move, not enough energy) are `ActionResult.failure(ERR_...)`, never `push_error`.
  `push_error` is for programmer errors (unknown stat id, calling a stub). GUT fails any test that triggers one.
- **Randomness**: only `Rng`. Never `randi()`, `randf()`, `Array.shuffle()` or `pick_random()` in `src/`.
- **Numbers**: from `RulesConfig` or the definitions, never literals in rules code. The neutral resistance `1.0`
  and "range 1 = melee" are definitions of the format, not tunable numbers.
- **Square grid** is a placeholder: only `Grid.neighbors` and `Grid.distance` may assume it.
- **Stubs**: only M1-T1 and M9-T1 may add them. Each is marked `# STUB M1-T1 -> <task>` (or `# STUB M9-T1 -> <task>`) and
  calls `push_error("STUB M1-T1: ...")` (`"STUB M9-T1: ..."`) so a test that reaches one fails. The task named after the
  arrow replaces every stub in its files with real code and tests. `grep -rn "STUB M9-T1" src/` lists what is left;
  `test_core_architecture.gd` checks the marker names a task and the `push_error` follows it.


## 6. Phase 2: commander, stacks, timeline and free overworld (M9 to M14)

Written in M9-T1. ROADMAP section 4b has the rules and numbers; this section says where they live in code,
which old class each new one replaces, and which old tests each later task touches. Every class below exists in
`src/core/` with its public methods; bodies are `# STUB M9-T1 -> <task>` until that task lands.

### 6.1 How v2 replaces v1: side by side, then switch, then delete

Phase 2 replaces most of the battle and the overworld movement. Rewriting `CombatState` or `OverworldState` in
place would break the combat and overworld scenes (and their scene tests) from the first logic task until the
matching scene task, weeks of a game that does not run. So:

1. **Logic tasks (M9, M10, M12-T1, M12-T3, M13-T1) build v2 next to v1.** New behaviour goes into new classes
   (`BattleState`, `Timeline`, `StackState`, ...) or new methods on existing ones (`Damage.roll_stack_attack`,
   `Grid.footprint_tiles`, `Deck.start_cycle`, ...). Nothing v1 calls changes meaning, so **every v1 test keeps
   passing unchanged** and the game stays playable after every PR.
2. **Scene tasks switch over.** M11-T1 / M11-T2 move the combat scene and `GameState`'s battle flow to `BattleState`;
   M13-T2 moved the overworld scene to free movement. After that the v1 path is unused but still compiles.
3. **M14-T1 deletes v1**: the classes, methods, data folders and tests marked "v1, removed in M14-T1" below,
   listed one by one in its PR with the reason (ROADMAP 4b.3 "superseded rules"). It also bumps `SAVE_VERSION` to 2.

This replaces the "rewrite the old tests in the same PR" wording of ROADMAP 4b.3 for the classes below: old tests
are not rewritten piecemeal, they are deleted together with the code they test, once nothing uses it.

**M11-T1 (battle scene).** The v2 battle has its own scene, `src/scenes/combat/battle.tscn` (`BattleView`,
`BattleGridView`, `BattleInput`), beside `combat.tscn`. It draws the 16x13 / 10x8 grid (one tile = 2 world
units), sizes units to their footprint, badges creature stacks with their count, and takes move, attack, wait
and defend for **both** sides until M11-T4 connects `BattleAI`. Opened alone (F6) it plays a preview battle.
The game itself still opens `combat.tscn`; M11-T2 routes `GameManager` to the new scene.

### 6.2 Who owns what (v2)

| State | Owner | Saved? | Added in |
|---|---|---|---|
| Unit type definitions (creatures, champions, commander) | `Content.units` (`DataCatalog` of `UnitTypeData`) | No | M9-T5 |
| Creature stacks and champions between battles | `GameState.army` (`Army`) | Yes | M10-T3 |
| The commander: level, XP, SP, KN, HP, pending card offers | `GameState.commander` (`CommanderState`) | Yes | M10-T3 |
| Which champion a card is slotted on | `GameState.collection` (`CardCollection`) | Yes | M10-T9 |
| Creatures for sale at the base | `GameState.recruiting` (`Recruiting`) | Yes | M12-T3 |
| Party position (float) on the overworld | `GameState.overworld.party_pos` (`OverworldState`) | Yes | M13-T1 |
| Overworld cost field and paths | `OverworldState.nav` (`OverworldNav`) | No (rebuilt from the map) | M13-T1 |
| A v2 battle in progress | `BattleState` (owned by the combat scene) | No | M10-T3 |
| Units inside a v2 battle | `BattleState.stacks` (**copies** of army stacks, champions and the commander) | No | M10-T3 |
| Turn order | `BattleState.timeline` (`Timeline`, unit ids only) | No | M10-T2 / M10-T3 |
| Commander cards played this turn, champion card cycle, champion cards used this cycle | `BattleState` | No | M10-T4 / M10-T9 |

The two rules of section 2 hold: one owner per piece of state, and battles work on copies. `GameState.apply_battle_result`
(M10-T3) is the single place a v2 battle (played or auto-resolved) writes back: stack counts (top creature healed, a wiped
stack leaves the army), champion HP (a fallen one comes back with 1 HP), commander HP (at least 1 after a victory), gold
(`battle_gold_fraction` of the beaten creatures' gold cost [PLACEHOLDER]), loot, XP (from M12-T1).
`GameState.party` stays until M14-T1 for the v1 battle.

### 6.3 New classes

| Class | File | Done in | Replaces (v1, removed in M14-T1) | What it is |
|---|---|---|---|---|
| `UnitTypeData` | `unit_type_data.gd` | M9-T2 (format), M9-T5 (files) | `UnitData`, `EnemyData`, `Stats` | Read-only stat block per creature type, champion or the commander: HP, ATK, DEF, DMG range, INI, MOV, RNG, shots, size, traits, resistances, abilities, tier, cost, growth, MAG (champions). `get_resistance`, `has_trait`, `is_ranged`, `validate`. Format in `data/README.md`. |
| `StackState` | `stack_state.gd` | M9-T2 | `UnitState` | A unit type plus `count` and `top_hp` (4b.4.1). Champions and the commander are stacks of count 1, so battle, timeline, damage and AI handle one kind of unit. `from_type`, `copy_for_battle`, `get_total_hp`, `is_dead`, `take_damage` (returns creatures killed), `heal` (never above `start_count`), `get_stat` / `set_modifier` / `remove_modifier` (same rule as `UnitState`), plus battle fields `anchor`, `shots_left`, `has_retaliated`, `ability_uses`, `statuses`. M9-T3 adds `can_shoot` (ranged type with shots left) and `clear_retaliation` (BattleState calls it at the start of the stack's own turn). `split_off` makes the second half for the trait `split` (`has_split`, `split_from`, `whole_start_count`). |
| `Army` | `army.gd` | M9-T2 | `GameState.party` | Up to `army_max_stacks` creature stacks (same type merges) plus champions (kept apart, never merged). `add_creatures`, `set_creature_count` (after a battle; 0 removes), `remove_stack`, `find_stack`, `add_champion`, `get_champion`, `get_slowest_mov`. |
| `CommanderState` | `commander_state.gd` | M10-T3 (progression fields used by M12-T1) | the party as "the player" | The player's hero: `type` (kind commander), `level`, `xp`, `spell_power`, `knowledge`, `current_hp`, `pending_offers` (one per level reached, oldest first; `get_offer` is the one to pick from now). `create`, `get_max_hp`, `get_max_energy` (3 + floor(KN / 2)), `get_hand_size` (2 + floor(level / 2)), `make_battle_stack` (above level 1 the stack gets a copy of the stat block with the higher HP, because `StackState` counts creatures from `type.hp`). |
| `Timeline` | `timeline.gd` | M10-T2 | `Initiative` | Initiative timeline (4b.4.3): `next_at` per unit, interval = scale / INI, random start offset, ties INI → player side → lower id. `add_unit`, `remove_unit`, `next_unit`, `end_turn`, `wait` (half interval), `act_now`, `delay` (once until the unit has taken a turn, `is_delayed` [PLACEHOLDER]), `add_twin` (a unit that joins mid-battle at another one's place, no roll), `set_initiative` (rescales the wait; INI below 1 counts as 1), `preview_turns(n)` and `copy()` for card previews (neither changes state), `get_next_at`, `get_ini`, `get_unit_ids`, `get_active_unit`. A turn is `next_unit` then exactly one of `end_turn` / `wait` (or `remove_unit` if the unit dies on its own turn); `next_unit` during a turn is an error. Times closer than 1e-6 are a tie. Scale is `timeline_scale` in `RulesConfig`. |
| `PowerRating` | `power_rating.gd` | M9-T4 | (new) | Stateless 4b.4.8 formulas: `creature_power`, `stack_power` (wounded counts less), `champion_power`, `commander_power`, `hero_bonus`, `army_power`, `stacks_power`, `threat_label` (`THREAT_*`). Weights from `RulesConfig`. |
| `AutoCombat` | `auto_combat.gd` | M10-T7 | (new) | Stateless 4b.4.9: `win_chance`, `winner_loss_fraction`, `player_power(battle)` / `enemy_power(battle)` (living units as they stand; no hero bonus once the commander is down), `preview(battle)` (odds, no roll), `resolve(battle)` (one roll, applies the losses, ends the battle, returns a `Result` with the losses per unit). Creature stacks lose whole creatures, champions and the commander lose HP. Works on a `BattleState` right after setup or mid-battle, so the result goes through the normal `get_result` → `apply_battle_result` path, and it emits the same events as a played battle. Numbers are `auto_*` in `RulesConfig`. |
| `HeroProgression` | `hero_progression.gd` | M12-T1 | (new; v1 XP was display only) | Stateless 4b.4.11: `xp_for_victory`, `xp_for_level` (total XP), `add_xp` (stat gains, stores one offer per level before it is shown), `max_offer_tier`, `roll_offer` (3 distinct, tier cap, game Rng: a rarity by weight, then any card of it), `choose_offer`. Called by `GameState.apply_battle_result` (`Loot.xp`, `Loot.levels_gained`) and `GameState.choose_offer`. |
| `Recruiting` | `recruiting.gd` | M12-T3 | (new) | Base stock (4b.4.12): `available` per type, `last_growth_day`. `setup` (one week of growth), `is_for_sale` (creatures with weekly growth above 0), `price`, `buy` (gold, availability, merge, cap; `creatures_recruited` event), `on_new_day` (growth on day 8, 15, ...; a late call adds every missed week). |
| `OverworldNav` | `overworld_nav.gd` | M13-T1 | 4-direction `OverworldState.move_party` / `preview_path` | Free movement (4b.4.10): terrain cost field from `RulesConfig.move_costs`, paths by 8-direction A* (Godot `AStarGrid2D`, 2 cells per unit) then string pulling that only takes a straight shortcut when it is clear and not dearer, around object circles, `path_cost` / `segment_cost` (length × terrain, split at tile edges), `cut_path` (last affordable point), `stop_at_zone` (enemy zones), `daily_stamina(army)` (from `Army.get_slowest_mov`). Done in M13-T1. |
| `BattleState` | `battle_state.gd` | M10-T3 (cards M10-T4, abilities M10-T5, champion cards M10-T9) | `CombatState` | One v2 battle. `Setup` (commander and an optional `commander_anchor`, `Placement`s of army stacks and champions, enemy stacks, arena), `Result` (counts left per type, champion HP, champions down, commander HP, killed enemy power, defeated enemy stacks). `check_setup(config)` (static, no error: the reason a deployment is refused, for the deployment screen), `setup` (refuses too many units, tiles outside the left `deploy_columns`, overlaps, units over `max_dungeon_unit_size` in dungeons on either side; ids: commander 1, placements, enemies), `start`, `check_action`, `apply_action` (reuses `CombatAction`; MOVE takes an anchor tile; WAIT = half interval later; ABILITY (M10-T5) spends one of the stack's uses, takes a target unit or an area's centre tile and works for both sides; `multi_strike` melee hits every adjacent enemy), `check_card_turn` (cards locked: commander down, not its turn, no deck, `ERR_CARD_LIMIT` = its one card a turn is played), `get_cards_left`, `is_commander_waiting`, `get_next_hand_size` (a new hand and full energy at the start of each commander turn, discarded at its end; WAIT keeps both), `play_champion_card` / `check_champion_card` (unit id, instance id, target: the champion's action, no energy, its MAG, once per cycle), `get_champion_cards(unit_id)`, `get_champion_card`, `is_champion_card_played` (M10-T9; copied from the collection's slots at setup), `check_card` / `play_card` (instance id, target unit or centre tile; pays energy, then `BattleCards.apply_card` with SP; ends the turn only when the last enemy or the commander falls), cycles, for champion cards only (`cycle`, `cycle_started_at`, `get_cycle_waiting` = stacks still to act before the cycle ends; checked when a turn ends, and `cycle_cap_time` when one starts), queries (`get_active_stack`, `get_stacks_on_side`, `get_stack_at`, `get_distance`, `has_adjacent_enemy`, `get_reachable_anchors`, `get_move_path`, `get_attack_targets`, `preview_turns`, `is_commander_down`), `get_result`. Trait `split`: a stack that is hit and survives becomes two (`_try_split`), so units can join `stacks` mid-battle; `get_whole_stack(unit_id)` puts the halves back together for results and losses. Same event contract as `CombatState` plus `cycle_ended`, `hand_discarded`, `next_hand_raised`, `creatures_killed`, `retaliated`, `timeline_changed`, `stack_split`. |
| `BattleCards` | `battle_cards.gd` | M10-T4 (abilities M10-T5, champion cards M10-T9) | `CardEffects` | Stateless effects for `BattleState`: `check_card`, `check_use` and `valid_targets` (any side, so abilities and enemies can share them), `apply_card` (power = SP or a champion's MAG), `scaled_amount`, `damage_by_unit` (exact damage per unit, also for previews), `area_targets`, `preview_timeline` (the turn order a card would produce), `ability_amount` (per creature x count or MAG, capped), `ability_for` (the ability with that number filled in: pass it with power 0 to `apply_card`, `valid_targets` or `damage_by_unit`), `check_ability` (known, uses left, then `check_use`), `check_champion_card` (its turn, in its slots, not played this cycle, then `check_use`). Effects and fields are in `data/README.md`. |
| `BattleAI` | `battle_ai.gd` | M10-T6 | `EnemyAI` | Stateless, read-only, no dice, never illegal. `choose_actions(battle, unit_id)`: optional MOVE, then ATTACK, ABILITY or DEFEND. Everything is compared as power (`PowerRating.creature_power` per HP, average damage): an attack is worth the HP it takes minus what the retaliation costs, areas count friends, a status counts what it changes in hits dealt or taken. A stack attacks whenever it can reach somebody (shooters always can, and move only to gain damage), uses an ability worth more than its best attack, else walks toward the nearest place to attack from (`Pathfinding.costs_to_goals`). The commander does not advance while its army lives. `choose_card(battle)` for simulated commanders: one card at a time (`{}` = done), because each card changes the battle; play it, ask again, then `choose_actions`. |

**Not added: `ChampionState`.** ROADMAP M10-T9 listed `champion_state.gd`, but a champion's HP already lives in its
`StackState` inside `Army`, and which cards sit in its slots belongs with the card instances in `CardCollection`
(one owner per piece of state). Cards used this cycle are battle state in `BattleState`. M10-T9's file list is updated.

### 6.4 Existing classes that grow (v1 behaviour unchanged)

| Class | New (task) | v1 part removed in M14-T1 |
|---|---|---|
| `Ids` | Phase 2 lists so far: `STAT_INI`, `STACK_STATS`, `UNIT_KIND_*`, `TRAIT_*` (M9-T1). `STAT_DAMAGE_PCT`, `STACK_MODIFIERS`, `BATTLE_CARD_EFFECTS`, `BATTLE_CARD_TARGETS` (M10-T4). Later: `road` terrain (M13-T1; the base is the existing `town` object: M12-T3 kept the id, so maps and saves need no change), rarity (M12-T1) | v1 stats `mag`, `res`, `spd` if unused |
| `RulesConfig` | One field group per task, listed in `data/README.md` "Phase 2 formats" | `initiative_die`, hit chances, variance, `combat_grid_*`, `max_party_size`, `food_per_hero_per_day`, ... |
| `Content` | `units` catalog (M9-T5) | `heroes`, `enemies` |
| `Damage` | `roll_stack_attack`, `expected_stack_damage`, `stack_attack_mod`, `stack_ranged_multiplier`, `can_retaliate`, `can_attack_at`, and `resolve_stack_attack` (shot spending, damage, then retaliation in one call, returns a `StackAttackOutcome`; BattleState M10-T3 uses it) (M9-T3) | `roll_attack`, `expected_damage`, `hit_chance`, `raw_damage`, `distance_multiplier` |
| `Grid` | `footprint_tiles`, `footprint_fits`, `footprint_distance`, `footprint_in_bounds`, `is_footprint_in_range` (M10-T1) | — |
| `Pathfinding` | `find_path_sized`, `reachable_anchors` (flying, footprints) (M10-T1), `costs_to_goals` (distance to the nearest of several goals from everywhere, for the AI) (M10-T6) | — |
| `Deck` | `deal_hand(hand_size, max_energy, rng)`: the hand of one commander turn; `next_hand_bonus` (draw cards) adds to it once (M10-T4, changed 2026-12-24) | `start_round` |
| `CardCollection` | `slot_card`, `unslot_card`, `get_slotted`, `get_slot_owner`, `get_slot_counts`; `get_equipped_ids` and `is_equipped` leave slotted cards out, and an unslotted card is back in the deck if it was there before (M10-T9) | — |
| `EffectData` / `CardData` / `AbilityData` | `tier`, `battle_amount`, `per_sp`, `duration_turns`, `area_size`, `chain_count`, `chain_percent`, `works_in_v1` (M10-T4), `rarity` (M12-T1), `uses_per_battle`, `per_creature` (M10-T5) | `duration_rounds`; `amount` takes the value of `battle_amount` |
| `StatusEffects` | owner parameter widened from `UnitState` to `UnitState` or `StackState` (legal stats `Ids.STATS` / `Ids.STACK_STATS`; Defend raises only DEF on a stack) (M10-T3) | `apply_for_rounds`, `on_round_end` |
| `GameState` | `army`, `commander`, `begin_battle(source_id, enemy_ids, placements, content) -> BattleState.Setup` (overworld group or dungeon encounter), `apply_battle_result` (M10-T3); `choose_offer`, `Loot.xp` / `levels_gained` (M12-T1); `recruiting` (M12-T3) | `party`, `begin_encounter`, `apply_combat_result`, `is_party_wiped` |
| `OverworldState` | `nav`, `party_pos`, `place_party_at`, `object_positions` / `get_object_pos`, `object_near`, `move_party_to(point)`, `preview_path_to(point)`, float `stamina` (M13-T1); `end_day` feeding stacks moves to M14-T1 (it needs M9-T2's `Army` and a starvation rule for stacks) | `party_tile`, tile `move_party`, `preview_path` |
| `OverworldMapData` | object `pos` floats, `party_start_pos` (M13-T1); `pos` defaults to the tile centre and must lie inside the object's tile | `tile`-only objects |
| `SaveSystem` | each task above saves its own state (ROADMAP 4b.3); version bump and old-save message in M14-T1 | `party` block |

### 6.5 A v2 battle, start to end (from M11-T2)

```
Overworld: the commander's path enters an enemy group's zone (OverworldNav.stop_at_zone, M13-T1)
Deployment screen (M11-T2):
  pick up to 5 (dungeon 3) stacks and champions from GameState.army, place them in the left 3 columns
  setup := state.begin_battle(object_id, enemy_ids, placements, content)  # BattleState.Setup, M10-T3
  battle := BattleState.new(); battle.setup(setup)
  [Auto] → AutoCombat.preview(battle) shows odds → AutoCombat.resolve(battle)   # M10-T7, M11-T5
  [Fight] → battle.start()
Combat scene loop:
  active unit is the player's commander → move, play_card(...) any number of times, then one action
  active unit is a player stack/champion → move, then attack / ability / champion card / defend / wait
  active unit is an enemy → for a in BattleAI.choose_actions(battle, id): battle.apply_action(a)
  timeline bar = battle.preview_turns(12); hovering a card = BattleCards.preview_timeline(...)
Back in GameManager:
  loot := state.apply_battle_result(battle.get_result(), content)      # counts, HP, gold, loot, XP
  level up → HeroProgression offers are already in commander.pending_offers → level-up screen (M12-T2)
    shows commander.get_offer(), calls state.choose_offer(card_id), repeats until get_offer() is empty
```

### 6.6 Save format v2

Format version stays `1` while fields are added (every field is optional and a missing one gets its new-game
value, so no step breaks loading). New blocks, each added by the task that adds the state:

```
"army":       {"stacks": [{"type": unit type id, "count": int >= 1}, ...],
               "champions": [{"type": unit type id, "hp": int >= 1}, ...]}                         (M10-T3)
"commander":  {"type": unit type id, "level", "xp", "sp", "kn", "hp", "pending_offers": [[card ids], ...]}  (M10-T3; offers M12-T1)
"collection": {..., "slots": [{"instance": int, "champion": unit type id}, ...]}                   (M10-T9)
"recruiting": {"available": {unit type id: int >= 0}, "last_growth_day": int >= 1}                 (M12-T3)
"overworld":  {..., "party_pos": [x, y] floats, objects with "pos": [x, y]}                        (M13-T1)
```

M14-T1 sets `SAVE_VERSION = 2`, removes the `party` block, and makes a version 1 file fail with a clear
"this save is from an older version" message (camilo agreed old saves may stop loading, ROADMAP 4b.7 #14).

### 6.7 Old tests: who touches what

Because v2 is built beside v1 (6.1), **no M9 to M13 logic task rewrites or deletes an existing test**. New tests go
in new files. The exceptions and the final removal:

| Task | Existing test files touched | Why |
|---|---|---|
| M9-T1 | `tests/unit/test_core_architecture.gd` (extended, nothing removed) | Phase 2 classes and `# STUB M9-T1` markers are checked like the M1-T1 ones |
| M9-T5 | none: its tests go in a new `tests/unit/test_unit_roster.gd` (the roadmap said `test_units.gd`, which already tests the v1 heroes and enemies) | |
| M10-T8 | none: its tests go in a new `tests/unit/test_card_pool.gd` (the roadmap said `test_deck.gd`, which tests v1 `Deck`). The 6 kept cards gain v2 fields; their v1 fields keep their values | |
| M10-T3 | none expected. If widening `StatusEffects`' owner type changes an error message a test checks, that test is updated and listed | |
| M10-T6 | none: new `tests/unit/test_battle_ai.gd` and `tests/unit/test_battle_sim_v2.gd` (the roadmap names were the v1 `test_enemy_ai.gd` / `test_battle_sim.gd`) | |
| M11-T1, M11-T2 | `tests/scene/test_combat_view.gd`, `test_combat_input.gd`, `test_combat_hud.gd`, `test_combat_result.gd`, `test_combat_camera.gd`, `test_encounter_flow.gd`, `test_dungeon_encounters.gd` (scene) | The combat scene now shows a `BattleState`: tests that build a v1 `CombatState` are rewritten to the v2 battle, each listed in the PR |
| M13-T2 | `tests/scene/test_overworld_input.gd` | Click-to-move in any direction replaces tile clicks |
| M14-T1 | **deletes** `test_initiative.gd`, `test_damage.gd` (v1 cases), `test_combat_state.gd`, `test_combat_cards.gd`, `test_card_effects.gd` (v1 cases), `test_enemy_ai.gd`, `test_battle_sim.gd`, `test_status_effects.gd` (round cases), `test_units.gd` (heroes/enemies), v1 parts of `test_game_state.gd`, `test_overworld.gd` (tile movement), `test_save.gd` (`party`, version 1) | Their classes and rules are gone; v2 tests cover the replacements. Each deleted test listed with its v2 replacement |

### 6.8 Decisions taken in M9-T1 (and roadmap updates)

- `BattleState`, `BattleCards` and `BattleAI` are new classes instead of in-place rewrites of `CombatState`,
  `CardEffects` and `EnemyAI` (6.1). The M10 file lists in ROADMAP 4b.6 are updated to match.
- No `ChampionState` (6.3).
- The commander's stat block is a unit file, `data/units/commander.tres` (M9-T5), so it gets a portrait and power
  like any unit.
- The v2 battle grid sizes are new rules fields (`battle_grid_*`), so v1 battles keep 10x8 and 6x5.
- `Ids.SIDE_HERO` means "the player's side" in v2 (stacks, champions and the commander); it is not renamed.
- ROADMAP 4b.4.5 says the commander gains +20 HP per level and 4b.4.11 says +10. The code reads one rules number,
  `commander_hp_per_level`; M10-T3 uses **20** (4b.4.5) until camilo picks.
