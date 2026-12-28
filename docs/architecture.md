# Architecture

This is the map of the game's code. It says what each core class does, who owns which state, and
how scenes talk to the core. Later tasks keep it current when they change a public method or move state.
Section 7 is the plan for phase 3 (M15 to M21): who owns the new state and which task fills in which part.
Section 8 is the same for phase 4 (M22): the story of act 1, encounters, and passives.
Sections 1 to 5 describe the game as it runs today. Section 6 records how phase 2 replaced the first battle
system and what was removed (M14-T1).

Rules behind it (from `CLAUDE.md`): game rules are plain GDScript classes in `src/core/` with no Node
dependencies; all randomness goes through `Rng`; numbers live in `data/`.

## 1. Layers

```
data/ (.tres, .json files)   read-only definitions, maps and rule numbers
   │  loaded once by Content (maps and dungeons when entered)
   ▼
src/core/ (RefCounted)       all game rules and all game state; tested headless with GUT
   ▲  actions in │ events and queries out
   │             ▼
src/autoload/ (Nodes)        GameManager holds the one GameState and the Content; SceneRouter swaps scenes;
                             Audio plays every sound by id; WorldFilter draws the dark pixel look
src/scenes/ (Nodes)          draw state, play animations, turn input into actions
```

- **Core never references a Node, a scene or an autoload.** It can be created and driven from a test with no scene tree.
  `tests/unit/test_core_architecture.gd` fails if any script in `src/core/` extends Node.
- **Scenes never change core state directly.** They call a core method that validates the request
  (`BattleState.apply_action`, `OverworldState.move_party_to`, ...) and then redraw from state or animate the returned events.
- **Data is read-only at runtime.** `UnitTypeData`, `CardData`, `AbilityData` and `RulesConfig` are never modified
  during play. Anything that changes lives in a state class (`StackState`, `CardCollection`, ...).

## 2. Who owns what

| State | Owner | Saved? | Notes |
|---|---|---|---|
| Rule numbers, unit type and card definitions | `Content` (held by `GameManager`) | No | Loaded from `data/` at startup. Passed into methods as a parameter. |
| The whole game | `GameState` (one, held by `GameManager`) | Yes | Everything a save file needs, nothing else. |
| Creature stacks and champions between battles | `GameState.army` (`Army`) | Yes | |
| The commander: level, XP, SP, KN, HP, pending card offers | `GameState.commander` (`CommanderState`) | Yes | |
| Owned cards, the equipped list | `GameState.collection` (`CardCollection`) | Yes | Cards are instances (instance id → card id). |
| Creatures for sale at the base | `GameState.recruiting` (`Recruiting`) | Yes | |
| Map, party position (float), stamina, day, gold, map objects | `GameState.overworld` (`OverworldState`) | Yes | |
| Equipment worn, and what nobody wears | `CommanderState.gear` (`GearState`) and `StackState.gear`; `Army.gear_bag` | Yes | Sections 7 and 8. |
| Permanent passives found | `CommanderState.passives` (`PassiveState`) | Yes | Section 8. |
| Dungeons cleared, battles won, game won, friendly factions, story moments shown | `GameState.progress` (`RoadProgress`) | Yes | Sections 7 and 8. |
| Region of each tile, region names | `OverworldState.regions`, `region_names` | No | Rebuilt from the map file, like the terrain. |
| Overworld cost field and paths | `OverworldState.nav` (`OverworldNav`) | No | Rebuilt from the map. |
| Current dungeon, first-person position, defeated encounters | `GameState.dungeon` (`DungeonState`) | Yes | `null` while on the overworld. |
| Randomness | `GameState.rng` (`Rng`) | Yes (seed + state) | The only `Rng` in the game. Battles use the same object. |
| The chosen formation and the player's own ones | `GameState.tactics` (`ArmyTactics`) | Yes | |
| Choices on the deployment screen | `Deployment` (owned by the deployment scene) | No | |
| A battle in progress | `BattleState` (held by `GameManager`, shown by the battle scene) | No | Saving is disabled during deployment and battle [PLACEHOLDER]. |
| Units inside a battle | `BattleState.stacks` | No | **Copies** of army stacks, champions and the commander, plus the enemies. |
| Turn order | `BattleState.timeline` (`Timeline`) | No | Stores unit ids only. |
| Buffs/debuffs | `StackState.statuses` (`StatusEffects`) | No | Cleared at the end of a battle. |
| Deck, hand, mana | `BattleState.deck` (`Deck`) | No | Built from `collection.equipped`. |
| Commander cards played this turn | `BattleState` | No | |

Two rules keep this simple:

1. **One owner per piece of state.** Other classes get it as a method parameter for the length of a call and do not keep a reference.
   For example `StatusEffects` is passed its owner `StackState` instead of storing it (that would also be a reference cycle).
2. **Battles work on copies.** `BattleState` copies the units (`StackState.copy_for_battle`) and at the end returns a
   `BattleState.Result`. `GameState.apply_battle_result` is the single place that writes a battle, played or
   auto-resolved, back into the game: stack counts (top creature healed, a wiped stack leaves the army), champion HP
   (a fallen one comes back with 1 HP), commander HP (at least 1 after a victory), gold (`battle_gold_fraction` of the
   beaten creatures' gold cost [PLACEHOLDER]), loot cards, XP, and the beaten enemy group. Buffs and battle positions can
   never leak into the overworld.

## 3. Classes

### Shared definitions and data format

| Class | File | What it is |
|---|---|---|
| `Ids` | `ids.gd` | Every string id that may appear in data or travel between classes: sides, stats, unit kinds, traits, damage types, arenas, AI profiles, card effects, targets and rarities, resources, terrain, map object types. A value is legal in data only if it is listed here. `SIDE_HERO` means the player's side (stacks, champions and the commander). |
| `RulesConfig` | `rules_config.gd` | Every rule number, loaded from `data/rules/default_rules.tres`; field groups are listed in `data/README.md`. `get_battle_grid_size(arena)`, `get_deploy_slots(arena)` (stacks, before passives), `is_passable(terrain)`. `validate()` lists problems. |
| `UnitTypeData` | `unit_type_data.gd` | Read-only stat block per creature type, champion or the commander: HP, ATK (the damage of one creature), INI, MOV, RNG, size, traits, resistances, abilities, tier, cost, growth, MAG (champions and enemy commanders), `passives` (enemy commanders). `get_specials` and `get_special` cover `special` and `passives`. `get_resistance`, `has_trait`, `is_ranged`, `validate`. Format in `data/README.md`. |
| `EffectData` | `effect_data.gd` | What a card or ability does: one effect, target, amount, stat, duration in turns, damage type, `per_sp`, area, chain, `allowed_arenas`; `is_allowed_in(arena)`, `needs_target_choice()`, `needs_tile_choice()`, `validate()`. Base of `CardData` and `AbilityData`. |
| `CardData` | `card_data.gd` | `EffectData` plus the mana `cost`, `tier`, `rarity` and `is_obtainable` (false = never found by chance). |
| `AbilityData` | `ability_data.gd` | `EffectData` for a unit ability (no cost; draw not allowed), plus `uses_per_battle` and `per_creature`. Units list theirs in `UnitTypeData.abilities`. |
| `DataCatalog` | `data_catalog.gd` | Loads every `.tres` in a folder, checks the type and `validate()`, indexes by id, reports bad files in `errors` instead of crashing. |
| `Content` | `content.gd` | Rules plus the `cards`, `units`, `gear`, `encounters`, `story` and `passives` catalogs. `Content.load_default()` reads `res://data`; `load_from(rules_path, cards_dir, ...)` reads other folders. Never saved. |
| `Portraits` | `portraits.gd` | Loads a unit's portrait PNG, or the generic one when it is missing. |
| `ActionResult` | `action_result.gd` | Return value of every state-changing call: `ok`, `error` (an `ERR_` id) and `events`. A failed action changes nothing. |
| `CombatAction` | `combat_action.gd` | A request for `BattleState.apply_action`: `move`, `attack`, `ability` (id plus a target unit or tile), `defend` or `wait`. |

The data file formats are documented in [`data/README.md`](../data/README.md).

### The army and the commander

| Class | File | What it is |
|---|---|---|
| `StackState` | `stack_state.gd` | A unit type plus `count` and `top_hp` (4b.4.1). Champions and the commander are stacks of count 1, so battle, timeline, damage and AI handle one kind of unit. `from_type`, `copy_for_battle`, `get_total_hp`, `is_dead`, `take_damage` (returns creatures killed), `heal` (never above `start_count`), `get_stat` / `set_modifier` / `remove_modifier` (modifiers by source: the same source and stat replaces, never stacks), plus battle fields `anchor`, `has_retaliated`, `ability_uses`, `statuses`. M9-T3 adds `can_shoot` (ranged type) and `clear_retaliation` (BattleState calls it at the start of the stack's own turn). `split_off` makes the second half for the trait `split` (`has_split`, `split_from`, `whole_start_count`). |
| `Army` | `army.gd` | Up to `army_max_stacks` creature stacks (same type merges) plus champions (kept apart, never merged). `add_creatures`, `set_creature_count` (after a battle; 0 removes), `remove_stack`, `find_stack`, `add_champion`, `get_champion`, `get_average_stealth`, `get_stealth` (by arena, 4j.1). |
| `CommanderState` | `commander_state.gd` | The player's hero: `type` (kind commander), `level`, `xp`, `spell_power`, `knowledge`, `current_hp`, `pending_offers` (one per level reached, oldest first; `get_offer` is the one to pick from now). `create`, `get_max_hp`, `get_max_mana` (`mana_per_battle` + floor(KN / 2) + passives: all the mana of a battle), `get_hand_size` (2 at level 1 and one more every 2 levels, plus passives and class skills), `make_battle_stack` (above level 1 the stack gets a copy of the stat block with the higher HP, because `StackState` counts creatures from `type.hp`). |
| `HeroProgression` | `hero_progression.gd` | Stateless 4b.4.11: `xp_for_victory`, `xp_for_level` (total XP), `add_xp` (stat gains, stores one offer per level before it is shown), `max_offer_tier`, `roll_offer` (3 distinct, tier cap, game Rng: a rarity by weight, then any card of it), `roll_level_offer` (the same with abilities of the skill tree, section 9), `choose_offer`. Called by `GameState.apply_battle_result` (`Loot.xp`, `Loot.levels_gained`) and `GameState.choose_offer`. |
| `Recruiting` | `recruiting.gd` | Base stock (4b.4.12): `available` per type, `last_growth_day`. `setup` (one week of growth), `is_for_sale` (creatures with weekly growth above 0), `price`, `buy` (gold, availability, merge, cap; `creatures_recruited` event), `on_new_day` (growth on day 8, 15, ...; a late call adds every missed week). |
| `BuildingData`, `Settlement` | `building_data.gd`, `settlement.gd` | The buildings of the town (`data/buildings/`), and the level of each one that stands with the stock of the shop (`GameState.settlement`, saved). `GameState.build` builds and improves; the Town Hall's level is the town's: daily gold (`get_income`), and the most the others can have. The barracks' level opens creatures to recruit (`is_unlocked`, `UnitTypeData.barracks_level`) and tiers for stacks (`improve_tier`, `UnitTiers`, `StackState.barracks_tier`). `buy_card` sells ability cards by `trees` and tier, `buy_item` what `restock_shop` rolled. |
| `ItemPool` | `item_pool.gd` | Stateless: all equipment as one pool for the shop and for fights. `get_left`, `is_taken`, `price`. |
| `HeroClassData` | `hero_class_data.gd` | Read-only hero class from `data/classes/*.tres`: five ranks with their XP, bonuses and powers. `raise(type, ranks)` gives the stat block of a hero or miniboss at its ranks. |
| `HeroRanks` | `hero_ranks.gd` | XP of each champion in its class (`commander.hero_ranks`): `get_rank`, `raise`, `add_xp`. `BaseStats.raise` uses it; `GameState` adds the XP after a victory. |
| `PowerRating` | `power_rating.gd` | Stateless 4b.4.8 formulas: `stat_power` (by the stats alone, for `BattleAI`), `creature_power` (times the unit's measured `power_factor`), `stack_power` (wounded counts less), `champion_power`, `commander_power`, `hero_bonus`, `combine` (units that fight together), `army_power`, `group_power` (an enemy group in a battle), `stacks_power` (plain sum, for shares and kills), `threat_label` (`THREAT_*`). Weights from `RulesConfig`. |
| `CardCollection` | `card_collection.gd` | Owned card instances (instance id → card id) and the `equipped` list. `add_card` (new instance id, never reused; auto-equips for now [PLACEHOLDER]), `remove_card`, `equip`/`unequip`, `is_equipped`, `owns`, `get_card_id`, `get_instance_ids`, `get_equipped_ids` (what `Deck.build` reads), `count_of`, `get_next_instance_id`, `restore` (load). |
| `UnitSheet` | `unit_sheet.gd` | What the battle shows about one unit: the HP line over it and its stat sheet (stats, active buffs and debuffs). Only reads the `BattleState`. |
| `EnemyArmy` | `enemy_army.gd` | The size of an enemy group on a map or in a dungeon: `ids_from(group)` lists one unit id per creature from `army`, or from `enemies` when there is none; `check` validates an `army` value. |
| `NoticeMeter` | `notice_meter.gd` | How much one enemy group has noticed the party (4j.1), `value` 0 to 1. `advance` by units walked (map) or seconds (dungeon) fills it in range and in sight, and lets it fall otherwise; `add_hit`, `is_alarmed` (start to chase), `is_full` (battle). Static: `closeness`, `fill_rate`. |
| `FirstStrike` | `first_strike.gd` | Stateless 4j.1: `strength` of a strike from the army's power, `strike` (who is left and killed, weakest first; guards and bosses keep half their power; `leftover` goes into the next hit), `count_kills` (adds them to a `BattleState.Result` for gold and XP), `won_outright` (the result when nobody is left). |

There is no `ChampionState`: a champion's HP lives in its `StackState` inside `Army`.

### Battle

| Class | File | What it is |
|---|---|---|
| `FormationData`, `ArmyTactics` | `formation_data.gd`, `army_tactics.gd` | The ready-made formations (`data/formations/`), and which formation the army starts its battles in, with up to three the player arranged (`GameState.tactics`, saved). `apply(deployment, content)` lines the army up: the deployment screen does it when it opens, `TacticsScreen` on a layout without a battle (`Deployment.create_plan`). A new game has none (`BY_HAND`), so nothing is deployed until the player does it. |
| `Deployment` | `deployment.gd` | Which units go into a battle and where, before it starts: `create`, `place`, `remove`, `move_commander`, `unavailable_reason`, `can_fight`, `get_placements`, `make_setup`, `make_preview` (a set-up `BattleState` for the odds). Rules come from `BattleState.check_setup`. |
| `BattleState` | `battle_state.gd` | One battle: grid, units (copies), `Timeline`, `Deck`, `event_log`. `Setup` (commander and an optional `commander_anchor`, `Placement`s of army stacks and champions, enemy stacks, arena), `Result` (counts left per type, champion HP, champions down, commander HP, killed enemy power, defeated enemy stacks). `check_setup(config)` (static, no error: the reason a deployment is refused, for the deployment screen), `setup` (refuses too many units, tiles outside the left `deploy_columns`, overlaps, units over `max_dungeon_unit_size` in dungeons on either side; ids: commander 1, placements, enemies), `start`, `check_action`, `apply_action` (reuses `CombatAction`; MOVE takes an anchor tile; WAIT = half interval later; ABILITY (M10-T5) spends one of the stack's uses, or mana when a hero of the player uses it (`pays_mana`, `get_mana_cost`), takes a target unit or an area's centre tile and works for both sides; `multi_strike` melee hits every adjacent enemy), `check_card_turn` (cards locked: commander down, not its turn, no deck, `ERR_CARD_LIMIT` = its one card a turn is played), `get_cards_left`, `is_commander_waiting`, `get_next_hand_size` (a new hand and `mana_per_turn` more mana at the start of each commander turn, the hand is discarded at its end; WAIT keeps the hand and adds no mana; after a card, a move, an attack or an ability it ends the turn), `has_something_to_do` (false = `BattleView` passes the turn of a player unit that has acted, `check_card` / `play_card` (instance id, target unit or centre tile; pays mana, then `BattleCards.apply_card` with SP; ends the turn only when the last enemy or the commander falls), queries (`get_active_stack`, `get_stacks_on_side`, `get_stack_at`, `get_distance`, `has_adjacent_enemy`, `get_reachable_anchors`, `get_move_path`, `get_attack_targets`, `preview_turns`, `is_commander_down`), `get_result`. Trait `split`: a stack that is hit and survives becomes two (`_try_split`), so units can join `stacks` mid-battle; `get_whole_stack(unit_id)` puts the halves back together for results and losses. The events and their fields are listed next to the `EVENT_*` constants. |
| `Timeline` | `timeline.gd` | Initiative timeline (4b.4.3): `next_at` per unit, interval = scale / INI, random start offset, ties INI → player side → lower id. `add_unit`, `remove_unit`, `next_unit`, `end_turn`, `wait` (half interval), `act_now`, `delay` (once until the unit has taken a turn, `is_delayed` [PLACEHOLDER]), `add_twin` (a unit that joins mid-battle at another one's place, no roll), `set_initiative` (rescales the wait; INI below 1 counts as 1), `preview_turns(n)` and `copy()` for card previews (neither changes state), `get_next_at`, `get_ini`, `get_unit_ids`, `get_active_unit`. A turn is `next_unit` then exactly one of `end_turn` / `wait` (or `remove_unit` if the unit dies on its own turn); `next_unit` during a turn is an error. Times closer than 1e-6 are a tie. Scale is `timeline_scale` in `RulesConfig`. |
| `Deck` | `deck.gd` | Draw pile (top = index 0), hand, discard and mana for one battle. `build` (equipped only, ascending instance id then shuffled with the Rng; cards missing from the catalog are left out with an error), `deal_hand(hand_size, rng)` (the hand of one commander turn; `next_hand_bonus` from draw cards adds to it once), `gain_mana(amount, max_mana)` (added to what is left), `discard_hand`, `draw` (reshuffles the discard pile when the draw pile is empty; returns how many were drawn), `can_afford`, `spend` (`ERR_NOT_IN_HAND` / `ERR_NOT_ENOUGH_MANA` change nothing), `size` = `total_cards` always. |
| `BattleCards` | `battle_cards.gd` | Stateless effects for `BattleState`: `check_card`, `check_use` and `valid_targets` (any side, so abilities and enemies can share them), `apply_card` (power = SP or a champion's MAG), `scaled_amount`, `damage_by_unit` (exact damage per unit, also for previews), `area_targets`, `preview_timeline` (the turn order a card would produce), `ability_amount` (per creature x count or MAG, capped), `ability_for` (the ability with that number filled in: pass it with power 0 to `apply_card`, `valid_targets` or `damage_by_unit`), `check_ability` (known, `check_price` = mana or uses left, then `check_use`). Effects and fields are in `data/README.md`. |
| `Damage` | `damage.gd` | Stateless stack damage (4b.4.2): no dice: count x attack x buffs x what the resistance lets through. `expected_stack_damage` (before rounding: previews and the AI), `expected_unresisted`, `type_multiplier`, `stack_ranged_multiplier`, `can_retaliate`, `can_attack_at`, and `resolve_stack_attack` (shot spending, damage, then retaliation in one call, returns a `StackAttackOutcome`). |
| `StatusEffects` | `status_effects.gd` | Active effects of one unit (kind, stat, add, mult, turns left), each also a modifier on the owner with source = kind. `apply` (N of the owner's turns; the same kind refreshes with the new values and the longer duration, never stacks), `apply_defend` (`defend_resist` more physical resistance), `on_owner_turn_start` (removes effects with no turns left, then counts this turn; returns the kinds removed), `remove`, `clear` (end of battle), `has_effect`, `get_turns_left`, `get_effects` (copies). An effect for N turns covers the owner's next N turns and ends when the one after starts; Defend ends at the owner's next turn start. What cards and abilities give is a trait for the whole battle (`WHOLE_BATTLE` turns, `EffectData.duration_turns` 0): of two of a kind the stronger one counts (`is_outdone`). |
| `BattleAI` | `battle_ai.gd` | Stateless, read-only, no dice, never illegal. `choose_actions(battle, unit_id)`: optional MOVE, then ATTACK, ABILITY or DEFEND. Everything is compared as power (`PowerRating.stat_power` per HP, average damage): an attack is worth the HP it takes minus what the retaliation costs (only units with the trait Strike Back), areas count friends, a status counts what it changes in hits dealt or taken. A stack attacks whenever it can reach somebody (a shooter within its range; it steps into range or away from an adjacent enemy when it has the actions for it), uses an ability worth more than its best attack, else walks toward the nearest place to attack from (`Pathfinding.costs_to_goals`). The commander does not advance while its army lives. `choose_card(battle)` for simulated commanders: one card at a time (`{}` = done), because each card changes the battle; play it, ask again, then `choose_actions`. |
| `AutoCombat` | `auto_combat.gd` | Stateless 4b.4.9: `win_chance`, `winner_loss_fraction`, `player_power(battle)` / `enemy_power(battle)` (living units as they stand; no hero bonus once the commander is down), `preview(battle)` (odds, no roll), `resolve(battle)` (one roll, applies the losses, ends the battle, returns a `Result` with the losses per unit). Creature stacks lose whole creatures, champions and the commander lose HP. Works on a `BattleState` right after setup or mid-battle, so the result goes through the normal `get_result` → `apply_battle_result` path, and it emits the same events as a played battle. Numbers are `auto_*` in `RulesConfig`. |

### Grid, map and game

| Class | File | What it is |
|---|---|---|
| `Rng` | `rng.gd` | The seeded generator: `set_seed`, `get_state`/`set_state` (for saves), `roll(min,max)`, `d20()`, `chance(p)`, `range_float`, `shuffle(array)`. |
| `Hex` | `hex.gd` | Stateless shape of the hex grid. Tiles stay `Vector2i(x, y)`; odd rows lie half a tile further east. `STEPS` (the 6 neighbours), `distance`, `center`, `tile_at`, `corners`, `grid_size` (points in tile widths). |
| `Grid` | `grid.gd` | A hex grid: size, blocked tiles, tile costs (at least 1; default 1). `in_bounds`, `set_blocked`/`is_blocked` (off-grid counts as blocked), `set_cost`/`get_cost`, `neighbors` (6 sides, blocked included), `distance` (steps, ignores walls), and for units of 1, 3 or 7 tiles (size 1, 2, 3) `footprint_tiles`, `footprint_center`, `footprint_fits`, `footprint_in_bounds`, `footprint_distance` (1 = adjacent), `tiles_around` (within a range). The anchor of a size 3 unit is its middle. Battle size comes from `RulesConfig.get_battle_grid_size` (16x13 overworld, 10x8 dungeon). |
| `Pathfinding` | `pathfinding.gd` | Stateless paths on a `Grid`: `find_path_sized` and `reachable_anchors` (footprints and flying, used by battles), `costs_to_goals` (distance to the nearest of several goals from everywhere, for the AI), and the one-tile versions `find_path` (A*, same tie-breaks every time), `path_cost`, `reachable_tiles`. A path may cross `no_stop` tiles (allies) but never ends there, and never enters `impassable` ones (enemies) or walls. |
| `OverworldNav` | `overworld_nav.gd` | Walking on the hex map (4b.4.10, hexes since 2026-12-25): `tile_centre` / `tile_of` (hexes squashed so that rows are 1 unit apart), a cost per tile from `RulesConfig.move_costs`, the cheapest way from tile centre to tile centre around the tiles of objects (`find_path`, Godot `AStar2D`), `path_cost` / `segment_cost` (a step costs half of each of its two tiles), `whole_steps` (the last affordable tile, for the party), `stop_at_zone` (enemy zones), `cut_path` and `cut_at_circle` (exact, for enemy groups, which may stop between two tiles), `daily_stamina(rules, commander)` (from `CommanderState.get_speed`). |
| `OverworldState` | `overworld_state.gd` | The map in play: terrain, `nav`, objects and their positions, `party_pos` (a tile centre), stamina, day, gold. `setup_map` (every tile needs a known terrain), `place_party` / `place_party_at`, `get_party_tile`, `add_object` (checks type fields), `restore_object` (same checks, keeps a saved id), `get_object_pos`, `object_near`, `preview_path_to(point)` and `move_party_to(point)` (paths go around objects, stop at enemy zones and are cut at the last affordable tile), `end_day(rules, commander)` (day + 1; stamina = `OverworldNav.daily_stamina`), `get_object_at`, `remove_object`, `get_resource`/`add_resource` (never below 0). `map_id` says which file the map came from. |
| `OverworldMapData` | `overworld_map_data.gd` | Reads `data/maps/<id>.json`: terrain rows, party start, objects (`tile` plus an optional float `pos` inside it). `apply_to(state, rules)`. A bad file fills `errors`. |
| `DungeonState` | `dungeon_state.gd` | Dungeon id, entrance, player position/yaw, defeated encounters. `enter`, `set_player_pose` (written every physics frame by the dungeon scene), `mark_encounter_defeated`, `is_encounter_defeated`. The puzzle (M28-T4): `place` (the `RoadProgress.Place` of this dungeon), `press_switch`, `is_door_open`, `open_shortcut`; the chest is `GameState.open_chest`. `boss` comes from the layout. [PLACEHOLDER] dropped on leaving, so a dungeon entered again starts fresh unless it was cleared. |
| `DungeonData` | `dungeon_data.gd` | Read-only layout from `data/dungeons/<id>.json` (never saved): walls, start, exits, rooms, encounters (id, cell, enemies, zone radius). `load_file`/`parse` (bad files fill `errors`, never crash), `is_wall` (outside = wall), `is_exit`, `cell_to_world`/`world_to_cell`, `start_position`, `room_at`, `reachable_cells`, `get_encounter`, `encounter_position`. |
| `GameState` | `game_state.gd` | Everything saved (table in section 2). `new_game(content, starter_card_ids, seed, map_data)`, `begin_battle(source_id, enemy_ids, placements, content)` → `BattleState.Setup` (overworld group or dungeon encounter), `apply_battle_result` → `Loot`, `cancel_encounter`, `is_battle_pending`, `is_defeated` (the commander is down), `get_enemy_army`, `choose_offer`, `visit_base`, `get_base_at_party`, `get_dungeon_entrance`, `enter_dungeon`, `leave_dungeon`. |
| `SaveSystem` | `save_system.gd` | Stateless; the only code that knows the save format (documented at the top of the file). `to_dict`/`to_json`, `from_dict`/`from_json` → `LoadResult` (`ok`, `error`, `is_old_save`, `state`, `saved_at`), `can_save` (no battle pending), `save_to_slot` (written to a `.tmp` file, then moved over the slot), `load_from_slot` (`user://saves/slot_N.json`; both take an optional folder for tests). |

Autoloads (Nodes, not in `src/core`):

- `GameManager` (`src/autoload/game_manager.gd`): holds `content`, the running `game` (`GameState`) and the `battle` in progress; starts
  new games, opens deployment and battles, writes results back, enters and leaves dungeons, and saves and loads
  through `SaveSystem` (`can_save`, `save_game(slot)`, `read_slot`, `load_game(slot)`, `newest_save_slot`, `has_old_save`,
  `load_newest_save`; `save_dir` lets tests use their own folder).
- `SceneRouter` (`src/autoload/scene_router.gd`): swaps scenes (`MainMenu → Overworld ⇄ Deployment → Battle`,
  `Overworld → Dungeon ⇄ Deployment → Battle`) and plays transitions.
  Before a scene goes, `KeptPrograms` (`src/scenes/common/kept_programs.gd`) keeps one material of every kind it used, so
  the graphics card's programs are not prepared again on the next visit.
- `PauseMenu` (`src/scenes/ui/pause_menu.tscn`): Esc on the overworld, in a dungeon or in a battle pauses the tree and shows
  Resume / Save / Load / Quit to Main Menu. Save and Load open `save_load_menu.tscn` (`SaveLoadMenu`: `save_slot_count`
  slots from the rules, each showing day and save time, Empty, Damaged save or Old save; overwriting needs a second click).
  Save is disabled during battles. Scenes see Esc first, so an Esc that cancels a selected card does not open it.

## 4. How scenes talk to core

Every scene follows the same loop:

```
input ──► build a request (CombatAction, target point, card instance id)
      ──► call the core method ──► ActionResult
              ok == false → show nothing / a "can't do that" hint; state is unchanged
              ok == true  → animate result.events in order, then redraw from state
```

- Scenes **read** state through public fields and query methods (`get_reachable_anchors`, `preview_path_to`, ...),
  for example to highlight tiles or grey out a card.
- `BattleState` also emits `event_added(event)` for every event and keeps them all in `event_log`. A view may
  listen to the signal or animate `result.events`; both carry the same dictionaries. The log is what makes a
  battle reproducible per seed.
- Event dictionaries are `{"type": <EVENT_ id>, ...}`; the fields of each type are listed next to the constants in
  `battle_state.gd`. Views must ignore event types they don't know.

### A battle, start to end

```
Overworld: the party's path enters an enemy group's zone (OverworldNav.stop_at_zone)
Dungeon: the player walks into an encounter's zone
Deployment screen (Deployment):
  pick up to 5 (dungeon 3) stacks and champions from GameState.army, place them in the left 3 columns
  setup := state.begin_battle(source_id, enemy_ids, placements, content)  # BattleState.Setup
  battle := BattleState.new(); battle.setup(setup)
  [Auto] → AutoCombat.preview(battle) shows odds → AutoCombat.resolve(battle)
  [Fight] → battle.start()
Battle scene loop (battle.tscn: BattleView, BattleGridView, BattleInput; events are shown by BattlePlayback, 7.4):
  active unit is the player's commander → 2 actions: move, one play_card(...), defend / wait; melee is free
  active unit is a player stack/champion → its actions (`get_actions_left`): move, shot, ability, defend / wait; melee is free
  active unit is an enemy → while it has the turn: for a in BattleAI.choose_actions(battle, id): battle.apply_action(a)
  timeline bar = battle.preview_turns(12); hovering a card = BattleCards.preview_timeline(...)
Back in GameManager (finish_battle):
  loot := state.apply_battle_result(battle.get_result(), content)      # counts, HP, gold, loot, XP
  level up → HeroProgression offers are in commander.pending_offers → state.choose_offer(card or ability id, content)
  victory → SceneRouter returns to the same overworld point / dungeon position
  defeat  → game over screen (reload from save)
```

Inside `BattleState` a turn is: `Timeline.next_unit` → `StatusEffects.on_owner_turn_start` (Defend and buffs count
down) → the unit spends its actions (`RulesConfig.actions_per_turn`) in any order: `move`, a shot, `ability` and a card cost
one, the `attack` of a melee unit none, each at most once. A ranged unit has only `ranged_actions_per_turn` (1). `defend`, `wait` and `end_turn` end the turn, and so does having nothing left to
do. `check_use_left(kind)` says why something cannot be done any more. An attack reaches as many tiles as
`StackState.get_reach()` says: the range stat, 1 for melee units. The
commander gets a new hand at the start of each of its turns. The mana (`CommanderState.get_max_mana`) is for the whole battle.
The heroes' abilities take mana from the same pool on their own turns.

### Saving

`SaveSystem.to_dict(GameState)` writes ids for definitions (unit type id, card id, map id, dungeon id) and
plain values for everything else, plus `rng` seed and state (as strings: they are 64-bit). Terrain is not saved: the
map is rebuilt from `data/maps/<map id>.json` and then the saved objects replace the map's. Loading rebuilds the
objects through `Content`, so a renamed data file never breaks a save; a changed id does. A missing field gets
its new-game value; a corrupt file (bad JSON, wrong type, unknown id, newer version, a position that does not
fit the map) returns `LoadResult.ok = false` with a message and never calls `push_error`. A pending battle is never
saved (`save_to_slot` returns `ERR_BUSY`).

The format is **version 3** (`SAVE_VERSION`), documented field by field at the top of `save_system.gd`. A version 1 file (the
six-hero party) or version 2 file (the road before the story, M22-T9) is refused before anything else in it is read: `LoadResult.is_old_save` is true, `error` is
`OLD_SAVE_ERROR`, and the menus say "Old save". There is no conversion (ROADMAP 4b.7 #14). Adding an optional field
needs no version bump, because a missing one gets its new-game value. **Every task that adds state to `GameState`
also saves it**: `test_save.gd` lists every saved field and fails when a new one is neither saved nor listed as not saved.

## 5. Conventions

- **Ids** are `StringName` (`&"fire"`) and must come from `Ids`. Unit ids and card instance ids are `int`.
- **Errors in requests** (illegal move, not enough mana) are `ActionResult.failure(ERR_...)`, never `push_error`.
  `push_error` is for programmer errors (unknown stat id, calling a stub). GUT fails any test that triggers one.
- **Randomness**: only `Rng`. Never `randi()`, `randf()`, `Array.shuffle()` or `pick_random()` in `src/`.
  `Audio` has an `Rng` of its own for its takes, so a sound never moves the game's dice.
- **Damage types**: an attack has a physical type (`UnitTypeData.damage_type`: piercing, slash, blunt) and may carry an element (`StackState.get_element(rules)`: its nature or a trait), which adds `get_element_share(rules)` of the hit. They land one after the other, each with its own resistance, rounding and HP loss (`Damage.type_parts`, `Damage.land`), and each gives its own `damaged` event (`part` from the second on), then one `creatures_killed` for all. `Damage.type_multiplier` puts both together with the target's resistances. A card or ability deals one type.
- **Resistance**: there is no DEF. `StackState.get_resistance(type)` is the percent of a damage type kept out: the unit's own number (with gear and traits), plus `STAT_RESIST` modifiers (gear, auras, cards, Defend) for the three physical types. Below 0 is weak; 100 is immune and takes 0 damage.
- **Unit levels and traits**: a creature stack gets 1 XP per won battle it survived (`StackState.xp`, the average over its creatures, so `Army.add_creatures` brings it down). Every level after the first is one pick of three `UnitTraitData` (`UnitTraits.roll_offer`, kept in `StackState.trait_offer`; `GameState.pick_trait`). `StackState.traits` holds the picks in order and `get_active_traits(rules)` those of the levels the stack has now; the others sleep. `BaseStats.make_unit` puts them on the battle copy; element and attack shape are read from the picks. `TraitData` is something else: the one special trait a unit is born with.
- **Numbers**: from `RulesConfig` or the definitions, never literals in rules code. A resistance of 100 = immune
  and "range 1 = melee" are definitions of the format, not tunable numbers.
- **Hex grid**: only `Hex`, the footprints in `Grid` and `OverworldNav.tile_centre` / `tile_of` know the shape of the tiles.
- **Stubs**: only an architecture task (M1-T1, M9-T1, M15-T1) may add them. Each is marked `# STUB M15-T1 -> <task>` and calls
  `push_error("STUB M15-T1: ...")`, so a test that reaches one fails. The task named after the arrow replaces it with real
  code and tests. Those left today are the phase 3 ones listed in 7.3.

## 6. Phase 2: how the first battle system was replaced (M9 to M14)

### 6.1 Side by side, then switch, then delete

Phase 2 replaced the six-hero battle and tile movement with a commander, stacks, a timeline and free movement
(ROADMAP 4b); since 2026-12-25 battles and the overworld are both on hexes. The new classes were built beside the old ones, the scenes switched over (M11, M13), and M14-T1 deleted
the old code, data and tests. Files and tests that kept a `_v2` in their name date from that time; there is only one
battle system now.

### 6.2 What M14-T1 removed

| Removed | Replaced by |
|---|---|
| `CombatState`, `Initiative` | `BattleState`, `Timeline` |
| `CardEffects`, `EnemyAI`, `QuickBattle`, `BattleRewards` | `BattleCards`, `BattleAI`, `AutoCombat`, `GameState.apply_battle_result` with `HeroProgression` |
| `UnitState`, `UnitData`, `EnemyData`, `Stats`; `data/heroes/`, `data/enemies/` | `StackState`, `UnitTypeData`; `data/units/` |
| `combat.tscn`, `CombatView`, `CombatInput`, `CombatSandbox`, `GridView` | `battle.tscn`, `BattleView`, `BattleInput`, `BattleGridView` |
| `CombatHud`, `UnitPanel`, `TurnOrderBar`, `CardHand`, `CombatResult`, `ability_bar.tscn` | the battle HUD in `BattleView`, `TimelineBar`, `BattleHand`, `BattleAbilities` |
| `Damage.roll_attack`, `expected_damage`, `hit_chance`, `raw_damage`, `distance_multiplier` | `Damage.resolve_stack_attack`, `expected_stack_damage`, `stack_ranged_multiplier` (no miss chance) |
| `Deck.start_round`, `hand_size`; `StatusEffects.apply_for_rounds`, `on_round_end`; `duration_rounds` | `Deck.deal_hand`, `commander_start_hand_size`; durations in the unit's own turns (`duration_turns`) |
| `EffectData.battle_amount`, `works_in_v1`; stats `mag`, `res`, `spd`, `max_hp` | `amount`; `Ids.STACK_STATS` |
| `GameState.party`, `begin_encounter`, `apply_combat_result`, `is_party_wiped` | `army` and `commander`, `begin_battle`, `apply_battle_result`, `is_defeated` |
| `OverworldState.party_tile`, `move_party`, `preview_path`, starvation | `party_pos` / `get_party_tile()`, `move_party_to`, `preview_path_to`; there is no food any more (M22-T9) |
| `RulesConfig`: hit chances, variance, `initiative_die`, `combat_grid_*`, `mana_per_round`, `max_party_size`, `stamina_per_day`, `terrain_costs`, food and starvation per hero | `battle_grid_*`, `mana_per_battle`, `army_max_stacks`, `stamina_base` and its group, `move_costs` |
| Save format 1 (`party`, `party_tile`) | Save format 2 (`army`, `commander`, `party_pos`) |

`test_core_architecture.gd` fails if one of the deleted classes comes back.

### 6.3 Decisions still in force

- The commander's stat block is a unit file, `data/units/commander.tres`, so it gets a portrait and power like any unit.
- ROADMAP 4b.4.5 says the commander gains +20 HP per level and 4b.4.11 says +10. The code reads one rules number,
  `commander_hp_per_level`, now **40**, since level-ups are rarer.
- `enemies` in map and dungeon files lists the figures shown, one unit id each; `army` is the real size of the group.

## 7. Phase 3: the road to the red castle (M15 to M21)

Set up by M15-T1 for ROADMAP 4c. The shared files (`game_state.gd`, `save_system.gd`, `content.gd`, `ids.gd`) already
have their phase 3 fields, save blocks and ids, so the tasks that run side by side mostly work in files of their own.

### 7.1 New state: one owner each

| State | Owner | Save block | Filled in by |
|---|---|---|---|
| Equipment worn by the commander and the heroes | `CommanderState.gear` (`GearState`) | `commander.gear` | done. That of stacks is in `StackState.gear`, what nobody wears in `Army.gear_bag` |
| Dungeons cleared for good | `GameState.progress.cleared_dungeons` | `progress.cleared_dungeons` | M17-T1 |
| Battles won | `GameState.progress.battles_won` | `progress.battles_won` | M17-T1 |
| Game won | `GameState.progress.won` | `progress.won` | M17-T1 (set), M17-T5 (shown) |
| Guards, last stretch, the castle | `OverworldState.objects` | `overworld.objects` (as before) | M16-T1 (map), M17-T1 (rules) |
| Regions and their names | `OverworldState.regions`, `region_names` | none: rebuilt from the map file | M16-T1 |
| Looks: models, clips, effects | `Visuals` (static data, `data/visuals/`) | none: display only | M15-T2, M16-T2, M18 |

What is deliberately **not** stored, because it can be read from the above:

- **How far along the last stretch, and whether the castle is open:** a beaten guard leaves the map objects, so both are
  read from the enemy groups with a `stretch` that are left (`RoadProgress.is_castle_open`, `get_goal`).
- **Whether a boss's reward was given:** it is given when `mark_dungeon_cleared` returns true, which happens once.
- **Base healing:** `GameState.visit_base` already heals the commander and the champions to full. It uses
  `CommanderState.get_max_hp`, so HP gear counts. No new state.
- **Days and army left** on the victory screen: `overworld.day` and `army`.

The save stays version 2: every new field is optional and a missing one gets its new-game value.

### 7.2 Classes

| Class | File | What it is |
|---|---|---|
| `GearData` | `gear_data.gd` | Read-only equipment for any unit: `tier`, `worn_by` (special pieces), `bonuses` (percent of the wearer's own stat; points for resistance and Speed), `is_for_army`, `element`, `perks`; `fits`, `is_unique`. In `data/gear/`. |
| `GearState` | `gear_state.gd` | `worn` (unit type id → items) of the commander and the heroes; `get_worn`, `get_army_bonus`. Static, for every unit: `total`, `raise`, `add_perks`, called by `BaseStats` and `CommanderState`. |
| `RoadProgress` | `road_progress.gd` | `cleared_dungeons`, `battles_won`, `won`, `extra_days`, `places` (a `Place` per dungeon id: switches, shortcut, chest, enemies that stay away; `get_place`); `is_dungeon_cleared`, `mark_dungeon_cleared`, `is_castle_open`, `get_goal`; the main objectives: `get_objective`, `get_days_left`, `give_time`. |
| `Visuals`, `UnitLook`, `ObjectLook`, `ProjectileLook`, `SpellLook` | `src/scenes/common/visuals/` | The looks in `data/visuals/`, by id. Scenes read `Visuals.shared()`; `src/core` never does. A missing look is null and the scene falls back to `PrimitiveModels` or a move by code. |

Also new: `GameState.get_battle_place(source_id)` (region id, dungeon id or `red_castle`, for the arena's look),
`OverworldState.region_at(tile)`, `DungeonData.get_boss()`, `Content.gear`, and the map object type
`red_castle` with its field checks. `enemy_group` may have `guard` and `stretch`. Formats are in `data/README.md`.

### 7.3 What each task fills in

**M16-T1 (map, regions, guards), done:** a new game starts on `overworld_02` with its regions, seven guards and castle;
how its passes work is in `data/README.md` ("The big map"). Until M17 fills them in, stopping on the castle does
nothing. Both files are big places with a switch puzzle and a chest since M28-T8 (ROADMAP 4j.4).

**M17-T1 (castle, dungeon rewards, winning), done:**

- `GameState.is_castle_ready(object_id)`: the object is the red castle, the last stretch is beaten and the game is not won
  yet. Only then does `get_enemy_army` return the garrison and `begin_battle` accept the castle, like an enemy group.
- `apply_battle_result` on a victory adds 1 to `battles_won`. For the castle it sets `won` and leaves the castle on the
  map; it cannot be fought again.
- `DungeonState.boss` is the layout's boss encounter, set on entering and on loading (not saved). When it falls,
  `mark_dungeon_cleared` returns true once, and its card goes to the player and into `Loot.card_ids`.
- `enter_dungeon` marks every encounter of a cleared dungeon defeated, so it stays empty. One left before its boss is
  beaten still starts fresh.
- `DungeonData` checks the shape of `boss` but not its ids: the test of the dungeon files must (M17-T2).

**M17-T3 (gear), done.** Where the bonuses go in:

- `CommanderState.get_max_hp`, `get_spell_power` add the worn items. Read SP and KN through these getters:
  the fields `spell_power` and `knowledge` are the values earned by levels, and those are what is saved.
- ATK, resistance and INI of the commander, and the banner for every stack and champion [PLACEHOLDER: not on the commander], go in
  through `BaseStats` (8.3), so battle, timeline, AI and power need nothing else.
- Change gear with `GameState.equip_item` / `unequip_item`, for any unit by its type id: they move the item from and to the bag and cap
  the HP. Refused during a battle.

**M17-T5 (victory screen):** stopping on the castle must call `start_overworld_battle` when `is_castle_ready`. `GameManager.finish_battle` goes to the victory screen when `progress.won` has just become
true. The load list reads `LoadResult.state.progress.won`.

### 7.4 Looks and battle animations

Each kind of look has its own folder under `data/visuals/`, and each task its own part of it; the table and all fields
are in `data/README.md` ("Visuals"). The queue (`BattlePlayback`, M18-T5) plays `BattleState` events, which come in this
order:

```
moved → attacked → damaged, creatures_killed, went_down (target)
      → retaliated → damaged, creatures_killed, went_down (attacker) → stack_split
card_played or ability_used → status_added / healed / damaged ... (every target) → stack_split
```

- The stacks hold the final values as soon as the call returns, so counts and HP on the field must come from the events
  (`hp`, `count`), not from the state, until the queue is empty.
- `status_added` names the kind (`ini_down`), not the card, and Slow and Static share a kind. The look is that of the last
  `card_played` or `ability_used` before it, or `defend` after a `defended`. The view keeps it per unit and kind; the same
  kind again replaces it. The new half of a split stack starts with a copy of the first half's looks.
- Stall is no status: its marker starts at `card_played` on the target and goes at that unit's next `turn_started`.
- A multi-strike attack is one `attacked` per target, one after the other.

Over the dark filter (M27-T3): `WorldFilter.draw_over(mesh)` keeps a mark on the ground sharp and under the units,
`outline_unit(model, is_enemy)` outlines a finished model in its side's color, `set_active()` doubles the outline of the
unit whose turn it is, and `show_only_with_filter(node)` hides a node while the filter is off.
In a dungeon, `hide_outline_behind_walls(model)` keeps the outline from showing through a wall.

How the queue works, for the tasks that add looks:

- `BattleView` sends every event to `BattlePlayback.add`. Each becomes a `Step` (walk, strike, shot, retaliation, cast,
  hit, heal, status, split, death), or a note that takes no time (turns, timeline). What a card or ability does to several
  units is one step per kind; a chain (`chain_count`) keeps one step per unit.
- When a step starts, its result goes on the field (`BattleGridView.place_unit`, `show_total_hp`, `split_unit`, ...) and
  `_animate()` plays its look (`play_*`). Add a look there and hold the step with `step.wait_for(tween)`, or with
  `step.wait()`, which returns a Callable to call when it is over. The step ends when all of them are, or at its limit in
  `data/visuals/battle_timing.tres`. `settle()` must undo a look that is cut short.
- Attacks (M18-T6): `UnitVisual` reads the clips and effects from the unit's look; `HitEffect` (`effects/hit_*.tscn`)
  is what appears where a blow lands, and `Projectile` (`effects/projectile.tscn`, set up from a `ProjectileLook`) is
  everything that flies. M18-T3 adds looks to these.
- Spells (M18-T3): the `cast` step plays the card's or ability's `SpellLook` (`BattleGridView.play_spell`) and ends when
  the spell has arrived, so damage and healing numbers come after it. `Step.targets` collects the units its events name.
  A card or ability added to `data/` needs a file in `data/visuals/spells/`.
- Spells, hits and status effects (M27-T5) are built from `GlowShapes`: few large squares in palette colors, named by
  `color_name` in the looks and effect scenes. `GlowShapes.show_sharp()` draws a shape smeared by the filter and sharp on top
  of it; trails are left to the filter. A mesh without a material in a projectile's scene glows in the look's color.
- `status` steps hold nothing up and take no time. Nothing stays on a unit while a buff or debuff lasts (M31-T2): it is on the unit's
  stat card only. `leaves_status` in a spell's look gives it the common sound of a buff or debuff.
- The unit whose turn it is wears a `TurnMarker` (`BattleGridView.active_unit`), and its portrait in the `TimelineBar` a pulsing gold frame.
- Orders, `BattleAI` and the HUD wait for `BattleView.is_busy()`. React to an event in `BattleView._on_event_played`, not on
  `BattleState.event_added`, which is ahead of the field.
- Units are `ModelLibrary` models (M18-T1): `Visual` moves along the ground, `Visual/Body` carries lunges, shakes and
  flight height, and `get_model(unit_id)` is turned and plays the clips. `settle()` puts all of them back to rest. A walk
  takes as long per tile as its clip needs (`walk_metres_per_second` in the look, `walk_clip_rate` and
  `walk_max_per_tile` in the timing).
- With `animate` off each step is over at once. `flush()` jumps to the end (auto combat).

**Arenas (M18-T2).** `BattleArena` (`src/scenes/combat/arena.gd`) is the ground, scenery and obstacles of a
battle; `arena_*.tscn` only set its values, one per place. `BattleGridView.place` (set from
`GameState.get_battle_place` by the deployment and battle views before `build`) picks it. Nothing south of the grid is
taller than `SOUTH_HEIGHT`, so the default camera sees every unit. Since M27-T8 the ground, walls, rocks and dungeon pieces take their
pictures from `art/textures/` through `PlaceMaterials`, which `DungeonLook` uses too (walls that are not KayKit pieces, such as house fronts, a palisade or cave rock, are built by `PlaceShell`), and every other color is a name in the
`Palette`. `ground_shade` and `field_light` set how bright the grid is.
The land is one mesh (`height_at`, `battle_ground.gdshader`): flat on the grid, so units, marks and clicks need no heights, and
around it hills (`hill_height`, `terraces`) and a stream, ponds or glowing cracks (`liquid`). `worn_ground` is the picture of
the track and the bare patches. `rim` stands along the edge of the grid, `detail` on it (at most `DETAIL_HEIGHT` tall, so that
nothing looks like an obstacle). `BattleGridView.arena_seed` (`seed_for` the encounter) moves all of it, so battles in one place
differ, while deployment and battle show the same land. None of it changes a rule.

### 7.5 Sound (M21)

The `Audio` autoload (`src/autoload/audio.gd`) plays everything; scenes only name an id. An id is a `SoundLook` file in
`data/audio/`, with its files, volume and bus (format in `data/README.md`, "Audio"). Nothing else loads a sound file, and
no path or volume is in code.

| Call | What it does |
|---|---|
| `Audio.play(id)` | A sound once: a random take, never the same twice in a row, at a slightly random pitch. Left out when the same one plays 3 times already or 24 sounds play (`data/audio/mix.tres`). |
| `Audio.play_music(id)` | Crossfades. Safe to call again with the same id: nothing restarts. `&""` fades out. |
| `Audio.play_ambience(id, quieter = false)` | The same for background noise; `quieter` for battles, and it can change while the noise goes on. |
| `Audio.set_music_ducked(reason, ducked)` | Quieter music until the same `reason` is set to false. The pause menu does this; jingles need no call. |
| `Audio.attach_loop(id, node_3d)` | A loop heard near a node (`torch_loop`). It goes away with the node. |
| `Audio.get_music_id()`, `get_ambience_id()` | What plays now, or `&""`. |

- **Tracks** (`TrackPlayer`, one for music and one for background noise) live in the autoload, so they go on when the scene
  changes or the game is paused. A look with `resumes` (regions, dungeons, base) goes on from where it stopped; the others
  start over with their next take. The normal battle music is one id, `battle`, whose two takes play in turns. A file that
  does not loop by itself crossfades into its next take or its own start. So M21-T3 only has to name the right id.
- **Music and background noise** (M21-T3): scenes say where the player is through `PlaceSound`
  (`src/scenes/common/place_sound.gd`), which names the ids: `explore`, `recruit`, `deployment`, `battle` and `screen`.
  A new dungeon needs a line in `PlaceSound.DUNGEON_TRACKS` (and one in `BattleArena.PLACES` unless its battles look like the crypt). `OverworldView` only sounds for the running game, so the map
  behind the menus is silent.
- **Buses** (`default_bus_layout.tres`): Music (also the jingles), Effects, Interface (menus and cards) and Background, all
  under Master. Only the volume settings set the bus volumes and mutes (`Audio.set_volume`, `set_muted`, kept by
  `SoundSettings` in `user://settings.cfg`, not in the save slots); playing sounds changes only the players.
- **An unknown id or a missing file** is silent with one warning. For a track, what was playing fades out.
- **Menu, card, overworld and dungeon sounds** (M21-T6): the `UiSounds` autoload gives every button and slider its
  sounds (a button's own sound is its metadata, or its name in `UiSounds.CLICKS`) and `FloatingPanel` sounds opening (`open_sound`)
  and closing, so a new screen needs no code. Everything else is one `Audio.play` where the thing happens.
- **Battle sounds** start in the `play_*` looks of `BattleGridView` and the steps of `BattlePlayback` (7.4), never from
  `BattleState.event_added`. With `animate` off or during `flush()` no step plays a look, so none sounds.
  A card or ability (M21-T5) sounds three times: `cast_player` or `cast_enemy`, then the `launch_sound` and `land_sound` of its
  `SpellLook`, once for all its targets (a chain lands at every jump). `status_ends` plays at most once per turn start, not for
  Defend and not when the battle ends. Every turn starts with `turn_player` or `turn_enemy`, and a special trait that does
  something of its own (heals, weakens, burns neighbours) has its sound in `BattleGridView.TRAIT_SOUNDS`.
- **Loudness** (M21-T7): targets per kind of sound are in `data/README.md` ("How loud"); a limiter on Master keeps the total
  below -1 dB.

### 7.5b The look of the 3D view

The `WorldFilter` autoload (`src/autoload/world_filter.gd`, shader in `src/scenes/common/world_filter.gdshader`) lays the dark,
finely pixelated look (some presets also smear) over the 3D view of every scene; no scene needs to know about it. Its canvas layer is -1, so
everything on a `Control` or a `CanvasLayer` of 0 or more stays sharp. Every `Label3D` is drawn again on top by a second
camera while the filter is on; other things in the 3D world are not. The numbers are a `ScreenLook`, kept in the
section `look` of `user://settings.cfg` and changed on the `LookPanel` (main menu, pause menu) or switched with L. In a new
install it is on, with the preset `WorldFilter.DEFAULT_PRESET`. A camera in the group `soft_filter` (the map's) sees the
look softened by `data/visuals/map_softening.tres`: a share of each of the four numbers, so presets and
sliders still count. A look can bring its own (`map_softening`; "Clear paint" and "Wet ink" do). When a new
default should reach players who have an older look saved, raise `WorldFilter.LOOK_VERSION`: they start from it once.

Characters are smeared less than the scene: `ScreenLook.character_smear` is the share left on every model given to
`outline_unit()`, found with the silhouettes that the outlines are made from. Things such as levers and the chest pass
`is_character = false` and keep the full smear.

Colors come from one `Palette` (`data/visuals/palette.tres`): `Palette.shared().fire` in code, `Palette.color(name)` for a name kept
in data. They are the colors before the filter. Scenes move over to it with M27-T2 to M27-T9.

### 7.6 Which files belong to which task

After M15-T1, M15-T2, M15-T3, M16-T1, M17-T3 and M18-T5 can run at the same time:

| Task | Its files | Shared files it may touch |
|---|---|---|
| M15-T2 | `art/models/`, `art/CREDITS.md`, `model_library.gd`, `data/visuals/units/`, `data/visuals/objects/` | none |
| M15-T3 | `world_light.tscn` and `world_light.gd` (the one light setup), `fog_bank.gdshader`, `fire_light.gd` (every fire's light, M27-T2), `environment_*.tres`, the light nodes in the scenes | `battle.tscn` (light only) |
| M16-T1 | `overworld_02.json`, `overworld_map_data.gd`, `overworld_state.gd`, stamina and terrain rules numbers | `game_state.gd` (the default map path only) |
| M17-T3 | `gear_*.gd`, `commander_state.gd`, `data/gear/`, power and battle files listed in 7.3 | `game_state.gd` |
| M18-T5 | `battle_playback.gd`, `battle_view.gd`, `battle_grid_view.gd`, `data/visuals/battle_timing.tres` | none |

M17-T1 follows M16-T1 and may overlap with M17-T3: they meet only in `game_state.gd`, in different functions.

## 8. Phase 4: the story of act 1 (M22)

Set up by M22-T1 for ROADMAP 4d: the data formats, the files and the saved fields. Since M22-T9
all of it is in play. Formats are in `data/README.md`.

### 8.1 New state: one owner each

| State | Owner | Save block | Used by |
|---|---|---|---|
| Extra days for the main objectives (old saves) | `GameState.progress.extra_days` | `progress.extra_days` | |
| XP of the heroes in their classes | `CommanderState.hero_ranks` (`HeroRanks`: champion id → XP) | `commander.hero_xp` | M30 |
| Abilities learned from the hidden skill tree | `CommanderState.skills` (`SkillState`) | `commander.skills` | M23-T1, section 9 |
| Passives and how often each was found | `CommanderState.passives` (`PassiveState`) | `commander.passives` | M22-T2 (found), M22-T3 (effects), M22-T8 (list) |
| Friendly factions | `GameState.progress.factions` | `progress.factions` | M22-T2 (won), M22-T4 (their stacks) |
| Story moments shown | `GameState.progress.seen_beats` | `progress.seen_beats` | M22-T4 (when), M22-T7 (panel) |
| Regions the party has entered | `OverworldState.visited_regions` | `overworld.visited_regions` | M22-T4 (story moments) |
| Encounters and landmarks on the map | `OverworldState.objects` | `overworld.objects` (as before) | M22-T2 (fight), M22-T5 (models), M22-T9 (map) |

A beaten encounter leaves the map objects, so nothing else records it. Every new field is optional: a save without them loads
with none found. The save became version 3 in M22-T9.

**M28-T6 (the bigger map), done:** a new game starts on `overworld_03`, written by `tools/make_overworld.py` (`data/README.md`,
"The big map"). Saves name their map, so older ones go on on `overworld_02`.

**M22-T9 (the story on the map), done:** `overworld_02` holds the camp, 2 dungeons, 7 guards, Veyra, the 15 encounters and the
landmarks. Piles, chests, card pedestals, food, wood and `overworld_01` are gone.

**M22-T2 (encounter fights and rewards), done:**

- `GameState.get_encounter(object_id, content)` is the definition behind a map object, and `get_enemy_army(object_id, content)`
  its army. `begin_battle` accepts an encounter only while the party stands on its tile: it has no zone.
- Every won fight has a reward tier: an encounter's `stars`, or `reward_tier` of a guard (default 1). The castle gives nothing. A fight in a
  dungeon has `reward_dungeon_tier`; a boss with a card in the layout has that card.
- A victory gives XP at once. Its find and its gold are a choice: `EncounterRewards.roll_offer` rolls the find with the game's
  Rng (an ability card, equipment, or extra XP) into `Loot.offer_*`, `GameState.pending_loot`
  holds it, and `GameState.choose_loot(take_gold, content)` gives one of the two. `RewardPanel` asks; saving waits for it.
- `EncounterRewards.pick_gear(tier, game, content)` picks an item of the `ItemPool`, the same equipment the Shop sells, and
  `give_gear(item, game, loot)` hands it over.
- Every place on the map has a `text` in its layout: `GameManager.meet_place` shows it in the `EncounterPanel` before going in.
- After an encounter `Loot` also has `encounter_id`, `champion_id` and `faction`; the closing text
  is `EncounterData.get_closing_text(loot.champion_id)`.

### 8.2 Classes

| Class | File | What it is |
|---|---|---|
| `EncounterData` | `encounter_data.gd` | Read-only encounter (4d.4): texts, `stars`, `army`, `champions`, `faction`; `get_closing_text(joined)`. Its place is the map object's `tile` and `pos`. M22-T2 fights it, M22-T7 shows it. |
| `EncounterRewards` | `encounter_rewards.gd` | Stateless 4d.5: `roll_offer`, `give_offer`, `pick_gear`, `give_gear`, `check_tier`. Weights are `RulesConfig.reward_*`. |
| `StoryBeatData` | `story_beat_data.gd` | Read-only story moment (4d.3): text, `order`, `trigger` and `trigger_id`. `StoryBeats` decides when it is due. |
| `StoryBeats` | `story_beats.gd` | Stateless: `next_due(game, content)`, `is_due(beat, game)`. |
| `FactionAllies` | `faction_allies.gd` | Stateless: the stacks friendly factions send (`make_stack`, `make_stacks`), `get_faction_name`, `unit_label`. Numbers and names are `RulesConfig.faction_allies`. |
| `PassiveData` | `passive_data.gd` | Read-only passive (4d.6): `rarity`, `max_times`, `effects` (`Ids.PASSIVE_EFFECTS` → amount). |
| `PassiveState` | `passive_state.gd` | `found` (passive → times); `add`, `count_of`, `get_bonus(effect)`. The rules read it through `CommanderState.get_passive_bonus(effect)`. |
| `BaseStats` | `base_stats.gd` | The one place that raises the player's units: `raise(type, commander)`, `max_hp`, `make_unit(stack, commander)` (8.3). |

- `RoadProgress.add_faction` and `mark_beat_seen` return true only the first time.
- `Content` also checks what one file cannot: that an encounter's units exist and that no two story moments share an `order`.
- Ids of factions say who they are, not what they are called: names may still change.
- `war_band` (effect `hero_places`) is the "hero size" passive. The three limits it works within (places at the start, at
  most, and at most in a dungeon) are rules numbers (8.3).

### 8.3 What each task fills in

**M22-T3 (passives) in the rules, done:**

- `BaseStats.raise(type, commander)` returns the stat block with banner and passives in it: the original when nothing
  changes it, else a copy. `BattleState.setup` makes the player's units with `BaseStats.make_unit`, so in battle
  `StackState.type` is the raised block and a spell multiplies it. `StackState.unraised_type` keeps the definition, for the
  stat sheet. Enemies never go through it. The bonuses of the skill tree (section 9) are modifiers on top.
- `PowerRating.stack_power` and `champion_power` rate a stack as it is. For a unit of the army outside battle pass
  `BaseStats.make_unit(...)`; `army_power` does, and counts only the strongest champions that fit the hero places.
- Recruit with `GameState.recruit`, which needs the party at the base. `GameState.on_new_day(content)` runs after every End Day:
  it restocks the base and pays the daily gold.
- Main objectives (`RulesConfig.main_objectives`) have a last day. `GameState.is_out_of_time(rules)` is true once the current one is
  missed; `GameManager` then opens the game over screen instead of beginning the day. `OverworldHud` shows the days left.
- `BaseScreen` (`src/scenes/ui/base_screen.*`) shows both. While it is open `OverworldCamera.show_place()` holds the camera on
  the base, and `leave_place()` takes it back.
- `TownView` (`src/scenes/town/`) is the same town on foot. "Walk around the town" on the base screen opens it
  (`GameManager.enter_town`), its gate goes back (`leave_town`). The game stays on the overworld on the base's tile, so nothing
  of it is saved. `TownShapes` builds each building per level; a new building also needs a place in `TownView.PLACES` and a
  size in `TownShapes.SIZES`. The player is the dungeon's (`src/scenes/dungeon/player.tscn`).
- Places: `CommanderState.get_stack_places(arena, rules)` and `get_hero_places(arena, rules)`, also on `Deployment`.
- Passives that need the commander: pass it to `OverworldNav.daily_stamina`, `OverworldState.end_day`,
  `GameState.victory_gold` and `HeroProgression.xp_for_victory`. Heals go through `BattleCards.heal_amount`.
- Field Medic: `apply_battle_result` gives the creatures back and lists them in `Loot.recovered`.

**Held settlements (4d.3):** a landmark with `freed_by` changes look and text when that encounter is won
(`OverworldState.free_settlements`, called by `GameState`); it is saved like any other field of a map object.

**M22-T4 (friendly factions at Veyra, story moments), done:**

- `GameState.get_allies(source_id, content)` gives one stack per friendly faction for the battle at the red castle, and none
  for any other. Pass them to `Deployment.create`; `begin_battle` accepts them next to the army's own units.
- `StackState.faction` marks an ally. Two player stacks of one type can be in a battle, so tell units apart by `unit_id`, or
  by `get_deploy_id()` while laying the battle out. Allies take no stack or hero place, get the banner and the army passives
  but no equipment, and are left out of `BattleState.Result.counts_left`, so the army never sees them.
- They count in `AutoCombat` like any player stack, and in the threat label through the `allies` of `PowerRating.army_power`.
- A story moment is due when its trigger has happened, read from the saved game, and it is not in `progress.seen_beats`. Show
  `StoryBeats.next_due`, call `progress.mark_beat_seen`, ask again. It leaves out the `castle_taken` moment, which belongs to
  the victory screen. A region counts as entered when the walked path crosses it.
- `RoadProgress.get_goal` has a new first goal, `GOAL_FOLLOW_ROAD`, until guard `g1` is beaten.

**M22-T7 (story and reward panels), done:**

- `StoryMenu` (autoload, like `LevelUpMenu` a `MenuOverlay`: modal panels over the scene, tree paused) shows `EncounterPanel`,
  `RewardPanel` and `StoryPanel`. It decides nothing; `GameManager` tells it what to show.
- `GameManager.show_next_panel()` is the one queue after a battle, a load, a new game, a dungeon left or a walk into another
  region: the reward, then level-up choices, then `StoryBeats.next_due`. Every panel calls it again when it closes, and a moment
  is marked as seen when its panel closes.
- Walking onto an encounter sends `OverworldView.encounter_reached`, `GameManager.meet_encounter` opens the panel, and only
  Step in begins the battle. A click on the encounter the party stands on opens the panel again.
- The victory screen shows the `castle_taken` moment and marks it.
- In scene tests a won battle now opens the reward panel, which pauses the tree: `tests/fixtures/pick_level_up.gd` goes through
  every panel. A test that crosses regions or uses New Game meets story moments too.

## 8b. Special traits (M26)

ROADMAP 4h. `TraitData` (`trait_data.gd`) is the read-only definition, `UnitTypeData.special`. `TraitRules` (`trait_rules.gd`) is
stateless and works out hit multipliers, auras, newborn creatures and targets; `BattleState` applies them and `BattleAI` values
attacks with the same numbers. In a battle, `StackState.auras` holds the auras that reach a unit (modifiers, refreshed on every
move, fall and split, without events), `born` the newborn creatures (never in a result) and `turns_taken` its turns. What a
trait does sends `trait_used` and then the usual events; a status has the kind `trait_<id>`, so it stacks with a card's.

## 9. The hidden skill trees (M23, six trees since 2026-12-25)

The commander's abilities (ROADMAP 4e in the progress tracker): six hidden trees (`SkillData.TREES`) and their combos.
The player never sees the tree, a path or a requirement. An ability is only ever shown as a choice at a level-up.

| Class | File | What it is |
|---|---|---|
| `SkillData` | `skill_data.gd` | Read-only ability from `data/skills/*.tres`: `tree`, `requires` (any one opens it), or `combo_of`, and what it does. `changes_card(card)` says whether a card is in its group. |
| `SkillState` | `skill_state.gd` | What the commander has learned: `learn`, `learn_combos`, `is_open(skill)`, `count_in(tree)`, `can_use(card)`, `get_perk`, `apply_to_troop(stack)`, `improve_card(card)`. |

- `HeroProgression.roll_level_offer`: `offer_started_skills` skills of started trees, the rest from new trees, never one that would
  do nothing yet, cards only when skills run out, shuffled. A combo is learned with the pick that completes it and shown on its own.
- **Class trees** (2026-12-27): the player picks the commander's class for a new game (`ClassPanel`, main menu). Each class is a
  unit type of kind `commander` with one of the `HeroClassData` in `hero_classes`; `commander.tres` is the Knight, so older saves
  are Knights. A skill with `hero_class` belongs to that class's tree of 7 (4 rows). Every offer has `offer_class_skills` of
  them, first, on top of the others. They may change the commander itself: `SkillState.raise_commander` (stats, shape, abilities;
  used by `BaseStats.raise`), `apply_to_commander` (perks), and the getters of `CommanderState` (HP, Ability Power, mana, cards).
  An ability a skill `teaches` costs mana like a hero's. `Content.get_commanders` lists the choices.
- `SkillState.can_use` decides which cards enter the deck (`Deck.build`); the Abilities screen dims the others.
  A learned skill opens the cards of its tree up to its `opens_tier`; the player reads "Opens tier 2 attack abilities".
- **Perks** are the rules skills change. The ones of the troops travel on `StackState.perks` and are read where the number is
  made: `Damage.type_multiplier`, `AttackShape`, `TraitRules.hit_multiplier`, so the AI and previews know them too. The ones of
  the commander are read with `BattleState.get_perk(side, perk)`.
- Temporary HP (`StackState.temp_hp`) is lost before real HP; `damaged` events then carry `absorbed`.
- The ids of abilities and cards share `pending_offers`, so `Content.check_skills` refuses an id used by both.
- `improve_card` is applied once, where a battle takes its cards (`Deck.build`). Costs,
  previews and card texts in battle need nothing else. Screens outside battle call it themselves.
- `apply_to_troop` runs next to `GearState.apply_banner` in `BattleState.setup`. M22-T3 may move both into `BaseStats`.
- The power rating counts every learned ability alike (`hero_bonus_skill_weight`).
